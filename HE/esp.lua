-- Factory: call with (CFG, LocalPlayer) → returns ESP module
return function(CFG, LocalPlayer)

    local Camera = workspace.CurrentCamera  -- refreshed by updateAll each frame

    ----------------------------------------------------------------
    -- Drawing primitives
    ----------------------------------------------------------------
    local function newSquare(filled, color, thickness, zindex)
        local d = Drawing.new("Square")
        d.Filled = filled; d.Color = color
        d.Thickness = thickness; d.ZIndex = zindex or 1
        d.Visible = false; return d
    end

    local function newText(size, color)
        local d = Drawing.new("Text")
        d.Size = size; d.Color = color
        d.Outline = true; d.Center = true
        d.Visible = false; return d
    end

    local function newLine(color, thickness)
        local d = Drawing.new("Line")
        d.Color = color; d.Thickness = thickness
        d.Visible = false; return d
    end

    ----------------------------------------------------------------
    -- Utilities
    ----------------------------------------------------------------
    local function isAlive(char)
        if not char then return false end
        local h = char:FindFirstChildOfClass("Humanoid")
        return h and h.Health > 0
    end

    local function sameTeam(player)
        if not CFG.teamCheck then return false end
        return LocalPlayer.Team ~= nil and LocalPlayer.Team == player.Team
    end

    local function lerpColor(a, b, t)
        return Color3.new(
            a.R + (b.R - a.R) * t,
            a.G + (b.G - a.G) * t,
            a.B + (b.B - a.B) * t)
    end

    -- Uses Camera upvalue; valid after updateAll refreshes it
    local function w2s(world)
        local vp, on = Camera:WorldToViewportPoint(world)
        return Vector2.new(vp.X, vp.Y), on, vp.Z
    end

    ----------------------------------------------------------------
    -- Bounding box
    ----------------------------------------------------------------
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
            topSC  = topS, botSC = botS, depth = depth,
        }
    end

    ----------------------------------------------------------------
    -- Skeleton tables
    ----------------------------------------------------------------
    local R15 = {
        {"Head","UpperTorso"}, {"UpperTorso","LowerTorso"}, {"LowerTorso","HumanoidRootPart"},
        {"UpperTorso","LeftUpperArm"},   {"LeftUpperArm","LeftLowerArm"},   {"LeftLowerArm","LeftHand"},
        {"UpperTorso","RightUpperArm"},  {"RightUpperArm","RightLowerArm"}, {"RightLowerArm","RightHand"},
        {"LowerTorso","LeftUpperLeg"},   {"LeftUpperLeg","LeftLowerLeg"},   {"LeftLowerLeg","LeftFoot"},
        {"LowerTorso","RightUpperLeg"},  {"RightUpperLeg","RightLowerLeg"}, {"RightLowerLeg","RightFoot"},
    }
    local R6 = {
        {"Head","Torso"},
        {"Torso","Left Arm"}, {"Torso","Right Arm"},
        {"Torso","Left Leg"}, {"Torso","Right Leg"},
    }
    local function bonePairs(char)
        return char:FindFirstChild("UpperTorso") and R15 or R6
    end

    ----------------------------------------------------------------
    -- Bundle lifecycle
    ----------------------------------------------------------------
    local bundles = {}

    local function allocate()
        return {
            boxOut = newSquare(false, Color3.new(0,0,0),      CFG.boxThickness + 1, 1),
            boxIn  = newSquare(false, CFG.boxColor,            CFG.boxThickness,     2),
            hpBg   = newSquare(true,  Color3.fromRGB(40,0,0), 1, 1),
            hpFg   = newSquare(true,  CFG.healthHigh,          1, 2),
            name   = newText(CFG.nameSize,     CFG.nameColor),
            dist   = newText(CFG.nameSize - 2, Color3.fromRGB(200,200,200)),
            bones  = {},
        }
    end

    local function rm(d) if d and d.Remove then pcall(d.Remove, d) end end

    local function freeBundle(b)
        if not b then return end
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

    ----------------------------------------------------------------
    -- Per-player update (called each RenderStepped)
    ----------------------------------------------------------------
    local function updatePlayer(player, b, masterEnabled)
        local char = player.Character
        if not masterEnabled or not CFG.espEnabled
           or not isAlive(char) or sameTeam(player) then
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

        -- Box
        if CFG.showBoxes then
            b.boxOut.Position = bd.pos - Vector2.new(1,1)
            b.boxOut.Size     = bd.size + Vector2.new(2,2)
            b.boxOut.Visible  = true
            b.boxIn.Position  = bd.pos
            b.boxIn.Size      = bd.size
            b.boxIn.Visible   = true
        else
            b.boxOut.Visible = false; b.boxIn.Visible = false
        end

        -- Health bar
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

        -- Name
        if CFG.showNames then
            local label = (player.DisplayName ~= "") and player.DisplayName or player.Name
            b.name.Text     = label
            b.name.Position = Vector2.new(bd.center.X, bd.pos.Y - CFG.nameSize - 2)
            b.name.Visible  = true
        else
            b.name.Visible = false
        end

        -- Distance
        if CFG.showDistance then
            b.dist.Text     = string.format("%.0f", dist)
            b.dist.Position = Vector2.new(bd.center.X, bd.botSC.Y + 2)
            b.dist.Visible  = true
        else
            b.dist.Visible = false
        end

        -- Skeleton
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

    ----------------------------------------------------------------
    -- Public API
    ----------------------------------------------------------------
    return {
        addPlayer = function(p)
            if p == LocalPlayer then return end
            bundles[p] = allocate()
        end,

        removePlayer = function(p)
            local b = bundles[p]
            if b then freeBundle(b); bundles[p] = nil end
        end,

        -- camera: passed from render loop so w2s and distance are always fresh
        updateAll = function(masterEnabled, camera)
            Camera = camera
            for player, b in pairs(bundles) do
                updatePlayer(player, b, masterEnabled)
            end
        end,

        hideAll = function()
            for _, b in pairs(bundles) do hideBundle(b) end
        end,

        freeAll = function()
            for p, b in pairs(bundles) do
                freeBundle(b); bundles[p] = nil
            end
        end,
    }
end
