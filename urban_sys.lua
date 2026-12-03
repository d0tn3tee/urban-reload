--!nocheck
--=====================================================================
--  URBAN.SYS  v3.4  ·  brutalist shell
--  silent aim / camera aim · esp suite · tabbed shell
--  aim base: "Silent aim open source" by reflexscriptt
--=====================================================================

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local HttpService      = game:GetService("HttpService")
local GuiService       = game:GetService("GuiService")
local Stats            = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
local Camera      = workspace.CurrentCamera

local TARGET_GAME_ID = 84448037861644
local CONFIG_FILE    = "urban_sys.json"
local BIND_NAME      = "UrbanSys.render"

local PARTS      = { "Head", "UpperTorso", "Torso", "HumanoidRootPart" }
local PRIORITIES = { "Crosshair", "Distance", "LowHealth", "Time" }
local MODES      = { "Silent", "Camera", "Both" }
local TRACERS    = { "Bottom", "Top", "Mouse" }
local BOX_STYLES = { "Full", "Corner" }
local JITTER_MODES = { "Off", "Sine", "Random" }

local BONE_CHAINS = {
    { "Head", "UpperTorso" }, { "Head", "Torso" },
    { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
    { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
    { "UpperTorso", "LowerTorso" }, { "Torso", "LowerTorso" },
    { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
    { "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}

--=====================================================================
-- re-exec guard
--=====================================================================
if getgenv then
    local prev = getgenv().UrbanSys
    if type(prev) == "table" and type(prev.unload) == "function" then
        pcall(prev.unload)
    end
end

local HAS_DRAWING = false
if Drawing then
    HAS_DRAWING = pcall(function()
        local t = Drawing.new("Text")
        t:Remove()
    end)
end

--=====================================================================
-- palette / themes  (brutalist: flat fills, opaque black, no softness)
--=====================================================================
local C = {
    bg = Color3.fromRGB(247, 243, 232),
    panel = Color3.fromRGB(255, 255, 255),
    card = Color3.fromRGB(255, 233, 74),
    line = Color3.fromRGB(0, 0, 0),
    text = Color3.fromRGB(0, 0, 0),
    dim = Color3.fromRGB(78, 78, 78),
    accent = Color3.fromRGB(0, 196, 255),
    accentText = Color3.fromRGB(0, 0, 0),
    danger = Color3.fromRGB(255, 58, 58),
    ok = Color3.fromRGB(64, 224, 122),
    warn = Color3.fromRGB(255, 166, 0),
    shadow = Color3.fromRGB(0, 0, 0),
}

local THEMES = {
    { name = "Cyan" }, { name = "Acid" }, { name = "Pink" },
    { name = "Orange" }, { name = "Lime" }, { name = "Violet" }, { name = "Ink" },
}

local THEME_ACCENTS = {
    Color3.fromRGB(0, 196, 255), Color3.fromRGB(178, 255, 62),
    Color3.fromRGB(255, 98, 196), Color3.fromRGB(255, 132, 32),
    Color3.fromRGB(140, 232, 40), Color3.fromRGB(166, 108, 255),
    Color3.fromRGB(0, 0, 0),
}

local FONT    = Enum.Font.Code
local FONT_B  = Enum.Font.Code

--=====================================================================
-- state
--=====================================================================
local DEFAULT_AIM = {
    enabled = false, mode = "Silent", hold = false,
    fov = 130, useFOV = true, maxDistance = 350, hitChance = 100,
    part = "Head", teamCheck = true, wallCheck = false,
    priority = "Crosshair", smooth = 0.25, prediction = 1,
    jitter = 0.06, offset = 0, bulletSpeed = 800,
    hitscan = false, gravity = 0, convergence = 90, maxTurn = 720,
    accelTrack = true, verticalLead = true,
    jitterMode = "Sine", jitterFreq = 9,
}

local DEFAULT_ESP = {
    enabled = false, box = true, name = true, distance = true,
    health = true, tracer = false, fill = false,
    teamCheck = true, wallCheck = false, teamColor = true,
    maxDistance = 800, textSize = 12, tracerFrom = "Bottom",
    boxStyle = "Full", skeleton = false, snapline = false, headDot = false,
    offscreenArrow = false, offscreenArrowRange = 150,
    chamsFade = true, toolName = false,
    skeletonThickness = 1, headDotRadius = 3,
}

local function defaultAim() return table.clone(DEFAULT_AIM) end
local function defaultEsp() return table.clone(DEFAULT_ESP) end

local S = {
    aim = defaultAim(),
    esp = defaultEsp(),
    ui = {
        themeIndex = 1,
        hidden = false,
        page = "AIM",
        scale = 1,
        notify = true,
        snap = true,
        remember = true,
        pos = nil,
        size = nil,
        keys = { aim = "RightShift", menu = "RightAlt" },
    },
}

local LIMITS = {
    aim = {
        fov = { 10, 600 }, maxDistance = { 50, 1000 }, hitChance = { 1, 100 },
        smooth = { 0.02, 1 }, prediction = { 0, 2 }, bulletSpeed = { 50, 20000 },
        jitter = { 0, 0.3 }, offset = { -1.5, 1.5 },
        gravity = { 0, 1 }, convergence = { 20, 500 }, maxTurn = { 0, 1440 },
        jitterFreq = { 1, 30 },
    },
    esp = {
        maxDistance = { 50, 3000 }, textSize = { 8, 22 },
        skeletonThickness = { 1, 4 }, headDotRadius = { 2, 10 },
        offscreenArrowRange = { 25, 1000 },
    },
    ui = { scale = { 0.8, 1.35 } },
}

--=====================================================================
-- utils
--=====================================================================
local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function toInt(v)
    if type(v) == "number" then return math.floor(v) end
    local n = tonumber((tostring(v):gsub("[^%d]", "")))
    return n and math.floor(n) or nil
end

local function gameMatches()
    local t = toInt(TARGET_GAME_ID)
    return t ~= nil and (toInt(game.GameId) == t or toInt(game.PlaceId) == t)
end

local function round(v, step)
    if not step or step <= 0 then return v end
    return math.floor(v / step + 0.5) * step
end

local function fmtNum(v, dp)
    if dp and dp > 0 then return string.format("%." .. dp .. "f", v) end
    return tostring(math.floor(v + 0.5))
end

local function mergeInto(dst, src)
    if type(src) ~= "table" then return end
    for g, values in pairs(src) do
        if type(values) == "table" and type(dst[g]) == "table" then
            for k, v in pairs(values) do
                if dst[g][k] ~= nil and type(v) == type(dst[g][k]) then dst[g][k] = v end
            end
        end
    end
end

--=====================================================================
-- config
--=====================================================================
local saveToken = 0

local function saveConfig()
    if type(writefile) ~= "function" then return end
    pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(S)) end)
end

local function scheduleSave()
    saveToken = saveToken + 1
    local token = saveToken
    task.delay(0.35, function()
        if token == saveToken then saveConfig() end
    end)
end

local function num(v, fallback)
    v = tonumber(v)
    if not v or v ~= v then return fallback end
    return v
end

local function vec2Field(t)
    if type(t) ~= "table" then return nil end
    local x, y = tonumber(t[1]), tonumber(t[2])
    if not x or not y or x ~= x or y ~= y then return nil end
    return { x, y }
end

local function validate()
    for group, keys in pairs(LIMITS) do
        if S[group] then
            for k, range in pairs(keys) do
                local v = tonumber(S[group][k])
                S[group][k] = v and clamp(v, range[1], range[2]) or range[1]
            end
        end
    end
    if not table.find(PARTS, S.aim.part) then S.aim.part = "Head" end
    if not table.find(PRIORITIES, S.aim.priority) then S.aim.priority = "Crosshair" end
    if not table.find(MODES, S.aim.mode) then S.aim.mode = "Silent" end
    if not table.find(JITTER_MODES, S.aim.jitterMode) then S.aim.jitterMode = "Sine" end
    if not table.find(TRACERS, S.esp.tracerFrom) then S.esp.tracerFrom = "Bottom" end
    if not table.find(BOX_STYLES, S.esp.boxStyle) then S.esp.boxStyle = "Full" end
    if not THEMES[S.ui.themeIndex] then S.ui.themeIndex = 1 end
    if not (Enum.KeyCode[S.ui.keys.aim]) then S.ui.keys.aim = "RightShift" end
    if not (Enum.KeyCode[S.ui.keys.menu]) or S.ui.keys.menu == "Insert" or S.ui.keys.menu == "LeftAlt" then S.ui.keys.menu = "RightAlt" end
    S.ui.pos = vec2Field(S.ui.pos)
    S.ui.size = vec2Field(S.ui.size)
    S.ui.scale = num(S.ui.scale, 1)
end

local function loadConfig()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
    pcall(function()
        if not isfile(CONFIG_FILE) then return end
        mergeInto(S, HttpService:JSONDecode(readfile(CONFIG_FILE)))
    end)
    validate()
end

--=====================================================================
-- aim: target tracking
--=====================================================================
local SAMPLE_N       = 6
local SAMPLE_MIN_SPAN = 0.03
local SAMPLE_MAX_AGE  = 0.40
local ACCEL_CLAMP     = 900

local tracks = {}

local function trackFor(uid)
    local tr = tracks[uid]
    if not tr then
        tr = { s = {}, accel = Vector3.zero, lastVel = Vector3.zero, lastT = 0 }
        tracks[uid] = tr
    end
    return tr
end

local function pushSample(tr, pos, now)
    local s = tr.s
    s[#s + 1] = { t = now, p = pos }
    while #s > SAMPLE_N do table.remove(s, 1) end
end

local function fitVelocity(tr, now)
    local s = tr.s
    if #s < 3 then return Vector3.zero end
    local span = s[#s].t - s[1].t
    if span < SAMPLE_MIN_SPAN or span > SAMPLE_MAX_AGE then return Vector3.zero end

    local n = #s
    local meanT, mx, my, mz = 0, 0, 0, 0
    for i = 1, n do
        meanT = meanT + s[i].t
        mx = mx + s[i].p.X
        my = my + s[i].p.Y
        mz = mz + s[i].p.Z
    end
    meanT, mx, my, mz = meanT / n, mx / n, my / n, mz / n

    local numX, numY, numZ, den = 0, 0, 0, 0
    for i = 1, n do
        local dt = s[i].t - meanT
        den = den + dt * dt
        numX = numX + dt * (s[i].p.X - mx)
        numY = numY + dt * (s[i].p.Y - my)
        numZ = numZ + dt * (s[i].p.Z - mz)
    end
    if den < 1e-9 then return Vector3.zero end
    return Vector3.new(numX / den, numY / den, numZ / den)
end

local function sample(plr, pos, now)
    local tr = trackFor(plr.UserId)
    pushSample(tr, pos, now)

    local vel = fitVelocity(tr, now)
    if S.aim.accelTrack and tr.lastT > 0 then
        local dt = now - tr.lastT
        if dt > 1e-4 and dt < 0.2 then
            local a = (vel - tr.lastVel) / dt
            if a.Magnitude > ACCEL_CLAMP then a = a.Unit * ACCEL_CLAMP end
            tr.accel = tr.accel:Lerp(a, clamp(dt * 12, 0, 1))
        end
    else
        tr.accel = Vector3.zero
    end
    tr.lastVel, tr.lastT = vel, now
    return vel, tr.accel
end

--=====================================================================
-- aim: ballistics
--=====================================================================
local function interceptTime(origin, pos, vel, speed)
    local r = pos - origin
    if speed >= 1e5 then return 0 end

    local a = vel:Dot(vel) - speed * speed
    local b = 2 * r:Dot(vel)
    local c = r:Dot(r)

    if math.abs(a) < 1e-4 then
        if b == 0 then return 0 end
        return clamp(-c / b, 0, 3)
    end

    local disc = b * b - 4 * a * c
    if disc < 0 then return 0 end

    local sq = math.sqrt(disc)
    local t1, t2 = (-b - sq) / (2 * a), (-b + sq) / (2 * a)
    local best = math.huge
    if t1 > 1e-4 and t1 < best then best = t1 end
    if t2 > 1e-4 and t2 < best then best = t2 end
    if best == math.huge then return 0 end
    return clamp(best, 0, 3)
end

local function leadFor(pos, vel, accel, travel, gravity)
    local lead = vel * travel + 0.5 * accel * travel * travel
    if gravity > 0 then
        lead = lead + Vector3.new(0, 0.5 * workspace.Gravity * gravity * travel * travel, 0)
    end
    if not S.aim.verticalLead then lead = Vector3.new(lead.X, 0, lead.Z) end
    return lead * S.aim.prediction
end

--=====================================================================
-- aim: targeting
--=====================================================================
local centre = Vector2.zero
local aimRayParams = RaycastParams.new()
aimRayParams.FilterType = Enum.RaycastFilterType.Exclude
local espRayParams = RaycastParams.new()
espRayParams.FilterType = Enum.RaycastFilterType.Exclude

local cache = {
    part = nil, plr = nil, accepted = false,
    vel = Vector3.zero, accel = Vector3.zero,
    point = nil, jitter = Vector3.zero, phase = 0, travel = 0,
}

local function resolvePart(char)
    local start = table.find(PARTS, S.aim.part) or 1
    for i = start, #PARTS do
        local p = char:FindFirstChild(PARTS[i])
        if p then return p end
    end
    return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
end

local function visible(part, char)
    if not S.aim.wallCheck then return true end
    local filter = {}
    if LocalPlayer.Character then filter[#filter + 1] = LocalPlayer.Character end
    if char then filter[#filter + 1] = char end
    aimRayParams.FilterDescendantsInstances = filter
    local o = Camera.CFrame.Position
    return workspace:Raycast(o, part.Position - o, aimRayParams) == nil
end

local function aimPoint()
    return cache.point or (Camera.CFrame.Position + Camera.CFrame.LookVector * 100)
end

local function aimRay()
    local o = Camera.CFrame.Position
    local d = aimPoint() - o
    if d.Magnitude < 1e-4 then d = Camera.CFrame.LookVector end
    return Ray.new(o, d.Unit * 1000)
end

local function acquire(now)
    local fov = S.aim.useFOV and S.aim.fov or math.huge
    local maxDist = S.aim.maxDistance
    local origin = Camera.CFrame.Position
    local ownTeam = LocalPlayer.Team
    local speed = S.aim.hitscan and 1e6 or math.max(S.aim.bulletSpeed, 1)

    local best, bestPart, bestVel, bestAccel, bestScore = nil, nil, nil, nil, math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and not (S.aim.teamCheck and ownTeam and plr.Team == ownTeam) then
            local char = plr.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local part = resolvePart(char)
                if part then
                    local raw = part.Position
                    local world = (raw - origin).Magnitude
                    if world <= maxDist then
                        local vel, accel = sample(plr, raw, now)
                        local travel = (speed >= 1e5) and 0 or (world / speed)
                        local predicted = raw + vel * travel
                        local screen, onScreen = Camera:WorldToViewportPoint(predicted)
                        if onScreen and screen.Z > 0 then
                            local dx, dy = screen.X - centre.X, screen.Y - centre.Y
                            local flat = dx * dx + dy * dy
                            if flat < fov * fov then
                                local score
                                if S.aim.priority == "Distance" then
                                    score = world
                                elseif S.aim.priority == "LowHealth" then
                                    score = hum.Health
                                elseif S.aim.priority == "Time" then
                                    score = travel
                                else
                                    score = flat
                                end
                                if score < bestScore and visible(part, char) then
                                    best, bestPart, bestVel, bestAccel, bestScore = plr, part, vel, accel, score
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if not best then
        cache.part, cache.plr, cache.accepted, cache.point = nil, nil, false, nil
        return
    end

    if best ~= cache.plr then
        cache.plr = best
        cache.accepted = S.aim.hitChance >= 100 or math.random(100) <= S.aim.hitChance
    end

    cache.part = cache.accepted and bestPart or nil
    cache.vel = bestVel or Vector3.zero
    cache.accel = bestAccel or Vector3.zero
end

local function solveAim()
    cache.point = nil
    if not cache.part or not cache.part.Parent then return end

    local origin = Camera.CFrame.Position
    local base = cache.part.Position + Vector3.new(0, S.aim.offset, 0)
    local speed = S.aim.hitscan and 1e6 or math.max(S.aim.bulletSpeed, 1)
    local travel = interceptTime(origin, base, cache.vel, speed)
    cache.travel = travel

    cache.point = base + leadFor(base, cache.vel, cache.accel, travel, S.aim.gravity) + cache.jitter
end

--=====================================================================
-- aim: hooks
--=====================================================================
local hooks = { namecall = false, index = false }
local origNamecall, origIndex, mouseObj

local function installHooks()
    if type(hookmetamethod) ~= "function" then return false end
    local namecall = (type(getnamecallmethod) == "function" and getnamecallmethod)
        or (type(debug) == "table" and debug.getnamecallmethod)
    if not namecall then return false end

    if not hooks.namecall then
        hooks.namecall = pcall(function()
            origNamecall = hookmetamethod(Camera, "__namecall", function(self, ...)
                local m = namecall()
                if self == Camera and S.aim.enabled and (S.aim.mode == "Silent" or S.aim.mode == "Both")
                    and cache.part and cache.part.Parent
                    and (m == "ViewportPointToRay" or m == "ScreenPointToRay") then
                    return aimRay()
                end
                return origNamecall(self, ...)
            end)
        end)
    end

    if not hooks.index then
        local ok = pcall(function() mouseObj = LocalPlayer:GetMouse() end)
        if ok and mouseObj then
            hooks.index = pcall(function()
                origIndex = hookmetamethod(mouseObj, "__index", function(self, key)
                    if self == mouseObj and S.aim.enabled and (S.aim.mode == "Silent" or S.aim.mode == "Both")
                        and cache.part and cache.part.Parent then
                        if key == "Hit" then return CFrame.new(Camera.CFrame.Position, aimPoint()) end
                        if key == "UnitRay" then return aimRay() end
                        if key == "Origin" then return CFrame.new(Camera.CFrame.Position) end
                    end
                    return origIndex(self, key)
                end)
            end)
        end
    end

    return hooks.namecall or hooks.index
end

local function removeHooks()
    if hooks.namecall and origNamecall then
        pcall(function() hookmetamethod(Camera, "__namecall", origNamecall) end)
        hooks.namecall, origNamecall = false, nil
    end
    if hooks.index and origIndex and mouseObj then
        pcall(function() hookmetamethod(mouseObj, "__index", origIndex) end)
        hooks.index, origIndex = false, nil
    end
end

--=====================================================================
-- esp
--=====================================================================
local pool = {}

local function newObj(cls)
    local d = Drawing.new(cls)
    d.Visible = false
    return d
end

local function ensurePool(plr)
    local o = pool[plr]
    if o then return o end
    o = {
        box = newObj("Square"), corners = {}, fill = newObj("Square"),
        name = newObj("Text"), dist = newObj("Text"), tool = newObj("Text"),
        hbg = newObj("Square"), hbar = newObj("Square"),
        tracer = newObj("Line"), snap = newObj("Line"), headDot = newObj("Circle"),
        arrow = {}, bones = {},
    }
    o.box.Thickness = 1
    o.box.Filled = false
    o.fill.Filled = true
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
    for i = 1, 8 do local l = newObj("Line"); l.Thickness = 2; o.corners[i] = l end
    for i = 1, #BONE_CHAINS do local l = newObj("Line"); l.Thickness = 1; o.bones[i] = l end
    for i = 1, 3 do local l = newObj("Line"); l.Thickness = 2; o.arrow[i] = l end
    pool[plr] = o
    return o
end

local function hide(o)
    o.box.Visible, o.fill.Visible = false, false
    o.name.Visible, o.dist.Visible, o.tool.Visible = false, false, false
    o.hbg.Visible, o.hbar.Visible = false, false
    o.tracer.Visible, o.snap.Visible, o.headDot.Visible = false, false, false
    for _, l in ipairs(o.corners) do l.Visible = false end
    for _, l in ipairs(o.bones) do l.Visible = false end
    for _, l in ipairs(o.arrow) do l.Visible = false end
end

local function destroyPool(o)
    pcall(function()
        o.box:Remove(); o.fill:Remove(); o.name:Remove(); o.dist:Remove(); o.tool:Remove()
        o.hbg:Remove(); o.hbar:Remove(); o.tracer:Remove(); o.snap:Remove(); o.headDot:Remove()
        for _, l in ipairs(o.corners) do l:Remove() end
        for _, l in ipairs(o.bones) do l:Remove() end
        for _, l in ipairs(o.arrow) do l:Remove() end
    end)
end

local function teamColour(plr)
    if S.esp.teamColor and plr.Team then
        local ok, c = pcall(function() return plr.TeamColor.Color end)
        if ok and c then return c end
    end
    return C.accent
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
        local filter = {}
        if LocalPlayer.Character then filter[#filter + 1] = LocalPlayer.Character end
        filter[#filter + 1] = char
        espRayParams.FilterDescendantsInstances = filter
        occluded = workspace:Raycast(origin, hrp.Position - origin, espRayParams) ~= nil
        if occluded and not S.esp.chamsFade then return hide(o) end
    end

    local opacity = (occluded and S.esp.chamsFade) and 0.55 or 1
    local alpha = 1 - opacity

    local top = (head and head.Position + Vector3.new(0, 0.6, 0)) or (hrp.Position + Vector3.new(0, 2, 0))
    local bottom = hrp.Position - Vector3.new(0, 3, 0)

    local tp, tOn = Camera:WorldToViewportPoint(top)
    local bp, bOn = Camera:WorldToViewportPoint(bottom)

    if not (tOn and bOn) or tp.Z <= 0 or bp.Z <= 0 then
        hide(o)
        if S.esp.offscreenArrow and dist <= S.esp.offscreenArrowRange then
            local vp = Camera.ViewportSize
            local mid = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
            local flatDir = Camera.CFrame:VectorToObjectSpace(hrp.Position - origin)
            local ang = math.atan2(flatDir.X, -flatDir.Z)
            local r = math.min(vp.X, vp.Y) * 0.42
            local tip = mid + Vector2.new(math.sin(ang), -math.cos(ang)) * r
            local back = mid + Vector2.new(math.sin(ang), -math.cos(ang)) * (r - 14)
            local perp = Vector2.new(-math.cos(ang), -math.sin(ang)) * 6
            local col = teamColour(plr)
            for i = 1, 3 do o.arrow[i].Color = col; o.arrow[i].Visible = true end
            o.arrow[1].From, o.arrow[1].To = tip, back + perp
            o.arrow[2].From, o.arrow[2].To = tip, back - perp
            o.arrow[3].From, o.arrow[3].To = back + perp, back - perp
        end
        return
    end

    local h = math.abs(bp.Y - tp.Y)
    local w = h * 0.55
    local x = tp.X - w * 0.5
    local y = tp.Y
    if w < 2 or h < 4 then return hide(o) end

    hide(o)

    local col = teamColour(plr)

    if S.esp.box and S.esp.boxStyle == "Full" then
        o.box.Visible = true
        o.box.Color = col
        o.box.Transparency = alpha
        o.box.Position = Vector2.new(x, y)
        o.box.Size = Vector2.new(w, h)
    elseif S.esp.box then
        local cl = math.min(w, h) * 0.3
        local segs = {
            { x, y, x + cl, y }, { x, y, x, y + cl },
            { x + w, y, x + w - cl, y }, { x + w, y, x + w, y + cl },
            { x, y + h, x + cl, y + h }, { x, y + h, x, y + h - cl },
            { x + w, y + h, x + w - cl, y + h }, { x + w, y + h, x + w, y + h - cl },
        }
        for i = 1, 8 do
            local s = segs[i]
            local l = o.corners[i]
            l.Visible = true
            l.Color = col
            l.Transparency = alpha
            l.From = Vector2.new(s[1], s[2])
            l.To = Vector2.new(s[3], s[4])
        end
    end

    if S.esp.fill then
        o.fill.Visible = true
        o.fill.Color = col
        o.fill.Transparency = 0.86
        o.fill.Position = Vector2.new(x, y)
        o.fill.Size = Vector2.new(w, h)
    end

    if S.esp.name then
        o.name.Visible = true
        o.name.Color = col
        o.name.Size = S.esp.textSize
        o.name.Text = plr.DisplayName
        o.name.Position = Vector2.new(x + w * 0.5, y - S.esp.textSize - 4)
    end

    if S.esp.distance then
        o.dist.Visible = true
        o.dist.Color = col
        o.dist.Size = math.max(S.esp.textSize - 2, 8)
        o.dist.Text = tostring(math.floor(dist)) .. "m"
        o.dist.Position = Vector2.new(x + w * 0.5, y + h + 3)
    end

    if S.esp.health then
        local frac = clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        o.hbg.Visible = true
        o.hbg.Color = Color3.fromRGB(16, 16, 18)
        o.hbg.Transparency = 0.4
        o.hbg.Position = Vector2.new(x - 5, y)
        o.hbg.Size = Vector2.new(2, h)
        o.hbar.Visible = true
        o.hbar.Color = Color3.fromRGB(255 * (1 - frac), 255 * frac, 60)
        o.hbar.Position = Vector2.new(x - 5, y + h * (1 - frac))
        o.hbar.Size = Vector2.new(2, h * frac)
    end

    if S.esp.tracer then
        local vp = Camera.ViewportSize
        local from
        if S.esp.tracerFrom == "Top" then
            from = Vector2.new(vp.X * 0.5, 0)
        elseif S.esp.tracerFrom == "Mouse" then
            local m = UserInputService:GetMouseLocation()
            local inset = GuiService:GetGuiInset()
            from = Vector2.new(m.X - inset.X, m.Y - inset.Y)
        else
            from = Vector2.new(vp.X * 0.5, vp.Y)
        end
        o.tracer.Visible = true
        o.tracer.Color = col
        o.tracer.Thickness = 1
        o.tracer.From = from
        o.tracer.To = Vector2.new(x + w * 0.5, y + h)
    end

    if S.esp.snapline then
        local vp = Camera.ViewportSize
        o.snap.Visible = true
        o.snap.Color = col
        o.snap.Thickness = 1
        o.snap.From = Vector2.new(vp.X * 0.5, 0)
        o.snap.To = Vector2.new(x + w * 0.5, y)
    end

    if S.esp.headDot then
        o.headDot.Visible = true
        o.headDot.Color = col
        o.headDot.Radius = S.esp.headDotRadius
        o.headDot.Position = Vector2.new(x + w * 0.5, tp.Y)
    end

    if S.esp.toolName then
        local tool = char:FindFirstChildOfClass("Tool")
        if tool then
            o.tool.Visible = true
            o.tool.Color = col
            o.tool.Size = math.max(S.esp.textSize - 2, 8)
            o.tool.Text = "[" .. tool.Name .. "]"
            o.tool.Position = Vector2.new(x + w * 0.5, y + h + (S.esp.distance and 16 or 3))
        end
    end

    if S.esp.skeleton then
        for i, chain in ipairs(BONE_CHAINS) do
            local line = o.bones[i]
            local p1, p2 = char:FindFirstChild(chain[1]), char:FindFirstChild(chain[2])
            if p1 and p2 then
                local a, aOn = Camera:WorldToViewportPoint(p1.Position)
                local b, bOn2 = Camera:WorldToViewportPoint(p2.Position)
                if aOn and bOn2 and a.Z > 0 and b.Z > 0 then
                    line.Visible = true
                    line.Color = col
                    line.Thickness = S.esp.skeletonThickness
                    line.From = Vector2.new(a.X, a.Y)
                    line.To = Vector2.new(b.X, b.Y)
                end
            end
        end
    end
end

local ring
if HAS_DRAWING then
    ring = Drawing.new("Circle")
    ring.Thickness = 1
    ring.Transparency = 0.5
    ring.NumSides = 72
    ring.Filled = false
    ring.Visible = false
end

local cameraConn

local function rebindCamera()
    local cam = workspace.CurrentCamera
    if cam == Camera then return end
    if S.aim.enabled then removeHooks() end
    Camera = cam
    cache.point, cache.part, cache.plr, cache.accepted = nil, nil, nil, false
    if ring then ring.Visible = false end
    if cam and S.aim.enabled then installHooks() end
end

cameraConn = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(rebindCamera)

--=====================================================================
-- render
--=====================================================================
local frame = 0
local fpsCounter = 0
local phase = 0

local function dampCamera(goal, dt)
    local rate = (1000 / math.max(S.aim.convergence, 1)) * clamp(S.aim.smooth / 0.25, 0.02, 4)
    local alpha = 1 - math.exp(-rate * dt)
    local delta = Camera.CFrame.LookVector:Angle(goal.LookVector)
    if S.aim.maxTurn > 0 and delta > 1e-5 then
        local maxStep = math.rad(S.aim.maxTurn) * dt
        if delta > maxStep then alpha = alpha * (maxStep / delta) end
    end
    Camera.CFrame = Camera.CFrame:Lerp(goal, clamp(alpha, 0, 1))
end

local function jitterOffset(dt)
    local amp = S.aim.jitter
    if amp <= 0 or S.aim.jitterMode == "Off" then return Vector3.zero end
    if S.aim.jitterMode == "Random" then
        return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * amp
    end
    phase = phase + dt * S.aim.jitterFreq
    return Vector3.new(
        math.sin(phase),
        math.sin(phase * 1.37) * 0.7,
        math.cos(phase * 0.83)
    ) * amp
end

local function render(dt)
    if not Camera then
        rebindCamera()
        if not Camera then return end
    end
    frame = frame + 1
    fpsCounter = fpsCounter + 1
    local vp = Camera.ViewportSize
    centre = Vector2.new(vp.X * 0.5, vp.Y * 0.5)

    if S.aim.enabled then
        local now = os.clock()
        cache.jitter = jitterOffset(dt)
        acquire(now)
        solveAim()
    else
        cache.part, cache.plr, cache.accepted, cache.point = nil, nil, false, nil
    end

    if cache.point and (S.aim.mode == "Camera" or S.aim.mode == "Both") then
        dampCamera(CFrame.lookAt(Camera.CFrame.Position, cache.point), dt)
    end

    if ring then
        ring.Position = centre
        ring.Radius = S.aim.fov
        ring.Color = C.accent
        ring.Visible = S.aim.enabled and S.aim.useFOV and (hooks.namecall or hooks.index)
    end

    if frame % 2 == 0 then
        if S.esp.enabled and HAS_DRAWING then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr == LocalPlayer then
                    if pool[plr] then hide(pool[plr]) end
                elseif not (S.esp.teamCheck and LocalPlayer.Team and plr.Team == LocalPlayer.Team) then
                    drawPlayer(plr, ensurePool(plr))
                elseif pool[plr] then
                    hide(pool[plr])
                end
            end
        elseif HAS_DRAWING then
            for _, o in pairs(pool) do hide(o) end
        end
    end
end

--=====================================================================
-- ui toolkit  (hard corners, opaque strokes, offset shadows)
--=====================================================================
local gui, root, pageHolder, sidebar, hintLbl, popupLayer, toastLayer
local conns = {}
local paints = {}
local pageButtons = {}
local pages = {}
local swatchHost, swatchCount = nil, 0
local dragState
local menuOpen = true
local keySwallowed = false

local DEFAULT_HINT = "RightAlt — menu · aim key rebindable in SETTINGS"

local function bind(sig, fn)
    local c = sig:Connect(fn)
    conns[#conns + 1] = c
    return c
end

local function New(cls, props, parent)
    local inst = Instance.new(cls)
    local p = parent
    for k, v in pairs(props or {}) do
        if k == "Parent" then p = v else inst[k] = v end
    end
    if p then inst.Parent = p end
    return inst
end

local function uiScale()
    return clamp(num(S.ui.scale, 1), 0.8, 1.35)
end

local function corner(inst)
    local c = inst:FindFirstChildOfClass("UICorner")
    if not c then c = New("UICorner", {}, inst) end
    c.CornerRadius = UDim.new(0, 0)
    return c
end

local function stroke(inst, colour, thickness)
    local s = inst:FindFirstChildOfClass("UIStroke")
    if not s then s = New("UIStroke", {}, inst) end
    s.Color = colour or C.line
    s.Thickness = thickness or 2
    s.Transparency = 0
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    return s
end

-- hard offset block behind an element, no blur, opaque black
local function shadow(inst, size)
    size = size or 4
    local s = New("Frame", {
        Size = UDim2.new(1, 0, 1, 0),
        Position = UDim2.new(0, size, 0, size),
        BackgroundColor3 = C.shadow,
        BorderSizePixel = 0,
        ZIndex = math.max(inst.ZIndex - 1, 1),
        Parent = inst.Parent,
    })
    paints[#paints + 1] = function() s.BackgroundColor3 = C.shadow end
    return s
end

local function hint(text)
    if hintLbl then hintLbl.Text = text or DEFAULT_HINT end
end

local function toast(text, colour)
    if not S.ui.notify or not toastLayer then return end
    local t = New("Frame", {
        Size = UDim2.new(0, 204, 0, 30),
        Position = UDim2.new(1, -212, 0, #toastLayer:GetChildren() * 34),
        BackgroundColor3 = C.panel,
        ZIndex = 21,
        Parent = toastLayer,
    })
    corner(t)
    stroke(t, colour or C.accent, 2)
    New("TextLabel", {
        Size = UDim2.new(1, -16, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Font = FONT_B,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = C.text,
        Text = string.upper(text),
        ZIndex = 22,
        Parent = t,
    })
    paints[#paints + 1] = function()
        t.BackgroundColor3 = C.panel
        stroke(t, colour or C.accent, 2)
    end
    task.delay(1.8, function()
        if t.Parent then t:Destroy() end
    end)
end

local function closePopup()
    if popupLayer then
        for _, c in ipairs(popupLayer:GetChildren()) do c:Destroy() end
    end
end

local function openPopup(anchor, items, current, onPick)
    closePopup()
    local ap = anchor.AbsolutePosition
    local p = New("Frame", {
        Size = UDim2.new(0, 172, 0, #items * 26 + 12),
        Position = UDim2.new(0, math.max(ap.X - 172, 8), 0, ap.Y),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        ZIndex = 50,
        Parent = popupLayer,
    })
    corner(p)
    stroke(p, C.line, 2)
    New("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }, p)
    New("UIListLayout", { Padding = UDim.new(0, 1) }, p)
    paints[#paints + 1] = function()
        p.BackgroundColor3 = C.panel
        stroke(p, C.line, 2)
    end

    for _, item in ipairs(items) do
        local b = New("TextButton", {
            Size = UDim2.new(1, 0, 0, 25),
            BackgroundColor3 = C.panel,
            BackgroundTransparency = 1,
            Font = FONT,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextColor3 = item == current and C.accent or C.text,
            Text = "  " .. string.upper(tostring(item)),
            ZIndex = 51,
            Parent = p,
        })
        b.MouseEnter:Connect(function()
            b.BackgroundTransparency = 0
            b.BackgroundColor3 = C.accent
            b.TextColor3 = C.accentText
        end)
        b.MouseLeave:Connect(function()
            b.BackgroundTransparency = 1
            b.TextColor3 = item == current and C.accent or C.text
        end)
        b.MouseButton1Click:Connect(function()
            onPick(item)
            closePopup()
            scheduleSave()
        end)
    end
end

local function card(parent, title)
    local c = New("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        ZIndex = 6,
        Parent = parent,
    })
    corner(c)
    stroke(c, C.line, 2)
    New("UIPadding", {
        PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
        PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
    }, c)
    New("UIListLayout", { Padding = UDim.new(0, 6) }, c)
    if title then
        local h = New("TextLabel", {
            Size = UDim2.new(1, 0, 0, 16),
            BackgroundTransparency = 1,
            Font = FONT_B,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextColor3 = C.text,
            Text = string.upper(title),
            Parent = c,
        })
        paints[#paints + 1] = function() h.TextColor3 = C.text end
    end
    paints[#paints + 1] = function()
        c.BackgroundColor3 = C.panel
        stroke(c, C.line, 2)
    end
    return c
end

local function switch(parent, label, tip, get, set)
    local row = New("TextButton", {
        Size = UDim2.new(1, 0, 0, 26),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        Parent = parent,
    })
    local text = New("TextLabel", {
        Size = UDim2.new(1, -44, 1, 0),
        BackgroundTransparency = 1,
        Font = FONT,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = C.text,
        Text = string.upper(label),
        Parent = row,
    })
    local pill = New("Frame", {
        Size = UDim2.new(0, 34, 0, 16),
        Position = UDim2.new(1, -34, 0.5, -8),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Parent = row,
    })
    corner(pill)
    stroke(pill, C.line, 2)
    local knob = New("Frame", {
        Size = UDim2.new(0, 10, 0, 10),
        Position = UDim2.new(0, 3, 0.5, -5),
        BackgroundColor3 = C.line,
        BorderSizePixel = 0,
        Parent = pill,
    })
    corner(knob)

    local function paint()
        local on = get()
        pill.BackgroundColor3 = on and C.accent or C.panel
        knob.Position = on and UDim2.new(1, -13, 0.5, -5) or UDim2.new(0, 3, 0.5, -5)
        knob.BackgroundColor3 = C.line
        text.TextColor3 = on and C.text or C.dim
    end
    paint()
    paints[#paints + 1] = paint

    row.MouseEnter:Connect(function() text.TextColor3 = C.accent; if tip then hint(tip) end end)
    row.MouseLeave:Connect(function() text.TextColor3 = get() and C.text or C.dim; hint(nil) end)
    row.MouseButton1Click:Connect(function()
        set(not get())
        paint()
        scheduleSave()
    end)
    return paint
end

local function slider(parent, label, min, max, step, dp, get, set)
    local row = New("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Parent = parent })
    local cap = New("TextLabel", {
        Size = UDim2.new(1, -50, 0, 13),
        BackgroundTransparency = 1,
        Font = FONT,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = C.dim,
        Text = string.upper(label),
        Parent = row,
    })
    local box = New("TextBox", {
        Size = UDim2.new(0, 50, 0, 14),
        Position = UDim2.new(1, -50, 0, 0),
        BackgroundTransparency = 1,
        Font = FONT_B,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextColor3 = C.text,
        ClearTextOnFocus = false,
        Text = "",
        Parent = row,
    })
    local track = New("Frame", {
        Size = UDim2.new(1, 0, 0, 3),
        Position = UDim2.new(0, 0, 0, 24),
        BackgroundColor3 = C.line,
        BorderSizePixel = 0,
        Parent = row,
    })
    local fill = New("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Parent = track,
    })
    local knob = New("Frame", {
        Size = UDim2.new(0, 9, 0, 9),
        Position = UDim2.new(0, -4.5, 0.5, -4.5),
        BackgroundColor3 = C.line,
        BorderSizePixel = 0,
        Parent = track,
    })
    corner(knob)

    local function paint()
        local v = clamp(get(), min, max)
        local p = (max - min > 0) and (v - min) / (max - min) or 0
        fill.Size = UDim2.new(p, 0, 1, 0)
        knob.Position = UDim2.new(p, -4.5, 0.5, -4.5)
        fill.BackgroundColor3 = C.accent
        knob.BackgroundColor3 = C.line
        box.TextColor3 = C.text
        cap.TextColor3 = C.dim
        if not box:IsFocused() then box.Text = fmtNum(v, dp) end
    end
    paint()
    paints[#paints + 1] = paint

    track.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragState = { track = track, min = min, max = max, step = step, set = set, paint = paint }
            local w = track.AbsoluteSize.X
            if w > 0 then
                local p = clamp((i.Position.X - track.AbsolutePosition.X) / w, 0, 1)
                set(round(min + p * (max - min), step))
                paint()
            end
        end
    end)

    box.FocusLost:Connect(function()
        local n = tonumber(box.Text)
        if n then set(clamp(round(n, step), min, max)) end
        paint()
        task.defer(function() if box.Parent then paint() end end)
        scheduleSave()
    end)

    return paint
end

local function labeledButton(parent, label)
    local row = New("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Parent = parent })
    New("TextLabel", {
        Size = UDim2.new(1, -96, 1, 0),
        BackgroundTransparency = 1,
        Font = FONT,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = C.dim,
        Text = string.upper(label),
        Parent = row,
    })
    local btn = New("TextButton", {
        Size = UDim2.new(0, 92, 0, 22),
        Position = UDim2.new(1, -92, 0.5, -11),
        BackgroundColor3 = C.card,
        BorderSizePixel = 0,
        Font = FONT_B,
        TextSize = 10,
        TextColor3 = C.text,
        Text = "",
        Parent = row,
    })
    corner(btn)
    stroke(btn, C.line, 2)
    return btn
end

local function select(parent, label, items, get, set)
    local btn = labeledButton(parent, label)

    local function paint()
        btn.Text = string.upper(tostring(get())) .. "  v"
        btn.TextColor3 = C.text
        btn.BackgroundColor3 = C.card
        stroke(btn, C.line, 2)
    end
    paint()
    paints[#paints + 1] = paint

    btn.MouseEnter:Connect(function() btn.BackgroundColor3 = C.accent end)
    btn.MouseLeave:Connect(function() btn.BackgroundColor3 = C.card end)

    btn.MouseButton1Click:Connect(function()
        openPopup(btn, items, get(), function(v)
            set(v)
            paint()
        end)
    end)
    return paint
end

local function keybind(parent, label, get, set)
    local btn = labeledButton(parent, label)
    local capturing = false

    local function paint()
        btn.Text = capturing and "PRESS KEY" or string.upper(tostring(get()))
        btn.TextColor3 = capturing and C.text or C.text
        btn.BackgroundColor3 = capturing and C.warn or C.card
        stroke(btn, C.line, 2)
    end
    paint()
    paints[#paints + 1] = paint

    btn.MouseButton1Click:Connect(function()
        capturing = true
        keySwallowed = false
        paint()
    end)

    bind(UserInputService.InputBegan, function(i)
        if not capturing then return end
        if i.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if i.KeyCode == Enum.KeyCode.Unknown then return end
        capturing = false
        keySwallowed = true
        set(i.KeyCode.Name)
        paint()
        scheduleSave()
    end)

    return paint
end

local function button(parent, label, colour, onClick, width)
    local b = New("TextButton", {
        Size = UDim2.new(0, width or 78, 0, 24),
        BackgroundColor3 = colour or C.card,
        BorderSizePixel = 0,
        Font = FONT_B,
        TextSize = 10,
        TextColor3 = C.text,
        Text = string.upper(label),
        Parent = parent,
    })
    corner(b)
    stroke(b, C.line, 2)
    b.MouseEnter:Connect(function() b.BackgroundTransparency = 0.25 end)
    b.MouseLeave:Connect(function() b.BackgroundTransparency = 0 end)
    b.MouseButton1Click:Connect(function() onClick() end)
    paints[#paints + 1] = function()
        b.BackgroundColor3 = colour or C.card
        b.TextColor3 = C.text
        stroke(b, C.line, 2)
    end
    return b
end

local function row(parent)
    local r = New("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Parent = parent })
    New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, r)
    return r
end

local function applyTheme(index)
    local t = THEMES[index]
    if not t then return end
    S.ui.themeIndex = index
    C.accent = THEME_ACCENTS[index] or C.accent
    C.accentText = (index == 7) and Color3.fromRGB(255, 255, 255) or C.text
    for _, paint in ipairs(paints) do pcall(paint) end
    if ring then ring.Color = C.accent end
end

local function addSwatch(i)
    local t = THEMES[i]
    if not t or not swatchHost then return end
    local b = New("TextButton", {
        Size = UDim2.new(0, 24, 0, 24),
        BackgroundColor3 = THEME_ACCENTS[i] or C.accent,
        BorderSizePixel = 0,
        Text = "",
        Parent = swatchHost,
    })
    corner(b)
    stroke(b, C.line, 2)
    b.MouseButton1Click:Connect(function()
        applyTheme(i)
        scheduleSave()
        toast("theme: " .. t.name, C.accent)
    end)
    paints[#paints + 1] = function()
        local sel = S.ui.themeIndex == i
        b.Size = sel and UDim2.new(0, 28, 0, 28) or UDim2.new(0, 24, 0, 24)
        stroke(b, sel and C.text or C.line, 2)
    end)
end

local function refreshSwatches()
    if not swatchHost then return end
    for i = swatchCount + 1, #THEMES do addSwatch(i) end
    swatchCount = #THEMES
end

local function makePage(name)
    local page = New("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = C.line,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
        Parent = pageHolder,
    })
    New("UIPadding", {
        PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
        PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 12),
    }, page)
    New("UIListLayout", { Padding = UDim.new(0, 10) }, page)
    pages[name] = page
    paints[#paints + 1] = function() page.ScrollBarImageColor3 = C.line end
    return page
end

local function setPage(name)
    if not pages[name] then return end
    S.ui.page = name
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(pageButtons) do
        b.TextColor3 = (n == name) and C.text or C.dim
        b.BackgroundColor3 = (n == name) and C.accent or C.panel
    end
    closePopup()
    scheduleSave()
end

local aimStatusLbl, espStatusLbl, aimPaint

local function setAim(v)
    S.aim.enabled = v
    if v and not installHooks() then toast("hook failed — camera mode only", C.warn) end
    if aimPaint then aimPaint() end
    if aimStatusLbl then
        aimStatusLbl.Text = v and "ENGAGED" or "IDLE"
        aimStatusLbl.TextColor3 = v and C.ok or C.dim
    end
    if ring then ring.Visible = v and S.aim.useFOV end
    scheduleSave()
end

local function setEsp(v)
    S.esp.enabled = v
    if espStatusLbl then
        espStatusLbl.Text = v and "ACTIVE" or "IDLE"
        espStatusLbl.TextColor3 = v and C.ok or C.dim
    end
    scheduleSave()
end

local function toggleMenu()
    if not gui then return end
    menuOpen = not menuOpen
    S.ui.hidden = not menuOpen
    gui.Enabled = menuOpen
    if menuOpen then closePopup() end
    saveConfig()
end

local function showMenu()
    if not gui then return end
    menuOpen = true
    S.ui.hidden = false
    gui.Enabled = true
end

--=====================================================================
-- ui build
--=====================================================================
local function buildUI()
    gui = New("ScreenGui", {
        Name = "UrbanSys",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 2147483647,
        ZIndexBehavior = Enum.ZIndexBehavior.Global,
    })
    local parented = pcall(function()
        gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
    end)
    if not parented then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end
    gui.Enabled = not S.ui.hidden
    menuOpen = not S.ui.hidden

    popupLayer = New("Frame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        ZIndex = 40,
        Parent = gui,
    })

    -- shadow outside the clipped root
    local rootShadow = nil

    root = New("Frame", {
        Size = UDim2.new(0, 620, 0, 430),
        Position = UDim2.new(0.5, -310, 0.5, -215),
        BackgroundColor3 = C.bg,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 1,
        Parent = gui,
    })
    corner(root)
    stroke(root, C.line, 2)

    rootShadow = New("Frame", {
        Size = UDim2.new(0, 620, 0, 430),
        Position = UDim2.new(0.5, -302, 0.5, -207),
        BackgroundColor3 = C.shadow,
        BorderSizePixel = 0,
        ZIndex = 0,
        Parent = gui,
    })
    corner(rootShadow)
    paints[#paints + 1] = function() rootShadow.BackgroundColor3 = C.shadow end

    local scale = New("UIScale", { Scale = uiScale() }, root)
    paints[#paints + 1] = function()
        scale.Scale = uiScale()
        root.BackgroundColor3 = C.bg
        stroke(root, C.line, 2)
    end

    toastLayer = New("Frame", {
        Size = UDim2.new(1, -24, 0, 140),
        Position = UDim2.new(0, 12, 0, 46),
        BackgroundTransparency = 1,
        ZIndex = 20,
        Parent = root,
    })

    local header = New("Frame", {
        Size = UDim2.new(1, 0, 0, 42),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = root,
    })
    stroke(header, C.line, 2)
    paints[#paints + 1] = function()
        header.BackgroundColor3 = C.accent
        stroke(header, C.line, 2)
    end

    local title = New("TextLabel", {
        Size = UDim2.new(0, 200, 1, 0),
        Position = UDim2.new(0, 12, 0, 0),
        BackgroundTransparency = 1,
        Font = FONT_B,
        TextSize = 16,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = C.text,
        Text = "URBAN.SYS",
        Parent = header,
    })
    paints[#paints + 1] = function() title.TextColor3 = C.text end

    local ver = New("TextLabel", {
        Size = UDim2.new(0, 44, 1, 0),
        Position = UDim2.new(0, 106, 0, 2),
        BackgroundTransparency = 1,
        Font = FONT,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = C.text,
        Text = "v3.4",
        Parent = header,
    })
    paints[#paints + 1] = function() ver.TextColor3 = C.text end

    local chips = New("Frame", {
        Size = UDim2.new(0, 240, 1, 0),
        Position = UDim2.new(1, -288, 0, 0),
        BackgroundTransparency = 1,
        Parent = header,
    })
    New("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0, 6),
    }, chips)

    local function chip(text, colour, w)
        local c = New("TextLabel", {
            Size = UDim2.new(0, w, 0, 18),
            BackgroundColor3 = C.panel,
            Font = FONT_B,
            TextSize = 9,
            TextColor3 = colour or C.text,
            Text = text,
            Parent = chips,
        })
        corner(c)
        stroke(c, C.line, 2)
        paints[#paints + 1] = function()
            c.BackgroundColor3 = C.panel
            stroke(c, C.line, 2)
        end
        return c
    end

    local placeChip = chip(gameMatches() and "PLACE OK" or "PLACE ?", gameMatches() and C.ok or C.warn, 70)
    local fpsChip = chip("-- fps", C.text, 50)
    local pingChip = chip("-- ms", C.text, 54)

    local closeBtn = New("TextButton", {
        Size = UDim2.new(0, 34, 0, 42),
        Position = UDim2.new(1, -34, 0, 0),
        BackgroundColor3 = C.danger,
        BorderSizePixel = 0,
        Font = FONT_B,
        TextSize = 14,
        TextColor3 = C.text,
        Text = "X",
        ZIndex = 4,
        Parent = header,
    })
    stroke(closeBtn, C.line, 2)
    paints[#paints + 1] = function()
        closeBtn.BackgroundColor3 = C.danger
        stroke(closeBtn, C.line, 2)
    end

    sidebar = New("Frame", {
        Size = UDim2.new(0, 96, 1, -76),
        Position = UDim2.new(0, 0, 0, 42),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = root,
    })
    stroke(sidebar, C.line, 2)
    New("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, sidebar)
    New("UIListLayout", { Padding = UDim.new(0, 6) }, sidebar)
    paints[#paints + 1] = function()
        sidebar.BackgroundColor3 = C.panel
        stroke(sidebar, C.line, 2)
    end

    for _, def in ipairs({ { "AIM", "AIM" }, { "VISUAL", "ESP" }, { "CONFIG", "CFG" }, { "SETTINGS", "SYS" } }) do
        local b = New("TextButton", {
            Size = UDim2.new(1, 0, 0, 32),
            BackgroundColor3 = C.panel,
            BorderSizePixel = 0,
            Font = FONT_B,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextColor3 = C.dim,
            Text = "  " .. def[1],
            Parent = sidebar,
        })
        corner(b)
        stroke(b, C.line, 2)
        b.MouseButton1Click:Connect(function() setPage(def[1]) end)
        paints[#paints + 1] = function()
            stroke(b, C.line, 2)
        end
        pageButtons[def[1]] = b
    end

    pageHolder = New("Frame", {
        Size = UDim2.new(1, -96, 1, -76),
        Position = UDim2.new(0, 96, 0, 42),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        ZIndex = 5,
        Parent = root,
    })

    local footer = New("Frame", {
        Size = UDim2.new(1, 0, 0, 34),
        Position = UDim2.new(0, 0, 1, -34),
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = root,
    })
    stroke(footer, C.line, 2)
    paints[#paints + 1] = function()
        footer.BackgroundColor3 = C.panel
        stroke(footer, C.line, 2)
    end

    hintLbl = New("TextLabel", {
        Size = UDim2.new(1, -114, 1, 0),
        Position = UDim2.new(0, 12, 0, 0),
        BackgroundTransparency = 1,
        Font = FONT,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = C.dim,
        Text = DEFAULT_HINT,
        Parent = footer,
    })
    paints[#paints + 1] = function() hintLbl.TextColor3 = C.dim end

    local unloadBtn = New("TextButton", {
        Size = UDim2.new(0, 62, 0, 22),
        Position = UDim2.new(1, -74, 0.5, -11),
        BackgroundColor3 = C.danger,
        BorderSizePixel = 0,
        Font = FONT_B,
        TextSize = 10,
        TextColor3 = C.text,
        Text = "UNLOAD",
        ZIndex = 4,
        Parent = footer,
    })
    corner(unloadBtn)
    stroke(unloadBtn, C.line, 2)
    paints[#paints + 1] = function()
        unloadBtn.BackgroundColor3 = C.danger
        stroke(unloadBtn, C.line, 2)
    end

    local grip = New("Frame", {
        Size = UDim2.new(0, 16, 0, 16),
        Position = UDim2.new(1, -17, 1, -17),
        BackgroundTransparency = 1,
        ZIndex = 5,
        Parent = root,
    })
    for i = 1, 3 do
        New("Frame", {
            Size = UDim2.new(0, 2 + i * 3, 0, 3),
            Position = UDim2.new(1, -(4 + i * 4), 1, -5 - i * 4),
            BackgroundColor3 = C.line,
            BorderSizePixel = 0,
            ZIndex = 5,
            Parent = grip,
        })
    end

    --=============================================================
    -- AIM
    --=============================================================
    local aim = makePage("AIM")

    local master = card(aim, "engine")
    aimPaint = switch(master, "SILENT AIM", "master switch — aim key toggles it", function() return S.aim.enabled end, setAim)
    local aimMeta = New("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Parent = master })
    aimStatusLbl = New("TextLabel", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Font = FONT_B,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = C.dim,
        Text = "IDLE",
        Parent = aimMeta,
    })
    paints[#paints + 1] = function() aimStatusLbl.TextColor3 = S.aim.enabled and C.ok or C.dim end

    keybind(master, "AIM KEY", function() return S.ui.keys.aim end, function(v) S.ui.keys.aim = v end)
    switch(master, "HOLD TO AIM", "fire only while the aim key is held", function() return S.aim.hold end, function(v) S.aim.hold = v end)

    local targ = card(aim, "targeting")
    select(targ, "MODE", MODES, function() return S.aim.mode end, function(v) S.aim.mode = v end)
    select(targ, "PRIORITY", PRIORITIES, function() return S.aim.priority end, function(v) S.aim.priority = v end)
    select(targ, "PART", PARTS, function() return S.aim.part end, function(v) S.aim.part = v end)
    switch(targ, "FOV LIMIT", "restrict acquisition to the on-screen ring", function() return S.aim.useFOV end, function(v) S.aim.useFOV = v end)
    slider(targ, "FOV", 10, 600, 1, 0, function() return S.aim.fov end, function(v) S.aim.fov = v end)

    local ball = card(aim, "ballistics")
    switch(ball, "HITSCAN", "treat the weapon as instantaneous — kills lead entirely", function() return S.aim.hitscan end, function(v) S.aim.hitscan = v end)
    slider(ball, "PROJECTILE SPEED", 50, 20000, 50, 0, function() return S.aim.bulletSpeed end, function(v) S.aim.bulletSpeed = v end)
    slider(ball, "LEAD SCALE %", 0, 200, 1, 0, function() return math.floor(S.aim.prediction * 100) end, function(v) S.aim.prediction = v / 100 end)
    slider(ball, "GRAVITY COMP %", 0, 100, 1, 0, function() return math.floor(S.aim.gravity * 100) end, function(v) S.aim.gravity = v / 100 end)
    switch(ball, "ACCEL TRACKING", "second-order term from the ve
