--[[
  TEL-AVIV V17 | TA IMGUI balanced adaptive height
  MAIN: Fly, Noclip, Spinbot
  VISUAL: Oriented ESP Box, Skeleton, Line, Name, Distance, Health
  COMBAT: Silent Ray (unchanged V10 hook), separate camera Aimbot
  EXPLOITS: one Device dropdown; sends on selection change

  Uses the provided GitHub UI; caps window height to content (TA 2.3).
  No license, webhook, telemetry or extra external loader is included.
  V17: Front-facing avatar with authentic R15 animation tracks (Idle/Walk/Wave),
  movement fallback if Roblox animation assets are inaccessible, live bone/box projection.
  The HSV color palette is embedded in Visual > Style inside the user's TA IMGUI.
  The library itself is loaded dynamically via game:HttpGet.
  Does not execute either uploaded reference script (which includes unrelated networking).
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

for _, key in ipairs({"TA_RAY_V17", "TA_RAY_V16", "TA_RAY_V15", "TA_RAY_V14", "TA_RAY_V13", "TA_RAY_V12", "TA_RAY_V11", "TA_RAY_V10", "TA_RAY_V9", "TA_RAY_V8"}) do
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
        warn(('[TEL-AVIV V17] UI upstream layout changed (%d/%d patches); using available layout'):format(matched, #replacements))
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
    previewPose="Idle",
}
local destroyed=false
local connections={}
local targetModels={}
local lastScan=-1e9
local espSlots={}
local lastEspFrame=0
local FlyToggle, NoclipToggle, SpinToggle
local startClassicFly, stopClassicFly
local playPreviewAnimation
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
gui.Name="TELAVIV_V17_ESP_OVERLAY"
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
RunService:BindToRenderStep("TELAVIV_V17_CAMERA_AIM",Enum.RenderPriority.Camera.Value+1,function(dt)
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
ESPDesign:AddDropdown("Preview animation",{"Idle","Walk","Wave"},S.previewPose,function(pose)
    S.previewPose=pose
    if avatarRig then playPreviewAnimation(pose) end
end)

-- VISUAL STYLE / ANIMATED 3D SIDE PREVIEW + INLINE TA COLOR PALETTE --
-- The preview is a separate side card. The HSV palette is INSIDE the
-- TA IMGUI Style page (in a regular Section row, never outside the menu).
local previewGui=Instance.new("ScreenGui")
previewGui.Name="TELAVIV_V17_SIDE_PREVIEW"
previewGui.ResetOnSpawn=false
previewGui.IgnoreGuiInset=true
previewGui.DisplayOrder=121
previewGui.ZIndexBehavior=Enum.ZIndexBehavior.Global
previewGui.Parent=LocalPlayer:WaitForChild("PlayerGui")
local previewPanel=frame(previewGui,"SideESPPreview",0,0,220,430,Color.bg,20)
corner(previewPanel,13)
stroke(previewPanel,Color.border,1.3,0.10)
label(previewPanel,"ESP PREVIEW  •  LIVE",13,10,205,20,13,Color.text,true)
label(previewPanel,"Avatar : Girl_power9526",13,30,205,19,11,Color.dim,false)
local previewStage=frame(previewPanel,"PreviewStage",9,57,202,325,Color.panel,21)
previewStage.Size=UDim2.new(1,-18,1,-101)
previewStage.ClipsDescendants=true
corner(previewStage,9)
stroke(previewStage,Color.border,1,.5)
local viewport=Instance.new("ViewportFrame")
viewport.Name="AnimatedAvatarViewport"
viewport.Position=UDim2.fromOffset(0,0)
viewport.Size=UDim2.fromScale(1,1)
viewport.BorderSizePixel=0
viewport.BackgroundTransparency=1
viewport.Ambient=Color3.fromRGB(180,173,212)
viewport.LightColor=Color3.fromRGB(255,244,255)
viewport.LightDirection=Vector3.new(-.45,-1,-.7)
viewport.ZIndex=22
viewport.Parent=previewStage
local previewWorld=Instance.new("WorldModel")
previewWorld.Parent=viewport
local previewCamera=Instance.new("Camera")
previewCamera.Name="ESPPreviewCamera"
previewCamera.FieldOfView=38
previewCamera.CFrame=CFrame.lookAt(Vector3.new(0,.15,-9.6),Vector3.new(0,.15,0))
previewCamera.Parent=viewport
viewport.CurrentCamera=previewCamera
local loadMessage=label(previewStage,"Chargement du vrai avatar 3D...",6,0,190,42,11,Color.dim,false,Enum.TextXAlignment.Center)
loadMessage.AnchorPoint=Vector2.new(.5,.5)
loadMessage.Position=UDim2.fromScale(.5,.5)
loadMessage.Size=UDim2.new(1,-10,0,42)
loadMessage.TextWrapped=true
loadMessage.ZIndex=23
local previewOverlay=Instance.new("Frame")
previewOverlay.Name="ESPLiveGeometryOverlay"
previewOverlay.Size=UDim2.fromScale(1,1)
previewOverlay.BackgroundTransparency=1
previewOverlay.ClipsDescendants=true
previewOverlay.Active=false
previewOverlay.ZIndex=24
previewOverlay.Parent=previewStage
local previewFooter=label(previewPanel,"Animation : chargement...",12,0,205,18,10,Color.dim,false)
previewFooter.AnchorPoint=Vector2.new(0,1)
previewFooter.Position=UDim2.new(0,12,1,-10)
previewFooter.Size=UDim2.new(1,-24,0,18)

-- WorldModel permits Motor6D rigs to render in ViewportFrame. One HRP is
-- anchored; all animated joints stay connected to the genuine Roblox avatar.
local avatarRig=nil
local previewJoints={}
local previewAnimator=nil
local previewTrack=nil
local previewAnimation=nil
local previewFallback=true
local previewGeneration=0
local previewAnimationIds = {
    Idle = 507766666,    -- Default Roblox R15 Idle
    Walk = 507777826,    -- Default Roblox R15 Walk
    Wave = 507770239,    -- Default Roblox R15 Wave
}
local function stopPreviewAnimation()
    if previewTrack then pcall(function() previewTrack:Stop(0.1) end) end
    if previewAnimation then previewAnimation:Destroy() end
    previewTrack=nil
    previewAnimation=nil
    previewFallback=true
end
local function stopPreviewRig()
    previewGeneration+=1
    stopPreviewAnimation()
    if avatarRig then avatarRig:Destroy() end
    avatarRig=nil
    previewAnimator=nil
    table.clear(previewJoints)
end
-- An Animator in a WorldModel animates an actual humanoid, rather than a
-- manually rotating thumbnail. Default animations also work if the owner
-- of the preview model has no custom idle available to this experience.
playPreviewAnimation=function(pose)
    if not avatarRig or not previewAnimator then return end
    S.previewPose=previewAnimationIds[pose] and pose or "Idle"
    stopPreviewAnimation()
    -- An earlier procedural fallback may have moved C0. Reset the base pose
    -- before a new Animator track starts, otherwise poses may look twisted.
    for _,joint in ipairs(previewJoints) do
        if joint.motor.Parent then joint.motor.C0=joint.base end
    end
    local token=previewGeneration
    local assetId=previewAnimationIds[S.previewPose]
    local animation=Instance.new("Animation")
    animation.Name="TA_Preview_"..S.previewPose
    animation.AnimationId="rbxassetid://"..tostring(assetId)
    animation.Parent=avatarRig
    previewAnimation=animation
    local ok,trackResult=pcall(function()
        return previewAnimator:LoadAnimation(animation)
    end)
    if ok and trackResult then
        previewTrack=trackResult
        local started=pcall(function()
            trackResult.Priority=Enum.AnimationPriority.Action
            trackResult.Looped=true
            trackResult:Play(0.2,1,S.previewPose=="Walk" and .7 or 1)
        end)
        if started then
            previewFallback=false
            previewFooter.Text="Animation : "..S.previewPose.." (chargement)"
            task.delay(3,function()
                if destroyed or token~=previewGeneration or previewTrack~=trackResult then return end
                if trackResult.Length > .02 and trackResult.IsPlaying then
                    previewFallback=false
                    previewFooter.Text="Animation : "..S.previewPose.."  •  Roblox R15"
                else
                    previewFallback=true
                    pcall(function() trackResult:Stop(0.1) end)
                    previewFooter.Text="Animation : "..S.previewPose.."  •  mode secours"
                end
            end)
            return
        end
    end
    previewFallback=true
    previewFooter.Text="Animation : "..S.previewPose.."  •  mode secours"
end
local function initializePreviewRig(model)
    if destroyed then if model then model:Destroy() end return false end
    if not model or not model:IsA("Model") then return false end
    local root=model:FindFirstChild("HumanoidRootPart")
    local humanoid=model:FindFirstChildOfClass("Humanoid")
    if not root or not root:IsA("BasePart") or not humanoid then
        model:Destroy()
        return false
    end
    stopPreviewRig()
    model.Name="Girl_power9526_PreviewRig"
    model.PrimaryPart=root
    for _,obj in ipairs(model:GetDescendants()) do
        if obj:IsA("BaseScript") then
            obj.Disabled=true
        elseif obj:IsA("BasePart") then
            obj.CanCollide=false
            obj.CanTouch=false
            obj.CanQuery=false
            obj.Anchored=(obj==root)
        elseif obj:IsA("Motor6D") then
            if obj.Name=="LeftShoulder" or obj.Name=="RightShoulder"
                or obj.Name=="LeftHip" or obj.Name=="RightHip"
                or obj.Name=="Waist" or obj.Name=="Neck"
                or obj.Name=="Root" then
                previewJoints[#previewJoints+1]={motor=obj,base=obj.C0,name=obj.Name}
            end
        end
    end
    model.Parent=previewWorld
    -- Zero rotation is intentional: Roblox avatars face their local -Z.
    model:PivotTo(CFrame.new(0,0,0))
    avatarRig=model
    local animator=humanoid:FindFirstChildOfClass("Animator")
    if not animator then
        animator=Instance.new("Animator")
        animator.Parent=humanoid
    end
    previewAnimator=animator
    -- Preview camera sits on the *front* side of the rig, never behind it.
    local bodySize=model:GetExtentsSize()
    local viewportSize=previewStage.AbsoluteSize
    local aspect=math.max(.4,viewportSize.X/math.max(1,viewportSize.Y))
    local fov=math.rad(previewCamera.FieldOfView)
    local requiredHeight=bodySize.Y/(2*math.tan(fov*.5))
    local requiredWidth=bodySize.X/(2*math.tan(fov*.5)*aspect)
    local distance=math.clamp(math.max(requiredHeight,requiredWidth)*1.32,7.5,16)
    local look=Vector3.new(0,.1,0)
    previewCamera.CFrame=CFrame.lookAt(look+root.CFrame.LookVector*distance,look)
    loadMessage.Visible=false
    playPreviewAnimation(S.previewPose)
    return true
end

task.spawn(function()
    local okID,uid=pcall(function() return Players:GetUserIdFromNameAsync("Girl_power9526") end)
    if destroyed then return end
    if not okID or type(uid)~="number" then
        loadMessage.Text="Girl_power9526 : compte introuvable"
        return
    end
    local model
    -- Native Roblox rig with avatar body/clothing. Retry using the description
    -- if direct model creation is unavailable in this client.
    local okRig,result=pcall(function() return Players:CreateHumanoidModelFromUserId(uid) end)
    if okRig and typeof(result)=="Instance" then model=result end
    if not model then
        local okDesc,desc=pcall(function() return Players:GetHumanoidDescriptionFromUserId(uid) end)
        if okDesc and desc then
            local okModel,fallback=pcall(function()
                return Players:CreateHumanoidModelFromDescription(desc,Enum.HumanoidRigType.R15)
            end)
            if okModel and typeof(fallback)=="Instance" then model=fallback end
        end
    end
    if destroyed then if model then model:Destroy() end return end
    if not initializePreviewRig(model) then
        loadMessage.Text="Impossible de creer l'avatar 3D (Roblox)"
    end
end)

local function previewLine()
    local obj=Instance.new("Frame")
    obj.Name="ESPAnimatedStroke"
    obj.BackgroundColor3=Color3.new(1,1,1)
    obj.BorderSizePixel=0
    obj.AnchorPoint=Vector2.new(.5,.5)
    obj.ZIndex=28
    obj.Visible=false
    obj.Parent=previewOverlay
    return obj
end
local previewBox,previewBones={},{}
local previewTracer,previewHealthBack,previewHealthFill=previewLine(),previewLine(),previewLine()
for i=1,4 do previewBox[i]=previewLine() end
for i=1,#r15 do previewBones[i]=previewLine() end
local function previewText(value,sz)
    local obj=Instance.new("TextLabel")
    obj.BackgroundTransparency=1
    obj.AnchorPoint=Vector2.new(.5,.5)
    obj.Size=UDim2.new(1,-4,0,19)
    obj.Font=Enum.Font.GothamBold
    obj.TextSize=sz
    obj.TextColor3=Color.text
    obj.TextStrokeColor3=Color3.new(0,0,0)
    obj.TextStrokeTransparency=.12
    obj.Text=value
    obj.ZIndex=30
    obj.Parent=previewOverlay
    return obj
end
local previewName=previewText("Girl_power9526",11)
local previewDistance=previewText("38 st",10)
local function drawPreviewSegment(obj,a,b,col,thick)
    if not a or not b then obj.Visible=false return end
    local d=b-a
    if d.Magnitude<.3 then obj.Visible=false return end
    obj.Visible=true
    obj.BackgroundColor3=col
    obj.Size=UDim2.fromOffset(d.Magnitude,thick)
    obj.Position=UDim2.fromOffset((a.X+b.X)*.5,(a.Y+b.Y)*.5)
    obj.Rotation=math.deg(math.atan2(d.Y,d.X))
end
local function hidePreviewSegment(obj) obj.Visible=false end

-- The camera on a ViewportFrame does not always have the correct ViewportSize.
-- Project onto the preview's own pixel rectangle, using camera basis and FOV.
local function previewProject(world)
    local size=previewOverlay.AbsoluteSize
    if size.X<=1 or size.Y<=1 then return nil end
    local pos=previewCamera.CFrame:PointToObjectSpace(world)
    local depth=-pos.Z
    if depth<.15 then return nil end
    local pix=size.Y/(2*math.tan(math.rad(previewCamera.FieldOfView)*.5))
    return Vector2.new(size.X*.5+pos.X*pix/depth,size.Y*.5-pos.Y*pix/depth)
end
local function previewBoxCorners(model)
    local head=model:FindFirstChild("Head")
    local left=model:FindFirstChild("LeftFoot") or model:FindFirstChild("Left Leg")
    local right=model:FindFirstChild("RightFoot") or model:FindFirstChild("Right Leg")
    if not head or not left or not right then return nil end
    local base=previewProject(head.Position)
    local feet=previewProject((left.Position+right.Position)*.5)
    if not base or not feet then return nil end
    local axis=feet-base
    if axis.Magnitude<5 then return nil end
    axis=axis.Unit
    local side=Vector2.new(axis.Y,-axis.X)
    local loLong,hiLong,loSide,hiSide=math.huge,-math.huge,math.huge,-math.huge
    local valid=0
    local hum=model:FindFirstChildOfClass("Humanoid")
    local list=hum and hum.RigType==Enum.HumanoidRigType.R6 and r6Parts or r15Parts
    for _,partName in ipairs(list) do
        local part=model:FindFirstChild(partName)
        if part and part:IsA("BasePart") then
            local cf,half=part.CFrame,part.Size*.5
            for _,p in ipairs({part.Position,
                part.Position+cf.UpVector*half.Y,part.Position-cf.UpVector*half.Y,
                part.Position+cf.RightVector*half.X,part.Position-cf.RightVector*half.X}) do
                local v=previewProject(p)
                if v then
                    local d=v-base
                    local along,across=d:Dot(axis),d:Dot(side)
                    loLong,hiLong=math.min(loLong,along),math.max(hiLong,along)
                    loSide,hiSide=math.min(loSide,across),math.max(hiSide,across)
                    valid+=1
                end
            end
        end
    end
    if valid<10 then return nil end
    local pad=2.5
    loLong-=pad;hiLong+=pad;loSide-=pad;hiSide+=pad
    local function point(a,b) return base+axis*a+side*b end
    return point(loLong,loSide),point(loLong,hiSide),point(hiLong,hiSide),point(hiLong,loSide),side
end
local function animateAvatar(now)
    if not avatarRig or not previewFallback then return end
    -- Engine animation may be denied by asset permissions in some experiences.
    -- This visibly animates the existing Motor6D joints without touching the camera.
    local t=now*2.15
    local swing=math.sin(t)
    local sway=math.sin(t*.58)
    for _,joint in ipairs(previewJoints) do
        if joint.motor.Parent then
            local n=joint.name
            local rotation
            if S.previewPose=="Wave" then
                if n=="RightShoulder" then
                    rotation=CFrame.Angles(-1.3,0,.32+math.sin(t*2)*.34)
                elseif n=="LeftShoulder" then
                    rotation=CFrame.Angles(.08,0,-.04)
                elseif n=="Waist" or n=="Root" then
                    rotation=CFrame.Angles(0,sway*.13,0)
                elseif n=="Neck" then
                    rotation=CFrame.Angles(.03,sway*.06,0)
                end
            elseif S.previewPose=="Walk" then
                if n=="LeftShoulder" then rotation=CFrame.Angles(swing*.58,0,-.05)
                elseif n=="RightShoulder" then rotation=CFrame.Angles(-swing*.58,0,.05)
                elseif n=="LeftHip" then rotation=CFrame.Angles(-swing*.5,0,0)
                elseif n=="RightHip" then rotation=CFrame.Angles(swing*.5,0,0)
                elseif n=="Waist" or n=="Root" then rotation=CFrame.Angles(0,sway*.07,sway*.035)
                elseif n=="Neck" then rotation=CFrame.Angles(sway*.04,0,0) end
            else -- Idle, soft breathing plus clearly visible shifting of arms
                if n=="LeftShoulder" then rotation=CFrame.Angles(.08+sway*.17,0,-.07)
                elseif n=="RightShoulder" then rotation=CFrame.Angles(.08-sway*.17,0,.07)
                elseif n=="LeftHip" then rotation=CFrame.Angles(swing*.045,0,0)
                elseif n=="RightHip" then rotation=CFrame.Angles(-swing*.045,0,0)
                elseif n=="Waist" or n=="Root" then rotation=CFrame.Angles(sway*.02,sway*.08,math.sin(t*.7)*.035)
                elseif n=="Neck" then rotation=CFrame.Angles(sway*.035,math.sin(t*.34)*.07,0) end
            end
            joint.motor.C0=joint.base*(rotation or CFrame.new())
        end
    end
end

local function renderPreview()
    if not previewPanel.Visible then return end
    if not avatarRig or not avatarRig.Parent then return end
    local dim=previewOverlay.AbsoluteSize
    if dim.X<20 or dim.Y<20 then return end
    local tl,tr,br,bl,side=previewBoxCorners(avatarRig)
    if not tl then return end
    if S.box then
        local c=activeESPColor("BOX")
        drawPreviewSegment(previewBox[1],tl,tr,c,S.boxThickness)
        drawPreviewSegment(previewBox[2],tr,br,c,S.boxThickness)
        drawPreviewSegment(previewBox[3],br,bl,c,S.boxThickness)
        drawPreviewSegment(previewBox[4],bl,tl,c,S.boxThickness)
    else for _,obj in ipairs(previewBox) do hidePreviewSegment(obj) end end
    local hum=avatarRig:FindFirstChildOfClass("Humanoid")
    local pairsList=hum and hum.RigType==Enum.HumanoidRigType.R6 and r6 or r15
    if S.skeleton then
        for i,pair in ipairs(pairsList) do
            local a,b=avatarRig:FindFirstChild(pair[1]),avatarRig:FindFirstChild(pair[2])
            if a and b then
                drawPreviewSegment(previewBones[i],previewProject(a.Position),previewProject(b.Position),activeESPColor("Skeleton"),S.skeletonThickness)
            else hidePreviewSegment(previewBones[i]) end
        end
        for i=#pairsList+1,#previewBones do hidePreviewSegment(previewBones[i]) end
    else for _,obj in ipairs(previewBones) do hidePreviewSegment(obj) end end
    if S.tracer then
        drawPreviewSegment(previewTracer,Vector2.new(dim.X*.5,dim.Y-4),
            (bl+br)*.5,activeESPColor("Line"),1.6)
    else hidePreviewSegment(previewTracer) end
    previewName.Visible=S.names
    previewName.TextColor3=activeESPColor("Name")
    previewName.Position=UDim2.fromOffset((tl.X+tr.X)*.5,math.min(tl.Y,tr.Y)-13)
    previewDistance.Visible=S.distances
    previewDistance.TextColor3=activeESPColor("Distance")
    previewDistance.Position=UDim2.fromOffset((bl.X+br.X)*.5,math.max(bl.Y,br.Y)+10)
    if S.espHealth then
        local hpBottom,hpTop=bl-side*7,tl-side*7
        drawPreviewSegment(previewHealthBack,hpBottom,hpTop,Color3.fromRGB(14,14,19),5)
        drawPreviewSegment(previewHealthFill,hpBottom,hpBottom:Lerp(hpTop,.72),Color3.fromRGB(54,225,129),3)
    else hidePreviewSegment(previewHealthBack);hidePreviewSegment(previewHealthFill) end
end

-- TA controls remain inside the original TA IMGUI Style page.
ESPColorSection:AddToggle("Rainbow ESP",S.espRainbow,function(v) S.espRainbow=v end)
ESPColorSection:AddLabel("Couleurs propres a chaque element via la palette a droite.")
FOVColorSection:AddToggle("Rainbow FOV",S.fovRainbow,function(v) S.fovRainbow=v end)
FOVColorSection:AddSlider("Circle thickness",{
    Min=1,Max=5,Default=1.5,Increment=.5,
    Callback=function(v) ringStroke.Thickness=v end,
})

local PaletteSection=VisualStyle:AddSection("Palette de couleurs","Palette integree au menu TA","Right","palette")
local pickerTarget="BOX"
local pickerH,pickerS,pickerV=0,1,1
local paletteRefresh
local swatches={}
local function getColorOf(target)
    return target=="FOV" and S.fovColor or S.espColors[target]
end
local function setColorOf(target,col)
    if target=="FOV" then S.fovColor=col else S.espColors[target]=col end
end
local function formatHex(col)
    return string.format("#%02X%02X%02X",math.floor(col.R*255+.5),math.floor(col.G*255+.5),math.floor(col.B*255+.5))
end
PaletteSection:AddDropdown("Element",{"BOX","Skeleton","Line","Name","Distance","FOV"},"BOX",function(target)
    pickerTarget=target
    local color=getColorOf(target)
    pickerH,pickerS,pickerV=color:ToHSV()
    if paletteRefresh then paletteRefresh() end
end)
-- Reuse TA's own section/card row; raising row.height causes native TA
-- layout/scroll to include the full picker. No external popup ScreenGui.
PaletteSection:AddLabel("Palette interactive")
local paletteRow=PaletteSection.rows[#PaletteSection.rows]
paletteRow.height=288
for _,child in ipairs(paletteRow.box:GetChildren()) do
    if child:IsA("TextLabel") then child.Visible=false end
end
local picker=frame(paletteRow.box,"InlineColorPalette",0,0,200,285,Color.panel,8)
picker.Size=UDim2.new(1,0,0,285)
picker.BackgroundTransparency=1
local paletteTitle=label(picker,"BOX  •  #FFFFFF",8,0,250,18,11,Color.text,true)
paletteTitle.Size=UDim2.new(1,-15,0,18)
local sv=frame(picker,"SaturationValue",8,25,180,158,Color3.fromHSV(0,1,1),10)
sv.Size=UDim2.new(1,-16,0,158)
corner(sv,7)
local whiteLayer=frame(sv,"WhiteMask",0,0,180,158,Color3.new(1,1,1),11)
whiteLayer.Size=UDim2.fromScale(1,1)
corner(whiteLayer,7)
local wg=Instance.new("UIGradient")
wg.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(1,1)})
wg.Parent=whiteLayer
local blackLayer=frame(sv,"BlackMask",0,0,180,158,Color3.new(0,0,0),12)
blackLayer.Size=UDim2.fromScale(1,1)
corner(blackLayer,7)
local bg=Instance.new("UIGradient")
bg.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(1,0)})
bg.Rotation=90
bg.Parent=blackLayer
local svHit=Instance.new("TextButton")
svHit.Name="SaturationBrightness"
svHit.Text=""
svHit.BackgroundTransparency=1
svHit.Size=UDim2.fromScale(1,1)
svHit.ZIndex=15
svHit.Parent=sv
local svCursor=frame(svHit,"SVPointer",0,0,14,14,Color3.new(1,1,1),16)
svCursor.AnchorPoint=Vector2.new(.5,.5)
svCursor.BackgroundTransparency=1
corner(svCursor,15)
stroke(svCursor,Color3.new(1,1,1),2,0)
local hueBar=frame(picker,"HueSpectrum",8,193,180,19,Color3.new(1,1,1),10)
hueBar.Size=UDim2.new(1,-16,0,19)
corner(hueBar,6)
local hg=Instance.new("UIGradient")
local spectrum={}
for i=0,6 do spectrum[#spectrum+1]=ColorSequenceKeypoint.new(i/6,Color3.fromHSV(i/6,1,1)) end
hg.Color=ColorSequence.new(spectrum)
hg.Parent=hueBar
local hueHit=Instance.new("TextButton")
hueHit.Text=""
hueHit.BackgroundTransparency=1
hueHit.Size=UDim2.fromScale(1,1)
hueHit.ZIndex=15
hueHit.Parent=hueBar
local hueCursor=frame(hueHit,"HuePointer",0,0,4,22,Color3.new(1,1,1),16)
hueCursor.AnchorPoint=Vector2.new(.5,.5)
corner(hueCursor,2)
stroke(hueCursor,Color3.new(0,0,0),1,.2)
local swatch=frame(picker,"SelectedColor",8,223,37,29,Color3.new(1,1,1),11)
corner(swatch,6)
stroke(swatch,Color3.new(1,1,1),1,.4)
local hexEntry=Instance.new("TextBox")
hexEntry.Name="HexColor"
hexEntry.Position=UDim2.fromOffset(53,223)
hexEntry.Size=UDim2.new(1,-130,0,29)
hexEntry.BackgroundColor3=Color.panel2
hexEntry.TextColor3=Color.text
hexEntry.PlaceholderText="#AABBCC"
hexEntry.PlaceholderColor3=Color.dim
hexEntry.TextSize=12
hexEntry.Font=Enum.Font.GothamMedium
hexEntry.ClearTextOnFocus=false
hexEntry.ZIndex=15
hexEntry.Parent=picker
corner(hexEntry,6)
local resetButton=Instance.new("TextButton")
resetButton.Name="ResetColor"
resetButton.Text="Reset"
resetButton.Font=Enum.Font.GothamBold
resetButton.TextSize=11
resetButton.TextColor3=Color.text
resetButton.BackgroundColor3=Color.panel2
resetButton.BorderSizePixel=0
resetButton.Position=UDim2.new(1,-70,0,223)
resetButton.Size=UDim2.fromOffset(62,29)
resetButton.ZIndex=15
resetButton.Parent=picker
corner(resetButton,6)
local paletteHint=label(picker,"Glisse dans le carre pour modifier en direct",8,261,260,18,10,Color.dim,false)
paletteHint.Size=UDim2.new(1,-14,0,18)
local defaultColors={
    BOX=Color3.fromRGB(139,217,255),Skeleton=Color3.fromRGB(184,143,255),
    Line=Color3.fromRGB(203,160,255),Name=Color3.fromRGB(235,230,255),
    Distance=Color3.fromRGB(203,203,225),FOV=Color3.fromRGB(203,160,255),
}
paletteRefresh=function()
    local color=Color3.fromHSV(pickerH,pickerS,pickerV)
    setColorOf(pickerTarget,color)
    sv.BackgroundColor3=Color3.fromHSV(pickerH,1,1)
    svCursor.Position=UDim2.fromScale(pickerS,1-pickerV)
    hueCursor.Position=UDim2.fromScale(pickerH,.5)
    swatch.BackgroundColor3=color
    paletteTitle.Text=pickerTarget.."  •  "..formatHex(color)
    if not hexEntry:IsFocused() then hexEntry.Text=formatHex(color) end
end
local function sampleSV(pos)
    local rel=pos-sv.AbsolutePosition
    pickerS=math.clamp(rel.X/math.max(1,sv.AbsoluteSize.X),0,1)
    pickerV=1-math.clamp(rel.Y/math.max(1,sv.AbsoluteSize.Y),0,1)
    paletteRefresh()
end
local function sampleHue(pos)
    local rel=pos-hueBar.AbsolutePosition
    pickerH=math.clamp(rel.X/math.max(1,hueBar.AbsoluteSize.X),0,1)
    paletteRefresh()
end
local pickerDrag=nil
track(svHit.InputBegan,function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
        pickerDrag={kind="SV",input=input}
        sampleSV(Vector2.new(input.Position.X,input.Position.Y))
    end
end)
track(hueHit.InputBegan,function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
        pickerDrag={kind="Hue",input=input}
        sampleHue(Vector2.new(input.Position.X,input.Position.Y))
    end
end)
track(UserInputService.InputChanged,function(input)
    if not pickerDrag then return end
    if input~=pickerDrag.input and not (pickerDrag.input.UserInputType==Enum.UserInputType.MouseButton1
        and input.UserInputType==Enum.UserInputType.MouseMovement) then return end
    local p=Vector2.new(input.Position.X,input.Position.Y)
    if pickerDrag.kind=="SV" then sampleSV(p) else sampleHue(p) end
end)
track(UserInputService.InputEnded,function(input)
    if pickerDrag and pickerDrag.input==input then pickerDrag=nil end
end)
track(hexEntry.FocusLost,function()
    local digits=hexEntry.Text:gsub("^#",""):gsub("%s","")
    if #digits==3 then digits=digits:gsub("(.)","%1%1") end
    if #digits~=6 or not digits:match("^%x%x%x%x%x%x$") then paletteRefresh() return end
    local hex=tonumber(digits,16)
    local col=Color3.fromRGB(math.floor(hex/65536)%256,math.floor(hex/256)%256,hex%256)
    pickerH,pickerS,pickerV=col:ToHSV()
    paletteRefresh()
end)
track(resetButton.Activated,function()
    local col=defaultColors[pickerTarget]
    pickerH,pickerS,pickerV=col:ToHSV()
    paletteRefresh()
end)
pickerH,pickerS,pickerV=S.espColors.BOX:ToHSV()
paletteRefresh()
-- Trigger TA IMGUI layout now that the inline canvas row has a custom height.
PaletteSection:AddLabel("Les valeurs restent enregistrees pendant cette session.")

-- Keep preview beside the window. On narrower screens, temporarily scale down
-- the TA shell while Visual is selected, then restore its normal scale.
local rootWindow=Window.ScreenGui:FindFirstChild("Window")
local visualScale=nil
local function syncFloatingPreview()
    local visualShown=(VisualESP.view and VisualESP.view.Visible) or (VisualStyle.view and VisualStyle.view.Visible)
    local shown=rootWindow and rootWindow.Visible and visualShown and Window.ScreenGui.Enabled
    previewPanel.Visible=shown==true
    if not shown then
        if visualScale then Window:SetScale(.93); visualScale=nil end
        return
    end
    local vp=previewGui.AbsoluteSize
    local wanted=math.clamp((vp.X-390)/900,.6,.93)
    if not visualScale or math.abs(visualScale-wanted)>.01 then
        visualScale=wanted
        Window:SetScale(wanted)
    end
    local pos=rootWindow.AbsolutePosition
    local sz=rootWindow.AbsoluteSize
    local gap=10
    local left=pos.X-gap
    local right=vp.X-(pos.X+sz.X)-gap
    local available=math.max(left,right)
    if available<145 then previewPanel.Visible=false return end
    local w=math.floor(math.clamp(available-7,145,250))
    local h=math.floor(math.clamp(sz.Y,335,490))
    local x=right>=left and (pos.X+sz.X+gap) or (pos.X-gap-w)
    local y=math.clamp(pos.Y+(sz.Y-h)*.5,5,math.max(5,vp.Y-h-5))
    previewPanel.Size=UDim2.fromOffset(w,h)
    previewPanel.Position=UDim2.fromOffset(math.floor(x),math.floor(y))
end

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
    print("[TEL-AVIV V17] DeviceRemote sent:",value)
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
    pcall(function() RunService:UnbindFromRenderStep("TELAVIV_V17_CAMERA_AIM") end)
    stopClassicFly()
    stopSpinbot()
    restoreNoclip(false)
    destroyAllEsp()
    stopPreviewRig()
    if previewGui and previewGui.Parent then previewGui:Destroy() end
    for _,conn in ipairs(connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(connections)
    table.clear(targetModels)
    if gui and gui.Parent then gui:Destroy() end
    if Window and Window.ScreenGui and Window.ScreenGui.Parent then
        pcall(function() Window:Destroy() end)
    end
    if env.TA_RAY_V17==state then env.TA_RAY_V17=nil end
    print("[TEL-AVIV V17] Unloaded; AssistAim, ESP, Fly, Noclip, Spinbot restored.")
end
state.Options=S
state.SelectDevice=selectDevice
state.Version="V17"
state.StopClassicFly=stopClassicFly
env.TA_RAY_V17=state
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
        syncFloatingPreview()
        if previewPanel.Visible then
            animateAvatar(now)
            renderPreview()
        end
        if S.box or S.skeleton or S.tracer or S.names or S.distances or S.espHealth then
            renderEsp()
        else
            hideAllEsp()
        end
    end
end)
ring.Size=UDim2.fromOffset(S.fov*2,S.fov*2)
Main:Select()
notify("TEL-AVIV V17","TA IMGUI "..tostring(Library.Version).." charge; RightShift pour masquer",4)
print("[TEL-AVIV V17] Ready | TA IMGUI "..tostring(Library.Version).." | Silent + Aimbot + ESP + Fly + Noclip + Spinbot + Spoof")
