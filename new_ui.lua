-- ============================================================
-- Professional ESP + Aimbot for Roblox  —  UI Edition
-- Executor: UNC-compatible (Synapse X, KRNL, Fluxus, Celera…)
-- Insert: show/hide UI   |   Q (hold): aimbot
-- _G.HE_Cleanup() to unload
-- ============================================================

local CFG = {
    -- ── ESP ──────────────────────────────────────────────────
    espEnabled    = true,
    showBoxes     = true,
    showNames     = true,
    showHealth    = true,
    showDistance  = true,
    showSkeleton  = false,
    teamCheck     = false,
    maxDistance   = 1000,

    boxColor      = Color3.fromRGB(255,  60,  60),
    boxThickness  = 1,
    nameColor     = Color3.fromRGB(255, 255, 255),
    nameSize      = 14,
    healthHigh    = Color3.fromRGB( 50, 220,  50),
    healthLow     = Color3.fromRGB(220,  50,  50),
    healthBarW    = 4,
    skeletonColor = Color3.fromRGB(255, 180,   0),
    skeletonThick = 1,

    -- ── Aimbot ───────────────────────────────────────────────
    aimbotEnabled = true,
    aimbotKey     = Enum.KeyCode.Q,
    aimbotFov     = 150,
    aimbotSmooth  = 0.15,
    targetPart    = "Head",
    showFovCircle = true,
    fovColor      = Color3.fromRGB(255, 255, 255),
    fovThickness  = 1,

    -- ── Hotkeys ──────────────────────────────────────────────
    uiToggleKey   = Enum.KeyCode.Insert,
}

------------------------------------------------------------------------
-- Services
------------------------------------------------------------------------
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Camera      = workspace.CurrentCamera
local ScreenCenter = Camera.ViewportSize / 2

------------------------------------------------------------------------
-- State
------------------------------------------------------------------------
local masterEnabled = true
local uiVisible     = true
local playerBundles = {}

------------------------------------------------------------------------
-- Drawing helpers
------------------------------------------------------------------------
local function newSquare(filled, color, thickness, zindex)
    local d     = Drawing.new("Square")
    d.Filled    = filled
    d.Color     = color
    d.Thickness = thickness
    d.ZIndex    = zindex or 1
    d.Visible   = false
    return d
end

local function newText(size, color)
    local d   = Drawing.new("Text")
    d.Size    = size
    d.Color   = color
    d.Outline = true
    d.Center  = true
    d.Visible = false
    return d
end

local function newLine(color, thickness)
    local d     = Drawing.new("Line")
    d.Color     = color
    d.Thickness = thickness
    d.Visible   = false
    return d
end

------------------------------------------------------------------------
-- FOV circle
------------------------------------------------------------------------
local fovCircle        = Drawing.new("Circle")
fovCircle.NumSides     = 64
fovCircle.Thickness    = CFG.fovThickness
fovCircle.Filled       = false
fovCircle.Visible      = false

------------------------------------------------------------------------
-- Utility
------------------------------------------------------------------------
local function isAlive(char)
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0
end

local function sameTeam(player)
    if not CFG.teamCheck then return false end
    return LocalPlayer.Team ~= nil and LocalPlayer.Team == player.Team
end

local function lerpColor(a, b, t)
    return Color3.new(
        a.R + (b.R - a.R) * t,
        a.G + (b.G - a.G) * t,
        a.B + (b.B - a.B) * t
    )
end

local function w2s(world)
    local vp, on = Camera:WorldToViewportPoint(world)
    return Vector2.new(vp.X, vp.Y), on, vp.Z
end

------------------------------------------------------------------------
-- 2D bounding box
------------------------------------------------------------------------
local function charBounds(char)
    local head = char:FindFirstChild("Head")
    local hrp  = char:FindFirstChild("HumanoidRootPart")
    if not head or not hrp then return nil end

    local topW = head.Position + Vector3.new(0, head.Size.Y * 0.5, 0)
    local botW = hrp.Position  - Vector3.new(0, 3.5, 0)

    local topS, topOn, depth = w2s(topW)
    local botS, botOn         = w2s(botW)
    if not topOn or not botOn then return nil end

    local h = math.abs(botS.Y - topS.Y)
    local w = h * 0.5

    return {
        pos    = Vector2.new(topS.X - w * 0.5, topS.Y),
        size   = Vector2.new(w, h),
        center = Vector2.new(topS.X, (topS.Y + botS.Y) * 0.5),
        topSC  = topS,
        botSC  = botS,
        depth  = depth,
    }
end

------------------------------------------------------------------------
-- Skeleton
------------------------------------------------------------------------
local R15 = {
    {"Head","UpperTorso"},
    {"UpperTorso","LowerTorso"},
    {"LowerTorso","HumanoidRootPart"},
    {"UpperTorso","LeftUpperArm"},  {"LeftUpperArm","LeftLowerArm"},  {"LeftLowerArm","LeftHand"},
    {"UpperTorso","RightUpperArm"}, {"RightUpperArm","RightLowerArm"},{"RightLowerArm","RightHand"},
    {"LowerTorso","LeftUpperLeg"},  {"LeftUpperLeg","LeftLowerLeg"},  {"LeftLowerLeg","LeftFoot"},
    {"LowerTorso","RightUpperLeg"}, {"RightUpperLeg","RightLowerLeg"},{"RightLowerLeg","RightFoot"},
}
local R6 = {
    {"Head","Torso"},
    {"Torso","Left Arm"}, {"Torso","Right Arm"},
    {"Torso","Left Leg"}, {"Torso","Right Leg"},
}
local function bonePairs(char)
    return char:FindFirstChild("UpperTorso") and R15 or R6
end

------------------------------------------------------------------------
-- Bundle management
------------------------------------------------------------------------
local function allocate()
    return {
        boxOut = newSquare(false, Color3.new(0,0,0), CFG.boxThickness + 1, 1),
        boxIn  = newSquare(false, CFG.boxColor,       CFG.boxThickness,     2),
        hpBg   = newSquare(true,  Color3.fromRGB(40,0,0), 1, 1),
        hpFg   = newSquare(true,  CFG.healthHigh,         1, 2),
        name   = newText(CFG.nameSize,     CFG.nameColor),
        dist   = newText(CFG.nameSize - 2, Color3.fromRGB(200,200,200)),
        bones  = {},
    }
end

local function freeBundle(b)
    if not b then return end
    local function rm(d) if d and d.Remove then pcall(d.Remove, d) end end
    rm(b.boxOut); rm(b.boxIn); rm(b.hpBg); rm(b.hpFg); rm(b.name); rm(b.dist)
    for _, l in ipairs(b.bones) do rm(l) end
end

local function hideBundle(b)
    b.boxOut.Visible = false; b.boxIn.Visible = false
    b.hpBg.Visible   = false; b.hpFg.Visible  = false
    b.name.Visible   = false; b.dist.Visible   = false
    for _, l in ipairs(b.bones) do l.Visible = false end
end

local function ensureBones(b, n)
    while #b.bones < n do
        table.insert(b.bones, newLine(CFG.skeletonColor, CFG.skeletonThick))
    end
end

------------------------------------------------------------------------
-- Update player ESP
------------------------------------------------------------------------
local function updatePlayer(player, b)
    local char = player.Character
    if not masterEnabled or not CFG.espEnabled
       or not isAlive(char) or sameTeam(player)
    then
        hideBundle(b); return
    end

    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then hideBundle(b); return end

    local dist = (hrp.Position - Camera.CFrame.Position).Magnitude
    if CFG.maxDistance > 0 and dist > CFG.maxDistance then
        hideBundle(b); return
    end

    local bd = charBounds(char)
    if not bd then hideBundle(b); return end

    if CFG.showBoxes then
        b.boxOut.Position = bd.pos - Vector2.new(1, 1)
        b.boxOut.Size     = bd.size + Vector2.new(2, 2)
        b.boxOut.Visible  = true
        b.boxIn.Position  = bd.pos
        b.boxIn.Size      = bd.size
        b.boxIn.Visible   = true
    else
        b.boxOut.Visible = false; b.boxIn.Visible = false
    end

    local hum = char:FindFirstChildOfClass("Humanoid")
    if CFG.showHealth and hum then
        local pct  = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        local bx   = bd.pos.X - CFG.healthBarW - 2
        local barH = bd.size.Y
        b.hpBg.Position = Vector2.new(bx, bd.pos.Y)
        b.hpBg.Size     = Vector2.new(CFG.healthBarW, barH)
        b.hpBg.Visible  = true
        local fgH = barH * pct
        b.hpFg.Position = Vector2.new(bx, bd.pos.Y + barH - fgH)
        b.hpFg.Size     = Vector2.new(CFG.healthBarW, fgH)
        b.hpFg.Color    = lerpColor(CFG.healthLow, CFG.healthHigh, pct)
        b.hpFg.Visible  = true
    else
        b.hpBg.Visible = false; b.hpFg.Visible = false
    end

    if CFG.showNames then
        local label = (player.DisplayName ~= "") and player.DisplayName or player.Name
        b.name.Text     = label
        b.name.Position = Vector2.new(bd.center.X, bd.pos.Y - CFG.nameSize - 2)
        b.name.Visible  = true
    else
        b.name.Visible = false
    end

    if CFG.showDistance then
        b.dist.Text     = string.format("%.0f", dist)
        b.dist.Position = Vector2.new(bd.center.X, bd.botSC.Y + 2)
        b.dist.Visible  = true
    else
        b.dist.Visible = false
    end

    if CFG.showSkeleton then
        local pairs_ = bonePairs(char)
        ensureBones(b, #pairs_)
        for i, pair in ipairs(pairs_) do
            local pA = char:FindFirstChild(pair[1])
            local pB = char:FindFirstChild(pair[2])
            local ln = b.bones[i]
            if pA and pB then
                local sA, onA = w2s(pA.Position)
                local sB, onB = w2s(pB.Position)
                if onA and onB then
                    ln.From = sA; ln.To = sB; ln.Visible = true
                else
                    ln.Visible = false
                end
            else
                ln.Visible = false
            end
        end
        for i = #pairs_ + 1, #b.bones do b.bones[i].Visible = false end
    else
        for _, l in ipairs(b.bones) do l.Visible = false end
    end
end

------------------------------------------------------------------------
-- Aimbot
------------------------------------------------------------------------
local function findTarget()
    local best, bestDist = nil, math.huge
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer or sameTeam(player) then continue end
        local char = player.Character
        if not isAlive(char) then continue end
        local part = char:FindFirstChild(CFG.targetPart)
                  or char:FindFirstChild("HumanoidRootPart")
        if not part then continue end
        local ss, onScreen = w2s(part.Position)
        if not onScreen then continue end
        local d = (ss - ScreenCenter).Magnitude
        if d < CFG.aimbotFov and d < bestDist then
            bestDist = d; best = part
        end
    end
    return best
end

local function tickAimbot()
    if not masterEnabled or not CFG.aimbotEnabled then return end
    if not UserInputService:IsKeyDown(CFG.aimbotKey) then return end
    if UserInputService:GetFocusedTextBox() then return end

    local target = findTarget()
    if not target then return end

    local cur     = Camera.CFrame
    local desired = CFrame.lookAt(cur.Position, target.Position)
    Camera.CFrame = cur:Lerp(desired, CFG.aimbotSmooth)
end

------------------------------------------------------------------------
-- ══════════════════ UI SYSTEM ══════════════════
------------------------------------------------------------------------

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

local UI_W = 300
local PAD  = 10

-- Executor-safe parent
local guiParent = (gethui and gethui()) or game:GetService("CoreGui")

local screenGui = Instance.new("ScreenGui")
screenGui.Name              = "HE_UI"
screenGui.ResetOnSpawn      = false
screenGui.ZIndexBehavior    = Enum.ZIndexBehavior.Sibling
screenGui.IgnoreGuiInset    = true
screenGui.DisplayOrder      = 999
screenGui.Parent            = guiParent

-- Window
local win = Instance.new("Frame")
win.Size              = UDim2.new(0, UI_W, 0, 500)
win.Position          = UDim2.new(0, 80, 0, 80)
win.BackgroundColor3  = C.BG
win.BorderSizePixel   = 0
win.ClipsDescendants  = false
win.Parent            = screenGui
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 6)
local ws = Instance.new("UIStroke", win)
ws.Color = C.BORDER; ws.Thickness = 1

------------------------------------------------------------------------
-- Title bar
------------------------------------------------------------------------
local titleBar = Instance.new("Frame")
titleBar.Size             = UDim2.new(1, 0, 0, 32)
titleBar.BackgroundColor3 = C.TITLE_BG
titleBar.BorderSizePixel  = 0
titleBar.Parent           = win
Instance.new("UICorner", titleBar).CornerRadius = UDim.new(0, 6)
-- fill the bottom gap left by rounded corners
local tc = Instance.new("Frame", titleBar)
tc.Size = UDim2.new(1,0,0,8); tc.Position = UDim2.new(0,0,1,-8)
tc.BackgroundColor3 = C.TITLE_BG; tc.BorderSizePixel = 0

local titleLbl = Instance.new("TextLabel", titleBar)
titleLbl.Text = "[HE] Cheat"
titleLbl.Font = Enum.Font.GothamBold; titleLbl.TextSize = 13
titleLbl.TextColor3 = Color3.fromRGB(100,150,255)
titleLbl.BackgroundTransparency = 1
titleLbl.Size = UDim2.new(1,-50,1,0); titleLbl.Position = UDim2.new(0,PAD,0,0)
titleLbl.TextXAlignment = Enum.TextXAlignment.Left

local closeBtn = Instance.new("TextButton", titleBar)
closeBtn.Text = "×"; closeBtn.Font = Enum.Font.GothamBold; closeBtn.TextSize = 18
closeBtn.TextColor3 = Color3.fromRGB(220,220,220)
closeBtn.BackgroundColor3 = C.CLOSE
closeBtn.Size = UDim2.new(0,24,0,24)
closeBtn.Position = UDim2.new(1,-32,0.5,-12)
closeBtn.BorderSizePixel = 0; closeBtn.AutoButtonColor = false
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0,4)
closeBtn.MouseButton1Click:Connect(function()
    uiVisible = false; win.Visible = false
end)
closeBtn.MouseEnter:Connect(function() closeBtn.BackgroundColor3 = Color3.fromRGB(220,70,70) end)
closeBtn.MouseLeave:Connect(function() closeBtn.BackgroundColor3 = C.CLOSE end)

------------------------------------------------------------------------
-- Drag
------------------------------------------------------------------------
do
    local drag, ds, sp
    titleBar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then
            drag = true; ds = i.Position; sp = win.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if drag and i.UserInputType == Enum.UserInputType.MouseMovement then
            local d = i.Position - ds
            win.Position = UDim2.new(sp.X.Scale, sp.X.Offset+d.X, sp.Y.Scale, sp.Y.Offset+d.Y)
        end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then drag = false end
    end)
end

------------------------------------------------------------------------
-- Scrollable content
------------------------------------------------------------------------
local scroll = Instance.new("ScrollingFrame", win)
scroll.Size = UDim2.new(1,0,1,-32); scroll.Position = UDim2.new(0,0,0,32)
scroll.BackgroundTransparency = 1; scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.ScrollBarImageColor3 = Color3.fromRGB(80,80,120)
scroll.CanvasSize = UDim2.new(0,0,0,0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.ClipsDescendants = true

local layout = Instance.new("UIListLayout", scroll)
layout.FillDirection = Enum.FillDirection.Vertical
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0,0)

------------------------------------------------------------------------
-- Builder helpers
------------------------------------------------------------------------
local lo = 0
local function order() lo = lo + 1; return lo end

local function row(h, bg)
    local f = Instance.new("Frame", scroll)
    f.Size = UDim2.new(1,0,0,h)
    f.BackgroundColor3 = bg or C.BG
    f.BorderSizePixel = 0
    f.LayoutOrder = order()
    return f
end

local function sep()
    local f = row(1, C.BORDER); return f
end

local function sectionHeader(label)
    sep()
    local f = row(28, C.SECTION_BG)
    local accent = Instance.new("Frame", f)
    accent.Size = UDim2.new(0,3,1,0); accent.BackgroundColor3 = C.SECTION_H
    accent.BorderSizePixel = 0
    local lbl = Instance.new("TextLabel", f)
    lbl.Text = label; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 12
    lbl.TextColor3 = C.SECTION_H; lbl.BackgroundTransparency = 1
    lbl.Size = UDim2.new(1,-PAD,1,0); lbl.Position = UDim2.new(0,PAD+8,0,0)
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    sep()
end

local function makeToggle(label, init, cb)
    local f = row(32)
    local lbl = Instance.new("TextLabel", f)
    lbl.Text = label; lbl.Font = Enum.Font.Gotham; lbl.TextSize = 12
    lbl.TextColor3 = C.TEXT; lbl.BackgroundTransparency = 1
    lbl.Size = UDim2.new(1,-70,1,0); lbl.Position = UDim2.new(0,PAD,0,0)
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local btn = Instance.new("TextButton", f)
    btn.Size = UDim2.new(0,46,0,22); btn.Position = UDim2.new(1,-(46+PAD),0.5,-11)
    btn.Font = Enum.Font.GothamBold; btn.TextSize = 11
    btn.AutoButtonColor = false; btn.BorderSizePixel = 0
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0,4)

    local state = init
    local function refresh()
        btn.Text = state and "ON" or "OFF"
        btn.BackgroundColor3 = state and C.TOG_ON or C.TOG_OFF
        btn.TextColor3 = C.TOG_TXT
    end
    refresh()

    btn.MouseButton1Click:Connect(function() state = not state; refresh(); cb(state) end)
    btn.MouseEnter:Connect(function()
        btn.BackgroundColor3 = state and Color3.fromRGB(40,220,90) or Color3.fromRGB(220,70,70)
    end)
    btn.MouseLeave:Connect(function()
        btn.BackgroundColor3 = state and C.TOG_ON or C.TOG_OFF
    end)
end

local function makeSlider(label, min, max, default, step, dec, cb)
    dec = dec or 0
    local f = row(50)

    local topRow = Instance.new("Frame", f)
    topRow.Size = UDim2.new(1,0,0,20); topRow.BackgroundTransparency = 1

    local lbl = Instance.new("TextLabel", topRow)
    lbl.Text = label; lbl.Font = Enum.Font.Gotham; lbl.TextSize = 12
    lbl.TextColor3 = C.SUBTEXT; lbl.BackgroundTransparency = 1
    lbl.Size = UDim2.new(0.6,0,1,0); lbl.Position = UDim2.new(0,PAD,0,0)
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local valLbl = Instance.new("TextLabel", topRow)
    valLbl.Font = Enum.Font.GothamBold; valLbl.TextSize = 12
    valLbl.TextColor3 = C.SLIDER_FG; valLbl.BackgroundTransparency = 1
    valLbl.Size = UDim2.new(0.4,-PAD,1,0); valLbl.Position = UDim2.new(0.6,0,0,0)
    valLbl.TextXAlignment = Enum.TextXAlignment.Right

    local track = Instance.new("Frame", f)
    track.Size = UDim2.new(1,-(PAD*2),0,8); track.Position = UDim2.new(0,PAD,0,32)
    track.BackgroundColor3 = C.SLIDER_BG; track.BorderSizePixel = 0
    Instance.new("UICorner", track).CornerRadius = UDim.new(1,0)

    local fill = Instance.new("Frame", track)
    fill.BackgroundColor3 = C.SLIDER_FG; fill.BorderSizePixel = 0
    fill.Size = UDim2.new(0,0,1,0)
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1,0)

    local function setValue(v)
        if step then v = math.round(v / step) * step end
        v = math.clamp(v, min, max)
        local t = (v - min) / (max - min)
        fill.Size = UDim2.new(t, 0, 1, 0)
        valLbl.Text = string.format("%." .. dec .. "f", v)
        cb(v)
    end
    setValue(default)

    local dragging = false
    local function fromX(x)
        local rel = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        setValue(min + (max - min) * rel)
    end

    track.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true; fromX(i.Position.X)
        end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then
            fromX(i.Position.X)
        end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)
end

------------------------------------------------------------------------
-- Master row
------------------------------------------------------------------------
do
    local f = row(44, C.SECTION_BG)
    local lbl = Instance.new("TextLabel", f)
    lbl.Text = "MASTER"; lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 12
    lbl.TextColor3 = C.TEXT; lbl.BackgroundTransparency = 1
    lbl.Size = UDim2.new(0,80,1,0); lbl.Position = UDim2.new(0,PAD,0,0)
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local btn = Instance.new("TextButton", f)
    btn.Size = UDim2.new(1,-(80+PAD*2+10),0,28)
    btn.Position = UDim2.new(0,80+PAD,0.5,-14)
    btn.Font = Enum.Font.GothamBold; btn.TextSize = 12
    btn.AutoButtonColor = false; btn.BorderSizePixel = 0
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0,4)

    local function refreshM()
        btn.Text = masterEnabled and "✓  ENABLED" or "✕  DISABLED"
        btn.BackgroundColor3 = masterEnabled and C.TOG_ON or C.TOG_OFF
        btn.TextColor3 = Color3.fromRGB(240,240,240)
    end
    refreshM()

    btn.MouseButton1Click:Connect(function()
        masterEnabled = not masterEnabled
        if not masterEnabled then
            for _, b in pairs(playerBundles) do hideBundle(b) end
            fovCircle.Visible = false
        end
        refreshM()
    end)
    sep()
end

------------------------------------------------------------------------
-- ESP section
------------------------------------------------------------------------
sectionHeader("  ESP")

makeToggle("Enable ESP", CFG.espEnabled, function(v)
    CFG.espEnabled = v
    if not v then for _, b in pairs(playerBundles) do hideBundle(b) end end
end)
makeToggle("Boxes",       CFG.showBoxes,    function(v) CFG.showBoxes    = v end)
makeToggle("Names",       CFG.showNames,    function(v) CFG.showNames    = v end)
makeToggle("Health Bars", CFG.showHealth,   function(v) CFG.showHealth   = v end)
makeToggle("Distance",    CFG.showDistance, function(v) CFG.showDistance = v end)
makeToggle("Skeleton",    CFG.showSkeleton, function(v) CFG.showSkeleton = v end)
makeToggle("Team Check",  CFG.teamCheck,    function(v) CFG.teamCheck    = v end)
makeSlider("Max Distance", 0, 2000, CFG.maxDistance, 50, 0, function(v)
    CFG.maxDistance = v
end)

------------------------------------------------------------------------
-- Aimbot section
------------------------------------------------------------------------
sectionHeader("  AIMBOT")

makeToggle("Enable Aimbot",   CFG.aimbotEnabled, function(v) CFG.aimbotEnabled = v end)
makeToggle("Show FOV Circle", CFG.showFovCircle, function(v) CFG.showFovCircle = v end)
makeSlider("FOV Radius (px)", 10, 500, CFG.aimbotFov, 5, 0, function(v)
    CFG.aimbotFov = v
end)
makeSlider("Smoothing", 0.01, 1.0, CFG.aimbotSmooth, 0.01, 2, function(v)
    CFG.aimbotSmooth = v
end)

------------------------------------------------------------------------
-- Footer
------------------------------------------------------------------------
sep()
do
    local f = row(26, C.SECTION_BG)
    local lbl = Instance.new("TextLabel", f)
    lbl.Text = "Insert: show/hide UI   |   Q (hold): aim"
    lbl.Font = Enum.Font.Gotham; lbl.TextSize = 10
    lbl.TextColor3 = C.SUBTEXT; lbl.BackgroundTransparency = 1
    lbl.Size = UDim2.new(1,0,1,0); lbl.TextXAlignment = Enum.TextXAlignment.Center
end

------------------------------------------------------------------------
-- ══════════════════ END UI ══════════════════
------------------------------------------------------------------------

------------------------------------------------------------------------
-- Render loop
------------------------------------------------------------------------
local renderConn = RunService.RenderStepped:Connect(function()
    Camera       = workspace.CurrentCamera
    ScreenCenter = Camera.ViewportSize / 2

    for player, bundle in pairs(playerBundles) do
        updatePlayer(player, bundle)
    end

    tickAimbot()

    fovCircle.Visible  = masterEnabled and CFG.aimbotEnabled and CFG.showFovCircle
    fovCircle.Position = ScreenCenter
    fovCircle.Radius   = CFG.aimbotFov
    fovCircle.Color    = CFG.fovColor
end)

------------------------------------------------------------------------
-- Player management
------------------------------------------------------------------------
local function addPlayer(p)
    if p == LocalPlayer then return end
    playerBundles[p] = allocate()
end

local function removePlayer(p)
    local b = playerBundles[p]
    if b then freeBundle(b); playerBundles[p] = nil end
end

for _, p in ipairs(Players:GetPlayers()) do addPlayer(p) end
Players.PlayerAdded:Connect(addPlayer)
Players.PlayerRemoving:Connect(removePlayer)

------------------------------------------------------------------------
-- UI toggle (Insert)
------------------------------------------------------------------------
UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == CFG.uiToggleKey then
        uiVisible = not uiVisible
        win.Visible = uiVisible
    end
end)

------------------------------------------------------------------------
-- Cleanup
------------------------------------------------------------------------
_G.HE_Cleanup = function()
    renderConn:Disconnect()
    for p, b in pairs(playerBundles) do
        freeBundle(b); playerBundles[p] = nil
    end
    pcall(function() fovCircle:Remove() end)
    pcall(function() screenGui:Destroy() end)
    print("[HE] Unloaded.")
end

print("[HE] Loaded — Insert: show/hide UI | Q (hold): aim")
