-- Factory: call with (CFG, callbacks) → returns UI module
-- callbacks = {
--   masterEnabled : () → bool
--   toggleMaster  : () → void
--   onESPOff      : () → void
-- }
-- Zero game logic here: only Roblox GUI instances + CFG writes + callback calls.
return function(CFG, callbacks)

    local UIS = game:GetService("UserInputService")

    -- All UIS-level connections collected here for clean teardown
    -- (instance-level connections die automatically with screenGui:Destroy)
    local conns = {}

    ----------------------------------------------------------------
    -- Palette
    ----------------------------------------------------------------
    local C = {
        BG         = Color3.fromRGB(18,  18,  24),
        TITLE_BG   = Color3.fromRGB(12,  12,  18),
        SECTION_BG = Color3.fromRGB(25,  25,  35),
        SECTION_H  = Color3.fromRGB(90, 130, 220),
        TOG_ON     = Color3.fromRGB(50,  200,  80),
        TOG_OFF    = Color3.fromRGB(200,  60,  60),
        TOG_TXT    = Color3.fromRGB(240, 240, 240),
        SLIDER_BG  = Color3.fromRGB(40,  40,  55),
        SLIDER_FG  = Color3.fromRGB(70,  110, 230),
        TEXT       = Color3.fromRGB(210, 210, 215),
        SUBTEXT    = Color3.fromRGB(150, 150, 160),
        BORDER     = Color3.fromRGB(40,  40,  60),
        CLOSE      = Color3.fromRGB(180,  50,  50),
    }

    local UI_W      = 300
    local PAD       = 10
    local uiVisible = true

    ----------------------------------------------------------------
    -- Root
    ----------------------------------------------------------------
    local guiParent = (gethui and gethui()) or game:GetService("CoreGui")

    local screenGui = Instance.new("ScreenGui")
    screenGui.Name              = "HE_UI"
    screenGui.ResetOnSpawn      = false
    screenGui.ZIndexBehavior    = Enum.ZIndexBehavior.Sibling
    screenGui.IgnoreGuiInset    = true
    screenGui.DisplayOrder      = 999
    screenGui.Parent            = guiParent

    local win = Instance.new("Frame")
    win.Size             = UDim2.new(0, UI_W, 0, 500)
    win.Position         = UDim2.new(0, 80, 0, 80)
    win.BackgroundColor3 = C.BG
    win.BorderSizePixel  = 0
    win.ClipsDescendants = false
    win.Parent           = screenGui
    Instance.new("UICorner", win).CornerRadius = UDim.new(0, 6)
    local ws = Instance.new("UIStroke", win)
    ws.Color = C.BORDER; ws.Thickness = 1

    ----------------------------------------------------------------
    -- Title bar
    ----------------------------------------------------------------
    local titleBar = Instance.new("Frame")
    titleBar.Size             = UDim2.new(1, 0, 0, 32)
    titleBar.BackgroundColor3 = C.TITLE_BG
    titleBar.BorderSizePixel  = 0
    titleBar.Parent           = win
    Instance.new("UICorner", titleBar).CornerRadius = UDim.new(0, 6)
    -- fills rounded-corner gap at bottom of title bar
    local tc = Instance.new("Frame", titleBar)
    tc.Size             = UDim2.new(1,0,0,8)
    tc.Position         = UDim2.new(0,0,1,-8)
    tc.BackgroundColor3 = C.TITLE_BG
    tc.BorderSizePixel  = 0

    local titleLbl = Instance.new("TextLabel", titleBar)
    titleLbl.Text                = "[HE] Cheat"
    titleLbl.Font                = Enum.Font.GothamBold
    titleLbl.TextSize            = 13
    titleLbl.TextColor3          = Color3.fromRGB(100,150,255)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Size                = UDim2.new(1,-50,1,0)
    titleLbl.Position            = UDim2.new(0,PAD,0,0)
    titleLbl.TextXAlignment      = Enum.TextXAlignment.Left

    local closeBtn = Instance.new("TextButton", titleBar)
    closeBtn.Text             = "×"
    closeBtn.Font             = Enum.Font.GothamBold
    closeBtn.TextSize         = 18
    closeBtn.TextColor3       = Color3.fromRGB(220,220,220)
    closeBtn.BackgroundColor3 = C.CLOSE
    closeBtn.Size             = UDim2.new(0,24,0,24)
    closeBtn.Position         = UDim2.new(1,-32,0.5,-12)
    closeBtn.BorderSizePixel  = 0
    closeBtn.AutoButtonColor  = false
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0,4)
    closeBtn.MouseButton1Click:Connect(function()
        uiVisible = false; win.Visible = false
    end)
    closeBtn.MouseEnter:Connect(function()
        closeBtn.BackgroundColor3 = Color3.fromRGB(220,70,70)
    end)
    closeBtn.MouseLeave:Connect(function()
        closeBtn.BackgroundColor3 = C.CLOSE
    end)

    ----------------------------------------------------------------
    -- Drag
    ----------------------------------------------------------------
    do
        local drag, ds, sp
        titleBar.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 then
                drag = true; ds = i.Position; sp = win.Position
            end
        end)
        table.insert(conns, UIS.InputChanged:Connect(function(i)
            if drag and i.UserInputType == Enum.UserInputType.MouseMovement then
                local d = i.Position - ds
                win.Position = UDim2.new(
                    sp.X.Scale, sp.X.Offset + d.X,
                    sp.Y.Scale, sp.Y.Offset + d.Y)
            end
        end))
        table.insert(conns, UIS.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 then
                drag = false
            end
        end))
    end

    ----------------------------------------------------------------
    -- Scroll container
    ----------------------------------------------------------------
    local scroll = Instance.new("ScrollingFrame", win)
    scroll.Size                  = UDim2.new(1,0,1,-32)
    scroll.Position              = UDim2.new(0,0,0,32)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel       = 0
    scroll.ScrollBarThickness    = 4
    scroll.ScrollBarImageColor3  = Color3.fromRGB(80,80,120)
    scroll.CanvasSize            = UDim2.new(0,0,0,0)
    scroll.AutomaticCanvasSize   = Enum.AutomaticSize.Y
    scroll.ClipsDescendants      = true

    local layout = Instance.new("UIListLayout", scroll)
    layout.FillDirection = Enum.FillDirection.Vertical
    layout.SortOrder     = Enum.SortOrder.LayoutOrder
    layout.Padding       = UDim.new(0,0)

    ----------------------------------------------------------------
    -- Layout helpers
    ----------------------------------------------------------------
    local lo = 0
    local function order() lo = lo + 1; return lo end

    local function row(h, bg)
        local f = Instance.new("Frame", scroll)
        f.Size             = UDim2.new(1,0,0,h)
        f.BackgroundColor3 = bg or C.BG
        f.BorderSizePixel  = 0
        f.LayoutOrder      = order()
        return f
    end

    local function sep() return row(1, C.BORDER) end

    local function sectionHeader(label)
        sep()
        local f = row(28, C.SECTION_BG)
        local accent = Instance.new("Frame", f)
        accent.Size             = UDim2.new(0,3,1,0)
        accent.BackgroundColor3 = C.SECTION_H
        accent.BorderSizePixel  = 0
        local lbl = Instance.new("TextLabel", f)
        lbl.Text                = label
        lbl.Font                = Enum.Font.GothamBold
        lbl.TextSize            = 12
        lbl.TextColor3          = C.SECTION_H
        lbl.BackgroundTransparency = 1
        lbl.Size                = UDim2.new(1,-PAD,1,0)
        lbl.Position            = UDim2.new(0,PAD+8,0,0)
        lbl.TextXAlignment      = Enum.TextXAlignment.Left
        sep()
    end

    local function makeToggle(label, init, cb)
        local f = row(32)
        local lbl = Instance.new("TextLabel", f)
        lbl.Text                = label
        lbl.Font                = Enum.Font.Gotham
        lbl.TextSize            = 12
        lbl.TextColor3          = C.TEXT
        lbl.BackgroundTransparency = 1
        lbl.Size                = UDim2.new(1,-70,1,0)
        lbl.Position            = UDim2.new(0,PAD,0,0)
        lbl.TextXAlignment      = Enum.TextXAlignment.Left

        local btn = Instance.new("TextButton", f)
        btn.Size            = UDim2.new(0,46,0,22)
        btn.Position        = UDim2.new(1,-(46+PAD),0.5,-11)
        btn.Font            = Enum.Font.GothamBold
        btn.TextSize        = 11
        btn.AutoButtonColor = false
        btn.BorderSizePixel = 0
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0,4)

        local state = init
        local function refresh()
            btn.Text             = state and "ON" or "OFF"
            btn.BackgroundColor3 = state and C.TOG_ON or C.TOG_OFF
            btn.TextColor3       = C.TOG_TXT
        end
        refresh()

        btn.MouseButton1Click:Connect(function()
            state = not state; refresh(); cb(state)
        end)
        btn.MouseEnter:Connect(function()
            btn.BackgroundColor3 = state and Color3.fromRGB(40,220,90)
                                           or Color3.fromRGB(220,70,70)
        end)
        btn.MouseLeave:Connect(function()
            btn.BackgroundColor3 = state and C.TOG_ON or C.TOG_OFF
        end)
    end

    local function makeSlider(label, min, max, default, step, dec, cb)
        dec = dec or 0
        local f = row(50)

        local topRow = Instance.new("Frame", f)
        topRow.Size                  = UDim2.new(1,0,0,20)
        topRow.BackgroundTransparency = 1

        local lbl = Instance.new("TextLabel", topRow)
        lbl.Text                = label
        lbl.Font                = Enum.Font.Gotham
        lbl.TextSize            = 12
        lbl.TextColor3          = C.SUBTEXT
        lbl.BackgroundTransparency = 1
        lbl.Size                = UDim2.new(0.6,0,1,0)
        lbl.Position            = UDim2.new(0,PAD,0,0)
        lbl.TextXAlignment      = Enum.TextXAlignment.Left

        local valLbl = Instance.new("TextLabel", topRow)
        valLbl.Font                = Enum.Font.GothamBold
        valLbl.TextSize            = 12
        valLbl.TextColor3          = C.SLIDER_FG
        valLbl.BackgroundTransparency = 1
        valLbl.Size                = UDim2.new(0.4,-PAD,1,0)
        valLbl.Position            = UDim2.new(0.6,0,0,0)
        valLbl.TextXAlignment      = Enum.TextXAlignment.Right

        local track = Instance.new("Frame", f)
        track.Size             = UDim2.new(1,-(PAD*2),0,8)
        track.Position         = UDim2.new(0,PAD,0,32)
        track.BackgroundColor3 = C.SLIDER_BG
        track.BorderSizePixel  = 0
        Instance.new("UICorner", track).CornerRadius = UDim.new(1,0)

        local fill = Instance.new("Frame", track)
        fill.BackgroundColor3 = C.SLIDER_FG
        fill.BorderSizePixel  = 0
        fill.Size             = UDim2.new(0,0,1,0)
        Instance.new("UICorner", fill).CornerRadius = UDim.new(1,0)

        local function setValue(v)
            if step then v = math.round(v / step) * step end
            v = math.clamp(v, min, max)
            fill.Size   = UDim2.new((v - min) / (max - min), 0, 1, 0)
            valLbl.Text = string.format("%." .. dec .. "f", v)
            cb(v)
        end
        setValue(default)

        local dragging = false
        local function fromX(x)
            local rel = math.clamp(
                (x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
            setValue(min + (max - min) * rel)
        end

        track.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 then
                dragging = true; fromX(i.Position.X)
            end
        end)
        table.insert(conns, UIS.InputChanged:Connect(function(i)
            if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then
                fromX(i.Position.X)
            end
        end))
        table.insert(conns, UIS.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 then
                dragging = false
            end
        end))
    end

    ----------------------------------------------------------------
    -- Master row
    ----------------------------------------------------------------
    do
        local f = row(44, C.SECTION_BG)
        local lbl = Instance.new("TextLabel", f)
        lbl.Text                = "MASTER"
        lbl.Font                = Enum.Font.GothamBold
        lbl.TextSize            = 12
        lbl.TextColor3          = C.TEXT
        lbl.BackgroundTransparency = 1
        lbl.Size                = UDim2.new(0,80,1,0)
        lbl.Position            = UDim2.new(0,PAD,0,0)
        lbl.TextXAlignment      = Enum.TextXAlignment.Left

        local btn = Instance.new("TextButton", f)
        btn.Size            = UDim2.new(1,-(80+PAD*2+10),0,28)
        btn.Position        = UDim2.new(0,80+PAD,0.5,-14)
        btn.Font            = Enum.Font.GothamBold
        btn.TextSize        = 12
        btn.AutoButtonColor = false
        btn.BorderSizePixel = 0
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0,4)

        local function refreshM()
            local on = callbacks.masterEnabled()
            btn.Text             = on and "✓  ENABLED" or "✕  DISABLED"
            btn.BackgroundColor3 = on and C.TOG_ON or C.TOG_OFF
            btn.TextColor3       = Color3.fromRGB(240,240,240)
        end
        refreshM()

        btn.MouseButton1Click:Connect(function()
            callbacks.toggleMaster(); refreshM()
        end)
        sep()
    end

    ----------------------------------------------------------------
    -- ESP section
    ----------------------------------------------------------------
    sectionHeader("  ESP")
    makeToggle("Enable ESP",   CFG.espEnabled,   function(v)
        CFG.espEnabled = v
        if not v then callbacks.onESPOff() end
    end)
    makeToggle("Boxes",        CFG.showBoxes,    function(v) CFG.showBoxes    = v end)
    makeToggle("Names",        CFG.showNames,    function(v) CFG.showNames    = v end)
    makeToggle("Health Bars",  CFG.showHealth,   function(v) CFG.showHealth   = v end)
    makeToggle("Distance",     CFG.showDistance, function(v) CFG.showDistance = v end)
    makeToggle("Skeleton",     CFG.showSkeleton, function(v) CFG.showSkeleton = v end)
    makeToggle("Team Check",   CFG.teamCheck,    function(v) CFG.teamCheck    = v end)
    makeSlider("Max Distance", 0, 2000, CFG.maxDistance, 50, 0, function(v)
        CFG.maxDistance = v
    end)

    ----------------------------------------------------------------
    -- Aimbot section
    ----------------------------------------------------------------
    sectionHeader("  AIMBOT")
    makeToggle("Enable Aimbot",   CFG.aimbotEnabled,    function(v) CFG.aimbotEnabled    = v end)
    makeToggle("Silent Aim",      CFG.silentAimEnabled, function(v) CFG.silentAimEnabled = v end)
    makeToggle("Show FOV Circle", CFG.showFovCircle,    function(v) CFG.showFovCircle    = v end)
    makeSlider("FOV Radius (px)", 10,   500, CFG.aimbotFov,    5,    0, function(v) CFG.aimbotFov    = v end)
    makeSlider("Smoothing", 0, 0.3, CFG.aimbotSmooth, 0.01, 2, function(v)
        CFG.aimbotSmooth = v
    end)

    ----------------------------------------------------------------
    -- Footer
    ----------------------------------------------------------------
    sep()
    do
        local f = row(26, C.SECTION_BG)
        local lbl = Instance.new("TextLabel", f)
        lbl.Text                = "Insert: show/hide UI   |   Q (hold): aim / silent"
        lbl.Font                = Enum.Font.Gotham
        lbl.TextSize            = 10
        lbl.TextColor3          = C.SUBTEXT
        lbl.BackgroundTransparency = 1
        lbl.Size                = UDim2.new(1,0,1,0)
        lbl.TextXAlignment      = Enum.TextXAlignment.Center
    end

    ----------------------------------------------------------------
    -- Insert key: show/hide
    ----------------------------------------------------------------
    table.insert(conns, UIS.InputBegan:Connect(function(input, gpe)
        if gpe then return end
        if input.KeyCode == CFG.uiToggleKey then
            uiVisible = not uiVisible
            win.Visible = uiVisible
        end
    end))

    ----------------------------------------------------------------
    -- Public API
    ----------------------------------------------------------------
    return {
        setVisible = function(v) uiVisible = v; win.Visible = v end,
        cleanup    = function()
            for _, c in ipairs(conns) do c:Disconnect() end
            table.clear(conns)
            pcall(function() screenGui:Destroy() end)
        end,
    }
end
