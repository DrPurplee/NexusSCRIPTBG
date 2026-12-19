--[[
  TEL-AVIV V14 | TA IMGUI balanced adaptive height
  MAIN: Fly, Noclip, Spinbot
  VISUAL: Oriented ESP Box, Skeleton, Line, Name, Distance, Health
  COMBAT: Silent Ray (unchanged V10 hook), separate camera Aimbot
  EXPLOITS: one Device dropdown; sends on selection change

  Uses the provided GitHub UI; caps window height to content (TA 2.3).
  No license, webhook, telemetry or extra external loader is included.
  V14: ESP preview with Girl_power9526 avatar and per-element colors; Rainbow ESP/FOV.
  The library itself is loaded dynamically via game:HttpGet.
  Intended only for an environment where testing is authorized.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = assert(Players.LocalPlayer, "TEL-AVIV: client only")

local okEnv, env = pcall(function() return getgenv() end)
if not okEnv or type(env) ~= "table" then env = _G end

for _, key in ipairs({"TA_RAY_V14", "TA_RAY_V13", "TA_RAY_V12", "TA_RAY_V11", "TA_RAY_V10", "TA_RAY_V9", "TA_RAY_V8"}) do
    local old = env[key]
    if type(old) == "table" and type(old.Destroy) == "function" then
        pcall(old.Destroy)
    end
end

local UI_URL = "https://raw.githubusercontent.com/DrPurplee/NexusSCRIPTBG/refs/heads/main/vacances.lua"
local okSource, uiSource = pcall(function() return game:HttpGet(UI_URL) end)
assert(okSource and type(uiSource) == "string" and #uiSource > 0,
    "TEL-AVIV: impossible de recuperer vacances.lua")

-- Keep the user's TA IMGUI assets/controls unchanged. Only patch its local shell
-- height: 545-600 logical pixels for normal screens, capped by screen space.
-- Extra-long pages remain scrollable. Main/Visual no longer have a huge blank area.
local function patchBalancedUI(source)
    local replacements = {
        {
            'local W,H,offsetX,offsetY=900,392,0,0',
            'local W,H,offsetX,offsetY=900,545,0,0'
        },
        {
            '        root.Size=off(W,H)\n        page.view.CanvasSize=',
            '        local availableH=math.max(392,math.floor((screen.AbsoluteSize.Y-32)/math.max(scale,0.65)))\n        H=math.clamp(math.min(availableH,math.clamp(needed+headerHeight+55,545,600)),392,600)\n        root.Size=off(W,H)\n        page.view.CanvasSize='
        },
        {
            'if name=="Action" then height=46 elseif name=="Switch" or name=="Slider" then height=44 end',
            'if name=="Action" then height=42 elseif name=="Switch" then height=38 elseif name=="Slider" then height=42 end'
        },
    }
    local matched = 0
    for _, pair in ipairs(replacements) do
        local from, to = pair[1], pair[2]
        -- plain find/replace: Lua patterns can interpret punctuation unexpectedly
        local a, b = source:find(from, 1, true)
        if a then
            source = source:sub(1, a - 1) .. to .. source:sub(b + 1)
            matched += 1
        end
    end
    if matched < #replacements then
        warn(('[TEL-AVIV V14] UI upstream layout changed (%d/%d patches); using available layout'):format(matched, #replacements))
    end
    return source
end
uiSource = patchBalancedUI(uiSource)
local uiChunk, compileError = loadstring(uiSource)
assert(type(uiChunk) == "function", "TEL-AVIV: UI invalide: " .. tostring(compileError))
local okLibrary, Library = pcall(uiChunk)
assert(okLibrary and type(Library) == "table" and type(Library.CreateWindow) == "function",
    "TEL-AVIV: la bibliotheque TA n'a pas charge: " .. tostring(Library))

local folder = assert(ReplicatedStorage:WaitForChild("Combat", 12), "Combat introuvable")
local module = assert(folder:WaitForChild("CombatRuntime", 12), "CombatRuntime introuvable")
local CombatRuntime = require(module)
assert(type(CombatRuntime) == "table" and type(CombatRuntime.AssistAim) == "function",
    "TEL-AVIV: CombatRuntime.AssistAim absent")
local originalAssist = CombatRuntime.AssistAim

local S = {
    silent=true, part="HEAD", team=false, los=true, showFOV=true, fov=220, range=1000,
    box=true, skeleton=false, tracer=false, names=true, distances=true,
    espTeam=false, espPlayers=true, espBots=true, espRange=650,
    espHealth=true, boxThickness=1.5, skeletonThickness=2,
    fly=false, flySpeed=80, noclip=false, spinbot=false, spinSpeed=180,
    aimbot=false, aimbotPart="HEAD", aimbotFov=190, aimbotRange=1000,
    aimbotSpeed=15, aimbotHold=true, aimbotTeam=false, aimbotLOS=true,
    redirects=0, passthrough=0, lastTarget="-", device=nil,
    espRainbow=false, fovRainbow=false, fovColor=Color3.fromRGB(203,160,255),
}
local destroyed=false
local connections={}
local targetModels={}
local lastScan=-1e9
local espSlots={}
local lastEspFrame=0
local FlyToggle, NoclipToggle, SpinToggle
local startClassicFly, stopClassicFly
local Window

local Color={
    bg=Color3.fromRGB(17,18,30),
    panel=Color3.fromRGB(25,26,41),
    panel2=Color3.fromRGB(36,37,57),
    active=Color3.fromRGB(119,88,192),
    border=Color3.fromRGB(91,83,132),
    text=Color3.fromRGB(240,235,250),
    dim=Color3.fromRGB(165,162,190),
    on=Color3.fromRGB(56,125,99),
    off=Color3.fromRGB(107,58,77),
    player=Color3.fromRGB(139,217,255),
    bot=Color3.fromRGB(216,152,255),
    line=Color3.fromRGB(203,160,255),
}


-- Custom color palette. The same colors drive the actual ESP and the preview.
S.espColors = {
    BOX = Color3.fromRGB(139,217,255),
    Skeleton = Color3.fromRGB(184,143,255),
    Line = Color3.fromRGB(203,160,255),
    Name = Color3.fromRGB(235,230,255),
    Distance = Color3.fromRGB(203,203,225),
}
local function rainbowColor()
    return Color3.fromHSV((os.clock() * 0.16) % 1, 0.92, 1)
end
local function activeESPColor(layer)
    return S.espRainbow and rainbowColor() or S.espColors[layer]
end

local function track(signal, callback)
    local conn=signal:Connect(callback)
    connections[#connections+1]=conn
    return conn
end
local function corner(obj, r)
    local c=Instance.new("UICorner")
    c.CornerRadius=UDim.new(0,r)
    c.Parent=obj
    return c
end
local function stroke(obj, color, thickness, transparency)
    local st=Instance.new("UIStroke")
    st.Color=color
    st.Thickness=thickness or 1
    st.Transparency=transparency or 0
    st.Parent=obj
    return st
end
local function frame(parent, name, x, y, w, h, bg, z)
    local obj=Instance.new("Frame")
    obj.Name=name
    obj.Position=UDim2.fromOffset(x,y)
    obj.Size=UDim2.fromOffset(w,h)
    obj.BackgroundColor3=bg or Color.panel
    obj.BorderSizePixel=0
    obj.ZIndex=z or 3
    obj.Parent=parent
    return obj
end
local function label(parent, textValue, x, y, w, h, size, clr, bold, align)
    local obj=Instance.new("TextLabel")
    obj.BackgroundTransparency=1
    obj.Position=UDim2.fromOffset(x,y)
    obj.Size=UDim2.fromOffset(w,h)
    obj.Text=textValue
    obj.TextColor3=clr or Color.text
    obj.TextSize=size or 12
    obj.Font=bold and Enum.Font.GothamBold or Enum.Font.Gotham
    obj.TextXAlignment=align or Enum.TextXAlignment.Left
    obj.TextYAlignment=Enum.TextYAlignment.Center
    obj.TextTruncate=Enum.TextTruncate.AtEnd
    obj.ZIndex=30
    obj.Parent=parent
    return obj
end

local gui=Instance.new("ScreenGui")
gui.Name="TELAVIV_V14_ESP_OVERLAY"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=119 -- under the TA window (120)
gui.ZIndexBehavior=Enum.ZIndexBehavior.Global
gui.Parent=LocalPlayer:WaitForChild("PlayerGui")
local overlay=frame(gui,"ESPOverlay",0,0,0,0,Color.bg,1)
overlay.Size=UDim2.fromScale(1,1)
overlay.BackgroundTransparency=1
overlay.ClipsDescendants=true
overlay.Active=false
local ring=frame(gui,"FOVCircle",0,0,440,440,Color.bg,2)
ring.BackgroundTransparency=1
ring.AnchorPoint=Vector2.new(0.5,0.5)
ring.Position=UDim2.fromScale(0.5,0.5)
corner(ring,9999)
local ringStroke=stroke(ring,S.fovColor,1.5,0.07)
ring.Active=false

local function notify(title, message, duration)
    if Window then Window:Notify(title, message, duration or 2.3) end
end

-- Target cache and selection: same core criteria as the working V8.
local function refreshTargets(force)
    local now = os.clock()
    if not force and now - lastScan < 0.9 then return end
    lastScan = now
    table.clear(targetModels)
    local localChar = LocalPlayer.Character
    for _, inst in ipairs(Workspace:GetDescendants()) do
        if inst:IsA("Humanoid") and inst.Health > 0 then
            local model = inst.Parent
            if model and model:IsA("Model") and model ~= localChar then
                targetModels[#targetModels + 1] = {
                    model = model,
                    humanoid = inst,
                    player = Players:GetPlayerFromCharacter(model)
                }
            end
        end
    end
end

local function friendly(model, check, player)
    if model == LocalPlayer.Character or (player and player == LocalPlayer) then return true end
    if not check then return false end
    if player then
        if LocalPlayer.Team and player.Team and LocalPlayer.Team == player.Team then return true end
        local tag = LocalPlayer:GetAttribute("MatchAllyTag")
        if tag ~= nil and tag == player:GetAttribute("MatchAllyTag") then return true end
        return false
    end
    local tag = LocalPlayer:GetAttribute("MatchAllyTag")
    return tag ~= nil and tag == model:GetAttribute("MatchAllyTag")
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
losParams.IgnoreWater = true
local function visibleFrom(origin, part, model)
    if not S.los then return true end
    local delta = part.Position - origin
    if delta.Magnitude < 0.01 then return true end
    losParams.FilterDescendantsInstances = {LocalPlayer.Character, Workspace.CurrentCamera}
    local result = Workspace:Raycast(origin, delta, losParams)
    return result == nil or result.Instance:IsDescendantOf(model)
end

local function desiredPart(model)
    if S.part == "HEAD" then return model:FindFirstChild("Head") end
    return model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso") or model:FindFirstChild("HumanoidRootPart")
end

local function selectTarget(origin)
    local camera = Workspace.CurrentCamera
    if not camera then return nil end
    refreshTargets(false)
    local size = camera.ViewportSize
    local center = Vector2.new(size.X * 0.5, size.Y * 0.5)
    local bestPart, bestModel
    local bestScreen = S.fov
    for _, item in ipairs(targetModels) do
        local model, hum = item.model, item.humanoid
        if model ~= LocalPlayer.Character and model.Parent and hum.Parent == model and hum.Health > 0
            and not model:FindFirstChildOfClass("ForceField") and not friendly(model, S.team, item.player) then
            local part = desiredPart(model)
            if part and part:IsA("BasePart") then
                local delta = part.Position - origin
                if delta.Magnitude <= S.range and delta.Magnitude > 0.5 then
                    local pos, onScreen = camera:WorldToViewportPoint(part.Position)
                    if onScreen and pos.Z > 0 then
                        local screenDist = (Vector2.new(pos.X, pos.Y) - center).Magnitude
                        if screenDist < bestScreen and visibleFrom(origin, part, model) then
                            bestPart, bestModel, bestScreen = part, model, screenDist
                        end
                    end
                end
            end
        end
    end
    return bestPart, bestModel
end

local hook
hook = function(origin, direction)
    if destroyed or not S.silent or typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
        return originalAssist(origin, direction)
    end
    local part, model = selectTarget(origin)
    if part then
        local toward = part.Position - origin
        if toward.Magnitude > 1e-4 then
            S.redirects += 1
            S.lastTarget = model.Name .. "/" .. part.Name
            return toward.Unit
        end
    end
    S.passthrough += 1
    S.lastTarget = "-"
    return originalAssist(origin, direction)
end
CombatRuntime.AssistAim = hook

-- ORIGINAL-STYLE ESP from the supplied menu(3).lua, isolated from its external loader.
-- Drawing for crisp geometry where supported; GUI line fallback for unsupported clients.
local r15 = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"},
}
local r6 = {
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
    {"Torso", "Left Leg"}, {"Torso", "Right Leg"},
}
local r15Parts = {
    "Head", "UpperTorso", "LowerTorso",
    "LeftUpperArm", "LeftLowerArm", "LeftHand",
    "RightUpperArm", "RightLowerArm", "RightHand",
    "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
    "RightUpperLeg", "RightLowerLeg", "RightFoot",
}
local r6Parts = {"Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg"}
local drawingAvailable = false
do
    local ok, probe = pcall(function() return Drawing.new("Line") end)
    if ok and probe then
        drawingAvailable = true
        pcall(function() probe:Remove() end)
    end
end

local function segment(name)
    if drawingAvailable then
        local ok, drawing = pcall(function()
            local line = Drawing.new("Line")
            line.Visible = false
            line.Thickness = 1.6
            line.Transparency = 1
            line.Color = Color.player
            line.From = Vector2.zero
            line.To = Vector2.zero
            return line
        end)
        if ok and drawing then return {drawing = drawing} end
    end
    local guiLine = frame(overlay, name, 0, 0, 0, 2, Color.player, 3)
    guiLine.AnchorPoint = Vector2.new(0.5, 0.5)
    guiLine.Visible = false
    return {frame = guiLine}
end

local function showSegment(seg, a, b, color, thick)
    if not seg or not a or not b or (b - a).Magnitude < 0.5 then return end
    if seg.drawing then
        local d = seg.drawing
        d.From, d.To = a, b
        d.Color = color
        d.Thickness = thick or 1.6
        d.Visible = true
    elseif seg.frame then
        local f = seg.frame
        local delta = b - a
        f.Position = UDim2.fromOffset((a.X + b.X) * 0.5, (a.Y + b.Y) * 0.5)
        f.Size = UDim2.fromOffset(delta.Magnitude, thick or 1.6)
        f.Rotation = math.deg(math.atan2(delta.Y, delta.X))
        f.BackgroundColor3 = color
        f.Visible = true
    end
end

local function hideSegment(seg)
    if seg and seg.drawing then seg.drawing.Visible = false
    elseif seg and seg.frame then seg.frame.Visible = false end
end

local function clearSegment(seg)
    if not seg then return end
    if seg.drawing then
        pcall(function() seg.drawing.Visible = false; seg.drawing:Remove() end)
    elseif seg.frame then
        pcall(function() seg.frame:Destroy() end)
    end
end

local function espText(name, font, size)
    local lbl = label(overlay, "", 0, 0, 200, 17, size, Color.player, font == Enum.Font.GothamBold, Enum.TextXAlignment.Center)
    lbl.Name = name
    lbl.Font = font
    lbl.TextSize = size
    lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    lbl.TextStrokeTransparency = 0.05
    lbl.AnchorPoint = Vector2.new(0.5, 0)
    lbl.Visible = false
    lbl.ZIndex = 5
    return lbl
end

local function makeSlot()
    local slot = {box = {}, joints = {}, health = {}}
    for i = 1, 4 do slot.box[i] = segment("Box" .. i) end
    for i = 1, #r15 do slot.joints[i] = segment("Bone" .. i) end
    slot.tracer = segment("Tracer")
    slot.health[1] = segment("HPBack")
    slot.health[2] = segment("HPFill")
    slot.name = espText("Name", Enum.Font.GothamBold, 12)
    slot.distance = espText("Distance", Enum.Font.Gotham, 10)
    espSlots[#espSlots + 1] = slot
    return slot
end

local function hideSlot(slot)
    for _, seg in ipairs(slot.box) do hideSegment(seg) end
    for _, seg in ipairs(slot.joints) do hideSegment(seg) end
    for _, seg in ipairs(slot.health) do hideSegment(seg) end
    hideSegment(slot.tracer)
    slot.name.Visible = false
    slot.distance.Visible = false
end

-- The reference script uses the projected head-to-feet axis to orient the box.
-- Accessories are deliberately excluded; only animated R6/R15 body parts matter.
local function orientedBox(model, hum, camera)
    local head = model:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return nil end
    local hv = camera:WorldToViewportPoint(head.Position)
    if hv.Z <= 0 then return nil end
    local head2 = Vector2.new(hv.X, hv.Y)
    local footA = model:FindFirstChild("LeftFoot") or model:FindFirstChild("Left Leg")
    local footB = model:FindFirstChild("RightFoot") or model:FindFirstChild("Right Leg")
    local bottom
    if footA and footB and footA:IsA("BasePart") and footB:IsA("BasePart") then
        bottom = camera:WorldToViewportPoint((footA.Position + footB.Position) * 0.5)
    end
    if not bottom or bottom.Z <= 0 then
        local pelvis = model:FindFirstChild("LowerTorso") or model:FindFirstChild("Torso")
        if pelvis and pelvis:IsA("BasePart") then bottom = camera:WorldToViewportPoint(pelvis.Position) end
    end
    if not bottom or bottom.Z <= 0 then return nil end
    local axis = Vector2.new(bottom.X, bottom.Y) - head2
    if axis.Magnitude < 9 then
        local torso = model:FindFirstChild("LowerTorso") or model:FindFirstChild("Torso")
        if torso and torso:IsA("BasePart") then
            local v = camera:WorldToViewportPoint(torso.Position)
            if v.Z > 0 then axis = Vector2.new(v.X, v.Y) - head2 end
        end
    end
    if axis.Magnitude < 5 then return nil end
    axis = axis.Unit
    local side = Vector2.new(axis.Y, -axis.X)
    local loLong, hiLong = math.huge, -math.huge
    local loSide, hiSide = math.huge, -math.huge
    local count = 0
    local function take(world)
        local v = camera:WorldToViewportPoint(world)
        if v.Z <= 0 then return end
        local p = Vector2.new(v.X, v.Y) - head2
        local a, b = p:Dot(axis), p:Dot(side)
        loLong, hiLong = math.min(loLong, a), math.max(hiLong, a)
        loSide, hiSide = math.min(loSide, b), math.max(hiSide, b)
        count += 1
    end
    local parts = hum.RigType == Enum.HumanoidRigType.R6 and r6Parts or r15Parts
    for _, partName in ipairs(parts) do
        local part = model:FindFirstChild(partName)
        if part and part:IsA("BasePart") then
            take(part.Position)
            local cf, half = part.CFrame, part.Size * 0.5
            local along, across = cf.UpVector * half.Y, cf.RightVector * half.X
            take(part.Position + along); take(part.Position - along)
            take(part.Position + across); take(part.Position - across)
        end
    end
    if count < 10 or hiLong - loLong < 10 or hiSide - loSide < 4 then return nil end
    local hp = camera:WorldToViewportPoint(head.Position + camera.CFrame.RightVector * head.Size.X * 0.5)
    local padding = math.clamp((Vector2.new(hp.X, hp.Y) - head2).Magnitude * 0.28, 2, 12)
    loLong -= padding; hiLong += padding
    loSide -= padding; hiSide += padding
    local function corner(along, across)
        return head2 + axis * along + side * across
    end
    local tl, tr = corner(loLong, loSide), corner(loLong, hiSide)
    local br, bl = corner(hiLong, hiSide), corner(hiLong, loSide)
    local v = camera.ViewportSize
    for _, pt in ipairs({tl, tr, br, bl}) do
        if pt.X < 3 or pt.Y < 3 or pt.X > v.X - 3 or pt.Y > v.Y - 3 then return nil end
    end
    return tl, tr, br, bl, side
end

local function drawSkeleton(slot, model, hum, camera, tint)
    local segs = hum.RigType == Enum.HumanoidRigType.R6 and r6 or r15
    local viewport = camera.ViewportSize
    for i, pair in ipairs(segs) do
        local pa, pb = model:FindFirstChild(pair[1]), model:FindFirstChild(pair[2])
        if pa and pb and pa:IsA("BasePart") and pb:IsA("BasePart") then
            local a, aVisible = camera:WorldToViewportPoint(pa.Position)
            local b, bVisible = camera:WorldToViewportPoint(pb.Position)
            if aVisible and bVisible and a.Z > 0 and b.Z > 0
                and a.X >= 0 and a.Y >= 0 and b.X >= 0 and b.Y >= 0
                and a.X <= viewport.X and a.Y <= viewport.Y
                and b.X <= viewport.X and b.Y <= viewport.Y then
                showSegment(slot.joints[i], Vector2.new(a.X, a.Y), Vector2.new(b.X, b.Y), tint, S.skeletonThickness)
            end
        end
    end
end

local function renderEsp()
    local camera = Workspace.CurrentCamera
    if not camera then return end
    refreshTargets(false)
    local used = 0
    local view = camera.ViewportSize
    local cameraPos = camera.CFrame.Position
    for _, item in ipairs(targetModels) do
        if used >= 45 then break end
        local model, hum, player = item.model, item.humanoid, item.player
        local typeEnabled = (player and S.espPlayers) or (not player and S.espBots)
        if typeEnabled and model ~= LocalPlayer.Character and model.Parent and hum.Parent == model
            and hum.Health > 0 and not friendly(model, S.espTeam, player) then
            local root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
            if root and root:IsA("BasePart") then
                local dist = (root.Position - cameraPos).Magnitude
                if dist <= S.espRange then
                    local rootScreen, screenVisible = camera:WorldToViewportPoint(root.Position)
                    if screenVisible and rootScreen.Z > 0 then
                        used += 1
                        local slot = espSlots[used] or makeSlot()
                        hideSlot(slot)
                        local boxColor = activeESPColor("BOX")
                        local boneColor = activeESPColor("Skeleton")
                        local lineColor = activeESPColor("Line")
                        local nameColor = activeESPColor("Name")
                        local distanceColor = activeESPColor("Distance")
                        local tl, tr, br, bl, side
                        if S.box or S.names or S.distances or S.espHealth then
                            tl, tr, br, bl, side = orientedBox(model, hum, camera)
                        end
                        if S.box and tl then
                            showSegment(slot.box[1], tl, tr, boxColor, S.boxThickness)
                            showSegment(slot.box[2], tr, br, boxColor, S.boxThickness)
                            showSegment(slot.box[3], br, bl, boxColor, S.boxThickness)
                            showSegment(slot.box[4], bl, tl, boxColor, S.boxThickness)
                        end
                        if S.espHealth and tl then
                            local ratio = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                            local hpColor = ratio > 0.6 and Color3.fromRGB(45, 215, 95)
                                or (ratio > 0.3 and Color3.fromRGB(255, 205, 55) or Color3.fromRGB(255, 65, 65))
                            local hpBottom, hpTop = bl - side*7, tl - side*7
                            showSegment(slot.health[1], hpBottom, hpTop, Color3.fromRGB(18,18,22), 4)
                            if ratio > 0 then
                                showSegment(slot.health[2], hpBottom, hpBottom:Lerp(hpTop,ratio), hpColor, 3)
                            end
                        end
                        if S.skeleton then drawSkeleton(slot, model, hum, camera, boneColor) end
                        if S.tracer then
                            local dest = bl and ((bl+br)*0.5) or Vector2.new(rootScreen.X, rootScreen.Y)
                            showSegment(slot.tracer, Vector2.new(view.X*0.5, view.Y-26), dest, lineColor, 1.6)
                        end
                        if S.names then
                            local topCenter = tl and ((tl+tr)*0.5) or Vector2.new(rootScreen.X,rootScreen.Y-35)
                            local nick = player and player.Name or model.Name
                            local scale = 1 - math.clamp((dist-25)/520,0,1)*0.62
                            slot.name.Text = nick
                            slot.name.TextSize = math.max(8, math.floor(12*scale+0.5))
                            slot.name.TextColor3 = nameColor
                            local nameY = topCenter.Y-31
                            if nameY > 2 and nameY < view.Y-18 then
                                slot.name.Position = UDim2.fromOffset(math.floor(topCenter.X+0.5), math.floor(nameY+0.5))
                                slot.name.Visible = true
                            end
                        end
                        if S.distances then
                            local bottomPoint = tl and Vector2.new((tl.X+tr.X+br.X+bl.X)*0.25,math.max(tl.Y,tr.Y,br.Y,bl.Y))
                                or Vector2.new(rootScreen.X,rootScreen.Y+28)
                            local scale = 1 - math.clamp((dist-25)/520,0,1)*0.62
                            slot.distance.Text = tostring(math.floor(dist+0.5)) .. " st"
                            slot.distance.TextSize = math.max(8, math.floor(10*scale+0.5))
                            slot.distance.TextColor3 = distanceColor
                            local distY = bottomPoint.Y+4
                            if distY > 2 and distY < view.Y-18 then
                                slot.distance.Position = UDim2.fromOffset(math.floor(bottomPoint.X+0.5), math.floor(distY+0.5))
                                slot.distance.Visible = true
                            end
                        end
                    end
                end
            end
        end
    end
    for i = used+1, #espSlots do hideSlot(espSlots[i]) end
end

local function hideAllEsp()
    for _, slot in ipairs(espSlots) do hideSlot(slot) end
end
local function destroyAllEsp()
    for _, slot in ipairs(espSlots) do
        hideSlot(slot)
        for _, seg in ipairs(slot.box) do clearSegment(seg) end
        for _, seg in ipairs(slot.joints) do clearSegment(seg) end
        for _, seg in ipairs(slot.health) do clearSegment(seg) end
        clearSegment(slot.tracer)
    end
    table.clear(espSlots)
end

-- Classic Fly: same BodyMover/camera-relative approach as the user-provided menu,
-- but independent from its globals, network, anti-cheat, assets and UI framework.
local flyState = {active=false, bodyVelocity=nil, bodyGyro=nil, humanoid=nil, root=nil,
    oldPlatformStand=nil, keys={F=false,B=false,L=false,R=false,U=false,D=false}}
local function resetFlyKeys()
    for key in pairs(flyState.keys) do flyState.keys[key] = false end
end
local function removeFlyMovers()
    if flyState.bodyVelocity then pcall(function() flyState.bodyVelocity:Destroy() end) end
    if flyState.bodyGyro then pcall(function() flyState.bodyGyro:Destroy() end) end
    flyState.bodyVelocity, flyState.bodyGyro = nil, nil
end
stopClassicFly = function()
    flyState.active = false
    removeFlyMovers()
    resetFlyKeys()
    local hum = flyState.humanoid
    if hum and hum.Parent and flyState.oldPlatformStand ~= nil then
        pcall(function()
            hum.PlatformStand = flyState.oldPlatformStand
            if not flyState.oldPlatformStand and hum.Health > 0 then
                hum:ChangeState(Enum.HumanoidStateType.GettingUp)
            end
        end)
    end
    flyState.humanoid, flyState.root, flyState.oldPlatformStand = nil, nil, nil
    S.fly = false
end
local function makeFlyMovers(root, camera)
    removeFlyMovers()
    local bv = Instance.new("BodyVelocity")
    bv.Name = "TA_ClassicFlyVelocity"
    bv.MaxForce = Vector3.new(1e9,1e9,1e9)
    bv.P = 12500
    bv.Velocity = Vector3.zero
    bv.Parent = root
    local bg = Instance.new("BodyGyro")
    bg.Name = "TA_ClassicFlyGyro"
    bg.MaxTorque = Vector3.new(1e9,1e9,1e9)
    bg.P = 90000
    bg.D = 900
    bg.CFrame = camera.CFrame
    bg.Parent = root
    flyState.bodyVelocity, flyState.bodyGyro = bv, bg
end
startClassicFly = function()
    if flyState.active then return true end
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local camera = Workspace.CurrentCamera
    if not root or not hum or hum.Health <= 0 or not camera then
        return false
    end
    flyState.active = true
    flyState.root, flyState.humanoid = root, hum
    flyState.oldPlatformStand = hum.PlatformStand
    resetFlyKeys()
    makeFlyMovers(root,camera)
    hum.PlatformStand = true
    S.fly = true
    return true
end
local function flyKey(input, down)
    local k = input.KeyCode
    if k==Enum.KeyCode.W or k==Enum.KeyCode.Z then flyState.keys.F = down
    elseif k==Enum.KeyCode.S then flyState.keys.B = down
    elseif k==Enum.KeyCode.A or k==Enum.KeyCode.Q then flyState.keys.L = down
    elseif k==Enum.KeyCode.D then flyState.keys.R = down
    elseif k==Enum.KeyCode.E or k==Enum.KeyCode.Space then flyState.keys.U = down
    elseif k==Enum.KeyCode.LeftControl or k==Enum.KeyCode.RightControl then flyState.keys.D = down end
end
track(UserInputService.InputBegan, function(input, processed)
    if flyState.active and not processed then flyKey(input, true) end
end)
track(UserInputService.InputEnded, function(input)
    if flyState.active then flyKey(input, false) end
end)
track(RunService.Heartbeat, function()
    if not flyState.active then return end
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local camera = Workspace.CurrentCamera
    if not root or not hum or hum.Health <= 0 or not camera then
        stopClassicFly(); if FlyToggle then FlyToggle:Set(false, true) end; return
    end
    if flyState.root ~= root then
        -- Different character after a respawn: avoid carrying old PlatformStand state.
        stopClassicFly(); if FlyToggle then FlyToggle:Set(false, true) end; return
    end
    if not flyState.bodyVelocity or flyState.bodyVelocity.Parent ~= root
        or not flyState.bodyGyro or flyState.bodyGyro.Parent ~= root then
        makeFlyMovers(root,camera)
    end
    hum.PlatformStand = true
    local cf, keys = camera.CFrame, flyState.keys
    local dir = Vector3.zero
    if keys.F then dir += cf.LookVector end
    if keys.B then dir -= cf.LookVector end
    if keys.R then dir += cf.RightVector end
    if keys.L then dir -= cf.RightVector end
    if keys.U then dir += Vector3.yAxis end
    if keys.D then dir -= Vector3.yAxis end
    local vel = dir.Magnitude > 0.001 and dir.Unit*S.flySpeed or Vector3.zero
    flyState.bodyVelocity.Velocity = vel
    flyState.bodyGyro.CFrame = cf
end)


-- Noclip: restore each touched part's previous CanCollide flag when disabled.
local noclipOriginal=setmetatable({}, {__mode="k"})
local function restoreNoclip(keepEnabled)
    for part, old in pairs(noclipOriginal) do
        if part and part.Parent then
            pcall(function() part.CanCollide=old end)
        end
        noclipOriginal[part]=nil
    end
    if not keepEnabled then S.noclip=false end
end
track(RunService.Stepped, function()
    if destroyed or not S.noclip then return end
    local char=LocalPlayer.Character
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if noclipOriginal[part]==nil then noclipOriginal[part]=part.CanCollide end
            if part.CanCollide then part.CanCollide=false end
        end
    end
end)

-- Spinbot: local character rotation, restored on disable/respawn.
local spinHumanoid, spinAutoRotate
local function stopSpinbot()
    if spinHumanoid and spinHumanoid.Parent and spinAutoRotate~=nil then
        pcall(function() spinHumanoid.AutoRotate=spinAutoRotate end)
    end
    spinHumanoid,spinAutoRotate=nil,nil
    S.spinbot=false
end
track(RunService.Heartbeat, function(dt)
    if destroyed or not S.spinbot then return end
    local char=LocalPlayer.Character
    local root=char and char:FindFirstChild("HumanoidRootPart")
    local hum=char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or hum.Health<=0 then
        stopSpinbot()
        if SpinToggle then SpinToggle:Set(false,true) end
        return
    end
    if spinHumanoid~=hum then
        spinHumanoid=hum
        spinAutoRotate=hum.AutoRotate
    end
    hum.AutoRotate=false
    root.CFrame=root.CFrame*CFrame.Angles(0,math.rad(S.spinSpeed)*dt,0)
end)

track(LocalPlayer.CharacterAdded, function()
    if flyState.active then
        stopClassicFly()
        if FlyToggle then FlyToggle:Set(false,true) end
    end
    if S.spinbot then
        stopSpinbot()
        if SpinToggle then SpinToggle:Set(false,true) end
    end
    if S.noclip then restoreNoclip(true) end
end)

-- Separate camera Aimbot: only moves camera while explicitly enabled.
-- Independent of the Silent Ray hook; no FireServer calls.
local function aimPoint(model, partMode)
    if partMode=="HEAD" then return model:FindFirstChild("Head") end
    return model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso") or model:FindFirstChild("HumanoidRootPart")
end
local function pickAimbotTarget()
    local camera=Workspace.CurrentCamera
    if not camera then return nil end
    refreshTargets(false)
    local center=camera.ViewportSize*0.5
    local bestPart=nil
    local bestDist=S.aimbotFov
    local camPos=camera.CFrame.Position
    for _, item in ipairs(targetModels) do
        local model,hum=item.model,item.humanoid
        if model and model.Parent and hum.Parent==model and hum.Health>0
            and model~=LocalPlayer.Character and not model:FindFirstChildOfClass("ForceField")
            and not friendly(model,S.aimbotTeam,item.player) then
            local part=aimPoint(model,S.aimbotPart)
            if part and part:IsA("BasePart") and (part.Position-camPos).Magnitude<=S.aimbotRange then
                local v,onScreen=camera:WorldToViewportPoint(part.Position)
                if onScreen and v.Z>0 then
                    local screenDist=(Vector2.new(v.X,v.Y)-center).Magnitude
                    if screenDist<bestDist then
                        local unobstructed=true
                        if S.aimbotLOS then
                            local delta=part.Position-camPos
                            if delta.Magnitude>0.01 then
                                losParams.FilterDescendantsInstances={LocalPlayer.Character,camera}
                                local result=Workspace:Raycast(camPos,delta,losParams)
                                unobstructed=not result or result.Instance:IsDescendantOf(model)
                            end
                        end
                        if unobstructed then
                            bestPart,bestDist=part,screenDist
                        end
                    end
                end
            end
        end
    end
    return bestPart
end
RunService:BindToRenderStep("TELAVIV_V14_CAMERA_AIM",Enum.RenderPriority.Camera.Value+1,function(dt)
    if destroyed or not S.aimbot then return end
    if S.aimbotHold and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return end
    if UserInputService:GetFocusedTextBox() then return end
    local camera=Workspace.CurrentCamera
    local part=pickAimbotTarget()
    if not camera or not part then return end
    local delta=part.Position-camera.CFrame.Position
    if delta.Magnitude<0.01 then return end
    local wanted=CFrame.lookAt(camera.CFrame.Position,part.Position,camera.CFrame.UpVector)
    local alpha=1-math.exp(-math.clamp(S.aimbotSpeed,1,50)*math.min(dt,0.1))
    camera.CFrame=camera.CFrame:Lerp(wanted,alpha)
end)


-- TA IMGUI: user-requested layout and version-specific API.
Window=Library:CreateWindow({ToggleKey=Enum.KeyCode.RightShift,Scale=0.93})
local Main=Window:AddTab("Main", nil, "home")
local Visual=Window:AddTab("Visual", nil, "eye")
local Combat=Window:AddTab("Combat", nil, "star")
local Exploits=Window:AddTab("Exploits", nil, "code")

-- MAIN ----------------------------------------------------------
local Movement=Main:AddSection("Movement","Fly, Noclip, Spinbot","Left","home")
local MovementSettings=Main:AddSection("Settings","Movement values and actions","Right","settings")
FlyToggle=Movement:AddToggle("Fly", false, function(on)
    if destroyed then return end
    if on then
        if S.spinbot then
            stopSpinbot()
            if SpinToggle then SpinToggle:Set(false,true) end
        end
        if not startClassicFly() then
            if FlyToggle then FlyToggle:Set(false,true) end
            notify("Fly", "Personnage pas encore pret", 2)
        end
    else
        stopClassicFly()
    end
end)
NoclipToggle=Movement:AddToggle("Noclip",false,function(on)
    if destroyed then return end
    S.noclip=on
    if not on then restoreNoclip(false) end
end)
SpinToggle=Movement:AddToggle("Spinbot",false,function(on)
    if destroyed then return end
    if on then
        if flyState.active then
            stopClassicFly()
            if FlyToggle then FlyToggle:Set(false,true) end
        end
        local char=LocalPlayer.Character
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health<=0 then
            if SpinToggle then SpinToggle:Set(false,true) end
            notify("Spinbot","Personnage pas encore pret",2)
            return
        end
        S.spinbot=true
    else
        stopSpinbot()
    end
end)
MovementSettings:AddSlider("Fly speed",{
    Min=10,Max=250,Default=S.flySpeed,Increment=5,Suffix=" st/s",
    Callback=function(v) S.flySpeed=v end,
})
MovementSettings:AddSlider("Spin speed",{
    Min=30,Max=720,Default=S.spinSpeed,Increment=15,Suffix=" deg/s",
    Callback=function(v) S.spinSpeed=v end,
})
MovementSettings:AddLabel("Fly: WASD/ZQSD, E/Espace pour monter, Ctrl pour descendre.")
MovementSettings:AddButton("Stop all movement",function()
    stopClassicFly()
    stopSpinbot()
    restoreNoclip(false)
    if FlyToggle then FlyToggle:Set(false,true) end
    if NoclipToggle then NoclipToggle:Set(false,true) end
    if SpinToggle then SpinToggle:Set(false,true) end
    notify("Movement","Fly, Noclip et Spinbot desactives")
end)
MovementSettings:AddButton("Recenter UI",function() Window:Center() end)
MovementSettings:AddLabel("RightShift : ouvrir / masquer le menu.")

-- VISUAL --------------------------------------------------------
local VisualESP=Visual:AddPage("ESP", "eye")
local VisualStyle=Visual:AddPage("Style", "brush")
local ESPControls=VisualESP:AddSection("ESP","Oriented BOX & R6/R15 Skeleton","Left","eye")
local ESPFilters=VisualESP:AddSection("ESP filters","Targeting and display","Right","layers")
local ESPDesign=VisualStyle:AddSection("Appearance","ESP drawing settings","Left","brush")
local ESPPreviewSection=VisualStyle:AddSection("ESP Preview","Avatar: Girl_power9526","Right","eye")
local ESPColorSection=VisualStyle:AddSection("ESP colors","One color per visual element","Left","palette")
local FOVColorSection=VisualStyle:AddSection("FOV circle colors","Independent from ESP","Right","brush")
ESPControls:AddToggle("BOX",S.box,function(v) S.box=v end)
ESPControls:AddToggle("Skeleton",S.skeleton,function(v) S.skeleton=v end)
ESPControls:AddToggle("Line / Tracers",S.tracer,function(v) S.tracer=v end)
ESPControls:AddToggle("Name",S.names,function(v) S.names=v end)
ESPControls:AddToggle("Distance",S.distances,function(v) S.distances=v end)
ESPControls:AddToggle("Health bar",S.espHealth,function(v) S.espHealth=v end)
ESPFilters:AddToggle("Players",S.espPlayers,function(v) S.espPlayers=v end)
ESPFilters:AddToggle("Bots / NPCs",S.espBots,function(v) S.espBots=v end)
ESPFilters:AddToggle("Team Check",S.espTeam,function(v) S.espTeam=v end)
ESPFilters:AddSlider("ESP range",{
    Min=100,Max=1500,Default=S.espRange,Increment=50,Suffix=" st",
    Callback=function(v) S.espRange=v end,
})
ESPDesign:AddSlider("BOX thickness",{
    Min=1,Max=4,Default=S.boxThickness,Increment=0.5,
    Callback=function(v) S.boxThickness=v end,
})
ESPDesign:AddSlider("Skeleton thickness",{
    Min=1,Max=5,Default=S.skeletonThickness,Increment=0.5,
    Callback=function(v) S.skeletonThickness=v end,
})
ESPDesign:AddLabel("Les couleurs ESP sont reglables juste en dessous.")

-- VISUAL STYLE / LIVE ESP PREVIEW -------------------------------
-- TA 2.3 has no native color picker. Editable RGB sliders provide exact 0..255
-- color channels, instead of introducing a foreign UI framework.
local editingESPColor = "BOX"
local espRed, espGreen, espBlue
local function setESPChannel(channel, value)
    local old=S.espColors[editingESPColor]
    local r=math.floor(old.R*255+0.5)
    local g=math.floor(old.G*255+0.5)
    local b=math.floor(old.B*255+0.5)
    if channel=="R" then r=value elseif channel=="G" then g=value else b=value end
    S.espColors[editingESPColor]=Color3.fromRGB(r,g,b)
end
local function refreshESPChannelControls()
    local selected=S.espColors[editingESPColor]
    if espRed then espRed:Set(math.floor(selected.R*255+0.5),true) end
    if espGreen then espGreen:Set(math.floor(selected.G*255+0.5),true) end
    if espBlue then espBlue:Set(math.floor(selected.B*255+0.5),true) end
end
ESPColorSection:AddDropdown("ESP element",{"BOX","Skeleton","Line","Name","Distance"},"BOX",function(v)
    editingESPColor=v
    refreshESPChannelControls()
end)
ESPColorSection:AddToggle("Rainbow ESP (RGB)",false,function(v) S.espRainbow=v end)
espRed=ESPColorSection:AddSlider("Red (R)",{
    Min=0,Max=255,Default=139,Increment=1,
    Callback=function(v) setESPChannel("R",v) end,
})
espGreen=ESPColorSection:AddSlider("Green (G)",{
    Min=0,Max=255,Default=217,Increment=1,
    Callback=function(v) setESPChannel("G",v) end,
})
espBlue=ESPColorSection:AddSlider("Blue (B)",{
    Min=0,Max=255,Default=255,Increment=1,
    Callback=function(v) setESPChannel("B",v) end,
})
ESPColorSection:AddLabel("Rainbow ESP colore BOX, Skeleton, Line et textes en direct.")

-- Color settings for the real Silent Aim FOV circle, not just its preview.
FOVColorSection:AddToggle("Rainbow FOV (RGB)",false,function(v) S.fovRainbow=v end)
local function setFOVChannel(channel,value)
    local color=S.fovColor
    local r=math.floor(color.R*255+0.5)
    local g=math.floor(color.G*255+0.5)
    local b=math.floor(color.B*255+0.5)
    if channel=="R" then r=value elseif channel=="G" then g=value else b=value end
    S.fovColor=Color3.fromRGB(r,g,b)
end
FOVColorSection:AddSlider("FOV Red",{Min=0,Max=255,Default=203,Increment=1,Callback=function(v) setFOVChannel("R",v) end})
FOVColorSection:AddSlider("FOV Green",{Min=0,Max=255,Default=160,Increment=1,Callback=function(v) setFOVChannel("G",v) end})
FOVColorSection:AddSlider("FOV Blue",{Min=0,Max=255,Default=255,Increment=1,Callback=function(v) setFOVChannel("B",v) end})
FOVColorSection:AddSlider("Circle thickness",{Min=1,Max=5,Default=1.5,Increment=0.5,Callback=function(v) ringStroke.Thickness=v end})

-- Reserve a native TA section row for the preview. Section rows normally have
-- 32 px height; enlarging this single row gives the 3D avatar breathing room.
ESPPreviewSection:AddLabel("")
local previewRow=ESPPreviewSection.rows[#ESPPreviewSection.rows]
previewRow.height=292
previewRow.box.ClipsDescendants=true
ESPPreviewSection:AddLabel("Apercu en direct : BOX, Skeleton, Line, Name, Distance.")

local previewHost=Instance.new("Frame")
previewHost.Name="TELAVIV_ESP_Preview"
previewHost.Size=UDim2.fromScale(1,1)
previewHost.BackgroundColor3=Color3.fromRGB(11,11,20)
previewHost.BorderSizePixel=0
previewHost.ClipsDescendants=true
previewHost.Parent=previewRow.box
corner(previewHost,10)
stroke(previewHost,Color3.fromRGB(74,61,103),1,0.3)

local previewViewport=Instance.new("ViewportFrame")
previewViewport.Name="AvatarViewport"
previewViewport.Size=UDim2.fromScale(1,1)
previewViewport.BackgroundTransparency=1
previewViewport.Ambient=Color3.fromRGB(190,180,210)
previewViewport.LightColor=Color3.fromRGB(255,235,255)
previewViewport.LightDirection=Vector3.new(-0.45,-1,-0.5)
previewViewport.Parent=previewHost
local previewWorld=Instance.new("WorldModel")
previewWorld.Parent=previewViewport
local previewCamera=Instance.new("Camera")
previewCamera.FieldOfView=35
previewCamera.Parent=previewViewport
previewViewport.CurrentCamera=previewCamera

local previewOverlay=Instance.new("Frame")
previewOverlay.Name="ESPLines"
previewOverlay.Size=UDim2.fromScale(1,1)
previewOverlay.BackgroundTransparency=1
previewOverlay.ClipsDescendants=true
previewOverlay.ZIndex=4
previewOverlay.Parent=previewHost

local function previewLabel(str, height, size)
    local t=Instance.new("TextLabel")
    t.BackgroundTransparency=1
    t.Text=str
    t.TextColor3=Color3.new(1,1,1)
    t.TextStrokeColor3=Color3.new(0,0,0)
    t.TextStrokeTransparency=0.06
    t.Font=Enum.Font.GothamBold
    t.TextSize=size
    t.AnchorPoint=Vector2.new(0.5,0.5)
    t.Size=UDim2.fromOffset(260,height)
    t.ZIndex=8
    t.Visible=false
    t.Parent=previewOverlay
    return t
end
local previewName=previewLabel("Girl_power9526",20,12)
local previewDistance=previewLabel("38 st",17,10)
local previewFallback=previewLabel("Chargement de Girl_power9526...",34,11)
previewFallback.Visible=true
previewFallback.Position=UDim2.fromScale(0.5,0.53)

local function previewLine()
    local line=Instance.new("Frame")
    line.BackgroundColor3=Color3.new(1,1,1)
    line.BorderSizePixel=0
    line.AnchorPoint=Vector2.new(0.5,0.5)
    line.ZIndex=7
    line.Visible=false
    line.Parent=previewOverlay
    return line
end
local previewBox,previewBones,previewTracer={}, {},previewLine()
local previewHealthBack,previewHealthFill=previewLine(),previewLine()
for i=1,4 do previewBox[i]=previewLine() end
for i=1,#r15 do previewBones[i]=previewLine() end
local function hidePreviewLine(line)
    line.Visible=false
end
local function updatePreviewLine(line,a,b,color,thickness)
    if not a or not b then hidePreviewLine(line);return end
    local d=b-a
    if d.Magnitude<0.5 then hidePreviewLine(line);return end
    line.BackgroundColor3=color
    line.Size=UDim2.fromOffset(d.Magnitude,thickness)
    line.Position=UDim2.fromOffset((a.X+b.X)*0.5,(a.Y+b.Y)*0.5)
    line.Rotation=math.deg(math.atan2(d.Y,d.X))
    line.Visible=true
end
local previewRig,previewHumanoid=nil,nil
local function previewProject(world)
    local bounds=previewOverlay.AbsoluteSize
    if bounds.X<20 or bounds.Y<20 then return nil end
    local p=previewCamera.CFrame:PointToObjectSpace(world)
    local depth=-p.Z
    if depth<0.05 then return nil end
    local f=(bounds.Y*0.5)/math.tan(math.rad(previewCamera.FieldOfView)*0.5)
    return Vector2.new(bounds.X*0.5+p.X*f/depth,bounds.Y*0.5-p.Y*f/depth)
end
local function renderPreview()
    if not previewHost.Parent or not previewRig or not previewHumanoid then return end
    local rig=previewRig
    local bounds=previewOverlay.AbsoluteSize
    if bounds.X<25 or bounds.Y<25 then return end
    local minX,maxX,minY,maxY=math.huge,-math.huge,math.huge,-math.huge
    local rigParts=(previewHumanoid.RigType==Enum.HumanoidRigType.R6) and r6Parts or r15Parts
    for _,partName in ipairs(rigParts) do
        local part=rig:FindFirstChild(partName)
        if part and part:IsA("BasePart") then
            local cf,half=part.CFrame,part.Size*0.5
            for _,p in ipairs({part.Position,
                part.Position+cf.UpVector*half.Y,part.Position-cf.UpVector*half.Y,
                part.Position+cf.RightVector*half.X,part.Position-cf.RightVector*half.X}) do
                local v=previewProject(p)
                if v then
                    minX=math.min(minX,v.X);maxX=math.max(maxX,v.X)
                    minY=math.min(minY,v.Y);maxY=math.max(maxY,v.Y)
                end
            end
        end
    end
    if minX==math.huge then return end
    minX=math.clamp(minX-5,6,bounds.X-6)
    maxX=math.clamp(maxX+5,6,bounds.X-6)
    minY=math.clamp(minY-6,7,bounds.Y-8)
    maxY=math.clamp(maxY+6,7,bounds.Y-8)
    local tl=Vector2.new(minX,minY)
    local tr=Vector2.new(maxX,minY)
    local br=Vector2.new(maxX,maxY)
    local bl=Vector2.new(minX,maxY)
    if S.box then
        updatePreviewLine(previewBox[1],tl,tr,activeESPColor("BOX"),S.boxThickness)
        updatePreviewLine(previewBox[2],tr,br,activeESPColor("BOX"),S.boxThickness)
        updatePreviewLine(previewBox[3],br,bl,activeESPColor("BOX"),S.boxThickness)
        updatePreviewLine(previewBox[4],bl,tl,activeESPColor("BOX"),S.boxThickness)
    else
        for _,line in ipairs(previewBox) do hidePreviewLine(line) end
    end
    for _,line in ipairs(previewBones) do hidePreviewLine(line) end
    if S.skeleton then
        local joints=(previewHumanoid.RigType==Enum.HumanoidRigType.R6) and r6 or r15
        for i,pair in ipairs(joints) do
            local p1,p2=rig:FindFirstChild(pair[1]),rig:FindFirstChild(pair[2])
            if p1 and p2 and p1:IsA("BasePart") and p2:IsA("BasePart") then
                updatePreviewLine(previewBones[i],previewProject(p1.Position),previewProject(p2.Position),activeESPColor("Skeleton"),S.skeletonThickness)
            end
        end
    end
    if S.tracer then
        updatePreviewLine(previewTracer,Vector2.new(bounds.X*0.5,bounds.Y-4),Vector2.new((minX+maxX)*0.5,maxY),activeESPColor("Line"),1.6)
    else hidePreviewLine(previewTracer) end
    previewName.Visible=S.names
    previewName.TextColor3=activeESPColor("Name")
    previewName.Position=UDim2.fromOffset((minX+maxX)*0.5,math.max(11,minY-13))
    previewDistance.Visible=S.distances
    previewDistance.TextColor3=activeESPColor("Distance")
    previewDistance.Position=UDim2.fromOffset((minX+maxX)*0.5,math.min(bounds.Y-11,maxY+12))
    if S.espHealth then
        local left=math.max(4,minX-7)
        updatePreviewLine(previewHealthBack,Vector2.new(left,maxY),Vector2.new(left,minY),Color3.fromRGB(17,17,23),5)
        updatePreviewLine(previewHealthFill,Vector2.new(left,maxY),Vector2.new(left,minY),Color3.fromRGB(57,229,121),3)
    else
        hidePreviewLine(previewHealthBack);hidePreviewLine(previewHealthFill)
    end
end

-- Fetch a 3D model by account name. No third-party image/assets/network calls.
-- Should Roblox not permit fetching this avatar, the preview reports it clearly.
task.spawn(function()
    local okID,userID=pcall(function() return Players:GetUserIdFromNameAsync("Girl_power9526") end)
    if destroyed then return end
    if not okID or type(userID)~="number" then
        previewFallback.Text="Girl_power9526 : avatar indisponible"
        return
    end
    local okRig,rig=pcall(function() return Players:CreateHumanoidModelFromUserId(userID) end)
    if not okRig or not rig or not rig:IsA("Model") then
        local okDesc,desc=pcall(function() return Players:GetHumanoidDescriptionFromUserId(userID) end)
        if okDesc and desc then
            okRig,rig=pcall(function()
                return Players:CreateHumanoidModelFromDescription(desc,Enum.HumanoidRigType.R15)
            end)
        end
    end
    if destroyed then
        if typeof(rig)=="Instance" then rig:Destroy() end
        return
    end
    if not okRig or not rig or not rig:IsA("Model") then
        previewFallback.Text="Girl_power9526 : avatar indisponible"
        return
    end
    for _,obj in ipairs(rig:GetDescendants()) do
        if obj:IsA("Script") or obj:IsA("LocalScript") then
            obj:Destroy()
        elseif obj:IsA("BasePart") then
            obj.Anchored=true
            obj.CanCollide=false
        end
    end
    rig:PivotTo(CFrame.new(0,0,0))
    local cf,sz=rig:GetBoundingBox()
    local distance=math.max(7,sz.Y*0.5/math.tan(math.rad(previewCamera.FieldOfView*0.5))*1.36)
    previewCamera.CFrame=CFrame.lookAt(cf.Position+Vector3.new(0,0,-distance),cf.Position)
    rig.Parent=previewWorld
    previewRig=rig
    previewHumanoid=rig:FindFirstChildOfClass("Humanoid")
    if not previewHumanoid then
        rig:Destroy()
        previewRig=nil
        previewFallback.Text="Avatar sans Humanoid"
        return
    end
    previewFallback.Visible=false
    renderPreview()
end)

-- COMBAT --------------------------------------------------------
local SilentControls=Combat:AddSection("Silent Aim","Original V10 ray hook","Left","star")
local AimControls=Combat:AddSection("Aimbot","Camera aim assist","Right","star")
SilentControls:AddToggle("Silent Aim",S.silent,function(v) S.silent=v end)
SilentControls:AddDropdown("Hit part",{"HEAD","TORSO"},S.part,function(v) S.part=v end)
SilentControls:AddToggle("Team Check",S.team,function(v) S.team=v end)
SilentControls:AddToggle("Line Of Sight",S.los,function(v) S.los=v end)
SilentControls:AddToggle("FOV circle",S.showFOV,function(v) S.showFOV=v end)
SilentControls:AddSlider("Silent FOV",{
    Min=40,Max=500,Default=S.fov,Increment=5,Suffix=" px",
    Callback=function(v) S.fov=v; ring.Size=UDim2.fromOffset(2*v,2*v) end,
})
SilentControls:AddSlider("Silent range",{
    Min=100,Max=1500,Default=S.range,Increment=25,Suffix=" st",
    Callback=function(v) S.range=v end,
})
AimControls:AddToggle("Aimbot",S.aimbot,function(v) S.aimbot=v end)
AimControls:AddDropdown("Aim part",{"HEAD","TORSO"},S.aimbotPart,function(v) S.aimbotPart=v end)
AimControls:AddToggle("Hold right click",S.aimbotHold,function(v) S.aimbotHold=v end)
AimControls:AddToggle("Team Check",S.aimbotTeam,function(v) S.aimbotTeam=v end)
AimControls:AddToggle("Line Of Sight",S.aimbotLOS,function(v) S.aimbotLOS=v end)
AimControls:AddSlider("Aimbot FOV",{
    Min=40,Max=500,Default=S.aimbotFov,Increment=5,Suffix=" px",
    Callback=function(v) S.aimbotFov=v end,
})
AimControls:AddSlider("Aimbot speed",{
    Min=2,Max=40,Default=S.aimbotSpeed,Increment=1,Suffix=" x",
    Callback=function(v) S.aimbotSpeed=v end,
})
AimControls:AddSlider("Aimbot range",{
    Min=100,Max=1500,Default=S.aimbotRange,Increment=25,Suffix=" st",
    Callback=function(v) S.aimbotRange=v end,
})

-- EXPLOITS ------------------------------------------------------
local Spoof=Exploits:AddSection("Spoofed Options","PC / Phone / Console","Left","code")
local deviceValues={PC="KeyboardMouse", Phone="Touch", Console="Gamepad"}
local function selectDevice(name, quiet)
    if destroyed then return end
    local value=deviceValues[name]
    if not value then return end
    local remotes=ReplicatedStorage:FindFirstChild("Remotes")
    local event=remotes and remotes:FindFirstChild("DeviceRemote")
    if not event or not event:IsA("RemoteEvent") then
        notify("Device Spoofer", "DeviceRemote introuvable")
        return
    end
    local ok,err=pcall(function() event:FireServer(value) end)
    if not ok then
        notify("Device Spoofer", "Envoi echoue: "..tostring(err):sub(1,60))
        return
    end
    S.device=name
    if not quiet then notify("Spoofed Options",name.." -> "..value,2) end
    print("[TEL-AVIV V14] DeviceRemote sent:",value)
end
Spoof:AddDropdown("Device",{"PC","Phone","Console"},"PC",selectDevice)
Spoof:AddLabel("PC initial puis envoi automatique a chaque changement.")
-- Because TA IMGUI initializes a dropdown silently, send the initial default
-- once; otherwise PC could not be selected without first choosing another item.
task.defer(function()
    if not destroyed then selectDevice("PC", true) end
end)

-- Cleanup + rendering ----------------------------------------------
local state={}
function state.Destroy()
    if destroyed then return end
    destroyed=true
    if CombatRuntime.AssistAim==hook then CombatRuntime.AssistAim=originalAssist end
    pcall(function() RunService:UnbindFromRenderStep("TELAVIV_V14_CAMERA_AIM") end)
    stopClassicFly()
    stopSpinbot()
    restoreNoclip(false)
    destroyAllEsp()
    previewRig=nil
    previewHumanoid=nil
    for _,conn in ipairs(connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(connections)
    table.clear(targetModels)
    if gui and gui.Parent then gui:Destroy() end
    if Window and Window.ScreenGui and Window.ScreenGui.Parent then
        pcall(function() Window:Destroy() end)
    end
    if env.TA_RAY_V14==state then env.TA_RAY_V14=nil end
    print("[TEL-AVIV V14] Unloaded; AssistAim, ESP, Fly, Noclip, Spinbot restored.")
end
state.Options=S
state.SelectDevice=selectDevice
state.Version="V14"
state.StopClassicFly=stopClassicFly
env.TA_RAY_V14=state
MovementSettings:AddButton("Unload TEL-AVIV",state.Destroy)
track(Window.ScreenGui.Destroying,state.Destroy)
track(gui.Destroying,state.Destroy)

track(RunService.RenderStepped,function()
    if destroyed then return end
    ring.Visible=S.silent and S.showFOV
    ringStroke.Color=S.fovRainbow and rainbowColor() or S.fovColor
    local now=os.clock()
    if now-lastEspFrame>=0.03 then
        lastEspFrame=now
        if previewHost.Parent then renderPreview() end
        if S.box or S.skeleton or S.tracer or S.names or S.distances or S.espHealth then
            renderEsp()
        else
            hideAllEsp()
        end
    end
end)
ring.Size=UDim2.fromOffset(S.fov*2,S.fov*2)
Main:Select()
notify("TEL-AVIV V14","TA IMGUI "..tostring(Library.Version).." charge; RightShift pour masquer",4)
print("[TEL-AVIV V14] Ready | TA IMGUI "..tostring(Library.Version).." | Silent + Aimbot + ESP + Fly + Noclip + Spinbot + Spoof")
