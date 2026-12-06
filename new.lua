-- ============================================================
-- Professional ESP + Aimbot for Roblox
-- Executor: UNC-compatible (Synapse X, KRNL, Fluxus, Celery…)
-- Insert: master toggle   |   Q (hold): aimbot
-- _G.HE_Cleanup() to unload
-- ============================================================

local CFG = {
    -- ── ESP ──────────────────────────────────────────────────
    espEnabled    = true,
    showBoxes     = true,
    showNames     = true,
    showHealth    = true,
    showDistance  = true,
    showSkeleton  = false,       -- R15 + R6 fallback
    teamCheck     = false,       -- true = skip same-team
    maxDistance   = 1000,        -- studs; 0 = no limit

    boxColor      = Color3.fromRGB(255,  60,  60),
    boxThickness  = 1,
    nameColor     = Color3.fromRGB(255, 255, 255),
    nameSize      = 14,
    healthHigh    = Color3.fromRGB( 50, 220,  50),
    healthLow     = Color3.fromRGB(220,  50,  50),
    healthBarW    = 4,           -- px wide
    skeletonColor = Color3.fromRGB(255, 180,   0),
    skeletonThick = 1,

    -- ── Aimbot ───────────────────────────────────────────────
    aimbotEnabled = true,
    aimbotKey     = Enum.KeyCode.Q,   -- hold
    aimbotFov     = 150,              -- px from crosshair
    aimbotSmooth  = 0.15,             -- lerp alpha; 1=instant, ~0=no move
    targetPart    = "Head",           -- "Head" | "HumanoidRootPart"
    showFovCircle = true,
    fovColor      = Color3.fromRGB(255, 255, 255),
    fovThickness  = 1,

    -- ── Hotkeys ──────────────────────────────────────────────
    masterToggle  = Enum.KeyCode.Insert,
}

------------------------------------------------------------------------
-- Services
------------------------------------------------------------------------
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Camera      = workspace.CurrentCamera
local ScreenCenter= Camera.ViewportSize / 2

------------------------------------------------------------------------
-- State
------------------------------------------------------------------------
local masterEnabled = true
local playerBundles = {}   -- [Player] = bundle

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
-- FOV circle (one, shared)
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

-- Returns screenVec2, onScreen, depth(studs)
local function w2s(world)
    local vp, on = Camera:WorldToViewportPoint(world)
    return Vector2.new(vp.X, vp.Y), on, vp.Z
end

------------------------------------------------------------------------
-- 2D bounding box from head-top to feet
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
-- Skeleton bone pairs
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
-- Per-player drawing bundle
------------------------------------------------------------------------
local function allocate()
    return {
        boxOut = newSquare(false, Color3.new(0,0,0), CFG.boxThickness + 1, 1),
        boxIn  = newSquare(false, CFG.boxColor,       CFG.boxThickness,     2),
        hpBg   = newSquare(true,  Color3.fromRGB(40,0,0), 1, 1),
        hpFg   = newSquare(true,  CFG.healthHigh,         1, 2),
        name   = newText(CFG.nameSize,     CFG.nameColor),
        dist   = newText(CFG.nameSize - 2, Color3.fromRGB(200,200,200)),
        bones  = {},    -- Line objects; allocated lazily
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
-- Update one player's visuals (called every RenderStepped)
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

    -- ── Box ──────────────────────────────────────────────────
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

    -- ── Health bar (left side, fills bottom-to-top) ──────────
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

    -- ── Name ─────────────────────────────────────────────────
    if CFG.showNames then
        local label = (player.DisplayName ~= "") and player.DisplayName or player.Name
        b.name.Text     = label
        b.name.Position = Vector2.new(bd.center.X, bd.pos.Y - CFG.nameSize - 2)
        b.name.Visible  = true
    else
        b.name.Visible = false
    end

    -- ── Distance ─────────────────────────────────────────────
    if CFG.showDistance then
        b.dist.Text     = string.format("%.0f", dist)
        b.dist.Position = Vector2.new(bd.center.X, bd.botSC.Y + 2)
        b.dist.Visible  = true
    else
        b.dist.Visible = false
    end

    -- ── Skeleton ─────────────────────────────────────────────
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
-- Aimbot: closest to crosshair within FOV radius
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
    if UserInputService:GetFocusedTextBox() then return end   -- chat open guard

    local target = findTarget()
    if not target then return end

    local cur     = Camera.CFrame
    local desired = CFrame.lookAt(cur.Position, target.Position)
    Camera.CFrame = cur:Lerp(desired, CFG.aimbotSmooth)
end

------------------------------------------------------------------------
-- Render loop
------------------------------------------------------------------------
local renderConn = RunService.RenderStepped:Connect(function()
    Camera       = workspace.CurrentCamera          -- refresh in case of switch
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
-- Master toggle
------------------------------------------------------------------------
UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == CFG.masterToggle then
        masterEnabled = not masterEnabled
        if not masterEnabled then
            for _, b in pairs(playerBundles) do hideBundle(b) end
            fovCircle.Visible = false
        end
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
    print("[HE] Unloaded.")
end

print("[HE] Loaded — Insert: toggle | Q (hold): aim")
