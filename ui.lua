--[[
    ObsidianUI — Minimal, Elegant, Rayfield-Inspired Roblox UI Library
    Theme: Midnight Obsidian (Deep Matte Dark + Subtle Borders + Cool Cyan Accent)
    100% Executor & Roblox Studio Compatible (pure Lua/Luau, no type annotations)
    Includes: Collapsible Sections, Modal Pop-up Dropdown, Floating FPS/Ping Pill, ProfileCard, Notifications
]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Stats = game:GetService("Stats")
local MarketplaceService = game:GetService("MarketplaceService")

local ObsidianUI = {}
ObsidianUI.__index = ObsidianUI

--// Theme: Midnight Obsidian
local Theme = {
    Background = Color3.fromRGB(13, 15, 20),
    Surface = Color3.fromRGB(18, 21, 28),
    Topbar = Color3.fromRGB(16, 19, 25),
    Card = Color3.fromRGB(23, 27, 36),
    CardHover = Color3.fromRGB(29, 35, 47),
    CardActive = Color3.fromRGB(19, 23, 31),
    Border = Color3.fromRGB(45, 53, 70),
    Divider = Color3.fromRGB(34, 40, 54),

    Accent = Color3.fromRGB(56, 189, 248),
    AccentSecondary = Color3.fromRGB(99, 102, 241),
    AccentSoft = Color3.fromRGB(20, 38, 52),

    TextPrimary = Color3.fromRGB(241, 245, 249),
    TextSecondary = Color3.fromRGB(148, 163, 184),
    TextMuted = Color3.fromRGB(100, 116, 139),

    Success = Color3.fromRGB(52, 211, 153),
    Warning = Color3.fromRGB(251, 191, 36),
    Danger = Color3.fromRGB(248, 113, 113),
}

local TWEEN_PRESS = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_FAST = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_SMOOTH = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local TWEEN_SPRING = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

--// Internal Helpers (Optimized for low-end devices)
local activeTweens = setmetatable({}, { __mode = "k" })

local function tween(instance, info, props)
    local prev = activeTweens[instance]
    if prev then
        prev:Cancel()
    end
    local t = TweenService:Create(instance, info, props)
    activeTweens[instance] = t
    t:Play()
    return t
end

local function create(className, props, children)
    local inst = Instance.new(className)
    local targetParent = nil
    for key, value in pairs(props) do
        if key == "Parent" then
            targetParent = value
        else
            inst[key] = value
        end
    end
    if children then
        for _, child in ipairs(children) do
            child.Parent = inst
        end
    end
    if targetParent then
        inst.Parent = targetParent
    end
    return inst
end

local function addCorner(parent, radius)
    return create("UICorner", {
        CornerRadius = UDim.new(0, radius),
        Parent = parent,
    })
end

local function addStroke(parent, color, transparency, thickness)
    return create("UIStroke", {
        Color = color or Theme.Border,
        Transparency = transparency or 0.45,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
end

local function addPadding(parent, top, right, bottom, left)
    return create("UIPadding", {
        PaddingTop = UDim.new(0, top),
        PaddingRight = UDim.new(0, right or top),
        PaddingBottom = UDim.new(0, bottom or top),
        PaddingLeft = UDim.new(0, left or right or top),
        Parent = parent,
    })
end

local function getGuiParent()
    -- 1. Executor hidden UI container (gethui)
    if typeof(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and hui then
            return hui
        end
    end

    -- 2. CoreGui (works in most executors)
    local ok, coreGui = pcall(function()
        local cg = game:GetService("CoreGui")
        local probe = Instance.new("Folder")
        probe.Parent = cg
        probe:Destroy()
        return cg
    end)
    if ok and coreGui then
        return coreGui
    end

    -- 3. PlayerGui fallback (Roblox Studio / local)
    local player = Players.LocalPlayer
    if not player then
        Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
        player = Players.LocalPlayer
    end
    return player:WaitForChild("PlayerGui")
end

--// Shared Notification Container
local function getOrCreateNotifyHolder(screenGui)
    local existing = screenGui:FindFirstChild("Notifications")
    if existing and existing:IsA("Frame") then
        return existing
    end

    local holder = create("Frame", {
        Name = "Notifications",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -20, 1, -20),
        Size = UDim2.new(0, 300, 1, -40),
        ZIndex = 50,
        Parent = screenGui,
    })

    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Bottom,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        Padding = UDim.new(0, 8),
        Parent = holder,
    })

    return holder
end

--// Public: CreateWindow
function ObsidianUI:CreateWindow(config)
    local cfg = config or {}
    local windowTitle = cfg.Name or "Obsidian"
    local windowSubtitle = cfg.Subtitle or "v1.0"
    local toggleKey = cfg.ToggleKey or Enum.KeyCode.K
    local windowSize = cfg.Size or UDim2.fromOffset(560, 380)
    local logoValue = cfg.Logo or string.upper(string.sub(windowTitle, 1, 1))
    local guiName = "ObsidianUI_" .. string.gsub(windowTitle, "%s+", "")

    local guiParent = getGuiParent()
    if cfg.ReplaceExisting ~= false then
        local old = guiParent:FindFirstChild(guiName)
        if old then
            old:Destroy()
        end
    end

    local connections = {}
    local isMinimized = false
    local isHidden = false

    local screenGui = create("ScreenGui", {
        Name = guiName,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        IgnoreGuiInset = true,
        Parent = guiParent,
    })

    -- Main Window Frame
    local mainFrame = create("Frame", {
        Name = "MainWindow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 16),
        Size = windowSize,
        BackgroundColor3 = Theme.Background,
        ClipsDescendants = true,
        Parent = screenGui,
    })
    addCorner(mainFrame, 12)
    addStroke(mainFrame, Theme.Border, 0.35, 1)

            --// Responsive Scaling (Proporsional otomatis di PC, Laptop, Tablet, HP & Emulator)
    local uiScale = create("UIScale", {
        Name = "ResponsiveScale",
        Scale = 1,
        Parent = mainFrame,
    })

    local baseW = math.max(windowSize.X.Offset, 400)
    local baseH = math.max(windowSize.Y.Offset, 280)

    local function updateResponsiveScale()
        local cam = workspace.CurrentCamera
        if not cam then return end
        local vp = cam.ViewportSize
        if vp.X <= 0 or vp.Y <= 0 then return end

        -- Target maksimal 68% lebar & 66% tinggi layar (di PC 1080p/768p tetap 1.0)
        local targetW = vp.X * 0.68
        local targetH = vp.Y * 0.66
        local scale = math.min(1, targetW / baseW, targetH / baseH)

        uiScale.Scale = math.clamp(scale, 0.35, 1)
    end

    updateResponsiveScale()
    local cam = workspace.CurrentCamera
    if cam then
        table.insert(connections, cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale))
    end

    updateResponsiveScale()
    local cam = workspace.CurrentCamera
    if cam then
        table.insert(connections, cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale))
    end

    local savedMainPos = UDim2.fromScale(0.5, 0.5)

    -- Subtle Top Accent Gradient Hairline
    local accentBar = create("Frame", {
        Name = "AccentBar",
        Size = UDim2.new(1, 0, 0, 2),
        Position = UDim2.fromOffset(0, 0),
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        ZIndex = 5,
        Parent = mainFrame,
    })
    create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.Accent),
            ColorSequenceKeypoint.new(0.55, Theme.AccentSecondary),
            ColorSequenceKeypoint.new(1, Theme.Background),
        }),
        Parent = accentBar,
    })

    --// Topbar
    local topbarHeight = 46
    local topbar = create("Frame", {
        Name = "Topbar",
        Size = UDim2.new(1, 0, 0, topbarHeight),
        Position = UDim2.fromOffset(0, 0),
        BackgroundColor3 = Theme.Topbar,
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = mainFrame,
    })

    create("Frame", {
        Name = "BottomLine",
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.new(0, 0, 1, -1),
        BackgroundColor3 = Theme.Divider,
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = topbar,
    })

    local titleCluster = create("Frame", {
        Name = "TitleCluster",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -100, 1, 0),
        Position = UDim2.fromOffset(16, 0),
        ZIndex = 4,
        Parent = topbar,
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 10),
        Parent = titleCluster,
    })

    local statusDot = create("Frame", {
        Name = "StatusDot",
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = Theme.Accent,
        BorderSizePixel = 0,
        LayoutOrder = 1,
        ZIndex = 4,
        Parent = titleCluster,
    })
    addCorner(statusDot, 99)

    local titleLabel = create("TextLabel", {
        Name = "Title",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 0, 20),
        Font = Enum.Font.GothamBold,
        Text = windowTitle,
        TextColor3 = Theme.TextPrimary,
        TextSize = 15,
        TextXAlignment = Enum.TextXAlignment.Left,
        LayoutOrder = 2,
        ZIndex = 4,
        Parent = titleCluster,
    })

    if windowSubtitle ~= "" then
        local badge = create("Frame", {
            Name = "SubtitleBadge",
            BackgroundColor3 = Theme.AccentSoft,
            AutomaticSize = Enum.AutomaticSize.X,
            Size = UDim2.fromOffset(0, 20),
            LayoutOrder = 3,
            ZIndex = 4,
            Parent = titleCluster,
        })
        addCorner(badge, 6)
        addStroke(badge, Theme.Accent, 0.72, 1)
        addPadding(badge, 0, 8, 0, 8)

        create("TextLabel", {
            Name = "Text",
            BackgroundTransparency = 1,
            AutomaticSize = Enum.AutomaticSize.X,
            Size = UDim2.new(0, 0, 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = windowSubtitle,
            TextColor3 = Theme.Accent,
            TextSize = 11,
            ZIndex = 4,
            Parent = badge,
        })
    end

    local controls = create("Frame", {
        Name = "Controls",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(64, 28),
        ZIndex = 4,
        Parent = topbar,
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0, 6),
        Parent = controls,
    })

    local function createTopButton(symbol, hoverColor, order)
        local btn = create("TextButton", {
            Name = "CtrlBtn_" .. tostring(order),
            Size = UDim2.fromOffset(26, 26),
            BackgroundColor3 = Theme.Card,
            BackgroundTransparency = 0.4,
            AutoButtonColor = false,
            Font = Enum.Font.GothamBold,
            Text = symbol,
            TextColor3 = Theme.TextSecondary,
            TextSize = 14,
            LayoutOrder = order,
            ZIndex = 5,
            Parent = controls,
        })
        addCorner(btn, 7)

        btn.MouseEnter:Connect(function()
            tween(btn, TWEEN_FAST, {
                BackgroundTransparency = 0,
                BackgroundColor3 = Theme.CardHover,
                TextColor3 = hoverColor,
            })
        end)
        btn.MouseLeave:Connect(function()
            tween(btn, TWEEN_FAST, {
                BackgroundTransparency = 0.4,
                BackgroundColor3 = Theme.Card,
                TextColor3 = Theme.TextSecondary,
            })
        end)
        return btn
    end

    local minimizeBtn = createTopButton("-", Theme.TextPrimary, 1)
    local closeBtn = createTopButton("X", Theme.Danger, 2)

    --// Body Container
    local body = create("Frame", {
        Name = "Body",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, topbarHeight),
        Size = UDim2.new(1, 0, 1, -topbarHeight),
        ClipsDescendants = true,
        Parent = mainFrame,
    })

    local sidebarWidth = 148
    local sidebar = create("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, sidebarWidth, 1, 0),
        Position = UDim2.fromOffset(0, 0),
        BackgroundColor3 = Theme.Surface,
        BorderSizePixel = 0,
        Parent = body,
    })

    create("Frame", {
        Name = "RightLine",
        Size = UDim2.new(0, 1, 1, 0),
        Position = UDim2.new(1, -1, 0, 0),
        BackgroundColor3 = Theme.Divider,
        BorderSizePixel = 0,
        Parent = sidebar,
    })

    local tabList = create("ScrollingFrame", {
        Name = "TabList",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -1, 1, -28),
        Position = UDim2.fromOffset(0, 0),
        CanvasSize = UDim2.fromOffset(0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 2,
        ScrollBarImageColor3 = Theme.Accent,
        ScrollBarImageTransparency = 0.65,
        BorderSizePixel = 0,
        Parent = sidebar,
    })
    addPadding(tabList, 10, 10, 10, 10)
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 5),
        Parent = tabList,
    })

    create("TextLabel", {
        Name = "KeybindHint",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -16, 0, 20),
        Position = UDim2.new(0, 10, 1, -24),
        Font = Enum.Font.Gotham,
        Text = "[" .. toggleKey.Name .. "] Toggle",
        TextColor3 = Theme.TextMuted,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        Parent = sidebar,
    })

    local pagesContainer = create("Frame", {
        Name = "Pages",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(sidebarWidth, 0),
        Size = UDim2.new(1, -sidebarWidth, 1, 0),
        ClipsDescendants = true,
        Parent = body,
    })

    --// Dragging (updates savedMainPos so smooth transitions always return to dragged spot)
    local mainDragging = false
    local mainDragStart = nil
    local mainStartPos = nil

    table.insert(connections, topbar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            mainDragging = true
            mainDragStart = input.Position
            mainStartPos = mainFrame.Position

            local changedConn
            changedConn = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    mainDragging = false
                    savedMainPos = mainFrame.Position
                    if changedConn then
                        changedConn:Disconnect()
                        changedConn = nil
                    end
                end
            end)
        end
    end))

    table.insert(connections, UserInputService.InputChanged:Connect(function(input)
        if not mainDragging or not mainDragStart or not mainStartPos then
            return
        end
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - mainDragStart
            local nextPos = UDim2.new(
                mainStartPos.X.Scale,
                mainStartPos.X.Offset + delta.X,
                mainStartPos.Y.Scale,
                mainStartPos.Y.Offset + delta.Y
            )
            mainFrame.Position = nextPos
            savedMainPos = nextPos
        end
    end))

    --// Floating Minimized HUD Pill (Draggable + Open Button + Live FPS & PING)
    local savedFloatPos = UDim2.new(0.5, 0, 0, 18)
    local floatBtn = create("TextButton", {
        Name = "MinimizedPill",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = savedFloatPos,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, 36),
        BackgroundColor3 = Theme.Background,
        BackgroundTransparency = 0.06,
        AutoButtonColor = false,
        Text = "",
        Visible = false,
        ZIndex = 40,
        Parent = screenGui,
    })
    addCorner(floatBtn, 99)
    addPadding(floatBtn, 0, 14, 0, 12)

    local floatStroke = addStroke(floatBtn, Color3.new(1, 1, 1), 0.2, 1.5)
    create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Theme.Accent),
            ColorSequenceKeypoint.new(0.5, Theme.AccentSecondary),
            ColorSequenceKeypoint.new(1, Theme.Accent),
        }),
        Parent = floatStroke,
    })

    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 10),
        Parent = floatBtn,
    })

    -- 1. Drag Grip Icon (6-dot grid, pure native UI)
    local dragGrip = create("Frame", {
        Name = "DragGrip",
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(10, 14),
        LayoutOrder = 1,
        ZIndex = 41,
        Parent = floatBtn,
    })
    for row = 0, 2 do
        for col = 0, 1 do
            local dot = create("Frame", {
                Size = UDim2.fromOffset(2, 2),
                Position = UDim2.fromOffset(col * 5 + 1, row * 5 + 1),
                BackgroundColor3 = Theme.Accent,
                BackgroundTransparency = 0.25,
                BorderSizePixel = 0,
                ZIndex = 41,
                Parent = dragGrip,
            })
            addCorner(dot, 99)
        end
    end

    -- Divider 1
    create("Frame", {
        Name = "Div1",
        Size = UDim2.fromOffset(1, 16),
        BackgroundColor3 = Theme.Divider,
        BorderSizePixel = 0,
        LayoutOrder = 2,
        ZIndex = 41,
        Parent = floatBtn,
    })

    -- 2. Mini Monitor Icon + "Open <WindowTitle>"
    local openCluster = create("Frame", {
        Name = "OpenCluster",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, 20),
        LayoutOrder = 3,
        ZIndex = 41,
        Parent = floatBtn,
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 7),
        Parent = openCluster,
    })

    local isImageLogo = (type(logoValue) == "string") and (string.find(logoValue, "rbxassetid://", 1, true) ~= nil or string.find(logoValue, "http", 1, true) ~= nil)
    if isImageLogo then
        create("ImageLabel", {
            Name = "LogoImage",
            Size = UDim2.fromOffset(16, 16),
            BackgroundTransparency = 1,
            Image = logoValue,
            ScaleType = Enum.ScaleType.Fit,
            LayoutOrder = 1,
            ZIndex = 41,
            Parent = openCluster,
        })
    else
        local monitorWrap = create("Frame", {
            Name = "MonitorIcon",
            BackgroundTransparency = 1,
            Size = UDim2.fromOffset(15, 14),
            LayoutOrder = 1,
            ZIndex = 41,
            Parent = openCluster,
        })
        local screenBox = create("Frame", {
            Size = UDim2.fromOffset(14, 10),
            Position = UDim2.fromOffset(0, 1),
            BackgroundTransparency = 1,
            ZIndex = 41,
            Parent = monitorWrap,
        })
        addCorner(screenBox, 2)
        addStroke(screenBox, Theme.Accent, 0.1, 1.4)

        create("Frame", {
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, 0),
            Size = UDim2.fromOffset(6, 2),
            BackgroundColor3 = Theme.Accent,
            BorderSizePixel = 0,
            ZIndex = 41,
            Parent = monitorWrap,
        })
    end

    local pillTitle = create("TextLabel", {
        Name = "OpenText",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 1, 0),
        Font = Enum.Font.GothamSemibold,
        Text = "Open " .. windowTitle,
        TextColor3 = Theme.TextPrimary,
        TextSize = 12,
        LayoutOrder = 2,
        ZIndex = 41,
        Parent = openCluster,
    })

    -- Divider 2
    create("Frame", {
        Name = "Div2",
        Size = UDim2.fromOffset(1, 16),
        BackgroundColor3 = Theme.Divider,
        BorderSizePixel = 0,
        LayoutOrder = 4,
        ZIndex = 41,
        Parent = floatBtn,
    })

    -- 3. Live FPS & PING Stats Cluster
    local statsCluster = create("Frame", {
        Name = "StatsCluster",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, 20),
        LayoutOrder = 5,
        ZIndex = 41,
        Parent = floatBtn,
    })
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8),
        Parent = statsCluster,
    })

    local fpsLabel = create("TextLabel", {
        Name = "FPS",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 1, 0),
        Font = Enum.Font.GothamMedium,
        Text = "60 FPS",
        TextColor3 = Theme.Success,
        TextSize = 11,
        LayoutOrder = 1,
        ZIndex = 41,
        Parent = statsCluster,
    })

    create("TextLabel", {
        Name = "Sep",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        Text = "|",
        TextColor3 = Theme.Divider,
        TextSize = 11,
        LayoutOrder = 2,
        ZIndex = 41,
        Parent = statsCluster,
    })

    local pingLabel = create("TextLabel", {
        Name = "PING",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.new(0, 0, 1, 0),
        Font = Enum.Font.GothamMedium,
        Text = "0 ms",
        TextColor3 = Theme.Accent,
        TextSize = 11,
        LayoutOrder = 3,
        ZIndex = 41,
        Parent = statsCluster,
    })

    -- Live FPS & PING updater (only connected while minimized pill is visible -> 0% idle CPU)
    local statsConn = nil
    local dataPingItem = nil
    pcall(function()
        dataPingItem = Stats.Network.ServerStatsItem["Data Ping"]
    end)

    local function stopStatsLoop()
        if statsConn then
            statsConn:Disconnect()
            statsConn = nil
        end
    end

    local function startStatsLoop()
        if statsConn then
            return
        end
        local frameCount = 0
        local lastStatTime = os.clock()
        statsConn = RunService.RenderStepped:Connect(function()
            frameCount = frameCount + 1
            local now = os.clock()
            local elapsed = now - lastStatTime
            if elapsed >= 0.75 then
                local fps = math.floor((frameCount / elapsed) + 0.5)
                frameCount = 0
                lastStatTime = now

                fpsLabel.Text = tostring(fps) .. " FPS"
                if fps >= 50 then
                    fpsLabel.TextColor3 = Theme.Success
                elseif fps >= 30 then
                    fpsLabel.TextColor3 = Theme.Warning
                else
                    fpsLabel.TextColor3 = Theme.Danger
                end

                local pingMs = 0
                if dataPingItem then
                    local okPing, val = pcall(function()
                        return dataPingItem:GetValue()
                    end)
                    if okPing and type(val) == "number" then
                        pingMs = math.floor(val + 0.5)
                    end
                else
                    local lp = Players.LocalPlayer
                    if lp and lp.GetNetworkPing then
                        local ok2, v2 = pcall(function()
                            return lp:GetNetworkPing() * 1000
                        end)
                        if ok2 and type(v2) == "number" then
                            pingMs = math.floor(v2 + 0.5)
                        end
                    end
                end

                pingLabel.Text = tostring(pingMs) .. " ms"
                if pingMs <= 80 then
                    pingLabel.TextColor3 = Theme.Accent
                elseif pingMs <= 150 then
                    pingLabel.TextColor3 = Theme.Warning
                else
                    pingLabel.TextColor3 = Theme.Danger
                end
            end
        end)
    end

    floatBtn.MouseEnter:Connect(function()
        tween(floatStroke, TWEEN_FAST, { Transparency = 0 })
        tween(floatBtn, TWEEN_FAST, { BackgroundColor3 = Theme.Surface })
    end)

    floatBtn.MouseLeave:Connect(function()
        tween(floatStroke, TWEEN_FAST, { Transparency = 0.2 })
        tween(floatBtn, TWEEN_FAST, { BackgroundColor3 = Theme.Background })
    end)

    -- Dragging + Click detection for Floating HUD Pill
    local floatDragging = false
    local floatDragged = false
    local floatDragStart = nil
    local floatStartPos = nil

    table.insert(connections, floatBtn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            floatDragging = true
            floatDragged = false
            floatDragStart = input.Position
            floatStartPos = floatBtn.Position

            local changedConn
            changedConn = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    floatDragging = false
                    savedFloatPos = floatBtn.Position
                    if changedConn then
                        changedConn:Disconnect()
                        changedConn = nil
                    end
                end
            end)
        end
    end))

    table.insert(connections, UserInputService.InputChanged:Connect(function(input)
        if not floatDragging or not floatDragStart or not floatStartPos then
            return
        end
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - floatDragStart
            if math.abs(delta.X) > 6 or math.abs(delta.Y) > 6 then
                floatDragged = true
            end
            if floatDragged then
                local nextPos = UDim2.new(
                    floatStartPos.X.Scale,
                    floatStartPos.X.Offset + delta.X,
                    floatStartPos.Y.Scale,
                    floatStartPos.Y.Offset + delta.Y
                )
                floatBtn.Position = nextPos
                savedFloatPos = nextPos
            end
        end
    end))

    --// Window Object
    local Window = {}
    local tabs = {}
    local activeTab = nil
    local transitionId = 0

    local function offsetUDim2(pos, dy)
        return UDim2.new(pos.X.Scale, pos.X.Offset, pos.Y.Scale, pos.Y.Offset + dy)
    end

    function Window:SetTitle(newTitle)
        titleLabel.Text = newTitle
        pillTitle.Text = "Open " .. newTitle
    end

    function Window:SetMinimized(state)
        isMinimized = state
        transitionId = transitionId + 1
        local myId = transitionId

        if isMinimized then
            isHidden = true
            screenGui.Enabled = true

            local hideTween = tween(mainFrame, TWEEN_FAST, {
                Position = offsetUDim2(savedMainPos, 16),
            })
            hideTween.Completed:Connect(function()
                if transitionId == myId and isMinimized then
                    mainFrame.Visible = false
                end
            end)

            floatBtn.Position = offsetUDim2(savedFloatPos, -12)
            floatBtn.Visible = true
            tween(floatBtn, TWEEN_SMOOTH, { Position = savedFloatPos })
            startStatsLoop()
        else
            isHidden = false
            screenGui.Enabled = true
            stopStatsLoop()

            local pillHide = tween(floatBtn, TWEEN_FAST, {
                Position = offsetUDim2(savedFloatPos, -12),
            })
            pillHide.Completed:Connect(function()
                if transitionId == myId and not isMinimized then
                    floatBtn.Visible = false
                end
            end)

            mainFrame.Position = offsetUDim2(savedMainPos, 16)
            mainFrame.Visible = true
            tween(mainFrame, TWEEN_SMOOTH, { Position = savedMainPos })
        end
    end

    function Window:SetVisible(visible)
        isHidden = not visible
        transitionId = transitionId + 1
        local myId = transitionId
        stopStatsLoop()

        if visible then
            isMinimized = false
            floatBtn.Visible = false
            screenGui.Enabled = true
            mainFrame.Position = offsetUDim2(savedMainPos, 16)
            mainFrame.Visible = true
            tween(mainFrame, TWEEN_SMOOTH, { Position = savedMainPos })
        else
            isMinimized = false
            floatBtn.Visible = false
            local hideTween = tween(mainFrame, TWEEN_FAST, {
                Position = offsetUDim2(savedMainPos, 16),
            })
            hideTween.Completed:Connect(function()
                if transitionId == myId and isHidden and not isMinimized then
                    mainFrame.Visible = false
                    local notifyHolder = screenGui:FindFirstChild("Notifications")
                    if not notifyHolder or #notifyHolder:GetChildren() <= 1 then
                        screenGui.Enabled = false
                    end
                end
            end)
        end
    end

    function Window:Destroy()
        stopStatsLoop()
        for _, conn in ipairs(connections) do
            if conn.Connected then
                conn:Disconnect()
            end
        end
        connections = {}
        if floatBtn then
            floatBtn.Visible = false
        end
        local hideTween = tween(mainFrame, TWEEN_FAST, {
            Position = offsetUDim2(savedMainPos, 16),
        })
        hideTween.Completed:Connect(function()
            if screenGui then
                screenGui:Destroy()
            end
        end)
    end

    floatBtn.MouseButton1Click:Connect(function()
        if not floatDragged then
            Window:SetMinimized(false)
        end
    end)

    function Window:Notify(notifyConfig)
        screenGui.Enabled = true
        local ncfg = notifyConfig or {}
        local title = ncfg.Title or "Notification"
        local content = ncfg.Content or ""
        local duration = ncfg.Duration or 3.5
        local style = ncfg.Style or "Default"

        local accentColor = Theme.Accent
        if style == "Success" then
            accentColor = Theme.Success
        elseif style == "Warning" then
            accentColor = Theme.Warning
        elseif style == "Danger" then
            accentColor = Theme.Danger
        end

        local holder = getOrCreateNotifyHolder(screenGui)
        local toast = create("Frame", {
            Name = "Toast",
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = Theme.Surface,
            BackgroundTransparency = 1,
            ClipsDescendants = true,
            Parent = holder,
        })
        addCorner(toast, 10)
        local stroke = addStroke(toast, accentColor, 1, 1)

        local inner = create("Frame", {
            Name = "Inner",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Parent = toast,
        })
        addPadding(inner, 11, 13, 13, 15)
        create("UIListLayout", {
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 3),
            Parent = inner,
        })

        create("Frame", {
            Name = "Strip",
            Size = UDim2.new(0, 3, 1, -16),
            Position = UDim2.fromOffset(0, 8),
            BackgroundColor3 = accentColor,
            BorderSizePixel = 0,
            Parent = toast,
        })

        local nTitle = create("TextLabel", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 16),
            Font = Enum.Font.GothamSemibold,
            Text = title,
            TextColor3 = Theme.TextPrimary,
            TextSize = 13,
            TextTransparency = 1,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = 1,
            Parent = inner,
        })

        local nContent = create("TextLabel", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Font = Enum.Font.Gotham,
            Text = content,
            TextColor3 = Theme.TextSecondary,
            TextSize = 12,
            TextTransparency = 1,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = 2,
            Parent = inner,
        })

        local progress = create("Frame", {
            Name = "Progress",
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.new(0, 0, 1, 0),
            Size = UDim2.new(1, 0, 0, 2),
            BackgroundColor3 = accentColor,
            BorderSizePixel = 0,
            Parent = toast,
        })

        tween(toast, TWEEN_SMOOTH, { BackgroundTransparency = 0.04 })
        tween(stroke, TWEEN_SMOOTH, { Transparency = 0.55 })
        tween(nTitle, TWEEN_SMOOTH, { TextTransparency = 0 })
        tween(nContent, TWEEN_SMOOTH, { TextTransparency = 0 })

        local drain = tween(progress, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
            Size = UDim2.new(0, 0, 0, 2),
        })
        drain.Completed:Connect(function()
            tween(toast, TWEEN_FAST, { BackgroundTransparency = 1 })
            tween(stroke, TWEEN_FAST, { Transparency = 1 })
            tween(nTitle, TWEEN_FAST, { TextTransparency = 1 })
            local fadeOut = tween(nContent, TWEEN_FAST, { TextTransparency = 1 })
            fadeOut.Completed:Connect(function()
                if toast then
                    toast:Destroy()
                end
            end)
        end)
    end

    minimizeBtn.MouseButton1Click:Connect(function()
        Window:SetMinimized(not isMinimized)
    end)

    closeBtn.MouseButton1Click:Connect(function()
        Window:Destroy()
    end)

    table.insert(connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then
            return
        end
        if input.KeyCode == toggleKey then
            Window:SetVisible(isHidden)
        end
    end))

    --// CreateTab
    function Window:CreateTab(tabName)
        local tabIndex = #tabs + 1

        local tabBtn = create("TextButton", {
            Name = "Tab_" .. tabName,
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundColor3 = Theme.AccentSoft,
            BackgroundTransparency = 1,
            AutoButtonColor = false,
            Text = "",
            LayoutOrder = tabIndex,
            Parent = tabList,
        })
        addCorner(tabBtn, 8)
        local tabStroke = addStroke(tabBtn, Theme.Accent, 1, 1)

        local indicator = create("Frame", {
            Name = "Indicator",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 4, 0.5, 0),
            Size = UDim2.fromOffset(3, 0),
            BackgroundColor3 = Theme.Accent,
            BorderSizePixel = 0,
            Parent = tabBtn,
        })
        addCorner(indicator, 99)

        local tabLabel = create("TextLabel", {
            Name = "Label",
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(1, -20, 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = tabName,
            TextColor3 = Theme.TextSecondary,
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = tabBtn,
        })

        local page = create("ScrollingFrame", {
            Name = "Page_" .. tabName,
            BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1),
            Position = UDim2.fromOffset(0, 0),
            CanvasSize = UDim2.fromOffset(0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = Theme.Accent,
            ScrollBarImageTransparency = 0.5,
            BorderSizePixel = 0,
            Visible = false,
            Parent = pagesContainer,
        })
        addPadding(page, 14, 14, 14, 14)
        create("UIListLayout", {
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 8),
            Parent = page,
        })

        local itemOrder = 0
        local function nextOrder()
            itemOrder = itemOrder + 1
            return itemOrder
        end

        local Tab = {
            _btn = tabBtn,
            _stroke = tabStroke,
            _indicator = indicator,
            _label = tabLabel,
            _page = page,
        }

        local function selectTab()
            if activeTab == Tab then
                return
            end
            if activeTab then
                activeTab._page.Visible = false
                tween(activeTab._btn, TWEEN_FAST, { BackgroundTransparency = 1 })
                tween(activeTab._stroke, TWEEN_FAST, { Transparency = 1 })
                tween(activeTab._indicator, TWEEN_FAST, { Size = UDim2.fromOffset(3, 0) })
                tween(activeTab._label, TWEEN_FAST, { TextColor3 = Theme.TextSecondary })
            end

            activeTab = Tab
            page.Visible = true
            page.Position = UDim2.fromOffset(0, 6)
            tween(page, TWEEN_SMOOTH, { Position = UDim2.fromOffset(0, 0) })
            tween(tabBtn, TWEEN_FAST, { BackgroundTransparency = 0.15 })
            tween(tabStroke, TWEEN_FAST, { Transparency = 0.72 })
            tween(indicator, TWEEN_SPRING, { Size = UDim2.fromOffset(3, 16) })
            tween(tabLabel, TWEEN_FAST, { TextColor3 = Theme.TextPrimary })
        end

        tabBtn.MouseEnter:Connect(function()
            if activeTab ~= Tab then
                tween(tabBtn, TWEEN_FAST, { BackgroundTransparency = 0.65 })
                tween(tabLabel, TWEEN_FAST, { TextColor3 = Theme.TextPrimary })
            end
        end)

        tabBtn.MouseLeave:Connect(function()
            if activeTab ~= Tab then
                tween(tabBtn, TWEEN_FAST, { BackgroundTransparency = 1 })
                tween(tabLabel, TWEEN_FAST, { TextColor3 = Theme.TextSecondary })
            end
        end)

        tabBtn.MouseButton1Click:Connect(selectTab)

        --// Component: Section (Collapsible)
        function Tab:CreateSection(sectionInput)
            local name = "Section"
            local isCollapsed = false
            if type(sectionInput) == "table" then
                name = sectionInput.Name or "Section"
                isCollapsed = sectionInput.Collapsed == true
            elseif sectionInput ~= nil then
                name = tostring(sectionInput)
            end

            local myOrder = nextOrder()

            local holder = create("TextButton", {
                Name = "Section_" .. name,
                BackgroundColor3 = Theme.Surface,
                BackgroundTransparency = 1,
                AutoButtonColor = false,
                Text = "",
                Size = UDim2.new(1, 0, 0, 28),
                LayoutOrder = myOrder,
                Parent = page,
            })
            addCorner(holder, 7)
            holder:SetAttribute("IsSectionHeader", true)

            local lbl = create("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.new(0, 0, 1, 0),
                Position = UDim2.fromOffset(6, 0),
                Font = Enum.Font.GothamBold,
                Text = string.upper(name),
                TextColor3 = Theme.TextMuted,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                Parent = holder,
            })

            local line = create("Frame", {
                Name = "Line",
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 0, 0.5, 0),
                Size = UDim2.new(1, 0, 0, 1),
                BackgroundColor3 = Theme.Divider,
                BorderSizePixel = 0,
                Parent = holder,
            })

            local arrow = create("TextLabel", {
                Name = "Chevron",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -6, 0.5, 0),
                Size = UDim2.fromOffset(18, 18),
                Font = Enum.Font.GothamBold,
                Text = "v",
                TextColor3 = Theme.TextMuted,
                TextSize = 11,
                Rotation = isCollapsed and -90 or 0,
                Parent = holder,
            })

            local lastTextWidth = -1
            local function updateLine()
                local textWidth = lbl.TextBounds.X
                if textWidth == lastTextWidth then
                    return
                end
                lastTextWidth = textWidth
                line.Position = UDim2.new(0, textWidth + 16, 0.5, 0)
                line.Size = UDim2.new(1, -(textWidth + 44), 0, 1)
            end
            lbl:GetPropertyChangedSignal("TextBounds"):Connect(updateLine)
            task.defer(updateLine)

            local function applyCollapsed(state)
                isCollapsed = state == true
                local nextSectionOrder = math.huge
                for _, child in ipairs(page:GetChildren()) do
                    if child:IsA("GuiObject") and child:GetAttribute("IsSectionHeader") == true then
                        if child.LayoutOrder > myOrder and child.LayoutOrder < nextSectionOrder then
                            nextSectionOrder = child.LayoutOrder
                        end
                    end
                end

                for _, child in ipairs(page:GetChildren()) do
                    if child:IsA("GuiObject") and child.LayoutOrder > myOrder and child.LayoutOrder < nextSectionOrder then
                        child.Visible = not isCollapsed
                    end
                end

                tween(arrow, TWEEN_FAST, {
                    Rotation = isCollapsed and -90 or 0,
                    TextColor3 = isCollapsed and Theme.Accent or Theme.TextMuted,
                })
                tween(lbl, TWEEN_FAST, {
                    TextColor3 = isCollapsed and Theme.TextSecondary or Theme.TextMuted,
                })
            end

            holder.MouseEnter:Connect(function()
                tween(holder, TWEEN_FAST, { BackgroundTransparency = 0.45 })
                tween(lbl, TWEEN_FAST, { TextColor3 = Theme.TextPrimary })
                tween(arrow, TWEEN_FAST, { TextColor3 = Theme.Accent })
            end)

            holder.MouseLeave:Connect(function()
                tween(holder, TWEEN_FAST, { BackgroundTransparency = 1 })
                tween(lbl, TWEEN_FAST, { TextColor3 = isCollapsed and Theme.TextSecondary or Theme.TextMuted })
                tween(arrow, TWEEN_FAST, { TextColor3 = isCollapsed and Theme.Accent or Theme.TextMuted })
            end)

            holder.MouseButton1Click:Connect(function()
                applyCollapsed(not isCollapsed)
            end)

            if isCollapsed then
                task.defer(function()
                    applyCollapsed(true)
                end)
            end

            local SectionHandle = {}
            function SectionHandle:Set(newName)
                lbl.Text = string.upper(tostring(newName))
            end
            function SectionHandle:SetCollapsed(state)
                applyCollapsed(state)
            end
            return SectionHandle
        end

        --// Component: Button
        function Tab:CreateButton(btnConfig)
            local bcfg = btnConfig or {}
            local btnName = bcfg.Name or "Button"
            local btnDesc = bcfg.Description
            local badgeText = bcfg.Badge or ">"
            local callback = bcfg.Callback

            local hasDesc = btnDesc ~= nil and btnDesc ~= ""
            local height = hasDesc and 52 or 38

            local card = create("TextButton", {
                Name = "Button_" .. btnName,
                Size = UDim2.new(1, 0, 0, height),
                BackgroundColor3 = Theme.Card,
                AutoButtonColor = false,
                Text = "",
                LayoutOrder = nextOrder(),
                Parent = page,
            })
            addCorner(card, 9)
            local stroke = addStroke(card, Theme.Border, 0.5, 1)

            local textGroup = create("Frame", {
                Name = "TextGroup",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(14, 0),
                Size = UDim2.new(1, -64, 1, 0),
                Parent = card,
            })
            create("UIListLayout", {
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 2),
                Parent = textGroup,
            })

            local titleLbl = create("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 16),
                Font = Enum.Font.GothamSemibold,
                Text = btnName,
                TextColor3 = Theme.TextPrimary,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                LayoutOrder = 1,
                Parent = textGroup,
            })

            local descLbl = nil
            if hasDesc then
                descLbl = create("TextLabel", {
                    Name = "Description",
                    BackgroundTransparency = 1,
                    Size = UDim2.new(1, 0, 0, 14),
                    Font = Enum.Font.Gotham,
                    Text = btnDesc,
                    TextColor3 = Theme.TextSecondary,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    LayoutOrder = 2,
                    Parent = textGroup,
                })
            end

            local indicatorLbl = create("TextLabel", {
                Name = "ActionBadge",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -14, 0.5, 0),
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.fromOffset(0, 20),
                Font = Enum.Font.GothamMedium,
                Text = badgeText,
                TextColor3 = Theme.TextMuted,
                TextSize = (badgeText == ">") and 16 or 11,
                Parent = card,
            })

            card.MouseEnter:Connect(function()
                tween(card, TWEEN_FAST, { BackgroundColor3 = Theme.CardHover })
                tween(stroke, TWEEN_FAST, { Color = Theme.Accent, Transparency = 0.55 })
                tween(indicatorLbl, TWEEN_FAST, { TextColor3 = Theme.Accent })
            end)

            card.MouseLeave:Connect(function()
                tween(card, TWEEN_FAST, { BackgroundColor3 = Theme.Card })
                tween(stroke, TWEEN_FAST, { Color = Theme.Border, Transparency = 0.5 })
                tween(indicatorLbl, TWEEN_FAST, { TextColor3 = Theme.TextMuted })
            end)

            card.MouseButton1Down:Connect(function()
                tween(card, TWEEN_PRESS, { BackgroundColor3 = Theme.CardActive })
            end)

            card.MouseButton1Up:Connect(function()
                tween(card, TWEEN_FAST, { BackgroundColor3 = Theme.CardHover })
            end)

            card.MouseButton1Click:Connect(function()
                if callback then
                    task.spawn(function()
                        local ok, err = pcall(callback)
                        if not ok then
                            warn("[ObsidianUI] Button callback error (" .. btnName .. "): " .. tostring(err))
                        end
                    end)
                end
            end)

            local ButtonHandle = {}
            function ButtonHandle:Set(newName, newDesc)
                titleLbl.Text = newName
                if descLbl and newDesc ~= nil then
                    descLbl.Text = newDesc
                end
            end
            function ButtonHandle:SetCallback(newCallback)
                callback = newCallback
            end
            return ButtonHandle
        end

        --// Component: Toggle
        function Tab:CreateToggle(toggleConfig)
            local tcfg = toggleConfig or {}
            local tglName = tcfg.Name or "Toggle"
            local tglDesc = tcfg.Description
            local state = tcfg.Default == true
            local callback = tcfg.Callback

            local hasDesc = tglDesc ~= nil and tglDesc ~= ""
            local height = hasDesc and 52 or 38

            local card = create("TextButton", {
                Name = "Toggle_" .. tglName,
                Size = UDim2.new(1, 0, 0, height),
                BackgroundColor3 = Theme.Card,
                AutoButtonColor = false,
                Text = "",
                LayoutOrder = nextOrder(),
                Parent = page,
            })
            addCorner(card, 9)
            local stroke = addStroke(card, Theme.Border, 0.5, 1)

            local textGroup = create("Frame", {
                Name = "TextGroup",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(14, 0),
                Size = UDim2.new(1, -74, 1, 0),
                Parent = card,
            })
            create("UIListLayout", {
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 2),
                Parent = textGroup,
            })

            local titleLbl = create("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 16),
                Font = Enum.Font.GothamSemibold,
                Text = tglName,
                TextColor3 = Theme.TextPrimary,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                LayoutOrder = 1,
                Parent = textGroup,
            })

            local descLbl = nil
            if hasDesc then
                descLbl = create("TextLabel", {
                    Name = "Description",
                    BackgroundTransparency = 1,
                    Size = UDim2.new(1, 0, 0, 14),
                    Font = Enum.Font.Gotham,
                    Text = tglDesc,
                    TextColor3 = Theme.TextSecondary,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    LayoutOrder = 2,
                    Parent = textGroup,
                })
            end

            local track = create("Frame", {
                Name = "SwitchTrack",
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -14, 0.5, 0),
                Size = UDim2.fromOffset(40, 22),
                BackgroundColor3 = state and Theme.Accent or Theme.Surface,
                BorderSizePixel = 0,
                Parent = card,
            })
            addCorner(track, 99)
            local trackStroke = addStroke(track, state and Theme.Accent or Theme.Border, state and 0.2 or 0.4, 1)

            local knob = create("Frame", {
                Name = "Knob",
                AnchorPoint = Vector2.new(0, 0.5),
                Position = state and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
                Size = UDim2.fromOffset(16, 16),
                BackgroundColor3 = state and Color3.new(1, 1, 1) or Theme.TextSecondary,
                BorderSizePixel = 0,
                Parent = track,
            })
            addCorner(knob, 99)

            local function applyVisual(instant)
                local targetTrack = state and Theme.Accent or Theme.Surface
                local targetStroke = state and Theme.Accent or Theme.Border
                local targetStrokeTrans = state and 0.2 or 0.4
                local targetKnobPos = state and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
                local targetKnobColor = state and Color3.new(1, 1, 1) or Theme.TextSecondary

                if instant then
                    track.BackgroundColor3 = targetTrack
                    trackStroke.Color = targetStroke
                    trackStroke.Transparency = targetStrokeTrans
                    knob.Position = targetKnobPos
                    knob.BackgroundColor3 = targetKnobColor
                else
                    tween(track, TWEEN_FAST, { BackgroundColor3 = targetTrack })
                    tween(trackStroke, TWEEN_FAST, { Color = targetStroke, Transparency = targetStrokeTrans })
                    tween(knob, TWEEN_FAST, { Position = targetKnobPos, BackgroundColor3 = targetKnobColor })
                end
            end

            local function setState(newState, silent)
                state = newState == true
                applyVisual(false)
                if not silent and callback then
                    task.spawn(function()
                        local ok, err = pcall(callback, state)
                        if not ok then
                            warn("[ObsidianUI] Toggle callback error (" .. tglName .. "): " .. tostring(err))
                        end
                    end)
                end
            end

            card.MouseEnter:Connect(function()
                tween(card, TWEEN_FAST, { BackgroundColor3 = Theme.CardHover })
                tween(stroke, TWEEN_FAST, { Color = Theme.Accent, Transparency = 0.55 })
            end)

            card.MouseLeave:Connect(function()
                tween(card, TWEEN_FAST, { BackgroundColor3 = Theme.Card })
                tween(stroke, TWEEN_FAST, { Color = Theme.Border, Transparency = 0.5 })
            end)

            card.MouseButton1Click:Connect(function()
                setState(not state, false)
            end)

            local ToggleHandle = {}
            function ToggleHandle:Set(newState, silent)
                setState(newState, silent)
            end
            function ToggleHandle:Get()
                return state
            end
            function ToggleHandle:SetCallback(newCallback)
                callback = newCallback
            end
            return ToggleHandle
        end

        --// Component: Label
        function Tab:CreateLabel(labelInput)
            local text = "Label"
            local style = "Default"
            if type(labelInput) == "table" then
                text = labelInput.Text or "Label"
                style = labelInput.Style or "Default"
            elseif labelInput ~= nil then
                text = tostring(labelInput)
            end

            local barColor = Theme.Accent
            if style == "Success" then
                barColor = Theme.Success
            elseif style == "Warning" then
                barColor = Theme.Warning
            elseif style == "Danger" then
                barColor = Theme.Danger
            elseif style == "Muted" then
                barColor = Theme.TextMuted
            end

            local card = create("Frame", {
                Name = "LabelCard",
                Size = UDim2.new(1, 0, 0, 34),
                BackgroundColor3 = Theme.Surface,
                ClipsDescendants = true,
                LayoutOrder = nextOrder(),
                Parent = page,
            })
            addCorner(card, 8)
            addStroke(card, Theme.Border, 0.65, 1)

            local accentStrip = create("Frame", {
                Name = "AccentStrip",
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 0, 0.5, 0),
                Size = UDim2.new(0, 3, 0, 16),
                BackgroundColor3 = barColor,
                BorderSizePixel = 0,
                Parent = card,
            })
            addCorner(accentStrip, 99)

            local lbl = create("TextLabel", {
                Name = "Text",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(14, 0),
                Size = UDim2.new(1, -24, 1, 0),
                Font = Enum.Font.GothamMedium,
                Text = text,
                TextColor3 = Theme.TextSecondary,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Parent = card,
            })

            local LabelHandle = {}
            function LabelHandle:Set(newText, newStyle)
                lbl.Text = tostring(newText)
                if newStyle then
                    local nextColor = Theme.Accent
                    if newStyle == "Success" then
                        nextColor = Theme.Success
                    elseif newStyle == "Warning" then
                        nextColor = Theme.Warning
                    elseif newStyle == "Danger" then
                        nextColor = Theme.Danger
                    elseif newStyle == "Muted" then
                        nextColor = Theme.TextMuted
                    end
                    tween(accentStrip, TWEEN_FAST, { BackgroundColor3 = nextColor })
                end
            end
            return LabelHandle
        end

        --// Component: Paragraph
        function Tab:CreateParagraph(paraConfig)
            local pcfg = paraConfig or {}
            local pTitle = pcfg.Title or "Info"
            local pContent = pcfg.Content or ""

            local card = create("Frame", {
                Name = "Paragraph_" .. pTitle,
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = Theme.Surface,
                LayoutOrder = nextOrder(),
                Parent = page,
            })
            addCorner(card, 9)
            addStroke(card, Theme.Border, 0.6, 1)
            addPadding(card, 12, 14, 12, 14)

            create("UIListLayout", {
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 4),
                Parent = card,
            })

            local titleLbl = create("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 16),
                Font = Enum.Font.GothamSemibold,
                Text = pTitle,
                TextColor3 = Theme.TextPrimary,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = 1,
                Parent = card,
            })

            local contentLbl = create("TextLabel", {
                Name = "Content",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                Font = Enum.Font.Gotham,
                Text = pContent,
                TextColor3 = Theme.TextSecondary,
                TextSize = 12,
                TextWrapped = true,
                LineHeight = 1.25,
                TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = 2,
                Parent = card,
            })

            local ParagraphHandle = {}
            function ParagraphHandle:Set(newTitle, newContent)
                titleLbl.Text = tostring(newTitle)
                if newContent ~= nil then
                    contentLbl.Text = tostring(newContent)
                end
            end
            return ParagraphHandle
        end

        --// Component: ProfileCard
        function Tab:CreateProfileCard(profileConfig)
            local pcfg = profileConfig or {}
            local player = pcfg.Player or Players.LocalPlayer
            local hiddenByDefault = pcfg.Hidden == true

            local displayName = (player and player.DisplayName) or "Player"
            local userName = (player and player.Name) or "Unknown"
            local isMasked = hiddenByDefault

            local card = create("Frame", {
                Name = "ProfileCard",
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = Theme.Surface,
                LayoutOrder = nextOrder(),
                Parent = page,
            })
            addCorner(card, 11)
            addStroke(card, Theme.Border, 0.45, 1)
            addPadding(card, 14, 14, 14, 14)

            create("UIListLayout", {
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 12),
                Parent = card,
            })

            local topRow = create("Frame", {
                Name = "TopRow",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 74),
                LayoutOrder = 1,
                Parent = card,
            })

            local avatarHolder = create("Frame", {
                Name = "AvatarHolder",
                Size = UDim2.fromOffset(72, 72),
                Position = UDim2.fromOffset(0, 1),
                BackgroundColor3 = Theme.Card,
                ClipsDescendants = true,
                Parent = topRow,
            })
            addCorner(avatarHolder, 12)
            addStroke(avatarHolder, Theme.Accent, 0.55, 1.2)

            local avatarImg = create("ImageLabel", {
                Name = "AvatarImage",
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                Image = "",
                ScaleType = Enum.ScaleType.Crop,
                Parent = avatarHolder,
            })
            addCorner(avatarImg, 12)

            local onlineDot = create("Frame", {
                Name = "OnlineDot",
                AnchorPoint = Vector2.new(1, 1),
                Position = UDim2.new(1, -5, 1, -5),
                Size = UDim2.fromOffset(10, 10),
                BackgroundColor3 = Theme.Success,
                BorderSizePixel = 0,
                ZIndex = 3,
                Parent = avatarHolder,
            })
            addCorner(onlineDot, 99)
            addStroke(onlineDot, Theme.Surface, 0, 2)

            if player then
                task.spawn(function()
                    local ok, content = pcall(function()
                        return Players:GetUserThumbnailAsync(
                            player.UserId,
                            Enum.ThumbnailType.AvatarBust,
                            Enum.ThumbnailSize.Size100x100
                        )
                    end)
                    if ok and content and avatarImg and avatarImg.Parent then
                        avatarImg.Image = content
                    end
                end)
            end

            local infoCol = create("Frame", {
                Name = "InfoCol",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(86, 0),
                Size = UDim2.new(1, -128, 1, 0),
                Parent = topRow,
            })
            create("UIListLayout", {
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 3),
                Parent = infoCol,
            })

            local displayLbl = create("TextLabel", {
                Name = "DisplayName",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 20),
                Font = Enum.Font.GothamBold,
                Text = isMasked and "••••••••" or displayName,
                TextColor3 = Theme.TextPrimary,
                TextSize = 15,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                LayoutOrder = 1,
                Parent = infoCol,
            })

            local handleLbl = create("TextLabel", {
                Name = "Username",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 16),
                Font = Enum.Font.GothamMedium,
                Text = isMasked and "@••••••••" or ("@" .. userName),
                TextColor3 = Theme.TextSecondary,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                LayoutOrder = 2,
                Parent = infoCol,
            })

            local statusPill = create("Frame", {
                Name = "StatusPill",
                BackgroundColor3 = Theme.AccentSoft,
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.fromOffset(0, 18),
                LayoutOrder = 3,
                Parent = infoCol,
            })
            addCorner(statusPill, 5)
            addPadding(statusPill, 0, 7, 0, 7)

            create("TextLabel", {
                BackgroundTransparency = 1,
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.new(0, 0, 1, 0),
                Font = Enum.Font.GothamMedium,
                Text = "Connected",
                TextColor3 = Theme.Accent,
                TextSize = 10,
                Parent = statusPill,
            })

            local eyeBtn = create("TextButton", {
                Name = "EyeToggle",
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, 0, 0.5, 0),
                Size = UDim2.fromOffset(32, 32),
                BackgroundColor3 = Theme.Card,
                AutoButtonColor = false,
                Text = "",
                Parent = topRow,
            })
            addCorner(eyeBtn, 8)
            local eyeBtnStroke = addStroke(eyeBtn, Theme.Border, 0.45, 1)

            local eyeOutline = create("Frame", {
                Name = "EyeOutline",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(16, 10),
                BackgroundTransparency = 1,
                Parent = eyeBtn,
            })
            addCorner(eyeOutline, 99)
            local eyeOutlineStroke = addStroke(eyeOutline, isMasked and Theme.TextMuted or Theme.Accent, 0.1, 1.5)

            local eyePupil = create("Frame", {
                Name = "EyePupil",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(5, 5),
                BackgroundColor3 = Theme.Accent,
                BackgroundTransparency = isMasked and 1 or 0,
                BorderSizePixel = 0,
                Parent = eyeOutline,
            })
            addCorner(eyePupil, 99)

            local eyeSlash = create("Frame", {
                Name = "EyeSlash",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(18, 2),
                Rotation = -35,
                BackgroundColor3 = Theme.TextMuted,
                BackgroundTransparency = isMasked and 0 or 1,
                BorderSizePixel = 0,
                ZIndex = 3,
                Parent = eyeBtn,
            })
            addCorner(eyeSlash, 99)

            local function applyMaskState()
                if isMasked then
                    displayLbl.Text = "••••••••"
                    handleLbl.Text = "@••••••••"
                    tween(eyeOutlineStroke, TWEEN_FAST, { Color = Theme.TextMuted })
                    tween(eyePupil, TWEEN_FAST, { BackgroundTransparency = 1 })
                    tween(eyeSlash, TWEEN_FAST, { BackgroundTransparency = 0 })
                else
                    displayLbl.Text = displayName
                    handleLbl.Text = "@" .. userName
                    tween(eyeOutlineStroke, TWEEN_FAST, { Color = Theme.Accent })
                    tween(eyePupil, TWEEN_FAST, { BackgroundTransparency = 0 })
                    tween(eyeSlash, TWEEN_FAST, { BackgroundTransparency = 1 })
                end
            end

            eyeBtn.MouseEnter:Connect(function()
                tween(eyeBtn, TWEEN_FAST, { BackgroundColor3 = Theme.CardHover })
                tween(eyeBtnStroke, TWEEN_FAST, { Color = Theme.Accent, Transparency = 0.45 })
            end)

            eyeBtn.MouseLeave:Connect(function()
                tween(eyeBtn, TWEEN_FAST, { BackgroundColor3 = Theme.Card })
                tween(eyeBtnStroke, TWEEN_FAST, { Color = Theme.Border, Transparency = 0.45 })
            end)

            eyeBtn.MouseButton1Click:Connect(function()
                isMasked = not isMasked
                applyMaskState()
            end)

            create("Frame", {
                Name = "CardDivider",
                Size = UDim2.new(1, 0, 0, 1),
                BackgroundColor3 = Theme.Divider,
                BorderSizePixel = 0,
                LayoutOrder = 2,
                Parent = card,
            })

            local gameRow = create("Frame", {
                Name = "GameRow",
                BackgroundColor3 = Theme.Card,
                Size = UDim2.new(1, 0, 0, 44),
                LayoutOrder = 3,
                Parent = card,
            })
            addCorner(gameRow, 8)
            addStroke(gameRow, Theme.Border, 0.65, 1)
            addPadding(gameRow, 6, 12, 6, 12)

            create("UIListLayout", {
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 2),
                Parent = gameRow,
            })

            create("TextLabel", {
                Name = "PlayingTag",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 12),
                Font = Enum.Font.GothamBold,
                Text = "PLAYING",
                TextColor3 = Theme.TextMuted,
                TextSize = 9,
                TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = 1,
                Parent = gameRow,
            })

            local gameNameLbl = create("TextLabel", {
                Name = "GameName",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 16),
                Font = Enum.Font.GothamSemibold,
                Text = "Loading experience...",
                TextColor3 = Theme.TextPrimary,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                LayoutOrder = 2,
                Parent = gameRow,
            })

            task.spawn(function()
                local resolvedName = nil
                if game.PlaceId and game.PlaceId ~= 0 then
                    local ok, info = pcall(function()
                        return MarketplaceService:GetProductInfo(game.PlaceId)
                    end)
                    if ok and type(info) == "table" and info.Name then
                        resolvedName = info.Name
                    end
                end
                if not resolvedName or resolvedName == "" then
                    resolvedName = (game.Name ~= "" and game.Name) or "Roblox Experience"
                end
                if gameNameLbl and gameNameLbl.Parent then
                    gameNameLbl.Text = resolvedName
                end
            end)

            local ProfileHandle = {}
            function ProfileHandle:SetHidden(hidden)
                isMasked = hidden == true
                applyMaskState()
            end
            return ProfileHandle
        end

        --// Component: Dropdown (Modal Pop-up Style)
        function Tab:CreateDropdown(ddConfig)
            local dcfg = ddConfig or {}
            local ddName = dcfg.Name or "Dropdown"
            local options = dcfg.Options or {}
            local selected = dcfg.Default
            local callback = dcfg.Callback
            local isOpen = false
            local openId = 0

            local card = create("TextButton", {
                Name = "Dropdown_" .. ddName,
                Size = UDim2.new(1, 0, 0, 42),
                BackgroundColor3 = Theme.Card,
                AutoButtonColor = false,
                Text = "",
                LayoutOrder = nextOrder(),
                Parent = page,
            })
            addCorner(card, 9)
            local stroke = addStroke(card, Theme.Border, 0.5, 1)

            create("TextLabel", {
                Name = "Title",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(14, 0),
                Size = UDim2.new(0.55, -14, 1, 0),
                Font = Enum.Font.GothamSemibold,
                Text = ddName,
                TextColor3 = Theme.TextPrimary,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Parent = card,
            })

            local valuePill = create("Frame", {
                Name = "ValuePill",
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -12, 0.5, 0),
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.fromOffset(0, 24),
                BackgroundColor3 = Theme.AccentSoft,
                Parent = card,
            })
            addCorner(valuePill, 6)
            addStroke(valuePill, Theme.Accent, 0.65, 1)
            addPadding(valuePill, 0, 10, 0, 10)

            local valueLbl = create("TextLabel", {
                Name = "Value",
                BackgroundTransparency = 1,
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.new(0, 0, 1, 0),
                Font = Enum.Font.GothamMedium,
                Text = selected and tostring(selected) or "Select...",
                TextColor3 = Theme.Accent,
                TextSize = 11,
                Parent = valuePill,
            })

            local backdrop = create("TextButton", {
                Name = "DropdownOverlay_" .. ddName,
                Size = UDim2.fromScale(1, 1),
                Position = UDim2.fromOffset(0, 0),
                BackgroundColor3 = Color3.fromRGB(5, 7, 10),
                BackgroundTransparency = 1,
                AutoButtonColor = false,
                Text = "",
                Visible = false,
                ZIndex = 30,
                Parent = mainFrame,
            })

            local modal = create("TextButton", {
                Name = "Modal",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 14),
                Size = UDim2.fromOffset(310, 220),
                BackgroundColor3 = Theme.Surface,
                AutoButtonColor = false,
                Text = "",
                ClipsDescendants = true,
                ZIndex = 31,
                Parent = backdrop,
            })
            addCorner(modal, 12)
            addStroke(modal, Theme.Accent, 0.5, 1.2)

            local modalHeader = create("Frame", {
                Name = "Header",
                Size = UDim2.new(1, 0, 0, 42),
                BackgroundColor3 = Theme.Topbar,
                BorderSizePixel = 0,
                ZIndex = 32,
                Parent = modal,
            })

            create("Frame", {
                Name = "Divider",
                Size = UDim2.new(1, 0, 0, 1),
                Position = UDim2.new(0, 0, 1, -1),
                BackgroundColor3 = Theme.Divider,
                BorderSizePixel = 0,
                ZIndex = 33,
                Parent = modalHeader,
            })

            create("TextLabel", {
                Name = "ModalTitle",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(14, 0),
                Size = UDim2.new(1, -50, 1, 0),
                Font = Enum.Font.GothamBold,
                Text = ddName,
                TextColor3 = Theme.TextPrimary,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                ZIndex = 33,
                Parent = modalHeader,
            })

            local closeModalBtn = create("TextButton", {
                Name = "CloseBtn",
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -10, 0.5, 0),
                Size = UDim2.fromOffset(24, 24),
                BackgroundColor3 = Theme.Card,
                AutoButtonColor = false,
                Font = Enum.Font.GothamBold,
                Text = "X",
                TextColor3 = Theme.TextSecondary,
                TextSize = 12,
                ZIndex = 33,
                Parent = modalHeader,
            })
            addCorner(closeModalBtn, 6)

            local list = create("ScrollingFrame", {
                Name = "OptionList",
                BackgroundTransparency = 1,
                Position = UDim2.fromOffset(0, 42),
                Size = UDim2.new(1, 0, 1, -42),
                CanvasSize = UDim2.fromOffset(0, 0),
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                ScrollBarThickness = 3,
                ScrollBarImageColor3 = Theme.Accent,
                ScrollBarImageTransparency = 0.4,
                BorderSizePixel = 0,
                ZIndex = 32,
                Parent = modal,
            })
            addPadding(list, 8, 10, 10, 10)
            create("UIListLayout", {
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 5),
                Parent = list,
            })

            local optionItems = {}

            local function updateModalHeight()
                local n = #options
                local contentH = (n * 32) + (math.max(0, n - 1) * 5) + 18
                local finalH = math.clamp(42 + contentH, 105, 270)
                modal.Size = UDim2.fromOffset(310, finalH)
            end

            local function refreshHighlight()
                for opt, item in pairs(optionItems) do
                    local isSel = (opt == selected)
                    item.btn.BackgroundColor3 = isSel and Theme.AccentSoft or Theme.Card
                    item.stroke.Color = isSel and Theme.Accent or Theme.Border
                    item.stroke.Transparency = isSel and 0.45 or 0.65
                    item.label.TextColor3 = isSel and Theme.Accent or Theme.TextPrimary
                    item.dot.BackgroundTransparency = isSel and 0 or 1
                end
            end

            local function setOpen(state)
                isOpen = state
                openId = openId + 1
                local myId = openId

                if isOpen then
                    updateModalHeight()
                    backdrop.Visible = true
                    backdrop.BackgroundTransparency = 1
                    modal.Position = UDim2.new(0.5, 0, 0.5, 14)
                    tween(backdrop, TWEEN_FAST, { BackgroundTransparency = 0.42 })
                    tween(modal, TWEEN_SMOOTH, { Position = UDim2.fromScale(0.5, 0.5) })
                else
                    tween(modal, TWEEN_FAST, { Position = UDim2.new(0.5, 0, 0.5, 12) })
                    local fade = tween(backdrop, TWEEN_FAST, { BackgroundTransparency = 1 })
                    fade.Completed:Connect(function()
                        if openId == myId and not isOpen then
                            backdrop.Visible = false
                        end
                    end)
                end
            end

            local function selectOption(opt, silent)
                selected = opt
                valueLbl.Text = opt and tostring(opt) or "Select..."
                refreshHighlight()
                if not silent and callback then
                    task.spawn(function()
                        local ok, err = pcall(callback, selected)
                        if not ok then
                            warn("[ObsidianUI] Dropdown callback error (" .. ddName .. "): " .. tostring(err))
                        end
                    end)
                end
            end

            local function buildOptions()
                for _, item in pairs(optionItems) do
                    item.btn:Destroy()
                end
                optionItems = {}

                for i, opt in ipairs(options) do
                    local btn = create("TextButton", {
                        Name = "Option_" .. tostring(opt),
                        Size = UDim2.new(1, 0, 0, 32),
                        BackgroundColor3 = Theme.Card,
                        AutoButtonColor = false,
                        Text = "",
                        LayoutOrder = i,
                        ZIndex = 33,
                        Parent = list,
                    })
                    addCorner(btn, 8)
                    local optStroke = addStroke(btn, Theme.Border, 0.65, 1)

                    local dot = create("Frame", {
                        Name = "ActiveDot",
                        AnchorPoint = Vector2.new(0, 0.5),
                        Position = UDim2.new(0, 10, 0.5, 0),
                        Size = UDim2.fromOffset(6, 6),
                        BackgroundColor3 = Theme.Accent,
                        BackgroundTransparency = 1,
                        BorderSizePixel = 0,
                        ZIndex = 34,
                        Parent = btn,
                    })
                    addCorner(dot, 99)

                    local lbl = create("TextLabel", {
                        Name = "Label",
                        BackgroundTransparency = 1,
                        Position = UDim2.fromOffset(24, 0),
                        Size = UDim2.new(1, -34, 1, 0),
                        Font = Enum.Font.GothamMedium,
                        Text = tostring(opt),
                        TextColor3 = Theme.TextPrimary,
                        TextSize = 12,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        ZIndex = 34,
                        Parent = btn,
                    })

                    btn.MouseEnter:Connect(function()
                        if opt ~= selected then
                            tween(btn, TWEEN_FAST, { BackgroundColor3 = Theme.CardHover })
                        end
                    end)
                    btn.MouseLeave:Connect(function()
                        if opt ~= selected then
                            tween(btn, TWEEN_FAST, { BackgroundColor3 = Theme.Card })
                        end
                    end)
                    btn.MouseButton1Click:Connect(function()
                        selectOption(opt, false)
                        setOpen(false)
                    end)

                    optionItems[opt] = {
                        btn = btn,
                        stroke = optStroke,
                        label = lbl,
                        dot = dot,
                    }
                end

                updateModalHeight()
                refreshHighlight()
            end

            card.MouseEnter:Connect(function()
                tween(card, TWEEN_FAST, { BackgroundColor3 = Theme.CardHover })
                tween(stroke, TWEEN_FAST, { Color = Theme.Accent, Transparency = 0.55 })
            end)
            card.MouseLeave:Connect(function()
                tween(card, TWEEN_FAST, { BackgroundColor3 = Theme.Card })
                tween(stroke, TWEEN_FAST, { Color = Theme.Border, Transparency = 0.5 })
            end)
            card.MouseButton1Click:Connect(function()
                setOpen(true)
            end)

            closeModalBtn.MouseEnter:Connect(function()
                tween(closeModalBtn, TWEEN_FAST, { BackgroundColor3 = Theme.CardHover, TextColor3 = Theme.Danger })
            end)
            closeModalBtn.MouseLeave:Connect(function()
                tween(closeModalBtn, TWEEN_FAST, { BackgroundColor3 = Theme.Card, TextColor3 = Theme.TextSecondary })
            end)
            closeModalBtn.MouseButton1Click:Connect(function()
                setOpen(false)
            end)
            backdrop.MouseButton1Click:Connect(function()
                setOpen(false)
            end)

            buildOptions()

            local DropdownHandle = {}
            function DropdownHandle:Set(opt, silent)
                selectOption(opt, silent)
            end
            function DropdownHandle:Get()
                return selected
            end
            function DropdownHandle:Refresh(newOptions)
                options = newOptions or {}
                buildOptions()
            end
            return DropdownHandle
        end

        --// Component: Divider
        function Tab:CreateDivider()
            local holder = create("Frame", {
                Name = "Divider",
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, 10),
                LayoutOrder = nextOrder(),
                Parent = page,
            })
            create("Frame", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.fromScale(0, 0.5),
                Size = UDim2.new(1, 0, 0, 1),
                BackgroundColor3 = Theme.Divider,
                BorderSizePixel = 0,
                Parent = holder,
            })
        end

        table.insert(tabs, Tab)
        if #tabs == 1 then
            selectTab()
        end

        return Tab
    end

    tween(mainFrame, TWEEN_SMOOTH, { Position = savedMainPos })

    return Window
end


--// ==========================================
--// BASE TEMPLATE (Siap diisi fitur per game)
--// ==========================================
local Window = ObsidianUI:CreateWindow({
    Name = "ZORTS Hub",
    Subtitle = "v1.0",
    ToggleKey = Enum.KeyCode.K,
})

local HomeTab = Window:CreateTab("Home")
local MainTab = Window:CreateTab("Main")
local SettingsTab = Window:CreateTab("Settings")

-- Home Tab
HomeTab:CreateSection("Overview")
HomeTab:CreateProfileCard()

HomeTab:CreateButton({
    Name = "Reset Character",
    Description = "Respawns your local player character",
    Callback = function()
        local player = game:GetService("Players").LocalPlayer
        if player and player.Character then
            player.Character:BreakJoints()
        end
    end,
})

-- Main Tab (Contoh komponen — ganti/tambah sesuai game)
MainTab:CreateSection("Features")

MainTab:CreateToggle({
    Name = "Example Toggle",
    Description = "Contoh toggle on/off",
    Default = false,
    Callback = function(enabled)
        print("Toggle:", enabled)
    end,
})

MainTab:CreateDropdown({
    Name = "Example Dropdown",
    Options = { "Option 1", "Option 2", "Option 3" },
    Default = "Option 1",
    Callback = function(selected)
        print("Selected:", selected)
    end,
})

MainTab:CreateButton({
    Name = "Example Button",
    Description = "Contoh tombol dengan notifikasi",
    Callback = function()
        Window:Notify({
            Title = "Obsidian Hub",
            Content = "Button berhasil diklik!",
            Style = "Success",
        })
    end,
})

-- Settings Tab
SettingsTab:CreateSection("Interface")

SettingsTab:CreateLabel({
    Text = "Press K anytime to open or close this window.",
    Style = "Default",
})

SettingsTab:CreateLabel({
    Text = "Click - in the topbar to minimize to the live FPS & Ping pill.",
    Style = "Default",
})
