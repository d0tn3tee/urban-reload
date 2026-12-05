--[[
  NEMESIS  |  Universal ESP + Silent Aim  |  Lebrel-style UI
  ─────────────────────────────────────────────────────────────────
  Combining bugs fixed (CB-01 … CB-12) – see table in script notes
  Single-script bugs also fixed (SB-01 … SB-08 from prior session)
]]

-- ── Services (CB-02: unified, no duplicates) ──────────────────────
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local CoreGui          = game:GetService("CoreGui")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer      = Players.LocalPlayer
local Camera           = workspace.CurrentCamera

-- ── Aliases (CB-07: dead aliases removed) ─────────────────────────
local mathfloor = math.floor
local mathclamp = math.clamp
local Color3RGB = Color3.fromRGB
local V2        = Vector2.new
local V3        = Vector3.new
local DrawNew   = Drawing.new

-- ── Lebrel-inspired theme ─────────────────────────────────────────
local Theme = {
    Bg      = Color3RGB(228, 244, 228),   -- mint green page bg
    Panel   = Color3RGB(250, 255, 250),   -- white card
    Row     = Color3RGB(240, 251, 240),   -- row bg
    Accent  = Color3RGB(38,  182,  72),   -- Lebrel green
    Text    = Color3RGB(8,   8,    8),    -- near-black
    TextDim = Color3RGB(100, 116, 100),   -- muted
    Border  = Color3RGB(188, 218, 188),   -- green-tinted border
    Red     = Color3RGB(210, 55,  55),
    TogOff  = Color3RGB(195, 212, 195),   -- pill bg when off
    White   = Color3RGB(255, 255, 255),
}

-- ── Unified config ────────────────────────────────────────────────
local Config = {
    ESP = {
        Enabled   = true,  TeamCheck = false,
        MaxDist   = 0,     FontSize  = 13,  Font = 2,
        Name      = { Enabled = true,  Outline = true,  DisplayNames = true,
                       Color = Color3RGB(255,255,255) },
        Box       = { Enabled = true,  Outline = true,  Color = Color3RGB(255,255,255) },
        FilledBox = { Enabled = true,  Transparency = 0.5, Color = Color3RGB(255,255,255) },
        HealthBar = { Enabled = true,  Size = 3,   Outline = true },
        HealthText= { Enabled = true,  Outline = true,  Color = Color3RGB(255,255,255) },
        Distance  = { Enabled = true,  Outline = true,  Color = Color3RGB(255,255,255) },
        ViewAngle = { Enabled = true,  Size = 10,  Color = Color3RGB(255,255,255) },
        Weapon    = { Enabled = true,  Outline = true,  Color = Color3RGB(255,255,255) },
    },
    Chams = {
        Enabled             = false,  TeamCheck           = false,
        Outline             = false,  FillColor           = Color3RGB(255,255,255),
        OutlineColor        = Color3RGB(0,0,0),
        FillTransparency    = 0,      OutlineTransparency = 0,
        AutoColor           = false,
        AutoColorOutline    = false,  -- CB-06: was missing; outline autocolor always failed
        VisibleColor        = Color3RGB(0,255,0),
        InvisibleColor      = Color3RGB(255,0,0),
    },
    Silent = {
        Enabled     = false,  UseFOV      = true,
        MaxDistance = 350,    TeamCheck   = true,
        WallCheck   = false,  Part        = "Head",
        HitChance   = 100,    FOV         = 130,
    },
}

-- ══════════════════════════════════════════════════════════════════
--  ESP CORE
-- ══════════════════════════════════════════════════════════════════

local espPlayers = {}

local function NewDraw(drawType, props)
    local d = DrawNew(drawType)
    for k, v in next, props or {} do d[k] = v end
    return d
end

local function NewCham(props)
    local h = Instance.new("Highlight", CoreGui)
    for k, v in next, props or {} do h[k] = v end
    return h
end

-- SB-05 / CB-10: RaycastParams cached at module level (not per-call)
local wallRp = RaycastParams.new()
wallRp.FilterType = Enum.RaycastFilterType.Exclude

local function WallVisible(part, char)
    local filter = {}
    if LocalPlayer.Character then table.insert(filter, LocalPlayer.Character) end
    if char then table.insert(filter, char) end
    wallRp.FilterDescendantsInstances = filter
    local origin = Camera.CFrame.Position
    local result = workspace:Raycast(origin, part.Position - origin, wallRp)
    if not result then return true end
    local h = result.Instance.Parent:FindFirstChildOfClass("Humanoid")
        or result.Instance.Parent.Parent:FindFirstChildOfClass("Humanoid")
    return h ~= nil and h.Parent == part.Parent
end

local function IsEnemy(player)
    return LocalPlayer.TeamColor ~= player.TeamColor
end

local function MakePlayerEntry(player)
    local cc = Config.Chams
    espPlayers[player] = {
        name            = NewDraw("Text",   { Color = Color3RGB(255,255,255), Outline = true,  Center = true, Size = 13, Font = 2 }),
        filledbox       = NewDraw("Square", { Color = Color3RGB(255,255,255), Thickness = 1,  Filled = true }),
        boxOutline      = NewDraw("Square", { Color = Color3RGB(0,0,0),       Thickness = 3 }),
        box             = NewDraw("Square", { Color = Color3RGB(255,255,255), Thickness = 1 }),
        healthBarOutline= NewDraw("Line",   { Color = Color3RGB(0,0,0),       Thickness = 3 }),
        healthBar       = NewDraw("Line",   { Color = Color3RGB(0,255,0),     Thickness = 1 }),
        healthText      = NewDraw("Text",   { Color = Color3RGB(255,255,255), Outline = true, Center = true, Size = 13, Font = 2 }),
        distance        = NewDraw("Text",   { Color = Color3RGB(255,255,255), Outline = true, Center = true, Size = 13, Font = 2 }),
        viewAngle       = NewDraw("Line",   { Color = Color3RGB(255,255,255), Thickness = 1 }),
        weapon          = NewDraw("Text",   { Color = Color3RGB(255,255,255), Outline = true, Center = true, Size = 13, Font = 2 }),
        cham            = NewCham({
            FillColor           = cc.FillColor,
            OutlineColor        = cc.OutlineColor,
            FillTransparency    = cc.FillTransparency,
            OutlineTransparency = cc.OutlineTransparency,
        }),
    }
end

local function HideDrawings(e)
    e.name.Visible            = false
    e.boxOutline.Visible      = false
    e.box.Visible             = false
    e.filledbox.Visible       = false
    e.healthBarOutline.Visible= false
    e.healthBar.Visible       = false
    e.healthText.Visible      = false
    e.distance.Visible        = false
    e.viewAngle.Visible       = false
    e.weapon.Visible          = false
end

for _, p in ipairs(Players:GetPlayers()) do
    if p ~= LocalPlayer then MakePlayerEntry(p) end
end

-- SB-02: guard IsA("Player") + exclude self
Players.ChildAdded:Connect(function(child)
    if child:IsA("Player") and child ~= LocalPlayer then
        MakePlayerEntry(child)
    end
end)

Players.PlayerRemoving:Connect(function(player)
    local entry = espPlayers[player]
    if not entry then return end
    -- CB-12: clear Adornee so Highlight doesn't linger on the removed character
    pcall(function()
        entry.cham.Enabled  = false
        entry.cham.Adornee  = nil
        entry.cham:Destroy()
    end)
    for key, obj in pairs(entry) do
        if key ~= "cham" then
            pcall(function() obj:Remove() end)
        end
    end
    espPlayers[player] = nil
end)

local ESP_Connection
ESP_Connection = RunService.RenderStepped:Connect(function()
    local cfg  = Config.ESP
    local cc   = Config.Chams
    local localChar = LocalPlayer.Character
    local localHRP  = localChar and localChar:FindFirstChild("HumanoidRootPart")  -- SB-03

    for player, e in pairs(espPlayers) do
        local char = player.Character
        local hum  = char and char:FindFirstChildOfClass("Humanoid")
        local hrp  = char and char:FindFirstChild("HumanoidRootPart")
        local head = char and char:FindFirstChild("Head")

        local withinDist = cfg.MaxDist == 0 or (
            localHRP and hrp and
            (hrp.Position - localHRP.Position).Magnitude < cfg.MaxDist
        )

        if char and hum and hrp and head and hum.Health > 0 and withinDist then

            -- CB-09: Highlight is 3D — no onScreen gate here
            if cc.Enabled then
                local vis = WallVisible(head, char)
                e.cham.Adornee  = char
                e.cham.FillColor = cc.AutoColor
                    and (vis and cc.VisibleColor or cc.InvisibleColor)
                    or cc.FillColor
                -- CB-06: AutoColorOutline now defined and checked
                e.cham.OutlineColor = (cc.AutoColor and cc.AutoColorOutline)
                    and (vis and cc.VisibleColor or cc.InvisibleColor)
                    or cc.OutlineColor
                e.cham.FillTransparency    = cc.FillTransparency
                e.cham.OutlineTransparency = cc.Outline and cc.OutlineTransparency or 1
                e.cham.Enabled = not (cc.TeamCheck and not IsEnemy(player))
            else
                e.cham.Enabled = false
            end

            local sVec, onScreen = Camera:WorldToViewportPoint(hrp.Position)
            if not (onScreen and cfg.Enabled) then
                HideDrawings(e)
                continue
            end

            -- SB-04: unified team check; previously show-branch was missing boxOutline/healthBarOutline
            if cfg.TeamCheck and not IsEnemy(player) then
                HideDrawings(e)
                continue
            end

            local sY      = (Camera:WorldToViewportPoint(hrp.Position - V3(0,3,0)).Y
                           - Camera:WorldToViewportPoint(hrp.Position + V3(0,2.6,0)).Y) / 2
            local BoxSize = V2(mathfloor(sY*1.5), mathfloor(sY*1.9))
            local BoxPos  = V2(mathfloor(sVec.X - sY*0.75), mathfloor(sVec.Y - sY*0.8))
            local bottomY = BoxPos.Y + BoxSize.Y + 1

            -- Name
            if cfg.Name.Enabled then
                e.name.Text     = cfg.Name.DisplayNames and player.DisplayName or player.Name
                e.name.Position = V2(BoxPos.X + BoxSize.X*0.5, BoxPos.Y - 16)
                e.name.Color    = cfg.Name.Color
                e.name.Outline  = cfg.Name.Outline
                e.name.Font     = cfg.Font
                e.name.Size     = cfg.FontSize
                e.name.Visible  = true
            else e.name.Visible = false end

            -- Distance
            if cfg.Distance.Enabled and localHRP then
                e.distance.Text     = "[" .. mathfloor((hrp.Position - localHRP.Position).Magnitude) .. "m]"
                e.distance.Position = V2(BoxPos.X + BoxSize.X*0.5, bottomY)
                e.distance.Color    = cfg.Distance.Color
                e.distance.Outline  = cfg.Distance.Outline
                e.distance.Font     = cfg.Font
                e.distance.Size     = cfg.FontSize
                e.distance.Visible  = true
                bottomY = bottomY + 15
            else e.distance.Visible = false end

            -- Filled box
            if cfg.FilledBox.Enabled then
                e.filledbox.Size         = BoxSize - V2(2,2)
                e.filledbox.Position     = BoxPos + V2(1,1)
                e.filledbox.Color        = cfg.FilledBox.Color
                e.filledbox.Transparency = cfg.FilledBox.Transparency
                e.filledbox.Visible      = true
            else e.filledbox.Visible = false end

            -- Box
            if cfg.Box.Enabled then
                e.boxOutline.Size     = BoxSize
                e.boxOutline.Position = BoxPos
                e.boxOutline.Visible  = cfg.Box.Outline
                e.box.Size            = BoxSize
                e.box.Position        = BoxPos
                e.box.Color           = cfg.Box.Color
                e.box.Visible         = true
            else
                e.boxOutline.Visible = false
                e.box.Visible        = false
            end

            -- Health bar (guarded against MaxHealth == 0)
            if cfg.HealthBar.Enabled and hum.MaxHealth > 0 then
                local ratio = mathclamp(hum.Health / hum.MaxHealth, 0, 1)
                local barX  = BoxPos.X - 5
                e.healthBar.From      = V2(barX, BoxPos.Y + BoxSize.Y)
                e.healthBar.To        = V2(barX, BoxPos.Y + BoxSize.Y - ratio * BoxSize.Y)
                e.healthBar.Color     = Color3RGB(mathfloor(255*(1-ratio)), mathfloor(255*ratio), 0)
                e.healthBar.Thickness = cfg.HealthBar.Size
                e.healthBar.Visible   = true
                -- SB-06: outline spans full bar column height
                e.healthBarOutline.From      = V2(barX, BoxPos.Y + BoxSize.Y + 1)
                e.healthBarOutline.To        = V2(barX, BoxPos.Y - 1)
                e.healthBarOutline.Thickness = cfg.HealthBar.Size + 2
                e.healthBarOutline.Visible   = cfg.HealthBar.Outline
            else
                e.healthBar.Visible        = false
                e.healthBarOutline.Visible = false
            end

            -- Health text
            if cfg.HealthText.Enabled and hum.MaxHealth > 0 then
                e.healthText.Text     = tostring(mathfloor(hum.Health/hum.MaxHealth*100 + 0.5))
                e.healthText.Position = V2(BoxPos.X - 20, BoxPos.Y)
                e.healthText.Color    = cfg.HealthText.Color
                e.healthText.Outline  = cfg.HealthText.Outline
                e.healthText.Font     = cfg.Font
                e.healthText.Size     = cfg.FontSize
                e.healthText.Visible  = true
            else e.healthText.Visible = false end

            -- View angle (SB-08: LookVector not lookVector)
            if cfg.ViewAngle.Enabled then
                local hp  = Camera:WorldToViewportPoint(head.CFrame.p)
                local hlp = Camera:WorldToViewportPoint(
                    (head.CFrame + head.CFrame.LookVector * cfg.ViewAngle.Size).p
                )
                e.viewAngle.From    = V2(hp.X,  hp.Y)
                e.viewAngle.To      = V2(hlp.X, hlp.Y)
                e.viewAngle.Color   = cfg.ViewAngle.Color
                e.viewAngle.Visible = true
            else e.viewAngle.Visible = false end

            -- Weapon (SB-07: .Name directly, not tostring(tool))
            if cfg.Weapon.Enabled then
                local tool = char:FindFirstChildOfClass("Tool")
                e.weapon.Text     = tool and tool.Name or "Hands"
                e.weapon.Position = V2(BoxPos.X + BoxSize.X + e.weapon.TextBounds.X*0.5 + 3, BoxPos.Y - 3)
                e.weapon.Color    = cfg.Weapon.Color
                e.weapon.Outline  = cfg.Weapon.Outline
                e.weapon.Font     = cfg.Font
                e.weapon.Size     = cfg.FontSize
                e.weapon.Visible  = true
            else e.weapon.Visible = false end

        else
            HideDrawings(e)
            e.cham.Enabled = false
        end
    end
end)

-- ══════════════════════════════════════════════════════════════════
--  SILENT AIM
-- ══════════════════════════════════════════════════════════════════

local function getAimPart(char, partName)
    if partName == "HumanoidRootPart" then
        return char:FindFirstChild("HumanoidRootPart")
    elseif partName == "UpperTorso" then
        return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    end
    return char:FindFirstChild("Head")
end

-- CB-10: RaycastParams cached
local silentRp = RaycastParams.new()
silentRp.FilterType = Enum.RaycastFilterType.Exclude

local function silentVizCheck(part, char)
    if not Config.Silent.WallCheck then return true end
    local filter = {}
    if LocalPlayer.Character then table.insert(filter, LocalPlayer.Character) end
    if char then table.insert(filter, char) end
    silentRp.FilterDescendantsInstances = filter
    local origin = Camera.CFrame.Position
    local result = workspace:Raycast(origin, part.Position - origin, silentRp)
    return result == nil
end

local function getSilentTarget()
    local cfg = Config.Silent
    if not cfg.Enabled then return nil end
    if cfg.HitChance < 100 and math.random(1,100) > cfg.HitChance then return nil end

    local closest, best = nil, cfg.UseFOV and cfg.FOV or math.huge
    local center = V2(Camera.ViewportSize.X * 0.5, Camera.ViewportSize.Y * 0.5)
    local camPos = Camera.CFrame.Position

    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end

        -- CB-11: guard nil Team; nil==nil is true in Lua, would skip everyone
        if cfg.TeamCheck then
            local myT    = LocalPlayer.Team
            local theirT = player.Team
            if myT ~= nil and theirT ~= nil and myT == theirT then continue end
        end

        local char = player.Character
        if not char then continue end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then continue end

        local part = getAimPart(char, cfg.Part)
        if not part then continue end
        if (part.Position - camPos).Magnitude > cfg.MaxDistance then continue end

        local screen, onScreen = Camera:WorldToViewportPoint(part.Position)
        if not onScreen or screen.Z <= 0 then continue end

        local dist2d = (V2(screen.X, screen.Y) - center).Magnitude
        if cfg.UseFOV and dist2d > cfg.FOV then continue end
        if dist2d >= best then continue end

        if silentVizCheck(part, char) then
            closest = part
            best    = dist2d
        end
    end
    return closest
end

local silentHooked      = false
local silentOldNamecall = nil

local function ensureSilentHook()
    if silentHooked then return true end
    if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
        return false
    end
    local ok = pcall(function()
        silentOldNamecall = hookmetamethod(Camera, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if (method == "ViewportPointToRay" or method == "ScreenPointToRay")
                and self == Camera and Config.Silent.Enabled then
                local ok2, target = pcall(getSilentTarget)
                if ok2 and target and target.Parent then
                    local origin = Camera.CFrame.Position
                    local jitter = V3(
                        (math.random()-0.5)*0.06,
                        (math.random()-0.5)*0.05,
                        (math.random()-0.5)*0.06
                    )
                    local aimPos = target.Position + jitter
                    -- Ray.new here is intentional: returning a Ray object the engine expects
                    return Ray.new(origin, (aimPos - origin).Unit * 1000)
                end
            end
            return silentOldNamecall(self, ...)
        end)
    end)
    if ok then silentHooked = true end
    return ok
end

-- CB-05: restore original namecall on unload
local function restoreSilentHook()
    if silentHooked and silentOldNamecall and type(hookmetamethod) == "function" then
        pcall(function()
            hookmetamethod(Camera, "__namecall", silentOldNamecall)
        end)
        silentHooked      = false
        silentOldNamecall = nil
    end
end

-- ══════════════════════════════════════════════════════════════════
--  GUI BOOTSTRAP
-- ══════════════════════════════════════════════════════════════════

-- Kill any previous instances of this script's GUIs
pcall(function()
    local function nuke(parent)
        for _, g in ipairs(parent:GetChildren()) do
            if g.Name == "NemesisGUI" or g.Name == "NemesisLoader"
                or g.Name == "SilentAimOpenSourceMini" then
                g:Destroy()
            end
        end
    end
    nuke(CoreGui)
    if gethui then pcall(function() nuke(gethui()) end) end
end)

local function parentGui(g)
    local ok = pcall(function()
        g.Parent = gethui and gethui() or CoreGui
    end)
    if not ok then g.Parent = LocalPlayer:WaitForChild("PlayerGui") end
end

-- ══════════════════════════════════════════════════════════════════
--  LEBREL-STYLE GUI
-- ══════════════════════════════════════════════════════════════════

local function buildGUI()
    local W, H = 300, 420

    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name           = "NemesisGUI"
    ScreenGui.ResetOnSpawn   = false
    ScreenGui.IgnoreGuiInset = true
    ScreenGui.DisplayOrder   = 999
    parentGui(ScreenGui)

    -- Window
    local Main = Instance.new("Frame")
    Main.Size             = UDim2.fromOffset(W, H)
    Main.Position         = UDim2.new(0.5, -W//2, 0.5, -H//2)
    Main.BackgroundColor3 = Theme.Bg
    Main.BorderSizePixel  = 0
    Main.ClipsDescendants = true
    Main.Active           = true
    Main.Parent           = ScreenGui
    Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 12)
    local mainStroke = Instance.new("UIStroke", Main)
    mainStroke.Color     = Theme.Border
    mainStroke.Thickness = 1.5

    -- Header (Lebrel: white bar, bold black title, green status dot)
    local Header = Instance.new("Frame")
    Header.Size             = UDim2.new(1, 0, 0, 52)
    Header.BackgroundColor3 = Theme.Panel
    Header.BorderSizePixel  = 0
    Header.Parent           = Main
    local headerDiv = Instance.new("Frame")
    headerDiv.Size = UDim2.new(1,0,0,1); headerDiv.Position = UDim2.new(0,0,1,-1)
    headerDiv.BackgroundColor3 = Theme.Border; headerDiv.BorderSizePixel = 0
    headerDiv.Parent = Header

    local Dot = Instance.new("Frame")
    Dot.Size             = UDim2.fromOffset(8, 8)
    Dot.Position         = UDim2.new(0, 14, 0.5, -4)
    Dot.BackgroundColor3 = Theme.Accent
    Dot.BorderSizePixel  = 0
    Dot.Parent           = Header
    Instance.new("UICorner", Dot).CornerRadius = UDim.new(1,0)

    local TitleLbl = Instance.new("TextLabel")
    TitleLbl.Size               = UDim2.new(1,-70,0,22)
    TitleLbl.Position           = UDim2.new(0,28,0,8)
    TitleLbl.BackgroundTransparency = 1
    TitleLbl.Text               = "NEMESIS"
    TitleLbl.TextColor3         = Theme.Text
    TitleLbl.Font               = Enum.Font.GothamBlack
    TitleLbl.TextSize           = 15
    TitleLbl.TextXAlignment     = Enum.TextXAlignment.Left
    TitleLbl.Parent             = Header

    local SubLbl = Instance.new("TextLabel")
    SubLbl.Size                 = UDim2.new(1,-70,0,14)
    SubLbl.Position             = UDim2.new(0,28,0,30)
    SubLbl.BackgroundTransparency = 1
    SubLbl.Text                 = "ESP + SILENT AIM"
    SubLbl.TextColor3           = Theme.TextDim
    SubLbl.Font                 = Enum.Font.Gotham
    SubLbl.TextSize             = 10
    SubLbl.TextXAlignment       = Enum.TextXAlignment.Left
    SubLbl.Parent               = Header

    local CloseBtn = Instance.new("TextButton")
    CloseBtn.Size             = UDim2.fromOffset(28,28)
    CloseBtn.Position         = UDim2.new(1,-38,0.5,-14)
    CloseBtn.BackgroundColor3 = Theme.Row
    CloseBtn.BorderSizePixel  = 0
    CloseBtn.Text             = "×"
    CloseBtn.TextColor3       = Theme.Text
    CloseBtn.Font             = Enum.Font.GothamBold
    CloseBtn.TextSize         = 16
    CloseBtn.AutoButtonColor  = false
    CloseBtn.Parent           = Header
    Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0,6)
    local cst = Instance.new("UIStroke", CloseBtn)
    cst.Color = Theme.Border; cst.Thickness = 1

    -- Tab bar
    local TabBar = Instance.new("Frame")
    TabBar.Size             = UDim2.new(1,0,0,36)
    TabBar.Position         = UDim2.new(0,0,0,52)
    TabBar.BackgroundColor3 = Theme.Panel
    TabBar.BorderSizePixel  = 0
    TabBar.Parent           = Main
    local tabDiv = Instance.new("Frame")
    tabDiv.Size = UDim2.new(1,0,0,1); tabDiv.Position = UDim2.new(0,0,1,-1)
    tabDiv.BackgroundColor3 = Theme.Border; tabDiv.BorderSizePixel = 0
    tabDiv.Parent = TabBar

    -- Content (each tab is its own ScrollingFrame, stacked, one visible)
    local ContentArea = Instance.new("Frame")
    ContentArea.Size             = UDim2.new(1,0,1,-88)
    ContentArea.Position         = UDim2.new(0,0,0,88)
    ContentArea.BackgroundColor3 = Theme.Bg
    ContentArea.BorderSizePixel  = 0
    ContentArea.ClipsDescendants = true
    ContentArea.Parent           = Main

    -- ── Factories ─────────────────────────────────────────────────

    local tabPages = {}

    local function makePage(name)
        local sf = Instance.new("ScrollingFrame")
        sf.Size                 = UDim2.new(1,0,1,0)
        sf.BackgroundColor3     = Theme.Bg
        sf.BorderSizePixel      = 0
        sf.ScrollBarThickness   = 3
        sf.ScrollBarImageColor3 = Theme.Accent
        sf.CanvasSize           = UDim2.new(0,0,0,0)
        sf.AutomaticCanvasSize  = Enum.AutomaticSize.Y
        sf.Visible              = false
        sf.Parent               = ContentArea
        local layout = Instance.new("UIListLayout", sf)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Padding   = UDim.new(0,6)
        local pad = Instance.new("UIPadding", sf)
        pad.PaddingLeft   = UDim.new(0,10)
        pad.PaddingRight  = UDim.new(0,10)
        pad.PaddingTop    = UDim.new(0,8)
        pad.PaddingBottom = UDim.new(0,8)
        tabPages[name] = sf
        return sf
    end

    -- Returns section / toggle / slider builders sharing a per-page order counter
    local function makeWidgets(page)
        local n = 0
        local function nxt() n+=1; return n end

        local function section(text)
            local lbl = Instance.new("TextLabel")
            lbl.Size               = UDim2.new(1,0,0,22)
            lbl.BackgroundTransparency = 1
            lbl.Text               = text
            lbl.TextColor3         = Theme.TextDim
            lbl.Font               = Enum.Font.GothamBold
            lbl.TextSize           = 10
            lbl.TextXAlignment     = Enum.TextXAlignment.Left
            lbl.LayoutOrder        = nxt()
            lbl.Parent             = page
        end

        local function toggle(label, initial, cb)
            local row = Instance.new("Frame")
            row.Size             = UDim2.new(1,0,0,36)
            row.BackgroundColor3 = Theme.Panel
            row.BorderSizePixel  = 0
            row.LayoutOrder      = nxt()
            row.Parent           = page
            Instance.new("UICorner", row).CornerRadius = UDim.new(0,8)
            local rs = Instance.new("UIStroke", row)
            rs.Color = Theme.Border; rs.Thickness = 1; rs.Transparency = 0.5

            local lbl = Instance.new("TextLabel")
            lbl.Size               = UDim2.new(1,-58,1,0)
            lbl.Position           = UDim2.new(0,12,0,0)
            lbl.BackgroundTransparency = 1
            lbl.Text               = label
            lbl.TextColor3         = Theme.Text
            lbl.Font               = Enum.Font.GothamMedium
            lbl.TextSize           = 12
            lbl.TextXAlignment     = Enum.TextXAlignment.Left
            lbl.Parent             = row

            -- Lebrel pill toggle
            local pill = Instance.new("Frame")
            pill.Size             = UDim2.fromOffset(36,20)
            pill.Position         = UDim2.new(1,-48,0.5,-10)
            pill.BackgroundColor3 = initial and Theme.Accent or Theme.TogOff
            pill.BorderSizePixel  = 0
            pill.Parent           = row
            Instance.new("UICorner", pill).CornerRadius = UDim.new(1,0)

            local knob = Instance.new("Frame")
            knob.Size             = UDim2.fromOffset(14,14)
            knob.Position         = UDim2.new(0, initial and 19 or 3, 0.5,-7)
            knob.BackgroundColor3 = Theme.White
            knob.BorderSizePixel  = 0
            knob.Parent           = pill
            Instance.new("UICorner", knob).CornerRadius = UDim.new(1,0)

            local value = initial
            local btn = Instance.new("TextButton")
            btn.Size               = UDim2.new(1,0,1,0)
            btn.BackgroundTransparency = 1
            btn.Text               = ""
            btn.Parent             = row
            btn.MouseButton1Click:Connect(function()
                value = not value
                pill.BackgroundColor3 = value and Theme.Accent or Theme.TogOff
                TweenService:Create(knob, TweenInfo.new(0.12), {
                    Position = UDim2.new(0, value and 19 or 3, 0.5,-7)
                }):Play()
                if cb then cb(value) end
            end)
        end

        local function slider(label, minV, maxV, initial, suffix, cb)
            local row = Instance.new("Frame")
            row.Size             = UDim2.new(1,0,0,52)
            row.BackgroundColor3 = Theme.Panel
            row.BorderSizePixel  = 0
            row.LayoutOrder      = nxt()
            row.Parent           = page
            Instance.new("UICorner", row).CornerRadius = UDim.new(0,8)
            local rs = Instance.new("UIStroke", row)
            rs.Color = Theme.Border; rs.Thickness = 1; rs.Transparency = 0.5

            local lbl = Instance.new("TextLabel")
            lbl.Size = UDim2.new(0.6,0,0,20); lbl.Position = UDim2.new(0,12,0,6)
            lbl.BackgroundTransparency=1; lbl.Text=label; lbl.TextColor3=Theme.Text
            lbl.Font=Enum.Font.GothamMedium; lbl.TextSize=12
            lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.Parent=row

            local valLbl = Instance.new("TextLabel")
            valLbl.Size = UDim2.new(0.4,-12,0,20); valLbl.Position = UDim2.new(0.6,0,0,6)
            valLbl.BackgroundTransparency=1
            valLbl.Text=tostring(initial)..(suffix or ""); valLbl.TextColor3=Theme.Accent
            valLbl.Font=Enum.Font.GothamBold; valLbl.TextSize=11
            valLbl.TextXAlignment=Enum.TextXAlignment.Right; valLbl.Parent=row

            local track = Instance.new("Frame")
            track.Size=UDim2.new(1,-24,0,4); track.Position=UDim2.new(0,12,0,38)
            track.BackgroundColor3=Theme.Border; track.BorderSizePixel=0; track.Parent=row
            Instance.new("UICorner",track).CornerRadius=UDim.new(1,0)

            local initR = mathclamp((initial-minV)/(maxV-minV),0,1)
            local fill = Instance.new("Frame")
            fill.Size=UDim2.new(initR,0,1,0); fill.BackgroundColor3=Theme.Accent
            fill.BorderSizePixel=0; fill.Parent=track
            Instance.new("UICorner",fill).CornerRadius=UDim.new(1,0)

            local thumb = Instance.new("Frame")
            thumb.Size=UDim2.fromOffset(12,12); thumb.Position=UDim2.new(initR,-6,0.5,-6)
            thumb.BackgroundColor3=Theme.Accent; thumb.BorderSizePixel=0; thumb.Parent=track
            Instance.new("UICorner",thumb).CornerRadius=UDim.new(1,0)

            -- Hitarea as child of row (not track) so it's not clipped
            local hitarea = Instance.new("TextButton")
            hitarea.Size=UDim2.new(1,-24,0,24); hitarea.Position=UDim2.new(0,12,0,28)
            hitarea.BackgroundTransparency=1; hitarea.Text=""; hitarea.Parent=row

            local draggingSl = false
            local function update(inputX)
                local tw = track.AbsoluteSize.X
                if tw == 0 then return end
                local r = mathclamp((inputX - track.AbsolutePosition.X)/tw, 0, 1)
                local v = mathfloor(minV + r*(maxV-minV) + 0.5)
                fill.Size = UDim2.new(r,0,1,0)
                thumb.Position = UDim2.new(r,-6,0.5,-6)
                valLbl.Text = tostring(v)..(suffix or "")
                if cb then cb(v) end
            end

            hitarea.MouseButton1Down:Connect(function()
                draggingSl = true
                pcall(update, UserInputService:GetMouseLocation().X)
            end)
            -- CB-08: single connection per slider, pcall guards destroyed instances
            UserInputService.InputChanged:Connect(function(inp)
                if draggingSl and inp.UserInputType == Enum.UserInputType.MouseMovement then
                    pcall(update, inp.Position.X)
                end
            end)
            UserInputService.InputEnded:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1 then
                    draggingSl = false
                end
            end)
        end

        return section, toggle, slider
    end

    -- ── ESP tab ───────────────────────────────────────────────────
    local espPage = makePage("ESP")
    do
        local sec, tog, sld = makeWidgets(espPage)
        sec("MASTER")
        tog("Enable ESP",    Config.ESP.Enabled,   function(v) Config.ESP.Enabled   = v end)
        tog("Team Check",    Config.ESP.TeamCheck,  function(v) Config.ESP.TeamCheck = v end)
        sld("Max Distance",  0, 5000, Config.ESP.MaxDist,  " studs", function(v) Config.ESP.MaxDist  = v end)
        sld("Font Size",     8, 24,   Config.ESP.FontSize, "px",     function(v) Config.ESP.FontSize = v end)
        sec("BOX")
        tog("Boxes",         Config.ESP.Box.Enabled,       function(v) Config.ESP.Box.Enabled       = v end)
        tog("Box Outline",   Config.ESP.Box.Outline,       function(v) Config.ESP.Box.Outline       = v end)
        tog("Filled Box",    Config.ESP.FilledBox.Enabled, function(v) Config.ESP.FilledBox.Enabled = v end)
        sld("Fill Alpha", 0, 10, mathfloor(Config.ESP.FilledBox.Transparency*10), "/10",
            function(v) Config.ESP.FilledBox.Transparency = v/10 end)
        sec("INFO & HEALTH")
        tog("Names",         Config.ESP.Name.Enabled,       function(v) Config.ESP.Name.Enabled       = v end)
        tog("Display Names", Config.ESP.Name.DisplayNames,  function(v) Config.ESP.Name.DisplayNames  = v end)
        tog("Distance",      Config.ESP.Distance.Enabled,   function(v) Config.ESP.Distance.Enabled   = v end)
        tog("Health Bar",    Config.ESP.HealthBar.Enabled,  function(v) Config.ESP.HealthBar.Enabled  = v end)
        tog("Health Text",   Config.ESP.HealthText.Enabled, function(v) Config.ESP.HealthText.Enabled = v end)
        tog("Weapon Name",   Config.ESP.Weapon.Enabled,     function(v) Config.ESP.Weapon.Enabled     = v end)
        tog("View Angle",    Config.ESP.ViewAngle.Enabled,  function(v) Config.ESP.ViewAngle.Enabled  = v end)
    end

    -- ── SILENT tab ────────────────────────────────────────────────
    local silentPage = makePage("SILENT")
    do
        local sec, tog, sld = makeWidgets(silentPage)
        sec("SILENT AIM")
        tog("Enable Silent Aim", Config.Silent.Enabled, function(v)
            Config.Silent.Enabled = v
            if v then ensureSilentHook() end
        end)
        tog("Use FOV",      Config.Silent.UseFOV,    function(v) Config.Silent.UseFOV    = v end)
        tog("Team Check",   Config.Silent.TeamCheck,  function(v) Config.Silent.TeamCheck = v end)
        tog("Wall Check",   Config.Silent.WallCheck,  function(v) Config.Silent.WallCheck = v end)
        sld("Max Distance", 0, 1000, Config.Silent.MaxDistance, " studs",
            function(v) Config.Silent.MaxDistance = v end)
        sld("FOV Radius",   10, 500, Config.Silent.FOV, "px",
            function(v) Config.Silent.FOV = v end)
        sld("Hit Chance",   1, 100,  Config.Silent.HitChance, "%",
            function(v) Config.Silent.HitChance = v end)
    end

    -- ── CHAMS tab ─────────────────────────────────────────────────
    local chamsPage = makePage("CHAMS")
    do
        local sec, tog, _ = makeWidgets(chamsPage)
        sec("CHAMS")
        tog("Enable Chams",       Config.Chams.Enabled,         function(v) Config.Chams.Enabled         = v end)
        tog("Team Check",         Config.Chams.TeamCheck,        function(v) Config.Chams.TeamCheck        = v end)
        tog("Outline",            Config.Chams.Outline,          function(v) Config.Chams.Outline          = v end)
        tog("Auto Color (Fill)",  Config.Chams.AutoColor,        function(v) Config.Chams.AutoColor        = v end)
        -- CB-06: AutoColorOutline now exposed in UI
        tog("Auto Color (Outline)", Config.Chams.AutoColorOutline, function(v) Config.Chams.AutoColorOutline = v end)
    end

    -- ── Tab buttons ───────────────────────────────────────────────
    local tabOrder  = { "ESP", "SILENT", "CHAMS" }
    local tabBtns   = {}
    local tabW      = mathfloor(W / #tabOrder)

    for i, name in ipairs(tabOrder) do
        local btn = Instance.new("TextButton")
        btn.Size               = UDim2.fromOffset(tabW, 36)
        btn.Position           = UDim2.fromOffset((i-1)*tabW, 0)
        btn.BackgroundTransparency = 1
        btn.Text               = name
        btn.TextColor3         = Theme.TextDim
        btn.Font               = Enum.Font.Gotham
        btn.TextSize           = 11
        btn.AutoButtonColor    = false
        btn.Parent             = TabBar

        local ul = Instance.new("Frame")
        ul.Size            = UDim2.new(0.6,0,0,2)
        ul.Position        = UDim2.new(0.2,0,1,-2)
        ul.BackgroundColor3 = Theme.Accent
        ul.BorderSizePixel = 0
        ul.Visible         = false
        ul.Parent          = btn

        tabBtns[name] = { btn=btn, ul=ul }

        btn.MouseButton1Click:Connect(function()
            for n, sf in pairs(tabPages) do sf.Visible = (n==name) end
            for n, tb in pairs(tabBtns) do
                local sel = (n==name)
                tb.btn.TextColor3 = sel and Theme.Text or Theme.TextDim
                tb.btn.Font       = sel and Enum.Font.GothamBold or Enum.Font.Gotham
                tb.ul.Visible     = sel
            end
        end)
    end

    -- Activate first tab
    tabPages["ESP"].Visible       = true
    tabBtns["ESP"].btn.TextColor3 = Theme.Text
    tabBtns["ESP"].btn.Font       = Enum.Font.GothamBold
    tabBtns["ESP"].ul.Visible     = true

    -- ── Drag (CB-08: single UIS.InputChanged / UIS.InputEnded) ───
    local dragging, dragStart, startPos
    Header.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging  = true
            dragStart = inp.Position
            startPos  = Main.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
            pcall(function()
                local d = inp.Position - dragStart
                Main.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + d.X,
                    startPos.Y.Scale, startPos.Y.Offset + d.Y
                )
            end)
        end
    end)
    UserInputService.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
        end
    end)

    -- Close hides window; RightShift toggles it
    CloseBtn.MouseButton1Click:Connect(function() Main.Visible = false end)
    UserInputService.InputBegan:Connect(function(inp, gp)
        if not gp and inp.KeyCode == Enum.KeyCode.RightShift then
            pcall(function() Main.Visible = not Main.Visible end)
        end
    end)
end

-- ══════════════════════════════════════════════════════════════════
--  UNLOAD
-- ══════════════════════════════════════════════════════════════════

local function Unload()
    if ESP_Connection then
        ESP_Connection:Disconnect()
        ESP_Connection = nil
    end
    for _, entry in pairs(espPlayers) do
        for key, obj in pairs(entry) do
            pcall(function()
                if key == "cham" then
                    obj.Enabled = false; obj.Adornee = nil; obj:Destroy()
                else
                    obj:Remove()
                end
            end)
        end
    end
    table.clear(espPlayers)
    restoreSilentHook()  -- CB-05
    -- CB-04: nil the global entirely, not just table.clear
    getgenv().NemesisUnload = nil
    pcall(function()
        local function nuke(parent)
            for _, g in ipairs(parent:GetChildren()) do
                if g.Name == "NemesisGUI" then g:Destroy() end
            end
        end
        nuke(CoreGui)
        if gethui then pcall(function() nuke(gethui()) end) end
    end)
end

getgenv().NemesisUnload = Unload

-- ══════════════════════════════════════════════════════════════════
--  ENTRY POINT
-- CB-01: game lock removed — works in any game
-- CB-03: AirFlow removed — GUI built directly
-- ══════════════════════════════════════════════════════════════════
buildGUI()
pcall(ensureSilentHook)
