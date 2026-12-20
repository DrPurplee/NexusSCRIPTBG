-- TA_Nexus V20.3 | Separate GitHub UI + tolerant config load/autoload + Dual FOV.
-- Autorun requires queue_on_teleport + executor readfile/writefile support.
-- Saves its autorun, device and named configuration profiles under TA_Nexus/.
local SOURCE = [==========[
-- TA_Nexus V20.3 | GitHub alz.lua UI 2.8 + fixed Config profiles + auto-rejoin
-- The TA IMGUI UI module is fetched separately from GitHub alz.lua.
-- Visual > Style: ESP appearance + compact in-menu palette; Visual > FOV: two circles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = assert(Players.LocalPlayer, "TEL-AVIV: client only")

local okEnv, env = pcall(function() return getgenv() end)
if not okEnv or type(env) ~= "table" then env = _G end

-- Persist only the selected spoofed device. Filesystem support depends on the executor.
local HttpService = game:GetService("HttpService")
local PREF_PATH = "TA_Nexus/V18_device.json" -- reuse the V18 selection: Console stays Console after upgrade
local AUTORUN_PATH = "TA_Nexus/V20_autorun.lua"
local function ensureTAFolder()
    if type(makefolder) ~= "function" then return false end
    local ok, result = pcall(function()
        if type(isfolder) ~= "function" or not isfolder("TA_Nexus") then
            makefolder("TA_Nexus")
        end
    end)
    return ok
end
local function readSavedDevice()
    if type(readfile) == "function" then
        local ok, raw = pcall(readfile, PREF_PATH)
        if ok and type(raw) == "string" and #raw > 0 then
            local decoded, data = pcall(function() return HttpService:JSONDecode(raw) end)
            if decoded and type(data) == "table" and
                (data.device == "PC" or data.device == "Phone" or data.device == "Console") then
                return data.device
            end
        end
    end
    local old = env.TA_V18_SELECTED_DEVICE
    if old == "PC" or old == "Phone" or old == "Console" then return old end
    return "PC"
end
local savedDevice = readSavedDevice()
local function saveSelectedDevice(name)
    env.TA_V18_SELECTED_DEVICE = name
    if type(writefile) ~= "function" then return false end
    ensureTAFolder()
    local ok, err = pcall(function()
        writefile(PREF_PATH, HttpService:JSONEncode({device=name}))
    end)
    if not ok then warn("[TEL-AVIV V20] Device non sauvegarde : " .. tostring(err)) end
    return ok
end

-- Executors that expose queue_on_teleport can reload this cached script on every hop.
-- The V20 launcher writes AUTORUN_PATH before the first execution; this payload
-- queues itself again after each teleport, so multiple server changes work.
local queueTeleport = queue_on_teleport or queueonteleport
    or (syn and syn.queue_on_teleport)
    or (fluxus and fluxus.queue_on_teleport)
    or env.queue_on_teleport
local autoRejoinQueued = env.TA_V20_QUEUED_JOB == game.JobId
local cacheOk, cachedSource = false, nil
if type(readfile) == "function" then
    cacheOk, cachedSource = pcall(readfile, AUTORUN_PATH)
end
if type(queueTeleport) == "function" and cacheOk and type(cachedSource) == "string"
    and #cachedSource > 100 and not autoRejoinQueued then
    local restartCode = [=[
local ok,source = pcall(function() return readfile("TA_Nexus/V20_autorun.lua") end)
if not ok or type(source) ~= "string" or #source < 100 then
    warn("[TEL-AVIV V20] Auto-rejoin: fichier de relance indisponible")
else
    local f,err = loadstring(source)
    if type(f) == "function" then f() else warn("[TEL-AVIV V20] " .. tostring(err)) end
end
]=]
    local ok, err = pcall(queueTeleport, restartCode)
    if ok then
        env.TA_V20_QUEUED_JOB = game.JobId
        autoRejoinQueued = true
    else
        warn("[TEL-AVIV V20] Auto-rejoin non disponible : " .. tostring(err))
    end
end

for _, key in ipairs({"TA_RAY_V20", "TA_RAY_V19", "TA_RAY_V18", "TA_RAY_V17", "TA_RAY_V16", "TA_RAY_V15", "TA_RAY_V14", "TA_RAY_V13", "TA_RAY_V12", "TA_RAY_V11", "TA_RAY_V10", "TA_RAY_V9", "TA_RAY_V8"}) do
    local old = env[key]
    if type(old) == "table" and type(old.Destroy) == "function" then
        pcall(old.Destroy)
    end
end

-- TA_Nexus V20.2: stable, user-supplied TA IMGUI 2.8 library.
-- Fully patched at build time; no brittle runtime text matching and no GitHub edit.
-- This snapshot preserves the existing TA appearance and preview dock.
-- UI externe : publier le fichier TA_Nexus_UI_2_8_REMOTE.lua dans alz.lua.
-- La UI reste editable sur GitHub sans modifier le script TA_Nexus.
local UI_URL = "https://raw.githubusercontent.com/DrPurplee/NexusSCRIPTBG/refs/heads/main/alz.lua"
local uiSource
local loadReason
for attempt=1,3 do
    local ok, response = pcall(function() return game:HttpGet(UI_URL) end)
    if ok and type(response)=="string" and #response>2000 then
        uiSource=response
        break
    end
    loadReason=tostring(response)
    if attempt<3 then task.wait(0.8) end
end
assert(uiSource, "TA_Nexus: impossible de charger l'UI GitHub alz.lua : "..tostring(loadReason))
local uiChunk, compileError = loadstring(uiSource)
assert(type(uiChunk) == "function", "TA_Nexus: UI GitHub alz.lua invalide: " .. tostring(compileError))
local okLibrary, Library = pcall(uiChunk)
assert(okLibrary and type(Library) == "table" and type(Library.CreateWindow) == "function",
    "TA_Nexus: chargement UI GitHub echoue: " .. tostring(Library))
assert(Library.TA_NexusProfileFix == "2.8-tolerant-full-config",
    "TA_Nexus: ancienne UI detectee. Publie TA_Nexus_UI_2_8_REMOTE.lua dans GitHub alz.lua avant de lancer ce script.")

assert(Library.HasPreviewDock and Library.MinimalPreview,
    "TA_Nexus: cette UI GitHub doit exposer PreviewDock et MinimalPreview.")

local folder = assert(ReplicatedStorage:WaitForChild("Combat", 12), "Combat introuvable")
local module = assert(folder:WaitForChild("CombatRuntime", 12), "CombatRuntime introuvable")
local CombatRuntime = require(module)
assert(type(CombatRuntime) == "table" and type(CombatRuntime.AssistAim) == "function",
    "TEL-AVIV: CombatRuntime.AssistAim absent")
local originalAssist = CombatRuntime.AssistAim

local S = {
    silent=true, part="HEAD", los=true, showFOV=true, fov=220, range=1000,
    box=true, skeleton=false, tracer=false, names=true, distances=true,
    espTeam=false, espPlayers=true, espBots=true, espRange=650,
    espHealth=true, boxThickness=1.5, skeletonThickness=2,
    fly=false, flySpeed=80, noclip=false, spinbot=false, spinSpeed=180,
    aimbot=false, aimbotShowFOV=true, aimbotFov=190, aimbotRange=1000,
    aimbotSpeed=15, aimbotHold=true, aimbotTeam=false, aimbotLOS=true,
    redirects=0, passthrough=0, lastTarget="-", device=savedDevice,
    espRainbow=false, fovRainbow=false, fovColor=Color3.fromRGB(203,160,255),
    aimbotFovRainbow=false, aimbotFovColor=Color3.fromRGB(255,154,187),
}
local destroyed=false
local connections={}
local targetModels={}
local lastScan=-1e9
local espSlots={}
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
local function rainbowColor(offset)
    return Color3.fromHSV((os.clock() * 0.16 + (offset or 0)) % 1, 0.92, 1)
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
gui.Name="TA_Nexus_V20_ESP_OVERLAY"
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
-- Two independent circles sharing the screen center, not their size/color/state.
local silentRing=frame(gui,"SilentFOVCircle",0,0,S.fov*2,S.fov*2,Color.bg,2)
silentRing.BackgroundTransparency=1
silentRing.AnchorPoint=Vector2.new(.5,.5)
silentRing.Position=UDim2.fromScale(.5,.5)
corner(silentRing,9999)
local silentRingStroke=stroke(silentRing,S.fovColor,1.5,.07)
silentRing.Active=false

local aimbotRing=frame(gui,"AimbotFOVCircle",0,0,S.aimbotFov*2,S.aimbotFov*2,Color.bg,2)
aimbotRing.BackgroundTransparency=1
aimbotRing.AnchorPoint=Vector2.new(.5,.5)
aimbotRing.Position=UDim2.fromScale(.5,.5)
corner(aimbotRing,9999)
local aimbotRingStroke=stroke(aimbotRing,S.aimbotFovColor,1.5,.07)
aimbotRing.Active=false

local StyleSilentFOVSlider, StyleAimbotFOVSlider
local SilentFOVSlider, AimbotFOVSlider
local function syncRadiusControl(control,value)
    if control and control.Get and control.Set and control:Get()~=value then
        control:Set(value,true)
    end
end
local function setSilentFOV(value)
    local radius=math.clamp(tonumber(value) or 220,40,500)
    S.fov=radius
    silentRing.Size=UDim2.fromOffset(radius*2,radius*2)
    syncRadiusControl(StyleSilentFOVSlider,radius)
    syncRadiusControl(SilentFOVSlider,radius)
end
local function setAimbotFOV(value)
    local radius=math.clamp(tonumber(value) or 190,40,500)
    S.aimbotFov=radius
    aimbotRing.Size=UDim2.fromOffset(radius*2,radius*2)
    syncRadiusControl(StyleAimbotFOVSlider,radius)
    syncRadiusControl(AimbotFOVSlider,radius)
end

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
            and not model:FindFirstChildOfClass("ForceField") then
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

-- Shared screen-space renderer. Never hide a whole shape for one cropped edge.
local function clipLine(a,b,dim)
    if not a or not b then return end
    local x,y=a.X,a.Y
    local dx,dy=b.X-x,b.Y-y
    local hi,lo=1,0
    if dx==0 then
        if x<0 or x>dim.X then return end
    else
        local first,last=-x/dx,(dim.X-x)/dx
        lo=math.max(lo,math.min(first,last))
        hi=math.min(hi,math.max(first,last))
    end
    if dy==0 then
        if y<0 or y>dim.Y then return end
    else
        local first,last=-y/dy,(dim.Y-y)/dy
        lo=math.max(lo,math.min(first,last))
        hi=math.min(hi,math.max(first,last))
    end
    if hi<=lo or (dx*dx+dy*dy)*(hi-lo)^2<.09 then return end
    if lo==0 and hi==1 then return a,b end
    return a:Lerp(b,lo),a:Lerp(b,hi)
end

local function paintFrame(line,a,b,col,thick)
    local d=b-a
    line.BackgroundColor3=col
    line.Size=UDim2.fromOffset(d.Magnitude+.55,thick)
    line.Position=UDim2.fromOffset((a.X+b.X)*.5,(a.Y+b.Y)*.5)
    line.Rotation=math.deg(math.atan2(d.Y,d.X))
    if not line.Visible then line.Visible=true end
end

local function showSegment(seg,a,b,color,thick,dim)
    a,b=clipLine(a,b,dim)
    if not a then return end
    seg.painted=true
    if seg.drawing then
        local d=seg.drawing
        d.From,d.To=a,b
        d.Color=color
        d.Thickness=thick or 1.6
        if not seg.shown then d.Visible=true end
    else
        paintFrame(seg.frame,a,b,color,thick or 1.6)
    end
    seg.shown=true
end
local function hideSegment(seg)
    if not seg or not seg.shown then return end
    if seg.drawing then seg.drawing.Visible=false else seg.frame.Visible=false end
    seg.shown=false
    seg.painted=false
end
local function finishStroke(seg)
    if not seg.painted then hideSegment(seg) end
    seg.painted=false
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
    local slot = {box = {}, joints = {}, health = {}, history = {}}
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
    if slot.history.model then slot.history={} end
    for _, seg in ipairs(slot.box) do hideSegment(seg) end
    for _, seg in ipairs(slot.joints) do hideSegment(seg) end
    for _, seg in ipairs(slot.health) do hideSegment(seg) end
    hideSegment(slot.tracer)
    slot.name.Visible = false
    slot.distance.Visible = false
end

-- Process the same projected pose for the exterior card and the on-screen lines.
-- Motion is filtered relative to the body, so moving the camera does not drag
-- a trail behind the character. History is discarded across cuts and rig swaps.
local function poseGeometry(history,model,hum,project,now,dim,needBounds)
    local six=hum and hum.RigType==Enum.HumanoidRigType.R6
    local names=six and r6Parts or r15Parts
    local joints=six and r6 or r15
    local points=history.points or {}
    local parts=history.parts or {}
    history.points,history.parts=points,parts
    local centerPart=model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild(six and "Torso" or "LowerTorso")
    local center=centerPart and project(centerPart.Position)
    if not center then history.time=nil return end
    local dt=now-(history.time or -1)
    local reset=history.model~=model or not history.time or dt>.12 or dt<=0 or history.size~=dim
        or (center-history.center).Magnitude>math.min(dim.X,dim.Y)*.20
    history.time,history.model,history.size=now,model,dim
    local shift=reset and Vector2.zero or center-history.center
    history.center=center
    local weight=reset and 1 or 1-math.exp(-dt*65)
    for _,name in ipairs(names) do
        local p=model:FindFirstChild(name)
        if p and not p:IsA("BasePart") then p=nil end
        parts[name]=p
        local v=p and project(p.Position)
        local old=points[name]
        if v and old and weight<1 then
            local prior=old+shift
            if (prior-v).Magnitude<18 then v=prior:Lerp(v,weight) end
        end
        points[name]=v
    end
    if reset or not needBounds then history.axis=nil history.width=nil end
    if not needBounds then return points,joints end
    local head=points.Head or points.UpperTorso or points.Torso
    local left=points.LeftFoot or points["Left Leg"]
    local right=points.RightFoot or points["Right Leg"]
    local lower=left and right and (left+right)*.5 or points.LowerTorso or points.Torso or center
    local axis=head and lower-head
    if not axis or axis.Magnitude<2 then
        axis=history.axis or Vector2.new(0,1)
    else
        axis=axis.Unit
        if history.axis and history.axis:Dot(axis)>.35 then
            axis=history.axis:Lerp(axis,1-math.exp(-dt*23)).Unit
        end
    end
    history.axis=axis
    local side=Vector2.new(axis.Y,-axis.X)
    local top,bottom,near,far=math.huge,-math.huge,math.huge,-math.huge
    local function include(v)
        if not v then return end
        local delta=v-center
        local y,x=delta:Dot(axis),delta:Dot(side)
        top=math.min(top,y) bottom=math.max(bottom,y)
        near=math.min(near,x) far=math.max(far,x)
    end
    for _,name in ipairs(names) do
        local part=parts[name]
        if part and points[name] then
            local cf,half=part.CFrame,part.Size*.5
            local vertical,horizontal=cf.UpVector*half.Y,cf.RightVector*half.X
            local p=part.Position
            include(points[name])
            include(project(p+vertical)) include(project(p-vertical))
            include(project(p+horizontal)) include(project(p-horizontal))
        end
    end
    if bottom<=top or far<=near then history.width=nil return points,joints end
    local pad=math.clamp((bottom-top)*.026,1.25,8)
    local midX,midY=(near+far)*.5,(top+bottom)*.5
    local w,h=(far-near)*.5+pad,(bottom-top)*.5+pad
    if history.width and math.abs(history.height-h)<h*.35 then
        local k=1-math.exp(-dt*32)
        midX=history.x+(midX-history.x)*k
        midY=history.y+(midY-history.y)*k
        -- Expand promptly and let small contractions settle more gradually.
        local shrink=1-math.exp(-dt*19)
        w=history.width+(w-history.width)*(w>history.width and weight or shrink)
        h=history.height+(h-history.height)*(h>history.height and weight or shrink)
    end
    history.x,history.y,history.width,history.height=midX,midY,w,h
    local mid=center+axis*midY+side*midX
    local up,across=axis*h,side*w
    return points,joints,mid-up-across,mid-up+across,mid+up+across,mid+up-across,side
end

local function finishSlot(slot)
    for _,seg in ipairs(slot.box) do finishStroke(seg) end
    for _,seg in ipairs(slot.joints) do finishStroke(seg) end
    for _,seg in ipairs(slot.health) do finishStroke(seg) end
    finishStroke(slot.tracer)
    slot.name.Visible=slot.showName==true
    slot.distance.Visible=slot.showDistance==true
end

local function renderEsp(now)
    local camera = Workspace.CurrentCamera
    if not camera then return end
    refreshTargets(false)
    local used = 0
    local view = camera.ViewportSize
    local cameraPos = camera.CFrame.Position
    local function project(world)
        local v=camera:WorldToViewportPoint(world)
        if v.Z>.15 then return Vector2.new(v.X,v.Y) end
    end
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
                        slot.showName,slot.showDistance=false,false
                        local boxColor = activeESPColor("BOX")
                        local boneColor = activeESPColor("Skeleton")
                        local lineColor = activeESPColor("Line")
                        local nameColor = activeESPColor("Name")
                        local distanceColor = activeESPColor("Distance")
                        local points,joints,tl,tr,br,bl,side
                        local bounds=S.box or S.names or S.distances or S.espHealth
                        if bounds or S.skeleton then
                            points,joints,tl,tr,br,bl,side=poseGeometry(slot.history,model,hum,project,now,view,bounds)
                        end
                        if S.box and tl then
                            showSegment(slot.box[1], tl, tr, boxColor, S.boxThickness,view)
                            showSegment(slot.box[2], tr, br, boxColor, S.boxThickness,view)
                            showSegment(slot.box[3], br, bl, boxColor, S.boxThickness,view)
                            showSegment(slot.box[4], bl, tl, boxColor, S.boxThickness,view)
                        end
                        if S.espHealth and tl then
                            local ratio = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                            local hpColor = ratio > 0.6 and Color3.fromRGB(45, 215, 95)
                                or (ratio > 0.3 and Color3.fromRGB(255, 205, 55) or Color3.fromRGB(255, 65, 65))
                            local hpBottom, hpTop = bl - side*7, tl - side*7
                            showSegment(slot.health[1], hpBottom, hpTop, Color3.fromRGB(18,18,22), 4,view)
                            if ratio > 0 then
                                showSegment(slot.health[2], hpBottom, hpBottom:Lerp(hpTop,ratio), hpColor, 3,view)
                            end
                        end
                        if S.skeleton and points then
                            for i,pair in ipairs(joints) do
                                showSegment(slot.joints[i],points[pair[1]],points[pair[2]],boneColor,S.skeletonThickness,view)
                            end
                        end
                        if S.tracer then
                            local dest = bl and ((bl+br)*0.5) or Vector2.new(rootScreen.X, rootScreen.Y)
                            showSegment(slot.tracer, Vector2.new(view.X*0.5, view.Y-26), dest, lineColor, 1.6,view)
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
                                slot.showName = true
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
                                slot.showDistance = true
                            end
                        end
                        finishSlot(slot)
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
            local part=model:FindFirstChild("Head") -- Aimbot always targets HEAD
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
RunService:BindToRenderStep("TELAVIV_V20_CAMERA_AIM",Enum.RenderPriority.Camera.Value+1,function(dt)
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
Window=Library:CreateWindow({ToggleKey=Enum.KeyCode.RightShift,Scale=1})
local Main=Window:AddTab("Main", nil, "home")
local Visual=Window:AddTab("Visual", nil, "eye")
local Combat=Window:AddTab("Combat", nil, "star")
local Exploits=Window:AddTab("Exploits", nil, "code")

-- MAIN ----------------------------------------------------------
local Movement=Main:AddSection("Movement","Fly, Noclip, Spinbot","Left","home")
local MovementSettings=Main:AddSection("Settings","Movement values","Right","settings")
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
MovementSettings:AddKeybind("Fly key",Enum.KeyCode.Unknown,function()
    if destroyed or not FlyToggle then return end
    FlyToggle:Set(not FlyToggle:Get())
end)
MovementSettings:AddSlider("Fly speed",{
    Min=10,Max=250,Default=S.flySpeed,Increment=5,Suffix=" st/s",
    Callback=function(v) S.flySpeed=v end,
})
MovementSettings:AddSlider("Spin speed",{
    Min=30,Max=720,Default=S.spinSpeed,Increment=15,Suffix=" deg/s",
    Callback=function(v) S.spinSpeed=v end,
})

-- VISUAL --------------------------------------------------------
local VisualESP=Visual:AddPage("ESP", "eye")
local VisualStyle=Visual:AddPage("Style", "brush")
local VisualFOV=Visual:AddPage("FOV", "star")
local ESPControls=VisualESP:AddSection("Elements","Visible layers","Left","eye")
local ESPFilters=VisualESP:AddSection("Filters","Visibility and range","Right","layers")

ESPControls:AddToggle("Box",S.box,function(v) S.box=v end)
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
-- Two columns with a shared palette.
local ESPDesign=VisualStyle:AddSection("Appearance","Line weights and effects","Left","settings")
local PaletteSection=VisualStyle:AddSection("Colors","Select a layer to edit","Right","palette")
ESPDesign:AddDivider("ESP")
ESPDesign:AddSlider("Box width",{
    Min=1,Max=4,Default=S.boxThickness,Increment=.5,Suffix=" px",
    Callback=function(v) S.boxThickness=v end,
})
ESPDesign:AddSlider("Skeleton",{
    Min=1,Max=5,Default=S.skeletonThickness,Increment=.5,Suffix=" px",
    Callback=function(v) S.skeletonThickness=v end,
})
ESPDesign:AddToggle("Rainbow ESP",S.espRainbow,function(v) S.espRainbow=v end)
-- Clean Style page: ESP appearance on the left, live color palette on right.
-- FOV has its own compact two-column subpage, without the enormous stacked card.
local SilentFOVDesign=VisualFOV:AddSection("Silent Aim FOV","Radius and visual effects","Left","eye")
SilentFOVDesign:AddDivider("Silent Aim")
StyleSilentFOVSlider=SilentFOVDesign:AddSlider("Silent FOV radius",{
    Min=40,Max=500,Default=S.fov,Increment=5,Suffix=" px",
    Callback=setSilentFOV,
})
SilentFOVDesign:AddSlider("Silent circle width",{
    Min=1,Max=5,Default=1.5,Increment=.5,Suffix=" px",
    Callback=function(v) silentRingStroke.Thickness=v end,
})
SilentFOVDesign:AddToggle("Rainbow Silent FOV",S.fovRainbow,function(v) S.fovRainbow=v end)
local AimbotFOVDesign=VisualFOV:AddSection("Aimbot FOV","Radius and visual effects","Right","eye")
AimbotFOVDesign:AddDivider("Aimbot")
StyleAimbotFOVSlider=AimbotFOVDesign:AddSlider("Aimbot FOV radius",{
    Min=40,Max=500,Default=S.aimbotFov,Increment=5,Suffix=" px",
    Callback=setAimbotFOV,
})
AimbotFOVDesign:AddSlider("Aimbot circle width",{
    Min=1,Max=5,Default=1.5,Increment=.5,Suffix=" px",
    Callback=function(v) aimbotRingStroke.Thickness=v end,
})
AimbotFOVDesign:AddToggle("Rainbow Aimbot FOV",S.aimbotFovRainbow,function(v) S.aimbotFovRainbow=v end)
PaletteSection:AddPalette({
    {Key="BOX",Label="Box",Color=S.espColors.BOX},
    {Key="Skeleton",Color=S.espColors.Skeleton},
    {Key="Line",Color=S.espColors.Line},
    {Key="Name",Color=S.espColors.Name},
    {Key="Distance",Color=S.espColors.Distance},
    {Key="FOV",Label="Silent FOV",Color=S.fovColor},
    {Key="AimbotFOV",Label="Aimbot FOV",Color=S.aimbotFovColor},
},function(key,color)
    if key=="FOV" then S.fovColor=color
    elseif key=="AimbotFOV" then S.aimbotFovColor=color
    else S.espColors[key]=color end
end)

local preview=Window:AddPreview(Visual,{Title="ESP Preview",Minimal=true})
local previewStage=preview.Stage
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
local loadMessage=label(previewStage,"Loading avatar…",6,0,190,42,11,Color.dim,false,Enum.TextXAlignment.Center)
loadMessage.AnchorPoint=Vector2.new(.5,.5)
loadMessage.Position=UDim2.fromScale(.5,.5)
loadMessage.Size=UDim2.new(1,-10,0,42)
loadMessage.TextWrapped=true
loadMessage.ZIndex=23
local previewOverlay=Instance.new("Frame")
previewOverlay.Name="ESPLiveGeometryOverlay"
previewOverlay.Visible=false
previewOverlay.Size=UDim2.fromScale(1,1)
previewOverlay.BackgroundTransparency=1
previewOverlay.ClipsDescendants=true
previewOverlay.Active=false
previewOverlay.ZIndex=24
previewOverlay.Parent=previewStage

-- WorldModel permits Motor6D rigs to render in ViewportFrame. One HRP is
-- anchored; all animated joints stay connected to the genuine Roblox avatar.
local avatarRig=nil
local previewJoints={}
local previewAnimator=nil
local previewTrack=nil
local previewAnimation=nil
local previewFallback=true
local previewGeneration=0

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
local function playPreviewAnimation()
    if not avatarRig or not previewAnimator then return end
    stopPreviewAnimation()
    -- An earlier procedural fallback may have moved C0. Reset the base pose
    -- before a new Animator track starts, otherwise poses may look twisted.
    for _,joint in ipairs(previewJoints) do
        if joint.motor.Parent then joint.motor.C0=joint.base end
    end
    local token=previewGeneration
    local assetId=507766666
    local animation=Instance.new("Animation")
    animation.Name="TA_Preview_Idle"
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
            trackResult:Play(0.2,1,1)
        end)
        if started then
            previewFallback=false
            task.delay(3,function()
                if destroyed or token~=previewGeneration or previewTrack~=trackResult then return end
                if trackResult.Length > .02 and trackResult.IsPlaying then
                    previewFallback=false
                else
                    previewFallback=true
                    pcall(function() trackResult:Stop(0.1) end)
                end
            end)
            return
        end
    end
    previewFallback=true
end
local previewBodySize
local function fitAvatar()
    if not avatarRig or not previewBodySize then return end
    -- Preview camera sits on the *front* side of the rig, never behind it.
    local bodySize=previewBodySize
    local viewportSize=preview:Size()
    local aspect=math.max(.4,viewportSize.X/math.max(1,viewportSize.Y))
    local fov=math.rad(previewCamera.FieldOfView)
    local requiredHeight=bodySize.Y/(2*math.tan(fov*.5))
    local requiredWidth=bodySize.X/(2*math.tan(fov*.5)*aspect)
    local distance=math.clamp(math.max(requiredHeight,requiredWidth)*1.32,7.5,16)
    local look=Vector3.new(0,.1,0)
    previewCamera.CFrame=CFrame.lookAt(look+Vector3.new(0,0,-distance),look)
end
track(preview.Panel:GetPropertyChangedSignal("Size"),fitAvatar)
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
    model.Name="TA_PreviewRig"
    humanoid.DisplayName="telaviv_menu"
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
    previewBodySize=model:GetExtentsSize()
    fitAvatar()
    loadMessage.Visible=false
    playPreviewAnimation()
    return true
end

task.spawn(function()
    local okID,uid=pcall(function() return Players:GetUserIdFromNameAsync("Girl_power9526") end)
    if destroyed then return end
    if not okID or type(uid)~="number" then
        loadMessage.Text="Avatar indisponible"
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
local previewName=previewText("telaviv_menu",11)
local previewDistance=previewText("38 st",10)
local previewHistory={}
local previewSize=preview:Size()
local function drawPreviewSegment(obj,a,b,col,thick)
    a,b=clipLine(a,b,previewSize)
    if a then paintFrame(obj,a,b,col,thick) else obj.Visible=false end
end
local function hidePreviewSegment(obj) obj.Visible=false end

-- The camera on a ViewportFrame does not always have the correct ViewportSize.
-- Project onto the preview's own pixel rectangle, using camera basis and FOV.
local function previewProject(world)
    local size=previewSize
    if size.X<=1 or size.Y<=1 then return nil end
    local pos=previewCamera.CFrame:PointToObjectSpace(world)
    local depth=-pos.Z
    if depth<.15 then return nil end
    local pix=size.Y/(2*math.tan(math.rad(previewCamera.FieldOfView)*.5))
    return Vector2.new(size.X*.5+pos.X*pix/depth,size.Y*.5-pos.Y*pix/depth)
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

            if n=="LeftShoulder" then rotation=CFrame.Angles(.08+sway*.17,0,-.07)
            elseif n=="RightShoulder" then rotation=CFrame.Angles(.08-sway*.17,0,.07)
            elseif n=="LeftHip" then rotation=CFrame.Angles(swing*.045,0,0)
            elseif n=="RightHip" then rotation=CFrame.Angles(-swing*.045,0,0)
            elseif n=="Waist" or n=="Root" then rotation=CFrame.Angles(sway*.02,sway*.08,math.sin(t*.7)*.035)
            elseif n=="Neck" then rotation=CFrame.Angles(sway*.035,math.sin(t*.34)*.07,0) end
            joint.motor.C0=joint.base*(rotation or CFrame.new())
        end
    end
end

local function renderPreview(now)
    if not preview:IsVisible() then return end
    if not avatarRig or not avatarRig.Parent then previewOverlay.Visible=false return end
    local dim=preview:Size()
    previewSize=dim
    local hum=avatarRig:FindFirstChildOfClass("Humanoid")
    local points,joints,tl,tr,br,bl,side=poseGeometry(previewHistory,avatarRig,hum,previewProject,now,dim,true)
    previewOverlay.Visible=tl~=nil
    if not tl then return end
    if S.box then
        local c=activeESPColor("BOX")
        drawPreviewSegment(previewBox[1],tl,tr,c,S.boxThickness)
        drawPreviewSegment(previewBox[2],tr,br,c,S.boxThickness)
        drawPreviewSegment(previewBox[3],br,bl,c,S.boxThickness)
        drawPreviewSegment(previewBox[4],bl,tl,c,S.boxThickness)
    else for _,obj in ipairs(previewBox) do hidePreviewSegment(obj) end end
    local boneColor=activeESPColor("Skeleton")
    for i,line in ipairs(previewBones) do
        local pair=joints[i]
        if S.skeleton and pair then
            drawPreviewSegment(line,points[pair[1]],points[pair[2]],boneColor,S.skeletonThickness)
        else hidePreviewSegment(line) end
    end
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


-- COMBAT --------------------------------------------------------
local SilentControls=Combat:AddSection("Silent Aim","Original V10 ray hook","Left","star")
local AimControls=Combat:AddSection("Aimbot","Camera aim assist","Right","star")
SilentControls:AddToggle("Silent Aim",S.silent,function(v) S.silent=v end)
SilentControls:AddDropdown("Hit part",{"HEAD","TORSO"},S.part,function(v) S.part=v end)
SilentControls:AddToggle("Silent FOV circle",S.showFOV,function(v) S.showFOV=v end)
SilentFOVSlider=SilentControls:AddSlider("Silent FOV",{
    Min=40,Max=500,Default=S.fov,Increment=5,Suffix=" px",
    Callback=setSilentFOV,
})
SilentControls:AddSlider("Silent range",{
    Min=100,Max=1500,Default=S.range,Increment=25,Suffix=" st",
    Callback=function(v) S.range=v end,
})
AimControls:AddToggle("Aimbot",S.aimbot,function(v) S.aimbot=v end)
AimControls:AddToggle("Aimbot FOV circle",S.aimbotShowFOV,function(v) S.aimbotShowFOV=v end)
AimbotFOVSlider=AimControls:AddSlider("Aimbot FOV",{
    Min=40,Max=500,Default=S.aimbotFov,Increment=5,Suffix=" px",RadiusGuide=false,
    Callback=setAimbotFOV,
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
    if destroyed then return false end
    local value = deviceValues[name]
    if not value then return false end

    -- Keep the choice even if the remote is temporarily unavailable at join time.
    S.device = name
    saveSelectedDevice(name)

    local remotes=ReplicatedStorage:FindFirstChild("Remotes")
    local event=remotes and remotes:FindFirstChild("DeviceRemote")
    if not event or not event:IsA("RemoteEvent") then
        if not quiet then notify("Device Spoofer", "DeviceRemote introuvable") end
        return false
    end
    local ok,err=pcall(function() event:FireServer(value) end)
    if not ok then
        if not quiet then notify("Device Spoofer", "Envoi echoue: "..tostring(err):sub(1,60)) end
        return false
    end
    if not quiet then notify("Spoofed Options",name.." -> "..value,2) end
    print("[TEL-AVIV V20] DeviceRemote sent:",value)
    return true
end
Spoof:AddDropdown("Device",{"PC","Phone","Console"},S.device,selectDevice)
Spoof:AddLabel("Le choix est conserve et reenvoye apres changement de serveur.")
-- Do not force PC on startup: re-send the persisted selection (e.g. Console).
-- Wait for the remote to be present in the new server before sending it.
task.spawn(function()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        or ReplicatedStorage:WaitForChild("Remotes",20)
    if not remotes or destroyed then return end
    local event = remotes:FindFirstChild("DeviceRemote")
        or remotes:WaitForChild("DeviceRemote",20)
    if not destroyed and event and event:IsA("RemoteEvent") then
        selectDevice(S.device,true)
    end
end)

-- Cleanup + rendering ----------------------------------------------
local state={}
function state.Destroy()
    if destroyed then return end
    destroyed=true
    if CombatRuntime.AssistAim==hook then CombatRuntime.AssistAim=originalAssist end
    pcall(function() RunService:UnbindFromRenderStep("TELAVIV_V20_CAMERA_AIM") end)
    stopClassicFly()
    stopSpinbot()
    restoreNoclip(false)
    destroyAllEsp()
    stopPreviewRig()
    for _,conn in ipairs(connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(connections)
    table.clear(targetModels)
    if gui and gui.Parent then gui:Destroy() end
    if Window and Window.ScreenGui and Window.ScreenGui.Parent then
        pcall(function() Window:Destroy() end)
    end
    if env.TA_RAY_V20==state then env.TA_RAY_V20=nil end
    print("[TEL-AVIV V20] Unloaded; AssistAim, ESP, Fly, Noclip, Spinbot restored.")
end
state.Options=S
state.SelectDevice=selectDevice
state.Version="V20"
state.AutoRejoinQueued=autoRejoinQueued
state.StopClassicFly=stopClassicFly
env.TA_RAY_V20=state
track(Window.ScreenGui.Destroying,state.Destroy)
track(gui.Destroying,state.Destroy)

track(RunService.RenderStepped,function()
    if destroyed then return end
    silentRing.Visible=S.silent and S.showFOV
    aimbotRing.Visible=S.aimbot and S.aimbotShowFOV
    silentRingStroke.Color=S.fovRainbow and rainbowColor() or S.fovColor
    aimbotRingStroke.Color=S.aimbotFovRainbow and rainbowColor(.5) or S.aimbotFovColor
    local now=os.clock()
    if preview:IsVisible() then
        animateAvatar(now)
        renderPreview(now)
    end
    if S.box or S.skeleton or S.tracer or S.names or S.distances or S.espHealth then
        renderEsp(now)
    else
        hideAllEsp()
    end
end)
setSilentFOV(S.fov)
setAimbotFOV(S.aimbotFov)
Main:Select()
notify("TEL-AVIV V20","TA IMGUI "..tostring(Library.Version).." | auto-rejoin "..(autoRejoinQueued and "OK" or "indisponible"),3)
print("[TEL-AVIV V20] Ready | TA IMGUI "..tostring(Library.Version).." | Silent + Aimbot + ESP + Fly + Noclip + Spinbot + Spoof")

]==========]
local cachePath = "TA_Nexus/V20_autorun.lua"
if type(writefile) == "function" then
    if type(makefolder) == "function" then
        pcall(function()
            if type(isfolder) ~= "function" or not isfolder("TA_Nexus") then
                makefolder("TA_Nexus")
            end
        end)
    end
    local saved, saveErr = pcall(writefile, cachePath, SOURCE)
    if not saved then warn("[TEL-AVIV V20] Ecriture autorun impossible : " .. tostring(saveErr)) end
end
local f,err = loadstring(SOURCE)
assert(type(f) == "function", "TEL-AVIV V20: " .. tostring(err))
f()
