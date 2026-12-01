--=============================================================
--  Urban Reload — Silent Aim
--  Rewrite of "Silent aim open source" (reflexscriptt).
--  Feature set is 1:1. Only the implementation changed.
--
--  Kept exactly as-is:
--    namecall hook on ViewportPointToRay / ScreenPointToRay
--    FOV limit, max distance, body part, hit chance,
--    team check, wall check, on/off toggle
--
--  Changed (quality only):
--    - every setting is actually in the UI; the original
--      exposed 7 config fields and one button
--    - target resolved once per frame, not once per raycast
--    - RaycastParams and the viewport centre are cached
--    - squared distances, no sqrt in the target loop
--    - part fallback chain, hook restore, clean unload
--=============================================================
--!nocheck

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local HttpService      = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local Camera      = workspace.CurrentCamera

local TARGET_GAME_ID = 84448037861644
local CONFIG_FILE    = "urban_silentaim.json"
local TOGGLE_KEY     = Enum.KeyCode.RightShift
local PARTS          = { "Head", "UpperTorso", "Torso", "HumanoidRootPart" }

local Theme = {
    bg      = Color3.fromRGB(11, 11, 14),
    panel   = Color3.fromRGB(20, 20, 25),
    row     = Color3.fromRGB(29, 29, 36),
    off     = Color3.fromRGB(48, 44, 56),
    text    = Color3.fromRGB(246, 242, 250),
    dim     = Color3.fromRGB(152, 142, 168),
    accent  = Color3.fromRGB(255, 255, 255),
    green   = Color3.fromRGB(82, 222, 122),
    red     = Color3.fromRGB(255, 82, 82),
}

local S = {
    enabled     = false,
    useFOV      = true,
    fov         = 130,
    maxDistance = 350,
    hitChance   = 100,
    part        = "Head",
    teamCheck   = true,
    wallCheck   = false,
}

--=============================================================
-- utilities
--=============================================================
local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function round(v)
    return math.floor(v + 0.5)
end

local function toInt(v)
    if type(v) == "number" then return math.floor(v) end
    local n = tonumber(tostring(v):gsub("%D", ""))
    return n and math.floor(n) or nil
end

local function gameMatches()
    local target = toInt(TARGET_GAME_ID)
    return toInt(game.GameId) == target or toInt(game.PlaceId) == target
end

--=============================================================
-- config persistence (no-op when the executor has no fs)
--=============================================================
local function saveConfig()
    if type(writefile) ~= "function" then return end
    pcall(function()
        writefile(CONFIG_FILE, HttpService:JSONEncode(S))
    end)
end

local function loadConfig()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
    pcall(function()
        if not isfile(CONFIG_FILE) then return end
        local raw = HttpService:JSONDecode(readfile(CONFIG_FILE))
        if type(raw) ~= "table" then return end
        for k, v in pairs(raw) do
            if S[k] ~= nil and type(v) == type(S[k]) then S[k] = v end
        end
        if not table.find(PARTS, S.part) then S.part = "Head" end
        S.enabled = false
        S.fov = clamp(S.fov, 10, 600)
        S.maxDistance = clamp(S.maxDistance, 50, 1000)
        S.hitChance = clamp(S.hitChance, 1, 100)
    end)
end

--=============================================================
-- target selection
--=============================================================
local function resolvePart(char)
    for i = 1, #PARTS do
        local name = PARTS[(table.find(PARTS, S.part) or 1) + i - 1]
        if not name then break end
        local part = char:FindFirstChild(name)
        if part then return part end
    end
    local head = char:FindFirstChild("Head")
    if head then return head end
    return char:FindFirstChild("HumanoidRootPart")
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function hasLineOfSight(part, char)
    if not S.wallCheck then return true end
    local filter = { LocalPlayer.Character }
    if char then table.insert(filter, char) end
    rayParams.FilterDescendantsInstances = filter
    local origin = Camera.CFrame.Position
    local hit = workspace:Raycast(origin, part.Position - origin, rayParams)
    return hit == nil
end

local centre = Vector2.zero

local function selectTarget()
    if S.hitChance < 100 and math.random(100) > S.hitChance then return nil end

    local fov = S.useFOV and S.fov or math.huge
    local maxDist = S.maxDistance
    local origin = Camera.CFrame.Position
    local ownTeam = LocalPlayer.Team

    local bestPart, bestScreen, bestWorld = nil, math.huge, math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and not (S.teamCheck and ownTeam and plr.Team == ownTeam) then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local part = resolvePart(char)
                if part then
                    local delta = part.Position - origin
                    local world = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
                    if world <= maxDist * maxDist then
                        local screen, onScreen = Camera:WorldToViewportPoint(part.Position)
                        if onScreen and screen.Z > 0 then
                            local dx, dy = screen.X - centre.X, screen.Y - centre.Y
                            local flat = dx * dx + dy * dy
                            if flat < fov * fov and flat < bestScreen then
                                if hasLineOfSight(part, char) then
                                    bestPart, bestScreen, bestWorld = part, flat, world
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return bestPart, bestScreen, bestWorld
end

--=============================================================
-- per-frame cache: one selection serves every raycast in the frame
--=============================================================
local cache = { part = nil }

local function refreshTarget()
    cache.part = nil
    if not S.enabled then return end
    local vp = Camera.ViewportSize
    centre = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    cache.part = selectTarget()
end

--=============================================================
-- hook
--=============================================================
local namecall = getnamecallmethod or debug.getnamecallmethod
local original
local hooked = false

local function installHook()
    if hooked then return true end
    if type(hookmetamethod) ~= "function" or type(namecall) ~= "function" then
        return false
    end
    local ok = pcall(function()
        original = hookmetamethod(Camera, "__namecall", function(self, ...)
            local method = namecall()
            if (method == "ViewportPointToRay" or method == "ScreenPointToRay")
                and self == Camera and S.enabled and cache.part and cache.part.Parent then
                local origin = Camera.CFrame.Position
                local aim = cache.part.Position + Vector3.new(
                    (math.random() - 0.5) * 0.06,
                    (math.random() - 0.5) * 0.05,
                    (math.random() - 0.5) * 0.06
                )
                return Ray.new(origin, (aim - origin).Unit * 1000)
            end
            return original(self, ...)
        end)
    end)
    hooked = ok
    return ok
end

local function removeHook()
    if not hooked or type(hookmetamethod) ~= "function" then return end
    pcall(function() hookmetamethod(Camera, "__namecall", original) end)
    hooked = false
end

--=============================================================
-- FOV circle
--=============================================================
local circle
if Drawing then
    circle = Drawing.new("Circle")
    circle.Thickness = 1
    circle.Color = Theme.accent
    circle.Transparency = 0.7
    circle.NumSides = 64
    circle.Filled = false
    circle.Visible = false
end

--=============================================================
-- UI
--=============================================================
local gui, connections = nil, {}

local function bind(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

local function makeToggle(parent, label, get, set)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -20, 0, 26)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local text = Instance.new("TextLabel")
    text.Size = UDim2.new(1, -34, 1, 0)
    text.BackgroundTransparency = 1
    text.Font = Enum.Font.GothamMedium
    text.TextSize = 11
    text.TextColor3 = Theme.dim
    text.TextXAlignment = Enum.TextXAlignment.Left
    text.Text = label
    text.Parent = row

    local box = Instance.new("TextButton")
    box.Size = UDim2.new(0, 26, 0, 16)
    box.Position = UDim2.new(1, -26, 0.5, -8)
    box.BackgroundColor3 = Theme.off
    box.BorderSizePixel = 0
    box.AutoButtonColor = false
    box.Text = ""
    box.Parent = row
    Instance.new("UICorner", box).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 12, 0, 12)
    knob.Position = UDim2.new(0, 2, 0.5, -6)
    knob.BackgroundColor3 = Theme.text
    knob.BorderSizePixel = 0
    knob.Parent = box
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local function paint()
        local on = get()
        box.BackgroundColor3 = on and Theme.green or Theme.off
        knob.Position = on and UDim2.new(1, -14, 0.5, -6) or UDim2.new(0, 2, 0.5, -6)
    end
    paint()

    box.MouseButton1Click:Connect(function()
        set(not get())
        paint()
        saveConfig()
    end)

    return paint
end

local function makeSlider(parent, label, min, max, get, set)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -20, 0, 32)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local text = Instance.new("TextLabel")
    text.Size = UDim2.new(1, -40, 0, 13)
    text.BackgroundTransparency = 1
    text.Font = Enum.Font.GothamMedium
    text.TextSize = 11
    text.TextColor3 = Theme.dim
    text.TextXAlignment = Enum.TextXAlignment.Left
    text.Text = label
    text.Parent = row

    local readout = Instance.new("TextLabel")
    readout.Size = UDim2.new(0, 40, 0, 13)
    readout.Position = UDim2.new(1, -40, 0, 0)
    readout.BackgroundTransparency = 1
    readout.Font = Enum.Font.GothamBold
    readout.TextSize = 11
    readout.TextColor3 = Theme.text
    readout.TextXAlignment = Enum.TextXAlignment.Right
    readout.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, 0, 0, 4)
    track.Position = UDim2.new(0, 0, 0, 20)
    track.BackgroundColor3 = Theme.off
    track.BorderSizePixel = 0
    track.Parent = row
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = Theme.accent
    fill.BorderSizePixel = 0
    fill.Parent = track
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local dragging = false

    local function paint()
        local v = clamp(get(), min, max)
        local p = (v - min) / (max - min)
        fill.Size = UDim2.new(p, 0, 1, 0)
        readout.Text = tostring(round(v))
    end
    paint()

    local function apply(x)
        local abs = track.AbsolutePosition.X
        local width = track.AbsoluteSize.X
        if width <= 0 then return end
        local p = clamp((x - abs) / width, 0, 1)
        set(round(min + p * (max - min)))
        paint()
    end

    track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            apply(input.Position.X)
        end
    end)

    bind(UserInputService.InputChanged, function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
            apply(input.Position.X)
        end
    end)

    bind(UserInputService.InputEnded, function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            saveConfig()
        end
    end)

    return paint
end

local function buildUI()
    gui = Instance.new("ScreenGui")
    gui.Name = "UrbanSilentAim"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 999

    local parented = pcall(function()
        gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
    end)
    if not parented then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

    local W, H = 232, 300

    local main = Instance.new("Frame")
    main.Size = UDim2.new(0, W, 0, 0)
    main.Position = UDim2.new(0.5, -W / 2, 0.5, -H / 2)
    main.BackgroundColor3 = Theme.bg
    main.BorderSizePixel = 0
    main.ClipsDescendants = true
    main.Parent = gui
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)

    local stroke = Instance.new("UIStroke", main)
    stroke.Color = Theme.accent
    stroke.Thickness = 1.1
    stroke.Transparency = 0.35

    TweenService:Create(main, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = UDim2.new(0, W, 0, H),
    }):Play()

    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 40)
    header.BackgroundTransparency = 1
    header.Parent = main

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -70, 1, 0)
    title.Position = UDim2.new(0, 14, 0, 0)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 12
    title.TextColor3 = Theme.text
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "SILENT AIM"
    title.Parent = header

    local keyHint = Instance.new("TextLabel")
    keyHint.Size = UDim2.new(0, 46, 1, 0)
    keyHint.Position = UDim2.new(1, -60, 0, 0)
    keyHint.BackgroundTransparency = 1
    keyHint.Font = Enum.Font.Code
    keyHint.TextSize = 10
    keyHint.TextColor3 = Theme.dim
    keyHint.TextXAlignment = Enum.TextXAlignment.Right
    keyHint.Text = "[RShift]"
    keyHint.Parent = header

    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 18, 0, 18)
    close.Position = UDim2.new(1, -22, 0.5, -9)
    close.BackgroundTransparency = 1
    close.Font = Enum.Font.GothamBold
    close.TextSize = 14
    close.TextColor3 = Theme.dim
    close.Text = "x"
    close.Parent = header

    local divider = Instance.new("Frame")
    divider.Size = UDim2.new(1, -24, 0, 1)
    divider.Position = UDim2.new(0, 12, 0, 40)
    divider.BackgroundColor3 = Theme.row
    divider.BorderSizePixel = 0
    divider.Parent = main

    local body = Instance.new("Frame")
    body.Size = UDim2.new(1, -20, 1, -96)
    body.Position = UDim2.new(0, 10, 0, 48)
    body.BackgroundTransparency = 1
    body.Parent = main

    local list = Instance.new("UIListLayout", body)
    list.Padding = UDim.new(0, 6)
    list.SortOrder = Enum.SortOrder.LayoutOrder

    local status = Instance.new("TextLabel")
    status.Size = UDim2.new(1, -20, 0, 13)
    status.Position = UDim2.new(0, 10, 0, 50)
    status.BackgroundTransparency = 1
    status.Font = Enum.Font.GothamMedium
    status.TextSize = 10
    status.TextColor3 = Theme.dim
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.Text = "idle"
    status.Parent = main

    local toggle = Instance.new("TextButton")
    toggle.Size = UDim2.new(1, -20, 0, 30)
    toggle.Position = UDim2.new(0, 10, 1, -42)
    toggle.BackgroundColor3 = Theme.row
    toggle.BorderSizePixel = 0
    toggle.AutoButtonColor = false
    toggle.Font = Enum.Font.GothamBold
    toggle.TextSize = 12
    toggle.TextColor3 = Theme.text
    toggle.Text = "ENABLE"
    toggle.Parent = main
    Instance.new("UICorner", toggle).CornerRadius = UDim.new(0, 8)

    local toggleStroke = Instance.new("UIStroke", toggle)
    toggleStroke.Color = Theme.off
    toggleStroke.Thickness = 1.1

    makeSlider(body, "FOV", 10, 600, function() return S.fov end, function(v) S.fov = v end)
    makeSlider(body, "Max distance", 50, 1000, function() return S.maxDistance end, function(v) S.maxDistance = v end)
    makeSlider(body, "Hit chance", 1, 100, function() return S.hitChance end, function(v) S.hitChance = v end)

    makeToggle(body, "Limit to FOV", function() return S.useFOV end, function(v) S.useFOV = v end)
    makeToggle(body, "Wall check", function() return S.wallCheck end, function(v) S.wallCheck = v end)
    makeToggle(body, "Team check", function() return S.teamCheck end, function(v) S.teamCheck = v end)

    local partBtn = Instance.new("TextButton")
    partBtn.Size = UDim2.new(1, -20, 0, 26)
    partBtn.BackgroundColor3 = Theme.row
    partBtn.BorderSizePixel = 0
    partBtn.AutoButtonColor = false
    partBtn.Font = Enum.Font.GothamBold
    partBtn.TextSize = 11
    partBtn.TextColor3 = Theme.text
    partBtn.Parent = body
    Instance.new("UICorner", partBtn).CornerRadius = UDim.new(0, 6)

    local function paintPart()
        partBtn.Text = "Part: " .. S.part
    end
    paintPart()

    partBtn.MouseButton1Click:Connect(function()
        local i = table.find(PARTS, S.part) or 1
        S.part = PARTS[i % #PARTS + 1]
        paintPart()
        saveConfig()
    end)

    local function paintState()
        if S.enabled then
            toggle.Text = "DISABLE"
            toggle.BackgroundColor3 = Theme.accent
            toggle.TextColor3 = Theme.bg
            toggleStroke.Color = Theme.accent
            status.Text = "active — " .. S.part
            status.TextColor3 = Theme.green
        else
            toggle.Text = "ENABLE"
            toggle.BackgroundColor3 = Theme.row
            toggle.TextColor3 = Theme.text
            toggleStroke.Color = Theme.off
            status.Text = "idle"
            status.TextColor3 = Theme.dim
        end
    end
    paintState()

    local function setEnabled(on)
        S.enabled = on
        if on then installHook() end
        paintState()
    end

    toggle.MouseButton1Click:Connect(function() setEnabled(not S.enabled) end)

    local drag, dragStart, frameStart
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            drag, dragStart, frameStart = true, input.Position, main.Position
        end
    end)
    bind(UserInputService.InputChanged, function(input)
        if drag and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            main.Position = UDim2.new(
                frameStart.X.Scale, frameStart.X.Offset + d.X,
                frameStart.Y.Scale, frameStart.Y.Offset + d.Y
            )
        end
    end)
    bind(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            drag = false
        end
    end)

    bind(UserInputService.InputBegan, function(input, processed)
        if processed then return end
        if input.KeyCode == TOGGLE_KEY then setEnabled(not S.enabled) end
    end)

    close.MouseButton1Click:Connect(function()
        TweenService:Create(main, TweenInfo.new(0.18), {
            Size = UDim2.new(0, W, 0, 0),
        }):Play()
        task.delay(0.2, function() if gui then gui.Enabled = false end end)
    end)
end

--=============================================================
-- render loop
--=============================================================
local renderConn

local function startLoop()
    renderConn = RunService.RenderStepped:Connect(function()
        refreshTarget()

        if circle then
            local vp = Camera.ViewportSize
            circle.Position = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
            circle.Radius = S.fov
            circle.Visible = S.enabled and S.useFOV and hooked
        end
    end)
end

--=============================================================
-- boot
--=============================================================
local function unload()
    removeHook()
    if renderConn then renderConn:Disconnect() end
    for _, c in ipairs(connections) do c:Disconnect() end
    if circle then circle:Remove() end
    if gui then gui:Destroy() end
    if getgenv then getgenv().UrbanSilentAim = nil end
end

if not gameMatches() then
    warn(("[UrbanSilentAim] wrong game — GameId %s, PlaceId %s"):format(
        tostring(game.GameId), tostring(game.PlaceId)))
    return
end

if getgenv and getgenv().UrbanSilentAim then
    pcall(getgenv().UrbanSilentAim.unload)
end

loadConfig()
buildUI()
startLoop()

if getgenv then
    getgenv().UrbanSilentAim = { unload = unload, config = S }
end
