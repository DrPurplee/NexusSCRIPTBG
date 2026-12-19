--[[
    TA IMGUI | v1.0.0
    Dark lavender Roblox UI library (client-side, pure Luau)
    API: CreateWindow, AddTab, AddSection, AddLabel, AddButton,
         AddToggle, AddSlider, AddDropdown, AddKeybind, Notify.

    This is a Roblox GUI inspired by an IMGUI aesthetic, not a native
    immediate-mode renderer. No exploit-specific functions are required.
    License: MIT (see LICENSE).
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Library = { Version = "1.0.0" }
local nextWindowId = 0

local C = {
    Background = Color3.fromRGB(10, 9, 19),
    Sidebar = Color3.fromRGB(16, 14, 28),
    Card = Color3.fromRGB(26, 23, 40),
    CardBottom = Color3.fromRGB(15, 14, 27),
    Row = Color3.fromRGB(32, 29, 48),
    RowHover = Color3.fromRGB(47, 39, 67),
    Accent = Color3.fromRGB(177, 147, 255),
    AccentLight = Color3.fromRGB(227, 213, 255),
    AccentDark = Color3.fromRGB(91, 61, 157),
    Text = Color3.fromRGB(248, 247, 255),
    Subtext = Color3.fromRGB(164, 157, 184),
    Stroke = Color3.fromRGB(90, 77, 120),
    Off = Color3.fromRGB(64, 59, 84),
}

local function new(class, properties, parent)
    local object = Instance.new(class)
    for key, value in pairs(properties or {}) do
        if key ~= "Parent" then
            object[key] = value
        end
    end
    object.Parent = parent or (properties and properties.Parent)
    return object
end

local function corner(gui, radius)
    return new("UICorner", { CornerRadius = UDim.new(0, radius) }, gui)
end

local function stroke(gui, color, transparency, thickness)
    return new("UIStroke", {
        Color = color or C.Stroke,
        Transparency = transparency or 0,
        Thickness = thickness or 1,
    }, gui)
end

local function padding(gui, x, y)
    return new("UIPadding", {
        PaddingLeft = UDim.new(0, x),
        PaddingRight = UDim.new(0, x),
        PaddingTop = UDim.new(0, y),
        PaddingBottom = UDim.new(0, y),
    }, gui)
end

local function gradient(gui, topColor, bottomColor, rotation)
    return new("UIGradient", {
        Color = ColorSequence.new(topColor, bottomColor),
        Rotation = rotation or 90,
    }, gui)
end

local function label(parent, text, size, weight, color)
    return new("TextLabel", {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Font = weight or Enum.Font.Gotham,
        Text = tostring(text or ""),
        TextColor3 = color or C.Text,
        TextSize = size or 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, parent)
end

local function animate(object, duration, goals, easing)
    if not object or not object.Parent then return end
    local tween = TweenService:Create(
        object,
        TweenInfo.new(duration or 0.18, easing or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        goals
    )
    tween:Play()
    return tween
end

local function invoke(callback, ...)
    if type(callback) ~= "function" then return end
    local args = table.pack(...)
    task.spawn(function()
        local ok, err = pcall(callback, table.unpack(args, 1, args.n))
        if not ok then warn("[TA IMGUI] Callback error:", err) end
    end)
end

local function shine(gui, height)
    local reflection = new("Frame", {
        Name = "Reflection",
        Active = false,
        Size = UDim2.new(1, -2, 0, height or 19),
        Position = UDim2.fromOffset(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.94,
        BorderSizePixel = 0,
    }, gui)
    corner(reflection, 9)
    new("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.08),
            NumberSequenceKeypoint.new(1, 1),
        }),
        Rotation = 90,
    }, reflection)
    return reflection
end

local function row(parent, height, clickable)
    local r = new(clickable and "TextButton" or "Frame", {
        Name = "Control",
        Size = UDim2.new(1, 0, 0, height or 42),
        BackgroundColor3 = C.Row,
        BackgroundTransparency = 0.19,
        BorderSizePixel = 0,
        AutoButtonColor = clickable and false or nil,
        Text = clickable and "" or nil,
    }, parent)
    corner(r, 10)
    stroke(r, C.Stroke, 0.72)
    return r
end

local function decorateHover(window, control, outline, normalColor)
    window:_connect(control.MouseEnter, function()
        animate(control, 0.16, { BackgroundColor3 = C.RowHover })
        if outline then animate(outline, 0.16, { Transparency = 0.32, Color = C.AccentDark }) end
    end)
    window:_connect(control.MouseLeave, function()
        animate(control, 0.16, { BackgroundColor3 = normalColor or C.Row })
        if outline then animate(outline, 0.16, { Transparency = 0.72, Color = C.Stroke }) end
    end)
end

local function asKey(value)
    if typeof(value) == "EnumItem" and value.EnumType == Enum.KeyCode then
        return value
    end
    if type(value) == "string" and Enum.KeyCode[value] then
        return Enum.KeyCode[value]
    end
    return Enum.KeyCode.Unknown
end

function Library:CreateWindow(options)
    local player = Players.LocalPlayer
    assert(player, "TA IMGUI doit etre utilisee depuis un LocalScript (cote client).")

    local cfg = type(options) == "table" and options or { Title = options }
    local windowTitle = tostring(cfg.Title or "TA IMGUI")
    local subtitle = tostring(cfg.Subtitle or "ROBLOX UI LIBRARY")
    local toggleKey = asKey(cfg.ToggleKey or Enum.KeyCode.RightShift)

    nextWindowId = nextWindowId + 1
    local screen = new("ScreenGui", {
        Name = "TA_IMGUI_" .. nextWindowId,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 120,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, player:WaitForChild("PlayerGui"))

    local root = new("Frame", {
        Name = "Root",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(780, 500),
        BackgroundTransparency = 1,
    }, screen)
    local rootScale = new("UIScale", { Scale = 1 }, root)

    local glow = new("Frame", {
        Name = "AmbientGlow",
        Position = UDim2.fromOffset(-8, -8),
        Size = UDim2.new(1, 16, 1, 16),
        BackgroundColor3 = C.AccentDark,
        BackgroundTransparency = 0.87,
        BorderSizePixel = 0,
    }, root)
    corner(glow, 23)
    stroke(glow, C.Accent, 0.79, 3)

    local main = new("Frame", {
        Name = "Main",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = C.Background,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, root)
    corner(main, 17)
    stroke(main, C.AccentDark, 0.18, 1.2)
    gradient(main, Color3.fromRGB(19, 16, 32), C.Background)

    -- Satin-like highlight on the top edge (doesn't intercept input).
    local topLight = new("Frame", {
        Name = "TopHighlight",
        Active = false,
        Size = UDim2.new(1, 0, 0, 3),
        BackgroundColor3 = C.AccentLight,
        BackgroundTransparency = 0.70,
        BorderSizePixel = 0,
    }, main)
    new("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.18, 0.35),
            NumberSequenceKeypoint.new(0.72, 0.52),
            NumberSequenceKeypoint.new(1, 1),
        }),
    }, topLight)

    local sidebar = new("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, 210, 1, 0),
        BackgroundColor3 = C.Sidebar,
        BorderSizePixel = 0,
    }, main)
    gradient(sidebar, Color3.fromRGB(24, 19, 39), Color3.fromRGB(11, 10, 22))
    new("Frame", {
        Position = UDim2.new(1, -1, 0, 0),
        Size = UDim2.new(0, 1, 1, 0),
        BackgroundColor3 = C.AccentDark,
        BackgroundTransparency = 0.68,
        BorderSizePixel = 0,
    }, sidebar)

    local brand = new("Frame", {
        Name = "Brand",
        Size = UDim2.fromOffset(184, 71),
        Position = UDim2.fromOffset(14, 13),
        BackgroundTransparency = 1,
    }, sidebar)

    local logoValue = cfg.LogoAssetId
    local logoId = nil
    if type(logoValue) == "number" and logoValue > 0 then
        logoId = "rbxassetid://" .. tostring(math.floor(logoValue))
    elseif type(logoValue) == "string" and logoValue ~= "" then
        logoId = string.find(logoValue, "rbxassetid://", 1, true) and logoValue
            or (tonumber(logoValue) and ("rbxassetid://" .. logoValue) or nil)
    end

    if logoId then
        new("ImageLabel", {
            Name = "TALogo",
            Position = UDim2.fromOffset(1, 6),
            Size = UDim2.fromOffset(66, 54),
            BackgroundTransparency = 1,
            Image = logoId,
            ScaleType = Enum.ScaleType.Fit,
        }, brand)
    else
        local logoText = label(brand, "TA", 42, Enum.Font.GothamBlack, C.AccentLight)
        logoText.Name = "TALogoFallback"
        logoText.Position = UDim2.fromOffset(1, 4)
        logoText.Size = UDim2.fromOffset(75, 58)
        new("UIGradient", {
            Color = ColorSequence.new(C.AccentLight, C.Accent),
            Rotation = 88,
        }, logoText)
    end

    local brandName = label(brand, "TA IMGUI", 17, Enum.Font.GothamBold)
    brandName.Position = UDim2.fromOffset(76, 15)
    brandName.Size = UDim2.fromOffset(108, 24)
    local brandSub = label(brand, "UI LIBRARY", 10, Enum.Font.GothamMedium, C.Accent)
    brandSub.Position = UDim2.fromOffset(77, 41)
    brandSub.Size = UDim2.fromOffset(106, 20)
    brandSub.TextTransparency = 0.06

    local sideTitle = label(sidebar, "NAVIGATION", 10, Enum.Font.GothamBold, C.Subtext)
    sideTitle.Position = UDim2.fromOffset(20, 100)
    sideTitle.Size = UDim2.fromOffset(164, 21)

    local sideList = new("ScrollingFrame", {
        Name = "TabList",
        Position = UDim2.fromOffset(14, 127),
        Size = UDim2.new(1, -28, 1, -227),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollBarImageColor3 = C.AccentDark,
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, sidebar)
    new("UIListLayout", {
        Padding = UDim.new(0, 9),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, sideList)

    local userCard = new("Frame", {
        Name = "Footer",
        Position = UDim2.new(0, 13, 1, -80),
        Size = UDim2.new(1, -26, 0, 63),
        BackgroundColor3 = C.Card,
        BorderSizePixel = 0,
    }, sidebar)
    corner(userCard, 13)
    stroke(userCard, C.AccentDark, 0.3)
    gradient(userCard, Color3.fromRGB(42, 33, 70), Color3.fromRGB(22, 18, 34))
    shine(userCard, 25)
    local userBadge = new("Frame", {
        Size = UDim2.fromOffset(41, 41),
        Position = UDim2.fromOffset(10, 10),
        BackgroundColor3 = C.AccentDark,
        BackgroundTransparency = 0.4,
        BorderSizePixel = 0,
    }, userCard)
    corner(userBadge, 10)
    stroke(userBadge, C.Accent, 0.55)
    local userIcon = label(userBadge, "TA", 20, Enum.Font.GothamBlack, C.AccentLight)
    userIcon.Size = UDim2.fromScale(1, 1)
    userIcon.TextXAlignment = Enum.TextXAlignment.Center
    local userName = label(userCard, "TA UI Library", 13, Enum.Font.GothamBold)
    userName.Position = UDim2.fromOffset(60, 11)
    userName.Size = UDim2.new(1, -66, 0, 22)
    local userSub = label(userCard, "●  Ready to build", 10, Enum.Font.Gotham, C.Accent)
    userSub.Position = UDim2.fromOffset(60, 33)
    userSub.Size = UDim2.new(1, -67, 0, 17)

    local header = new("Frame", {
        Name = "Header",
        Position = UDim2.fromOffset(228, 15),
        Size = UDim2.new(1, -244, 0, 76),
        BackgroundTransparency = 1,
        Active = true,
    }, main)
    local headline = label(header, windowTitle, 21, Enum.Font.GothamBold)
    headline.Position = UDim2.fromOffset(0, 5)
    headline.Size = UDim2.new(1, -112, 0, 29)
    local description = label(header, subtitle, 11, Enum.Font.Gotham, C.Subtext)
    description.Position = UDim2.fromOffset(1, 37)
    description.Size = UDim2.new(1, -10, 0, 24)

    local minimize = new("TextButton", {
        Name = "Minimize",
        Position = UDim2.new(1, -78, 0, 8),
        Size = UDim2.fromOffset(32, 30),
        BackgroundColor3 = C.Row,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "−",
        TextSize = 21,
        Font = Enum.Font.GothamMedium,
        TextColor3 = C.Subtext,
    }, header)
    corner(minimize, 9)
    stroke(minimize, C.Stroke, 0.6)

    local close = new("TextButton", {
        Name = "Close",
        Position = UDim2.new(1, -36, 0, 8),
        Size = UDim2.fromOffset(32, 30),
        BackgroundColor3 = C.Row,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "×",
        TextSize = 22,
        Font = Enum.Font.Gotham,
        TextColor3 = C.AccentLight,
    }, header)
    corner(close, 9)
    stroke(close, C.Stroke, 0.6)

    local pages = new("Frame", {
        Name = "Pages",
        Position = UDim2.fromOffset(228, 97),
        Size = UDim2.new(1, -244, 1, -113),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, main)

    local notices = new("Frame", {
        Name = "Notifications",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -18, 1, -16),
        Size = UDim2.fromOffset(306, 340),
        BackgroundTransparency = 1,
    }, screen)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        VerticalAlignment = Enum.VerticalAlignment.Bottom,
        Padding = UDim.new(0, 9),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, notices)

    local window = {
        ScreenGui = screen,
        _root = root,
        _rootScale = rootScale,
        _connections = {},
        _tabs = {},
        _keybinds = {},
        _capturing = nil,
        _selected = nil,
        _destroyed = false,
        _visible = true,
        ToggleKey = toggleKey,
    }

    function window:_connect(signal, callback)
        local connection = signal:Connect(callback)
        table.insert(self._connections, connection)
        return connection
    end

    local targetScale = 1
    local function recalculateScale()
        if window._destroyed then return end
        local camera = workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        targetScale = math.clamp(math.min((viewport.X - 30) / 780, (viewport.Y - 38) / 500), 0.50, 1)
        if window._visible then rootScale.Scale = targetScale end
    end
    recalculateScale()
    if workspace.CurrentCamera then
        window:_connect(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), recalculateScale)
    end

    function window:Show()
        if self._destroyed then return end
        self._visible = true
        root.Visible = true
        rootScale.Scale = targetScale * 0.94
        animate(rootScale, 0.22, { Scale = targetScale }, Enum.EasingStyle.Back)
    end

    function window:Hide()
        if self._destroyed then return end
        self._visible = false
        animate(rootScale, 0.15, { Scale = targetScale * 0.94 })
        task.delay(0.16, function()
            if not self._destroyed and not self._visible then root.Visible = false end
        end)
    end

    function window:Toggle()
        if self._visible then self:Hide() else self:Show() end
    end

    function window:Destroy()
        if self._destroyed then return end
        self._destroyed = true
        for _, connection in ipairs(self._connections) do
            connection:Disconnect()
        end
        table.clear(self._connections)
        screen:Destroy()
        if Library._lastWindow == self then Library._lastWindow = nil end
    end

    window:_connect(close.Activated, function() window:Hide() end)
    window:_connect(minimize.Activated, function() window:Hide() end)
    decorateHover(window, minimize, nil)
    decorateHover(window, close, nil)

    -- Drag the complete window using the top header (mouse or touch).
    local dragging = false
    local dragStart
    local dragPosition
    local dragInput
    window:_connect(header.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            dragPosition = root.Position
            dragInput = input
        end
    end)
    window:_connect(UserInputService.InputChanged, function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or (input.UserInputType == Enum.UserInputType.Touch and input == dragInput) then
            local difference = input.Position - dragStart
            root.Position = UDim2.new(
                dragPosition.X.Scale, dragPosition.X.Offset + difference.X,
                dragPosition.Y.Scale, dragPosition.Y.Offset + difference.Y
            )
        end
    end)
    window:_connect(UserInputService.InputEnded, function(input)
        if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
            dragInput = nil
        end
    end)

    function window:Notify(data, message, duration)
        if self._destroyed then return end
        local opts
        if type(data) == "table" then
            opts = data
        else
            opts = { Title = tostring(data or "Notification"), Content = tostring(message or ""), Duration = duration }
        end
        local time = math.clamp(tonumber(opts.Duration) or 3.5, 0.7, 30)
        local notification = new("Frame", {
            Name = "Toast",
            Size = UDim2.new(1, 0, 0, 75),
            BackgroundColor3 = C.Card,
            BorderSizePixel = 0,
        }, notices)
        corner(notification, 12)
        stroke(notification, C.Accent, 0.38)
        gradient(notification, Color3.fromRGB(42, 32, 70), C.CardBottom)
        local toastScale = new("UIScale", { Scale = 0.9 }, notification)
        local accentBar = new("Frame", {
            Size = UDim2.fromOffset(3, 43),
            Position = UDim2.fromOffset(10, 15),
            BackgroundColor3 = C.Accent,
            BorderSizePixel = 0,
        }, notification)
        corner(accentBar, 3)
        local title = label(notification, opts.Title or "TA IMGUI", 14, Enum.Font.GothamBold)
        title.Position = UDim2.fromOffset(23, 12)
        title.Size = UDim2.new(1, -36, 0, 23)
        local content = label(notification, opts.Content or "", 12, Enum.Font.Gotham, C.Subtext)
        content.Position = UDim2.fromOffset(23, 35)
        content.Size = UDim2.new(1, -36, 0, 29)
        content.TextWrapped = true
        new("Frame", {
            Name = "TimerTrack",
            Position = UDim2.new(0, 12, 1, -4),
            Size = UDim2.new(1, -24, 0, 2),
            BackgroundColor3 = C.Accent,
            BorderSizePixel = 0,
        }, notification)
        animate(toastScale, 0.23, { Scale = 1 }, Enum.EasingStyle.Back)
        task.delay(time, function()
            if self._destroyed or not notification.Parent then return end
            animate(toastScale, 0.23, { Scale = 0.90 })
            animate(notification, 0.23, { BackgroundTransparency = 1 })
            animate(title, 0.23, { TextTransparency = 1 })
            animate(content, 0.23, { TextTransparency = 1 })
            task.delay(0.24, function()
                if notification.Parent then notification:Destroy() end
            end)
        end)
        return notification
    end

    local function selectTab(tabData)
        window._selected = tabData
        for _, data in ipairs(window._tabs) do
            local current = data == tabData
            data.Page.Visible = current
            animate(data.Button, 0.20, {
                BackgroundColor3 = current and C.AccentDark or C.Row,
                BackgroundTransparency = current and 0.08 or 0.40,
            })
            animate(data.Name, 0.20, { TextColor3 = current and C.Text or C.Subtext })
            animate(data.Outline, 0.20, {
                Color = current and C.Accent or C.Stroke,
                Transparency = current and 0.17 or 0.80,
            })
            data.Indicator.Visible = current
        end
        headline.Text = tabData.NameText
        description.Text = tabData.Description
    end

    local function makeSection(tabData, sectionTitle, sectionDescription, column)
        local parent = column == "Right" and tabData.Right or tabData.Left
        local card = new("Frame", {
            Name = "Section",
            Size = UDim2.new(1, -5, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = C.Card,
            BorderSizePixel = 0,
        }, parent)
        corner(card, 14)
        stroke(card, C.Stroke, 0.55)
        gradient(card, Color3.fromRGB(36, 29, 55), C.CardBottom)
        padding(card, 12, 12)
        new("UIListLayout", {
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 8),
        }, card)

        local sectionHead = new("Frame", {
            Name = "Header",
            Size = UDim2.new(1, 0, 0, 46),
            BackgroundTransparency = 1,
        }, card)
        shine(sectionHead, 18)
        local heading = label(sectionHead, sectionTitle or "Controls", 14, Enum.Font.GothamBold)
        heading.Position = UDim2.fromOffset(2, 0)
        heading.Size = UDim2.new(1, -4, 0, 23)
        local help = label(sectionHead, sectionDescription or "", 10, Enum.Font.Gotham, C.Subtext)
        help.Position = UDim2.fromOffset(2, 23)
        help.Size = UDim2.new(1, -4, 0, 19)
        new("Frame", {
            Size = UDim2.new(1, 0, 0, 1),
            BackgroundColor3 = C.Stroke,
            BackgroundTransparency = 0.72,
            BorderSizePixel = 0,
        }, card)

        local section = { _container = card }

        function section:AddLabel(text)
            local element = label(card, text or "", 12, Enum.Font.Gotham, C.Subtext)
            element.Size = UDim2.new(1, 0, 0, 25)
            element.TextWrapped = true
            return {
                SetText = function(_, value) element.Text = tostring(value) end,
                Object = element,
            }
        end

        function section:AddButton(text, callback)
            local button = row(card, 41, true)
            local outline = button:FindFirstChildOfClass("UIStroke")
            shine(button, 17)
            local title = label(button, text or "Button", 12, Enum.Font.GothamMedium)
            title.Position = UDim2.fromOffset(12, 0)
            title.Size = UDim2.new(1, -42, 1, 0)
            local arrow = label(button, "›", 24, Enum.Font.Gotham, C.AccentLight)
            arrow.TextXAlignment = Enum.TextXAlignment.Center
            arrow.Position = UDim2.new(1, -29, 0, 0)
            arrow.Size = UDim2.fromOffset(23, 41)
            decorateHover(window, button, outline)
            window:_connect(button.Activated, function()
                animate(button, 0.08, { BackgroundColor3 = C.AccentDark })
                task.delay(0.09, function()
                    if button.Parent then animate(button, 0.18, { BackgroundColor3 = C.Row }) end
                end)
                invoke(callback)
            end)
            return {
                SetText = function(_, value) title.Text = tostring(value) end,
                Object = button,
            }
        end

        function section:AddToggle(text, default, callback)
            if type(default) == "function" then callback, default = default, false end
            local enabled = default == true
            local button = row(card, 43, true)
            decorateHover(window, button, button:FindFirstChildOfClass("UIStroke"))
            local title = label(button, text or "Toggle", 12, Enum.Font.GothamMedium)
            title.Position = UDim2.fromOffset(12, 0)
            title.Size = UDim2.new(1, -72, 1, 0)
            local capsule = new("Frame", {
                Position = UDim2.new(1, -54, 0.5, -12),
                Size = UDim2.fromOffset(42, 24),
                BackgroundColor3 = enabled and C.Accent or C.Off,
                BorderSizePixel = 0,
            }, button)
            corner(capsule, 12)
            stroke(capsule, C.AccentLight, 0.75)
            local thumb = new("Frame", {
                Size = UDim2.fromOffset(18, 18),
                Position = UDim2.fromOffset(enabled and 21 or 3, 3),
                BackgroundColor3 = C.Text,
                BorderSizePixel = 0,
            }, capsule)
            corner(thumb, 9)
            local function set(value, silent)
                local nextValue = value == true
                if enabled == nextValue then return end
                enabled = nextValue
                animate(capsule, 0.20, { BackgroundColor3 = enabled and C.Accent or C.Off })
                animate(thumb, 0.20, { Position = UDim2.fromOffset(enabled and 21 or 3, 3) }, Enum.EasingStyle.Back)
                if not silent then invoke(callback, enabled) end
            end
            window:_connect(button.Activated, function() set(not enabled) end)
            return {
                Get = function() return enabled end,
                Set = function(_, value, silent) set(value, silent) end,
                Object = button,
            }
        end

        function section:AddSlider(text, min, max, default, callback, increment)
            local spec
            if type(min) == "table" then
                spec = min
            else
                spec = { Min = min, Max = max, Default = default, Callback = callback, Increment = increment }
            end
            local minimum = tonumber(spec.Min) or 0
            local maximum = tonumber(spec.Max) or 100
            if maximum <= minimum then maximum = minimum + 1 end
            local step = math.max(tonumber(spec.Increment) or 1, 0.001)
            local onChange = spec.Callback
            local suffix = tostring(spec.Suffix or "")
            local value = minimum
            local slider = row(card, 70, false)
            local title = label(slider, text or "Slider", 12, Enum.Font.GothamMedium)
            title.Position = UDim2.fromOffset(12, 8)
            title.Size = UDim2.new(1, -92, 0, 24)
            local number = label(slider, "", 12, Enum.Font.GothamBold, C.AccentLight)
            number.TextXAlignment = Enum.TextXAlignment.Right
            number.Position = UDim2.new(1, -90, 0, 8)
            number.Size = UDim2.fromOffset(78, 24)
            local trackGlow = new("Frame", {
                Position = UDim2.new(0, 14, 0, 46),
                Size = UDim2.new(1, -28, 0, 10),
                BackgroundColor3 = C.AccentDark,
                BackgroundTransparency = 0.76,
                BorderSizePixel = 0,
            }, slider)
            corner(trackGlow, 6)
            local track = new("Frame", {
                Position = UDim2.new(0, 14, 0, 48),
                Size = UDim2.new(1, -28, 0, 6),
                BackgroundColor3 = C.Off,
                BorderSizePixel = 0,
            }, slider)
            corner(track, 4)
            local fill = new("Frame", {
                Size = UDim2.fromScale(0, 1),
                BackgroundColor3 = C.Accent,
                BorderSizePixel = 0,
            }, track)
            corner(fill, 4)
            gradient(fill, C.AccentDark, C.AccentLight, 0)
            local handle = new("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0, 0.5),
                Size = UDim2.fromOffset(15, 15),
                BackgroundColor3 = C.AccentLight,
                BorderSizePixel = 0,
            }, track)
            corner(handle, 8)
            stroke(handle, C.Accent, 0.03, 1.2)
            local hitbox = new("TextButton", {
                Position = UDim2.new(0, 4, 0, 35),
                Size = UDim2.new(1, -8, 0, 30),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Text = "",
                AutoButtonColor = false,
            }, slider)
            local draggingSlider = false
            local touchInput = nil
            local function set(raw, silent)
                local clamped = math.clamp(tonumber(raw) or minimum, minimum, maximum)
                local snapped = minimum + math.floor((clamped - minimum) / step + 0.5) * step
                local nextValue = math.clamp(snapped, minimum, maximum)
                local changed = math.abs(nextValue - value) > 0.00001
                value = nextValue
                local ratio = (value - minimum) / (maximum - minimum)
                fill.Size = UDim2.fromScale(ratio, 1)
                handle.Position = UDim2.fromScale(ratio, 0.5)
                number.Text = string.format("%g%s", value, suffix)
                if changed and not silent then invoke(onChange, value) end
            end
            set(spec.Default ~= nil and spec.Default or minimum, true)
            local function fromX(x)
                local width = math.max(track.AbsoluteSize.X, 1)
                local alpha = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
                set(minimum + (maximum - minimum) * alpha)
            end
            window:_connect(hitbox.InputBegan, function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1
                    or input.UserInputType == Enum.UserInputType.Touch then
                    draggingSlider = true
                    touchInput = input.UserInputType == Enum.UserInputType.Touch and input or nil
                    fromX(input.Position.X)
                    animate(trackGlow, 0.12, { BackgroundTransparency = 0.39 })
                end
            end)
            window:_connect(UserInputService.InputChanged, function(input)
                if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement
                    or (input.UserInputType == Enum.UserInputType.Touch and input == touchInput)) then
                    fromX(input.Position.X)
                end
            end)
            window:_connect(UserInputService.InputEnded, function(input)
                if input.UserInputType == Enum.UserInputType.MouseButton1
                    or (touchInput ~= nil and input == touchInput) then
                    draggingSlider = false
                    touchInput = nil
                    animate(trackGlow, 0.18, { BackgroundTransparency = 0.76 })
                end
            end)
            return {
                Set = function(_, raw, silent) set(raw, silent) end,
                Get = function() return value end,
                Object = slider,
            }
        end

        function section:AddDropdown(text, options, default, callback)
            if type(default) == "function" then callback, default = default, nil end
            local choices = type(options) == "table" and options or {}
            local current = default ~= nil and tostring(default) or tostring(choices[1] or "None")
            local isOpen = false
            local wrapper = new("Frame", {
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = C.Row,
                BackgroundTransparency = 0.19,
                BorderSizePixel = 0,
            }, card)
            corner(wrapper, 10)
            stroke(wrapper, C.Stroke, 0.72)
            padding(wrapper, 6, 5)
            new("UIListLayout", {
                Padding = UDim.new(0, 4),
                SortOrder = Enum.SortOrder.LayoutOrder,
            }, wrapper)
            local trigger = new("TextButton", {
                Name = "DropdownTrigger",
                Size = UDim2.new(1, 0, 0, 36),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
            }, wrapper)
            local title = label(trigger, text or "Dropdown", 12, Enum.Font.GothamMedium)
            title.Position = UDim2.fromOffset(6, 0)
            title.Size = UDim2.new(1, -110, 1, 0)
            local currentLabel = label(trigger, current, 11, Enum.Font.GothamMedium, C.AccentLight)
            currentLabel.TextXAlignment = Enum.TextXAlignment.Right
            currentLabel.Position = UDim2.new(1, -114, 0, 0)
            currentLabel.Size = UDim2.fromOffset(88, 36)
            local caret = label(trigger, "⌄", 22, Enum.Font.Gotham, C.Accent)
            caret.TextXAlignment = Enum.TextXAlignment.Center
            caret.Position = UDim2.new(1, -25, 0, 1)
            caret.Size = UDim2.fromOffset(20, 32)
            local optionBox = new("Frame", {
                Name = "Options",
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Visible = false,
            }, wrapper)
            new("UIListLayout", {
                Padding = UDim.new(0, 4),
                SortOrder = Enum.SortOrder.LayoutOrder,
            }, optionBox)
            local function open(state)
                isOpen = state == true
                optionBox.Visible = isOpen
                caret.Text = isOpen and "⌃" or "⌄"
                animate(caret, 0.15, { TextColor3 = isOpen and C.AccentLight or C.Accent })
            end
            local function set(value, silent)
                current = tostring(value)
                currentLabel.Text = current
                open(false)
                if not silent then invoke(callback, current) end
            end
            for _, item in ipairs(choices) do
                local optionValue = tostring(item)
                local option = new("TextButton", {
                    Name = "Option",
                    Size = UDim2.new(1, 0, 0, 30),
                    BackgroundColor3 = C.CardBottom,
                    BackgroundTransparency = 0.12,
                    BorderSizePixel = 0,
                    AutoButtonColor = false,
                    Text = optionValue,
                    TextColor3 = C.Text,
                    TextSize = 11,
                    Font = Enum.Font.Gotham,
                }, optionBox)
                corner(option, 7)
                window:_connect(option.Activated, function() set(optionValue) end)
                decorateHover(window, option, nil, C.CardBottom)
            end
            window:_connect(trigger.Activated, function() open(not isOpen) end)
            return {
                Get = function() return current end,
                Set = function(_, value, silent) set(value, silent) end,
                Open = function(_, state) open(state) end,
                Object = wrapper,
            }
        end

        function section:AddKeybind(text, defaultKey, callback, onChanged)
            if type(defaultKey) == "function" then callback, defaultKey = defaultKey, Enum.KeyCode.Unknown end
            local key = asKey(defaultKey or Enum.KeyCode.Unknown)
            local button = row(card, 43, true)
            decorateHover(window, button, button:FindFirstChildOfClass("UIStroke"))
            local title = label(button, text or "Keybind", 12, Enum.Font.GothamMedium)
            title.Position = UDim2.fromOffset(12, 0)
            title.Size = UDim2.new(1, -113, 1, 0)
            local keyPill = new("Frame", {
                Size = UDim2.fromOffset(89, 27),
                Position = UDim2.new(1, -99, 0.5, -13),
                BackgroundColor3 = C.CardBottom,
                BorderSizePixel = 0,
            }, button)
            corner(keyPill, 8)
            stroke(keyPill, C.AccentDark, 0.58)
            local keyName = label(keyPill, key == Enum.KeyCode.Unknown and "None" or key.Name, 10, Enum.Font.GothamMedium, C.AccentLight)
            keyName.Size = UDim2.fromScale(1, 1)
            keyName.TextXAlignment = Enum.TextXAlignment.Center
            local binding = {
                Key = key,
                Pressed = callback,
                Changed = onChanged,
                Label = keyName,
            }
            table.insert(window._keybinds, binding)
            local function set(value, silent)
                binding.Key = asKey(value)
                keyName.Text = binding.Key == Enum.KeyCode.Unknown and "None" or binding.Key.Name
                if not silent then invoke(onChanged, binding.Key) end
            end
            window:_connect(button.Activated, function()
                window._capturing = binding
                keyName.Text = "Press a key"
            end)
            return {
                Set = function(_, value, silent) set(value, silent) end,
                Get = function() return binding.Key end,
                Object = button,
            }
        end

        return section
    end

    function window:AddTab(name, descriptionText)
        assert(not self._destroyed, "This window has been destroyed")
        local tabName = tostring(name or "Main")
        local nav = new("TextButton", {
            Name = "Tab",
            Size = UDim2.new(1, -3, 0, 45),
            BackgroundColor3 = C.Row,
            BackgroundTransparency = 0.40,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
        }, sideList)
        corner(nav, 11)
        local navStroke = stroke(nav, C.Stroke, 0.8)
        local indicator = new("Frame", {
            Position = UDim2.fromOffset(2, 11),
            Size = UDim2.fromOffset(3, 22),
            BackgroundColor3 = C.AccentLight,
            BorderSizePixel = 0,
            Visible = false,
        }, nav)
        corner(indicator, 2)
        local glyph = label(nav, "◇", 22, Enum.Font.GothamBold, C.AccentLight)
        glyph.Position = UDim2.fromOffset(13, 3)
        glyph.Size = UDim2.fromOffset(25, 38)
        glyph.TextXAlignment = Enum.TextXAlignment.Center
        local tabTitle = label(nav, tabName, 13, Enum.Font.GothamMedium, C.Subtext)
        tabTitle.Position = UDim2.fromOffset(48, 0)
        tabTitle.Size = UDim2.new(1, -74, 1, 0)
        local chevron = label(nav, "›", 22, Enum.Font.Gotham, C.Subtext)
        chevron.Position = UDim2.new(1, -24, 0, 1)
        chevron.Size = UDim2.fromOffset(16, 40)
        chevron.TextXAlignment = Enum.TextXAlignment.Center

        local page = new("Frame", {
            Name = tabName .. "Page",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Visible = false,
        }, pages)
        local function column(offset, width)
            local scroller = new("ScrollingFrame", {
                Position = UDim2.new(offset, 0, 0, 0),
                Size = UDim2.new(width, -7, 1, 0),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 2,
                ScrollBarImageColor3 = C.AccentDark,
                CanvasSize = UDim2.fromOffset(0, 0),
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                ScrollingDirection = Enum.ScrollingDirection.Y,
            }, page)
            new("UIListLayout", {
                Padding = UDim.new(0, 11),
                SortOrder = Enum.SortOrder.LayoutOrder,
            }, scroller)
            return scroller
        end
        local left = column(0, 0.5)
        local right = column(0.5, 0.5)
        local data = {
            Button = nav,
            Name = tabTitle,
            Outline = navStroke,
            Indicator = indicator,
            NameText = tabName,
            Description = descriptionText or ("TA IMGUI  /  " .. string.upper(tabName)),
            Left = left,
            Right = right,
            Page = page,
        }
        table.insert(self._tabs, data)
        local tab = {}
        local defaultSection

        function tab:AddSection(sectionTitle, sectionDescription, sectionColumn)
            if sectionColumn == nil and (sectionDescription == "Left" or sectionDescription == "Right") then
                sectionColumn = sectionDescription
                sectionDescription = ""
            end
            return makeSection(data, sectionTitle, sectionDescription, sectionColumn)
        end

        local function fallbackSection()
            if not defaultSection then
                defaultSection = tab:AddSection("Controls", "Your actions and settings", "Left")
            end
            return defaultSection
        end

        for _, method in ipairs({ "AddLabel", "AddButton", "AddToggle", "AddSlider", "AddDropdown", "AddKeybind" }) do
            local methodName = method
            tab[methodName] = function(_, ...)
                return fallbackSection()[methodName](fallbackSection(), ...)
            end
        end

        function tab:Select()
            selectTab(data)
        end

        window:_connect(nav.Activated, function() selectTab(data) end)
        if not self._selected then selectTab(data) end
        return tab
    end

    window:_connect(UserInputService.InputBegan, function(input, processed)
        if window._destroyed or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if window._capturing then
            local binding = window._capturing
            window._capturing = nil
            if input.KeyCode == Enum.KeyCode.Escape then
                binding.Label.Text = binding.Key == Enum.KeyCode.Unknown and "None" or binding.Key.Name
            else
                binding.Key = input.KeyCode == Enum.KeyCode.Backspace and Enum.KeyCode.Unknown or input.KeyCode
                binding.Label.Text = binding.Key == Enum.KeyCode.Unknown and "None" or binding.Key.Name
                invoke(binding.Changed, binding.Key)
            end
            return
        end
        if processed or UserInputService:GetFocusedTextBox() then return end
        if input.KeyCode == window.ToggleKey then
            window:Toggle()
            return
        end
        for _, binding in ipairs(window._keybinds) do
            if binding.Key ~= Enum.KeyCode.Unknown and binding.Key == input.KeyCode then
                invoke(binding.Pressed)
            end
        end
    end)

    Library._lastWindow = window
    window:Show()
    return window
end

function Library:Notify(data, message, duration)
    if self._lastWindow then
        return self._lastWindow:Notify(data, message, duration)
    end
    warn("[TA IMGUI] Create a window before calling Library:Notify")
end

return Library
