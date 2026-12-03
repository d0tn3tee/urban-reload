--=============================================================
--  URBAN.SYS — Urban Reload
--  retro terminal UI · esp suite · silent aim / aimlock
--  based on "Silent aim open source" by reflexscriptt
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
local CONFIG_FILE    = "urban_sys.json"
local PARTS          = { "Head", "UpperTorso", "Torso", "HumanoidRootPart" }
local PRIORITIES     = { "Crosshair", "Distance", "LowHealth" }
local MODES          = { "Silent", "Camera", "Both" }
local TRACERS        = { "Bottom", "Top", "Mouse" }
local BOX_STYLES      = { "Full", "Corner" }

-- R15/R6 bone chains walked by resolved limb name, not rig-specific indices — works for either rig
-- since both expose these part names, Motor6D-joined, on the Character model.
local BONE_CHAINS = {
    { "Head", "UpperTorso" }, { "Head", "Torso" },
    { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
    { "Torso", "Left Arm" }, { "Torso", "Right Arm" }, -- R6 fallback names
    { "UpperTorso", "LowerTorso" }, { "Torso", "LowerTorso" },
    { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
    { "Torso", "Left Leg" }, { "Torso", "Right Leg" }, -- R6 fallback names
}

--=============================================================
-- palette
--=============================================================
local C = {
    bg     = Color3.fromRGB(246, 247, 248),
    panel  = Color3.fromRGB(255, 255, 255),
    line   = Color3.fromRGB(226, 228, 231),
    green  = Color3.fromRGB(45, 48, 219),   -- was terminal green; now the one accent color (sliders, fov ring, active states)
    mid    = Color3.fromRGB(90, 96, 102),
    dim    = Color3.fromRGB(134, 142, 150),
    amber  = Color3.fromRGB(255, 176, 0),
    red    = Color3.fromRGB(220, 60, 60),
}

-- user-facing theme presets the colour-picker cycles through; C.green is the live accent
-- mutated in place so every Drawing/UIObject reading off C repaints on the next tick/paint.
local THEME_PRESETS = {
    { name = "Indigo", accent = Color3.fromRGB(45, 48, 219) },
    { name = "Green",  accent = Color3.fromRGB(46, 204, 113) },
    { name = "Red",    accent = Color3.fromRGB(220, 60, 60) },
    { name = "Amber",  accent = Color3.fromRGB(255, 176, 0) },
    { name = "Cyan",   accent = Color3.fromRGB(0, 188, 212) },
    { name = "Pink",   accent = Color3.fromRGB(233, 30, 99) },
}

--=============================================================
-- state
--=============================================================
local S = {
    aim = {
        enabled = false, mode = "Silent", hold = false,
        fov = 130, useFOV = true, maxDistance = 350, hitChance = 100,
        part = "Head", teamCheck = true, wallCheck = false,
        priority = "Crosshair", smooth = 0.25, prediction = 0,
        jitter = 0.06, offset = 0, bulletSpeed = 800,
    },
    esp = {
        enabled = false, box = true, name = true, distance = true,
        health = true, tracer = false, fill = false,
        teamCheck = true, wallCheck = false, teamColor = true,
        maxDistance = 800, textSize = 12, tracerFrom = "Bottom",
        boxStyle = "Full",        -- Full | Corner
        skeleton = false,
        snapline = false,
        headDot = false,
        offscreenArrow = false,
        offscreenArrowRange = 150, -- studs; arrow only draws if the off-screen target is within this
        chamsFade = true,         -- box/fill dims when wallCheck would've hidden it, instead of hiding outright
        toolName = false,
        skeletonThickness = 1,
        headDotRadius = 3,
    },
    ui = {
        themeIndex = 1,     -- index into THEME_PRESETS
        hidden = false,     -- gui.Enabled mirror, persisted so a saved config reopens the way it was left
    },
}

--=============================================================
-- utils
--=============================================================
local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function toInt(v)
    if type(v) == "number" then return math.floor(v) end
    local n = tonumber(tostring(v):gsub("%D", ""))
    return n and math.floor(n) or nil
end

local function gameMatches()
    local t = toInt(TARGET_GAME_ID)
    return toInt(game.GameId) == t or toInt(game.PlaceId) == t
end

local function hex(rgb)
    return string.format("#%02X%02X%02X", rgb.R * 255, rgb.G * 255, rgb.B * 255)
end

--=============================================================
-- config
--=============================================================
local function saveConfig()
    if type(writefile) ~= "function" then return end
    pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(S)) end)
end

local function loadConfig()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
    pcall(function()
        if not isfile(CONFIG_FILE) then return end
        local raw = HttpService:JSONDecode(readfile(CONFIG_FILE))
        for group, values in pairs(raw) do
            if type(values) == "table" and S[group] then
                for k, v in pairs(values) do
                    if S[group][k] ~= nil and type(v) == type(S[group][k]) then
                        S[group][k] = v
                    end
                end
            end
        end
        if not table.find(PARTS, S.aim.part) then S.aim.part = "Head" end
        if not table.find(PRIORITIES, S.aim.priority) then S.aim.priority = "Crosshair" end
        if not table.find(MODES, S.aim.mode) then S.aim.mode = "Silent" end
        if not table.find(TRACERS, S.esp.tracerFrom) then S.esp.tracerFrom = "Bottom" end
        if not table.find(BOX_STYLES, S.esp.boxStyle) then S.esp.boxStyle = "Full" end
        if type(S.ui.themeIndex) ~= "number" or not THEME_PRESETS[S.ui.themeIndex] then S.ui.themeIndex = 1 end
    end)
end

--=============================================================
-- aim: target acquisition
--=============================================================
local centre = Vector2.zero

local function resolvePart(char)
    local start = table.find(PARTS, S.aim.part) or 1
    for i = start, #PARTS do
        local p = char:FindFirstChild(PARTS[i])
        if p then return p end
    end
    return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function visible(part, char)
    if not S.aim.wallCheck then return true end
    local filter = { LocalPlayer.Character }
    if char then table.insert(filter, char) end
    rayParams.FilterDescendantsInstances = filter
    local o = Camera.CFrame.Position
    return workspace:Raycast(o, part.Position - o, rayParams) == nil
end

-- accel tracking: last velocity + timestamp per target, keyed by UserId, so a direction/speed
-- change this frame actually shows up in the lead instead of waiting a full velocity sample behind.
local velHistory = {}

local function trackedAccel(plr, vel, now)
    local prev = velHistory[plr.UserId]
    velHistory[plr.UserId] = { vel = vel, t = now }
    if not prev then return Vector3.zero end
    local dt = now - prev.t
    if dt <= 1e-4 or dt > 0.5 then return Vector3.zero end -- stale/teleport sample, discard
    return (vel - prev.vel) / dt
end

local function leadPosition(part, plr)
    local pos = part.Position + Vector3.new(0, S.aim.offset, 0)
    if S.aim.prediction <= 0 then return pos end

    local vel = part.AssemblyLinearVelocity or Vector3.zero
    local accel = plr and trackedAccel(plr, vel, os.clock()) or Vector3.zero
    local speed = math.max(S.aim.bulletSpeed, 1)

    -- time-of-flight lead: t = dist(t)/bulletSpeed, dist depends on the lead point, so iterate.
    -- 2 passes converges well inside a stud at any sane FOV range/speed combo here.
    local t = (pos - Camera.CFrame.Position).Magnitude / speed
    for _ = 1, 2 do
        local predicted = pos + vel * t + 0.5 * accel * t * t
        t = (predicted - Camera.CFrame.Position).Magnitude / speed
    end

    local lead = vel * t + 0.5 * accel * t * t
    return pos + lead * S.aim.prediction
end

local function selectTarget()
    if S.aim.hitChance < 100 and math.random(100) > S.aim.hitChance then return nil end

    local fov = S.aim.useFOV and S.aim.fov or math.huge
    local maxDist = S.aim.maxDistance
    local origin = Camera.CFrame.Position
    local ownTeam = LocalPlayer.Team

    local best, bestScore, bestFlat = nil, math.huge, math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and not (S.aim.teamCheck and ownTeam and plr.Team == ownTeam) then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local part = resolvePart(char)
                if part then
                    local d = part.Position - origin
                    local world = d.X * d.X + d.Y * d.Y + d.Z * d.Z
                    if world <= maxDist * maxDist then
                        local screen, onScreen = Camera:WorldToViewportPoint(part.Position)
                        if onScreen and screen.Z > 0 then
                            local dx, dy = screen.X - centre.X, screen.Y - centre.Y
                            local flat = dx * dx + dy * dy
                            if flat < fov * fov then
                                local score
                                if S.aim.priority == "Distance" then
                                    score = world
                                elseif S.aim.priority == "LowHealth" then
                                    score = hum.Health
                                else
                                    score = flat
                                end
                                if score < bestScore and visible(part, char) then
                                    best, bestScore, bestFlat = part, score, flat
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return best
end

local cache = { part = nil }

--=============================================================
-- aim: silent hook
--=============================================================
local namecall = getnamecallmethod or debug.getnamecallmethod
local original, originalMouse
local hooked, hookedMouse = false, false

local function jitterPoint(p)
    if S.aim.jitter <= 0 then return p end
    local j = S.aim.jitter
    return p + Vector3.new((math.random() - 0.5) * j, (math.random() - 0.5) * j, (math.random() - 0.5) * j)
end

-- path A: games that build fire direction off Camera:ViewportPointToRay/ScreenPointToRay
local function installHook()
    if hooked then return true end
    if type(hookmetamethod) ~= "function" or type(namecall) ~= "function" then return false end
    local ok = pcall(function()
        original = hookmetamethod(Camera, "__namecall", function(self, ...)
            local m = namecall()
            if (m == "ViewportPointToRay" or m == "ScreenPointToRay")
                and self == Camera and S.aim.enabled and cache.part and cache.part.Parent then
                local plr = Players:GetPlayerFromCharacter(cache.part.Parent)
                local o = Camera.CFrame.Position
                local aim = jitterPoint(leadPosition(cache.part, plr))
                return Ray.new(o, (aim - o).Unit * 1000)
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

-- path B: games that read Mouse.Hit / Mouse.Origin directly (tool:Activated, remote built off mouse.Hit.Position)
-- hooks __index on the player's Mouse instance so Hit/Origin/UnitRay resolve to the locked target instead of cursor
local function installMouseHook()
    if hookedMouse then return true end
    if type(hookmetamethod) ~= "function" or type(namecall) ~= "function" then return false end
    local mouse
    local ok1 = pcall(function() mouse = LocalPlayer:GetMouse() end)
    if not ok1 or not mouse then return false end

    local okIndex = pcall(function()
        originalMouse = hookmetamethod(mouse, "__index", function(self, key)
            if S.aim.enabled and self == mouse and cache.part and cache.part.Parent
                and (key == "Hit" or key == "UnitRay") then
                local plr = Players:GetPlayerFromCharacter(cache.part.Parent)
                local o = Camera.CFrame.Position
                local aim = jitterPoint(leadPosition(cache.part, plr))
                local cf = CFrame.new(o, aim)
                if key == "Hit" then return cf end
                return Ray.new(o, (aim - o).Unit * 1000)
            end
            if key == "Origin" and S.aim.enabled and cache.part and cache.part.Parent then
                return CFrame.new(Camera.CFrame.Position)
            end
            return originalMouse(self, key)
        end)
    end)
    hookedMouse = okIndex
    return okIndex
end

local function removeMouseHook()
    if not hookedMouse or type(hookmetamethod) ~= "function" then return end
    local mouse
    pcall(function() mouse = LocalPlayer:GetMouse() end)
    if mouse and originalMouse then
        pcall(function() hookmetamethod(mouse, "__index", originalMouse) end)
    end
    hookedMouse = false
end

--=============================================================
-- esp
--=============================================================
local pool = {}

local function newObj(cls)
    local d = Drawing.new(cls)
    d.Visible = false
    return d
end

local function ensurePool(plr)
    if pool[plr] then return pool[plr] end
    local o = {
        box   = newObj("Square"),
        -- corner-box variant: 4 short L-shaped lines instead of one outline; drawn as 8 line segments
        corners = {},
        fill  = newObj("Square"),
        name  = newObj("Text"),
        dist  = newObj("Text"),
        tool  = newObj("Text"),
        hbg   = newObj("Square"),
        hbar  = newObj("Square"),
        tracer= newObj("Line"),
        snap  = newObj("Line"),
        headDot = newObj("Circle"),
        arrow = {}, -- 3 Line objects forming a chevron, used only when target is off-FOV
        bones = {}, -- up to #BONE_CHAINS Line objects, created lazily per-chain
    }
    o.box.Thickness = 1
    o.box.Filled = false
    o.fill.Filled = true
    o.fill.Thickness = 0
    o.hbg.Filled = true
    o.hbar.Filled = true
    o.name.Center = true
    o.name.Outline = true
    o.dist.Center = true
    o.dist.Outline = true
    o.tool.Center = true
    o.tool.Outline = true
    o.snap.Thickness = 1
    o.headDot.Filled = true
    o.headDot.NumSides = 16

    for i = 1, 8 do
        local l = newObj("Line")
        l.Thickness = 2
        o.corners[i] = l
    end
    for i = 1, #BONE_CHAINS do
        local l = newObj("Line")
        l.Thickness = 1
        o.bones[i] = l
    end
    for i = 1, 3 do
        local l = newObj("Line")
        l.Thickness = 2
        o.arrow[i] = l
    end

    pool[plr] = o
    return o
end

local function hide(o)
    for k, v in pairs(o) do
        if k == "corners" or k == "bones" or k == "arrow" then
            for _, sub in ipairs(v) do sub.Visible = false end
        else
            v.Visible = false
        end
    end
end

local function destroyPoolEntry(o)
    for k, v in pairs(o) do
        if k == "corners" or k == "bones" or k == "arrow" then
            for _, sub in ipairs(v) do pcall(function() sub:Remove() end) end
        else
            pcall(function() v:Remove() end)
        end
    end
end

local function drawPlayer(plr, o)
    local char = plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return hide(o) end

    local hrp = char:FindFirstChild("HumanoidRootPart")
    local head = char:FindFirstChild("Head")
    if not hrp then return hide(o) end

    local origin = Camera.CFrame.Position
    local dist = (hrp.Position - origin).Magnitude
    if dist > S.esp.maxDistance then return hide(o) end

    local occluded = false
    if S.esp.wallCheck then
        rayParams.FilterDescendantsInstances = { LocalPlayer.Character, char }
        occluded = workspace:Raycast(origin, hrp.Position - origin, rayParams) ~= nil
        if occluded and not S.esp.chamsFade then return hide(o) end
    end

    local top = (head and head.Position + Vector3.new(0, 0.6, 0)) or (hrp.Position + Vector3.new(0, 2, 0))
    local bottom = hrp.Position - Vector3.new(0, 3, 0)

    local tp, tOn = Camera:WorldToViewportPoint(top)
    local bp, bOn = Camera:WorldToViewportPoint(bottom)

    -- off-screen or behind camera: draw an edge arrow pointing at the target instead of hiding it outright
    if not (tOn and bOn) or tp.Z <= 0 or bp.Z <= 0 then
        for _, v in ipairs(o.corners) do v.Visible = false end
        for _, v in ipairs(o.bones) do v.Visible = false end
        o.box.Visible = false; o.fill.Visible = false; o.name.Visible = false
        o.dist.Visible = false; o.hbg.Visible = false; o.hbar.Visible = false
        o.tracer.Visible = false; o.snap.Visible = false; o.headDot.Visible = false
        o.tool.Visible = false

        -- gate: arrow only draws for targets actually near the local player, so a full-map off-screen
        -- enemy doesn't light up the chevron — only ones inside offscreenArrowRange studs do.
        if S.esp.offscreenArrow and dist <= S.esp.offscreenArrowRange then
            local vp = Camera.ViewportSize
            local centreScreen = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
            local dir3 = (hrp.Position - origin)
            local flatDir = (Camera.CFrame:VectorToObjectSpace(dir3))
            local ang = math.atan2(flatDir.X, -flatDir.Z) -- yaw relative to camera facing
            local edgeR = math.min(vp.X, vp.Y) * 0.42
            local tip = centreScreen + Vector2.new(math.sin(ang), -math.cos(ang)) * edgeR
            local back = centreScreen + Vector2.new(math.sin(ang), -math.cos(ang)) * (edgeR - 14)
            local perp = Vector2.new(-math.cos(ang), -math.sin(ang)) * 6
            local colour = C.green
            if S.esp.teamColor and plr.Team then
                local ok, tc = pcall(function() return plr.TeamColor.Color end)
                if ok and tc then colour = tc end
            end
            for i = 1, 3 do o.arrow[i].Color = colour; o.arrow[i].Visible = true end
            o.arrow[1].From, o.arrow[1].To = tip, back + perp
            o.arrow[2].From, o.arrow[2].To = tip, back - perp
            o.arrow[3].From, o.arrow[3].To = back + perp, back - perp
        else
            for _, v in ipairs(o.arrow) do v.Visible = false end
        end
        return
    end
    for _, v in ipairs(o.arrow) do v.Visible = false end

    local h = math.abs(bp.Y - tp.Y)
    local w = h * 0.55
    local x = tp.X - w * 0.5
    local y = tp.Y
    if w < 2 or h < 4 then return hide(o) end

    local colour = C.green
    if S.esp.teamColor and plr.Team then
        local ok, tc = pcall(function() return plr.TeamColor.Color end)
        if ok and tc then colour = tc end
    end
    -- chams fade: occluded-but-tracked targets draw dimmer instead of vanishing when wallCheck is on
    local alpha = (S.esp.wallCheck and occluded and S.esp.chamsFade) and 0.55 or 0

    if S.esp.box and S.esp.boxStyle == "Full" then
        o.box.Visible = true
        o.box.Color = colour
        o.box.Transparency = 1 - alpha * 0.6 -- Drawing uses 0=opaque,1=invisible so invert for fade
        o.box.Position = Vector2.new(x, y)
        o.box.Size = Vector2.new(w, h)
        for _, v in ipairs(o.corners) do v.Visible = false end
    elseif S.esp.box and S.esp.boxStyle == "Corner" then
        o.box.Visible = false
        local cl = math.min(w, h) * 0.3
        local pts = {
            { Vector2.new(x, y), Vector2.new(x + cl, y) }, { Vector2.new(x, y), Vector2.new(x, y + cl) },
            { Vector2.new(x + w, y), Vector2.new(x + w - cl, y) }, { Vector2.new(x + w, y), Vector2.new(x + w, y + cl) },
            { Vector2.new(x, y + h), Vector2.new(x + cl, y + h) }, { Vector2.new(x, y + h), Vector2.new(x, y + h - cl) },
            { Vector2.new(x + w, y + h), Vector2.new(x + w - cl, y + h) }, { Vector2.new(x + w, y + h), Vector2.new(x + w, y + h - cl) },
        }
        for i, seg in ipairs(pts) do
            o.corners[i].Visible = true
            o.corners[i].Color = colour
            o.corners[i].Transparency = 1 - alpha * 0.6
            o.corners[i].From, o.corners[i].To = seg[1], seg[2]
        end
    else
        o.box.Visible = false
        for _, v in ipairs(o.corners) do v.Visible = false end
    end

    if S.esp.fill then
        o.fill.Visible = true
        o.fill.Color = colour
        o.fill.Transparency = 0.85
        o.fill.Position = Vector2.new(x, y)
        o.fill.Size = Vector2.new(w, h)
    else o.fill.Visible = false end

    if S.esp.name then
        o.name.Visible = true
        o.name.Color = colour
        o.name.Size = S.esp.textSize
        o.name.Text = plr.DisplayName
        o.name.Position = Vector2.new(x + w * 0.5, y - S.esp.textSize - 4)
    else o.name.Visible = false end

    if S.esp.distance then
        o.dist.Visible = true
        o.dist.Color = colour
        o.dist.Size = S.esp.textSize - 2
        o.dist.Text = tostring(math.floor(dist)) .. "m"
        o.dist.Position = Vector2.new(x + w * 0.5, y + h + 3)
    else o.dist.Visible = false end

    if S.esp.health then
        local frac = clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        o.hbg.Visible = true
        o.hbg.Color = Color3.fromRGB(20, 20, 20)
        o.hbg.Transparency = 0.4
        o.hbg.Position = Vector2.new(x - 5, y)
        o.hbg.Size = Vector2.new(2, h)
        o.hbar.Visible = true
        o.hbar.Color = Color3.fromRGB(255 * (1 - frac), 255 * frac, 40)
        o.hbar.Position = Vector2.new(x - 5, y + h * (1 - frac))
        o.hbar.Size = Vector2.new(2, h * frac)
    else
        o.hbg.Visible = false
        o.hbar.Visible = false
    end

    if S.esp.tracer then
        local vp = Camera.ViewportSize
        local from
        if S.esp.tracerFrom == "Top" then
            from = Vector2.new(vp.X * 0.5, 0)
        elseif S.esp.tracerFrom == "Mouse" then
            local m = UserInputService:GetMouseLocation()
            from = Vector2.new(m.X, m.Y)
        else
            from = Vector2.new(vp.X * 0.5, vp.Y)
        end
        o.tracer.Visible = true
        o.tracer.Color = colour
        o.tracer.Thickness = 1
        o.tracer.From = from
        o.tracer.To = Vector2.new(x + w * 0.5, y + h)
    else o.tracer.Visible = false end

    if S.esp.snapline then
        local vp = Camera.ViewportSize
        o.snap.Visible = true
        o.snap.Color = colour
        o.snap.Thickness = 1
        o.snap.From = Vector2.new(vp.X * 0.5, 0)
        o.snap.To = Vector2.new(x + w * 0.5, y)
    else o.snap.Visible = false end

    if S.esp.headDot then
        o.headDot.Visible = true
        o.headDot.Color = colour
        o.headDot.Radius = S.esp.headDotRadius
        o.headDot.Position = Vector2.new(x + w * 0.5, tp.Y)
    else o.headDot.Visible = false end

    if S.esp.toolName then
        local toolObj = char:FindFirstChildOfClass("Tool")
        if toolObj then
            o.tool.Visible = true
            o.tool.Color = colour
            o.tool.Size = math.max(S.esp.textSize - 2, 8)
            o.tool.Text = "[" .. toolObj.Name .. "]"
            o.tool.Position = Vector2.new(x + w * 0.5, y + h + (S.esp.distance and 16 or 3))
        else
            o.tool.Visible = false
        end
    else o.tool.Visible = false end

    if S.esp.skeleton then
        local drawn = 0
        for _, chain in ipairs(BONE_CHAINS) do
            local p1 = char:FindFirstChild(chain[1])
            local p2 = char:FindFirstChild(chain[2])
            if p1 and p2 then
                local a, aOn = Camera:WorldToViewportPoint(p1.Position)
                local b, bOn2 = Camera:WorldToViewportPoint(p2.Position)
                if aOn and bOn2 and a.Z > 0 and b.Z > 0 then
                    drawn = drawn + 1
                    local line = o.bones[drawn]
                    line.Visible = true
                    line.Color = colour
                    line.Thickness = S.esp.skeletonThickness
                    line.From = Vector2.new(a.X, a.Y)
                    line.To = Vector2.new(b.X, b.Y)
                end
            end
        end
        for i = drawn + 1, #o.bones do o.bones[i].Visible = false end
    else
        for _, v in ipairs(o.bones) do v.Visible = false end
    end
end

--=============================================================
-- fov ring
--=============================================================
local ring
if Drawing then
    ring = Drawing.new("Circle")
    ring.Thickness = 1
    ring.Color = C.green
    ring.Transparency = 0.55
    ring.NumSides = 72
    ring.Filled = false
    ring.Visible = false
end

--=============================================================
-- loop
--=============================================================
local frame = 0
local renderConn

local function tick()
    frame = frame + 1
    local vp = Camera.ViewportSize
    centre = Vector2.new(vp.X * 0.5, vp.Y * 0.5)

    cache.part = nil
    if S.aim.enabled then cache.part = selectTarget() end

    if cache.part and (S.aim.mode == "Camera" or S.aim.mode == "Both")
        and visible(cache.part, cache.part.Parent) then
        local goal = CFrame.lookAt(Camera.CFrame.Position, leadPosition(cache.part, Players:GetPlayerFromCharacter(cache.part.Parent)))
        Camera.CFrame = Camera.CFrame:Lerp(goal, clamp(S.aim.smooth, 0.02, 1))
    end

    if ring then
        ring.Position = centre
        ring.Radius = S.aim.fov
        ring.Color = C.green
        ring.Visible = S.aim.enabled and S.aim.useFOV and hooked
    end

    if frame % 2 == 0 then
        if S.esp.enabled and Drawing then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr == LocalPlayer then
                    if pool[plr] then hide(pool[plr]) end
                elseif not (S.esp.teamCheck and LocalPlayer.Team and plr.Team == LocalPlayer.Team) then
                    drawPlayer(plr, ensurePool(plr))
                elseif pool[plr] then
                    hide(pool[plr])
                end
            end
        elseif Drawing then
            for _, o in pairs(pool) do hide(o) end
        end
    end
end

--=============================================================
-- ui toolkit
--=============================================================
local gui, conns = nil, {}
local repaintCallbacks = {} -- paint fns that read C.*, re-run on theme change

local function bind(sig, fn)
    local c = sig:Connect(fn)
    table.insert(conns, c)
    return c
end

local function label(parent, text, colour, size)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -16, 0, size and size + 6 or 18)
    l.BackgroundTransparency = 1
    l.Font = Enum.Font.RobotoMono
    l.TextSize = size or 11
    l.TextColor3 = colour or C.dim
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.Text = text
    l.Parent = parent
    return l
end

local function toggle(parent, text, get, set)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -16, 0, 18)
    b.BackgroundTransparency = 1
    b.Font = Enum.Font.RobotoMono
    b.TextSize = 11
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.TextColor3 = C.dim
    b.Text = text
    b.Parent = parent

    local function paint()
        if get() then
            b.TextColor3 = C.green
            b.Text = "[X] " .. text
        else
            b.TextColor3 = C.dim
            b.Text = "[ ] " .. text
        end
    end
    paint()
    table.insert(repaintCallbacks, paint)

    b.MouseEnter:Connect(function() b.BackgroundTransparency = 0.92; b.BackgroundColor3 = C.green end)
    b.MouseLeave:Connect(function() b.BackgroundTransparency = 1 end)

    b.MouseButton1Click:Connect(function()
        set(not get())
        paint()
        saveConfig()
    end)
    return paint
end

local function cycle(parent, prefix, list, get, set)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -16, 0, 18)
    b.BackgroundTransparency = 1
    b.Font = Enum.Font.RobotoMono
    b.TextSize = 11
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.TextColor3 = C.mid
    b.Parent = parent

    local function paint()
        b.Text = prefix .. " > " .. string.upper(tostring(get())) .. "  <<"
    end
    paint()

    b.MouseButton1Click:Connect(function()
        local i = table.find(list, get()) or 1
        set(list[i % #list + 1])
        paint()
        saveConfig()
    end)
    return paint
end

local function slider(parent, text, min, max, get, set, step)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -16, 0, 26)
    row.BackgroundTransparency = 1
    row.Parent = parent

    local cap = Instance.new("TextLabel")
    cap.Size = UDim2.new(1, -52, 0, 12)
    cap.BackgroundTransparency = 1
    cap.Font = Enum.Font.RobotoMono
    cap.TextSize = 10
    cap.TextColor3 = C.dim
    cap.TextXAlignment = Enum.TextXAlignment.Left
    cap.Text = text
    cap.Parent = row

    local read = Instance.new("TextLabel")
    read.Size = UDim2.new(0, 52, 0, 12)
    read.Position = UDim2.new(1, -52, 0, 0)
    read.BackgroundTransparency = 1
    read.Font = Enum.Font.RobotoMono
    read.TextSize = 10
    read.TextColor3 = C.green
    read.TextXAlignment = Enum.TextXAlignment.Right
    read.Parent = row

    local track = Instance.new("Frame")
    track.Size = UDim2.new(1, 0, 0, 3)
    track.Position = UDim2.new(0, 0, 0, 17)
    track.BackgroundColor3 = C.line
    track.BorderSizePixel = 0
    track.Parent = row

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = C.green
    fill.BorderSizePixel = 0
    fill.Parent = track

    local dragging = false

    local function paint()
        local v = clamp(get(), min, max)
        fill.Size = UDim2.new((v - min) / (max - min), 0, 1, 0)
        read.Text = tostring(v)
        fill.BackgroundColor3 = C.green
        read.TextColor3 = C.green
    end
    paint()
    table.insert(repaintCallbacks, paint)

    local function apply(px)
        local w = track.AbsoluteSize.X
        if w <= 0 then return end
        local p = clamp((px - track.AbsolutePosition.X) / w, 0, 1)
        local v = min + p * (max - min)
        if step then v = math.floor(v / step + 0.5) * step end
        set(v)
        paint()
    end

    track.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            apply(i.Position.X)
        end
    end)
    bind(UserInputService.InputChanged, function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            apply(i.Position.X)
        end
    end)
    bind(UserInputService.InputEnded, function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            saveConfig()
        end
    end)

    return paint
end

local function divider(parent)
    label(parent, string.rep("-", 46), C.line, 8)
end

--=============================================================
-- ui build
--=============================================================
local statusLbl

local function buildUI()
    gui = Instance.new("ScreenGui")
    gui.Name = "UrbanSys"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 999

    local ok = pcall(function()
        gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
    end)
    if not ok then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

    gui.Enabled = not S.ui.hidden

    local W, H = 520, 300

    local main = Instance.new("Frame")
    main.Size = UDim2.new(0, W, 0, 0)
    main.Position = UDim2.new(0.5, -W / 2, 0.5, -H / 2)
    main.BackgroundColor3 = C.bg
    main.BorderSizePixel = 0
    main.ClipsDescendants = true
    main.Parent = gui

    local stroke = Instance.new("UIStroke", main)
    stroke.Color = C.green
    stroke.Thickness = 1
    stroke.Transparency = 0.25

    TweenService:Create(main, TweenInfo.new(0.25, Enum.EasingStyle.Quad), {
        Size = UDim2.new(0, W, 0, H),
    }):Play()

    -- scanlines
    local scan = Instance.new("Frame")
    scan.Size = UDim2.new(1, 0, 1, 0)
    scan.BackgroundTransparency = 1
    scan.ClipsDescendants = true
    scan.ZIndex = 0
    scan.Parent = main
    local grid = Instance.new("UIListLayout", scan)
    grid.Padding = UDim.new(0, 2)
    local scanLines = {}
    for _ = 1, math.floor(H / 3) do
        local l = Instance.new("Frame")
        l.Size = UDim2.new(1, 0, 0, 1)
        l.BackgroundColor3 = C.green
        l.BackgroundTransparency = 0.93
        l.BorderSizePixel = 0
        l.Parent = scan
        table.insert(scanLines, l)
    end

    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 30)
    header.BackgroundColor3 = C.panel
    header.BorderSizePixel = 0
    header.ZIndex = 2
    header.Parent = main

    local hbar = Instance.new("Frame")
    hbar.Size = UDim2.new(1, 0, 0, 1)
    hbar.Position = UDim2.new(0, 0, 1, -1)
    hbar.BackgroundColor3 = C.line
    hbar.BorderSizePixel = 0
    hbar.Parent = header

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -60, 1, 0)
    title.Position = UDim2.new(0, 10, 0, 0)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.RobotoMono
    title.TextSize = 13
    title.TextColor3 = C.green
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Text = "URBAN.SYS v2.0"
    title.ZIndex = 3
    title.Parent = header

    local cursor = Instance.new("TextLabel")
    cursor.Size = UDim2.new(0, 10, 1, 0)
    cursor.Position = UDim2.new(1, -66, 0, 0)
    cursor.BackgroundTransparency = 1
    cursor.Font = Enum.Font.RobotoMono
    cursor.TextSize = 13
    cursor.TextColor3 = C.green
    cursor.Text = "_"
    cursor.ZIndex = 3
    cursor.Parent = header

    task.spawn(function()
        while gui and gui.Parent do
            cursor.Visible = not cursor.Visible
            task.wait(0.5)
        end
    end)

    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 22, 0, 30)
    close.Position = UDim2.new(1, -24, 0, 0)
    close.BackgroundTransparency = 1
    close.Font = Enum.Font.RobotoMono
    close.TextSize = 14
    close.TextColor3 = C.dim
    close.Text = "X"
    close.ZIndex = 3
    close.Parent = header

    -- two-column layout: AIM and ESP sit side by side, both always visible, no tab switching
    local content = Instance.new("Frame")
    content.Size = UDim2.new(1, 0, 1, -62)
    content.Position = UDim2.new(0, 0, 0, 30)
    content.BackgroundTransparency = 1
    content.ZIndex = 2
    content.Parent = main

    local colDivider = Instance.new("Frame")
    colDivider.Size = UDim2.new(0, 1, 1, 0)
    colDivider.Position = UDim2.new(0.5, 0, 0, 0)
    colDivider.BackgroundColor3 = C.line
    colDivider.BorderSizePixel = 0
    colDivider.ZIndex = 3
    colDivider.Parent = content

    local headers = { AIM = "AIM", ESP = "ESP", UI = "UI" }
    local pages = {}
    local colIndex = { AIM = 0, ESP = 1 }

    for _, name in ipairs({ "AIM", "ESP" }) do
        local col = colIndex[name]
        local heading = Instance.new("TextLabel")
        heading.Size = UDim2.new(0.5, col == 1 and -9 or -1, 0, 16)
        heading.Position = UDim2.new(0.5 * col, col == 1 and 9 or 1, 0, 0)
        heading.BackgroundTransparency = 1
        heading.Font = Enum.Font.RobotoMono
        heading.TextSize = 11
        heading.TextColor3 = C.green
        heading.TextXAlignment = Enum.TextXAlignment.Left
        heading.Text = "[ " .. headers[name] .. " ]"
        heading.ZIndex = 3
        heading.Parent = content
        table.insert(repaintCallbacks, function() heading.TextColor3 = C.green end)

        local page = Instance.new("ScrollingFrame")
        page.Size = UDim2.new(0.5, col == 1 and -9 or -1, 1, -18)
        page.Position = UDim2.new(0.5 * col, col == 1 and 9 or 1, 0, 18)
        page.BackgroundTransparency = 1
        page.BorderSizePixel = 0
        page.ScrollBarThickness = 2
        page.ScrollBarImageColor3 = C.line
        page.CanvasSize = UDim2.new(0, 0, 0, 0)
        page.AutomaticCanvasSize = Enum.AutomaticSize.Y
        page.Visible = true
        page.ZIndex = 2
        page.Parent = content
        pages[name] = page

        local lay = Instance.new("UIListLayout", page)
        lay.Padding = UDim.new(0, 3)
        Instance.new("UIPadding", page).PaddingLeft = UDim.new(0, 8)
    end

    -- AIM page
    local aimPage = pages.AIM
    local aimStatus = label(aimPage, "STATUS: IDLE", C.dim, 10)

    local aimPaint = toggle(aimPage, "SILENT AIM", function() return S.aim.enabled end, function(v)
        S.aim.enabled = v
        if v then installHook(); installMouseHook() end
        aimStatus.Text = v and "STATUS: ACTIVE" or "STATUS: IDLE"
        aimStatus.TextColor3 = v and C.green or C.dim
    end)

    divider(aimPage)
    cycle(aimPage, "MODE", MODES, function() return S.aim.mode end, function(v) S.aim.mode = v end)
    cycle(aimPage, "PRIORITY", PRIORITIES, function() return S.aim.priority end, function(v) S.aim.priority = v end)
    cycle(aimPage, "PART", PARTS, function() return S.aim.part end, function(v) S.aim.part = v end)
    divider(aimPage)

    slider(aimPage, "FOV", 10, 600, function() return S.aim.fov end, function(v) S.aim.fov = v end, 1)
    slider(aimPage, "MAX RANGE", 50, 1000, function() return S.aim.maxDistance end, function(v) S.aim.maxDistance = v end, 5)
    slider(aimPage, "HIT CHANCE %", 1, 100, function() return S.aim.hitChance end, function(v) S.aim.hitChance = v end, 1)
    slider(aimPage, "SMOOTHING", 2, 100, function() return math.floor(S.aim.smooth * 100) end, function(v) S.aim.smooth = v / 100 end, 1)
    slider(aimPage, "PREDICTION", 0, 100, function() return math.floor(S.aim.prediction * 100) end, function(v) S.aim.prediction = v / 100 end, 1)
    slider(aimPage, "BULLET SPEED", 50, 4000, function() return S.aim.bulletSpeed end, function(v) S.aim.bulletSpeed = v end, 10)
    slider(aimPage, "JITTER x1000", 0, 300, function() return math.floor(S.aim.jitter * 1000) end, function(v) S.aim.jitter = v / 1000 end, 1)
    slider(aimPage, "VERT OFFSET", -150, 150, function() return math.floor(S.aim.offset * 100) end, function(v) S.aim.offset = v / 100 end, 1)
    divider(aimPage)

    toggle(aimPage, "FOV LIMIT", function() return S.aim.useFOV end, function(v) S.aim.useFOV = v end)
    toggle(aimPage, "WALL CHECK", function() return S.aim.wallCheck end, function(v) S.aim.wallCheck = v end)
    toggle(aimPage, "TEAM CHECK", function() return S.aim.teamCheck end, function(v) S.aim.teamCheck = v end)
    toggle(aimPage, "HOLD KEY", function() return S.aim.hold end, function(v) S.aim.hold = v end)

    -- ESP page
    local espPage = pages.ESP
    if not Drawing then
        label(espPage, "! DRAWING API MISSING", C.red, 10)
    end
    toggle(espPage, "ESP MASTER", function() return S.esp.enabled end, function(v) S.esp.enabled = v end)
    divider(espPage)

    toggle(espPage, "BOX", function() return S.esp.box end, function(v) S.esp.box = v end)
    cycle(espPage, "BOX STYLE", BOX_STYLES, function() return S.esp.boxStyle end, function(v) S.esp.boxStyle = v end)
    toggle(espPage, "FILL", function() return S.esp.fill end, function(v) S.esp.fill = v end)
    toggle(espPage, "SKELETON", function() return S.esp.skeleton end, function(v) S.esp.skeleton = v end)
    toggle(espPage, "HEAD DOT", function() return S.esp.headDot end, function(v) S.esp.headDot = v end)
    toggle(espPage, "NAME", function() return S.esp.name end, function(v) S.esp.name = v end)
    toggle(espPage, "DISTANCE", function() return S.esp.distance end, function(v) S.esp.distance = v end)
    toggle(espPage, "TOOL NAME", function() return S.esp.toolName end, function(v) S.esp.toolName = v end)
    toggle(espPage, "HEALTH BAR", function() return S.esp.health end, function(v) S.esp.health = v end)
    toggle(espPage, "TRACER", function() return S.esp.tracer end, function(v) S.esp.tracer = v end)
    cycle(espPage, "TRACER FROM", TRACERS, function() return S.esp.tracerFrom end, function(v) S.esp.tracerFrom = v end)
    toggle(espPage, "SNAPLINE", function() return S.esp.snapline end, function(v) S.esp.snapline = v end)
    toggle(espPage, "OFFSCREEN ARROW", function() return S.esp.offscreenArrow end, function(v) S.esp.offscreenArrow = v end)
    slider(espPage, "ARROW RANGE", 25, 1000, function() return S.esp.offscreenArrowRange end, function(v) S.esp.offscreenArrowRange = v end, 5)
    divider(espPage)

    slider(espPage, "ESP RANGE", 50, 3000, function() return S.esp.maxDistance end, function(v) S.esp.maxDistance = v end, 10)
    slider(espPage, "TEXT SIZE", 8, 22, function() return S.esp.textSize end, function(v) S.esp.textSize = v end, 1)
    slider(espPage, "SKELETON THICKNESS", 1, 4, function() return S.esp.skeletonThickness end, function(v) S.esp.skeletonThickness = v end, 1)
    slider(espPage, "HEAD DOT SIZE", 2, 10, function() return S.esp.headDotRadius end, function(v) S.esp.headDotRadius = v end, 1)
    divider(espPage)

    toggle(espPage, "WALL CHECK", function() return S.esp.wallCheck end, function(v) S.esp.wallCheck = v end)
    toggle(espPage, "CHAMS FADE (SEE THRU WALLS)", function() return S.esp.chamsFade end, function(v) S.esp.chamsFade = v end)
    toggle(espPage, "TEAM CHECK", function() return S.esp.teamCheck end, function(v) S.esp.teamCheck = v end)
    toggle(espPage, "TEAM COLOURS", function() return S.esp.teamColor end, function(v) S.esp.teamColor = v end)

    divider(espPage)
    -- theme: cycles THEME_PRESETS, mutates C.green in place via setTheme (defined below after footer
    -- so it can reach stroke/scanLines/title/cursor/ring/repaintCallbacks), bound after creation.
    local themePaint = cycle(espPage, "THEME", (function()
        local names = {}
        for _, p in ipairs(THEME_PRESETS) do table.insert(names, p.name) end
        return names
    end)(), function() return THEME_PRESETS[S.ui.themeIndex].name end, function(name)
        for i, p in ipairs(THEME_PRESETS) do
            if p.name == name then
                S.ui.themeIndex = i
                C.green = p.accent
                for _, cb in ipairs(repaintCallbacks) do cb() end
                stroke.Color = C.green
                title.TextColor3 = C.green
                cursor.TextColor3 = C.green
                for _, l in ipairs(scanLines) do l.BackgroundColor3 = C.green end
                if ring then ring.Color = C.green end
                break
            end
        end
    end)

    -- footer
    statusLbl = Instance.new("TextLabel")
    statusLbl.Size = UDim2.new(1, -16, 0, 16)
    statusLbl.Position = UDim2.new(0, 8, 1, -30)
    statusLbl.BackgroundTransparency = 1
    statusLbl.Font = Enum.Font.RobotoMono
    statusLbl.TextSize = 9
    statusLbl.TextColor3 = C.dim
    statusLbl.TextXAlignment = Enum.TextXAlignment.Left
    statusLbl.Text = "READY"
    statusLbl.ZIndex = 3
    statusLbl.Parent = main

    local unloadBtn = Instance.new("TextButton")
    unloadBtn.Size = UDim2.new(0, 56, 0, 16)
    unloadBtn.Position = UDim2.new(1, -64, 1, -30)
    unloadBtn.BackgroundColor3 = C.panel
    unloadBtn.BorderSizePixel = 0
    unloadBtn.Font = Enum.Font.RobotoMono
    unloadBtn.TextSize = 9
    unloadBtn.TextColor3 = C.amber
    unloadBtn.Text = "[UNLOAD]"
    unloadBtn.ZIndex = 3
    unloadBtn.Parent = main

    unloadBtn.MouseButton1Click:Connect(function()
        if getgenv and getgenv().UrbanSys then
            pcall(getgenv().UrbanSys.unload)
        end
    end)

    -- hoisted above its original declaration site (was after the drag/hotkey block) so the
    -- footer button below can call it directly instead of duplicating the Enabled/S.ui.hidden flip
    local function setHidden(v)
        S.ui.hidden = v
        gui.Enabled = not v
        saveConfig()
    end

    local hideBtn = Instance.new("TextButton")
    hideBtn.Size = UDim2.new(0, 56, 0, 16)
    hideBtn.Position = UDim2.new(1, -124, 1, -30)
    hideBtn.BackgroundColor3 = C.panel
    hideBtn.BorderSizePixel = 0
    hideBtn.Font = Enum.Font.RobotoMono
    hideBtn.TextSize = 9
    hideBtn.TextColor3 = C.dim
    hideBtn.Text = "[HIDE]"
    hideBtn.ZIndex = 3
    hideBtn.Parent = main

    hideBtn.MouseButton1Click:Connect(function()
        setHidden(true) -- RightCtrl un-hides; button only hides, since once hidden the button is gone too
    end)

    -- apply persisted theme now that every themed instance above exists
    do
        local preset = THEME_PRESETS[S.ui.themeIndex]
        if preset then
            C.green = preset.accent
            for _, cb in ipairs(repaintCallbacks) do cb() end
            stroke.Color = C.green
            title.TextColor3 = C.green
            cursor.TextColor3 = C.green
            for _, l in ipairs(scanLines) do l.BackgroundColor3 = C.green end
            if ring then ring.Color = C.green end
        end
    end

    -- drag
    local drag, dStart, fStart
    header.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            drag, dStart, fStart = true, i.Position, main.Position
        end
    end)
    bind(UserInputService.InputChanged, function(i)
        if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - dStart
            main.Position = UDim2.new(fStart.X.Scale, fStart.X.Offset + d.X, fStart.Y.Scale, fStart.Y.Offset + d.Y)
        end
    end)
    bind(UserInputService.InputEnded, function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            drag = false
        end
    end)

    bind(UserInputService.InputBegan, function(i, processed)
        if processed then return end
        if i.KeyCode == Enum.KeyCode.RightShift then
            if S.aim.hold then
                S.aim.enabled = true
                installHook()
                installMouseHook()
            else
                S.aim.enabled = not S.aim.enabled
                if S.aim.enabled then installHook(); installMouseHook() end
            end
            aimStatus.Text = S.aim.enabled and "STATUS: ACTIVE" or "STATUS: IDLE"
            aimStatus.TextColor3 = S.aim.enabled and C.green or C.dim
        end
    end)
    bind(UserInputService.InputEnded, function(i)
        if i.KeyCode == Enum.KeyCode.RightShift and S.aim.hold then
            S.aim.enabled = false
            aimStatus.Text = "STATUS: IDLE"
            aimStatus.TextColor3 = C.dim
        end
    end)

    local menuOpen = true

    local function closeMenu()
        if not menuOpen then return end
        menuOpen = false
        TweenService:Create(main, TweenInfo.new(0.18), { Size = UDim2.new(0, W, 0, 0) }):Play()
        task.delay(0.2, function() if gui then gui.Enabled = false end end)
    end

    local function openMenu()
        if menuOpen then return end
        menuOpen = true
        if gui then gui.Enabled = true end
        TweenService:Create(main, TweenInfo.new(0.18), { Size = UDim2.new(0, W, 0, H) }):Play()
    end

    local function toggleMenu()
        if menuOpen then closeMenu() else openMenu() end
    end

    close.MouseButton1Click:Connect(closeMenu)

    -- full UI hide (distinct from the open/close tween above): RightControl instantly flips
    -- gui.Enabled and persists S.ui.hidden so a reload keeps it hidden. Menu tween state (menuOpen)
    -- is untouched — re-showing restores whatever open/closed state it was already in.
    -- (setHidden itself now declared earlier, next to the [HIDE] footer button)
    bind(UserInputService.InputBegan, function(i, processed)
        if processed then return end
        if i.KeyCode == Enum.KeyCode.RightControl then
            setHidden(not S.ui.hidden)
        end
    end)

    -- INSERT KEYBINDS, HOME toggles the whole menu open/closed
    bind(UserInputService.InputBegan, function(i, processed)
        if processed then return end
        if i.KeyCode == Enum.KeyCode.Insert or i.KeyCode == Enum.KeyCode.Home then
            toggleMenu()
        end
    end)

    return aimPaint
end

--=============================================================
-- boot
--=============================================================
local function unload()
    removeHook()
    removeMouseHook()
    if renderConn then renderConn:Disconnect() end
    for _, c in ipairs(conns) do c:Disconnect() end
    for _, o in pairs(pool) do destroyPoolEntry(o) end
    if ring then ring:Remove() end
    if gui then gui:Destroy() end
    if getgenv then getgenv().UrbanSys = nil end
end

if not gameMatches() then
    warn(("[URBAN.SYS] wrong game: %s / %s"):format(tostring(game.GameId), tostring(game.PlaceId)))
    return
end

if getgenv and getgenv().UrbanSys then pcall(getgenv().UrbanSys.unload) end

loadConfig()
local okBuild, errBuild = pcall(buildUI)
if not okBuild then
    warn("[URBAN.SYS] buildUI() failed: " .. tostring(errBuild))
end
renderConn = RunService.RenderStepped:Connect(tick)

-- S.aim.enabled can come back true from a saved config; hooks are otherwise only installed
-- from the toggle/hotkey callbacks, so a cold boot with it already on needs this or silent aim
-- stays dead until toggled off and on once.
if S.aim.enabled then
    installHook()
    installMouseHook()
end

Players.PlayerRemoving:Connect(function(plr)
    local o = pool[plr]
    if o then
        destroyPoolEntry(o)
        pool[plr] = nil
    end
end)

if getgenv then getgenv().UrbanSys = { unload = unload, config = S, gui = gui } end

--=============================================================
--  WINDUI SKIN (inlined) — runs immediately after buildUI(), same frame,
--  no poll loop needed since it's no longer a separate script.
--=============================================================
local SK = {
    bg       = Color3.fromRGB(16, 16, 16),    -- WindUI Dark Background
    panel    = Color3.fromRGB(24, 24, 27),    -- WindUI Dark Accent/panel
    card     = Color3.fromRGB(42, 42, 44),    -- WindUI ElementBackground
    line     = Color3.fromRGB(255, 255, 255), -- stroke base, used w/ transparency
    text     = Color3.fromRGB(255, 255, 255),
    dim      = Color3.fromRGB(161, 161, 161), -- WindUI Placeholder
    accent   = Color3.fromRGB(0, 145, 255),   -- WindUI Slider/Checkbox blue
    accentTx = Color3.fromRGB(255, 255, 255),
    danger   = Color3.fromRGB(244, 105, 95),  -- WindUI close-button red
    radius   = UDim.new(0, 18),               -- WindUI squircle radius reads bigger than plain rounded
    radiusSm = UDim.new(0, 14),
    radiusPill = UDim.new(1, 0),
}

local function corner(inst, r)
    local c = inst:FindFirstChildOfClass("UICorner")
    if not c then
        c = Instance.new("UICorner")
        c.Parent = inst
    end
    c.CornerRadius = r or SK.radius
end

local function softStroke(inst, colour, thick, transp)
    local s = inst:FindFirstChildOfClass("UIStroke")
    if not s then
        s = Instance.new("UIStroke")
        s.Parent = inst
    end
    s.Color = colour or SK.line
    s.Thickness = thick or 1
    s.Transparency = transp or 0
    return s
end

local function skinRecursive(inst)
    for _, child in ipairs(inst:GetChildren()) do
        if child:IsA("Frame") then
            if child.BackgroundTransparency and child.BackgroundTransparency > 0.85
                and child.Size.Y.Offset <= 2 then
                child.Visible = false -- strip terminal scanline rows, same as white skin
            elseif child.BackgroundColor3 == Color3.fromRGB(45, 48, 219) then
                child.BackgroundColor3 = SK.accent -- slider fill reads C.green at creation; keep accent, don't flatten to panel
            else
                child.BackgroundColor3 = SK.panel
                corner(child, SK.radiusSm)
                softStroke(child, SK.line, 1, 0.9)
            end
        elseif child:IsA("ScrollingFrame") then
            child.BackgroundColor3 = SK.bg
            child.ScrollBarImageColor3 = SK.dim
        elseif child:IsA("TextButton") then
            child.BackgroundTransparency = 1
            child.TextColor3 = SK.dim
            child.Font = Enum.Font.GothamMedium
        elseif child:IsA("TextLabel") then
            local wasGreen = child.TextColor3 == Color3.fromRGB(45, 48, 219)
                or child.TextColor3 == Color3.fromRGB(57, 255, 20)
            child.TextColor3 = wasGreen and SK.accent or SK.dim
            child.Font = Enum.Font.Gotham
        elseif child:IsA("UIStroke") then
            child.Color = SK.accent
            child.Transparency = 0.75
        end
        skinRecursive(child)
    end
end

local function applySkin(gui)
    if not gui then
        warn("[URBAN.SYS WindUI skin] no gui handle passed — nothing to skin")
        return false
    end

    local main = gui:FindFirstChildWhichIsA("Frame", false) -- direct child only; recursive search
    if not main then                                         -- grabs nested scanline frame first
        warn("[URBAN.SYS WindUI skin] couldn't find root frame")
        return false
    end

    main.BackgroundColor3 = SK.bg
    corner(main, SK.radius)
    softStroke(main, SK.accent, 1, 0.8) -- WindUI's subtle accent-tinted window edge

    for _, s in ipairs(main:GetDescendants()) do
        if s:IsA("UIStroke") then
            s.Color = SK.accent
            s.Transparency = 0.8
            s.Thickness = 1
        end
    end

    skinRecursive(main)

    -- header is urban_sys's 2nd Frame child of main (1st is the scanline container, added first);
    -- FindFirstChild("Frame") would grab the scanline frame instead, so walk children by order.
    local header
    do
        local frames = 0
        for _, c in ipairs(main:GetChildren()) do
            if c:IsA("Frame") then
                frames = frames + 1
                if frames == 2 then header = c; break end
            end
        end
    end
    if header then
        header.BackgroundColor3 = SK.panel
        header.BackgroundTransparency = 0
    end

    for _, d in ipairs(main:GetDescendants()) do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            if d.Text == "URBAN.SYS v2.0" then
                d.TextColor3 = SK.text
                d.Font = Enum.Font.GothamBold
            end
            if d.Text == "_" then
                d.Visible = false -- blinking terminal cursor, no place in WindUI's flat header
            end
        end
    end

    -- live rebind: urban_sys repaints button .Text on every click (tab pills, toggles, cycles),
    -- so a one-shot colour pass desyncs after the first interaction. Same pattern as white_skin.
    local function paintTabOrToggle(b)
        if not b:IsA("TextButton") then return end
        local text = b.Text

        if text:match("^%[ %w+ %]") or text == "  AIM  " or text == "  ESP  " then
            local active = text:match("^%[")
            if active then
                b.BackgroundTransparency = 0
                b.BackgroundColor3 = SK.accent
                b.TextColor3 = SK.accentTx
                corner(b, SK.radiusPill)
            else
                b.BackgroundTransparency = 1
                b.TextColor3 = SK.dim
            end
            return
        end

        if text:match("^%[X%]") or text:match("^%[ %]") then
            local on = text:match("^%[X%]") ~= nil
            b.TextColor3 = on and SK.accent or SK.dim
            b.Font = Enum.Font.GothamMedium
        end
    end

    for _, b in ipairs(main:GetDescendants()) do
        if b:IsA("TextButton") then
            paintTabOrToggle(b)
            b:GetPropertyChangedSignal("Text"):Connect(function() paintTabOrToggle(b) end)
        end
    end

    -- sliders: urban_sys's fill bar reads off C.green at creation time, so a one-shot repaint of
    -- track/fill colours is enough — slider.lua repaints fill.Size itself on drag, never fill.Color.
    for _, frame in ipairs(main:GetDescendants()) do
        if frame:IsA("Frame") and frame.BackgroundColor3 == Color3.fromRGB(226, 228, 231) then
            frame.BackgroundColor3 = SK.card -- slider track
        end
    end

    for _, b in ipairs(main:GetDescendants()) do
        if b:IsA("TextButton") and b.Text == "[UNLOAD]" then
            b.BackgroundColor3 = SK.bg
            b.TextColor3 = SK.danger
            corner(b, SK.radiusSm)
            softStroke(b, SK.danger, 1, 0.5)
        elseif b:IsA("TextButton") and b.Text == "[HIDE]" then
            b.BackgroundColor3 = SK.bg
            b.TextColor3 = SK.dim
            corner(b, SK.radiusSm)
            softStroke(b, SK.line, 1, 0.85)
        end
    end

    return true
end


local okSkin, errSkin = pcall(applySkin, gui)
if not okSkin then
    warn("[URBAN.SYS] applySkin() failed: " .. tostring(errSkin))
end
