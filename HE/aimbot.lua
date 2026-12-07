-- ============================================================
-- [HE] aimbot.lua
-- Factory: (CFG, LocalPlayer) -> { resolveTarget, tick, updateFovCircle, teardown }
--
-- Camera strategy: the PlayerModule camera script reassigns
-- camera.CFrame every frame at RenderPriority.Camera (200). Our loop is
-- bound one priority above it (201), so a DIRECT assignment survives the
-- frame. TweenService does NOT survive: it interpolates on Heartbeat, which
-- runs before RenderStepped, so the camera script wipes the tween's write
-- before the frame is ever drawn. Smoothing is therefore done by hand here
-- against our own persistent rotation state, driven by the frame's dt.
-- ============================================================

return function(CFG, LocalPlayer)

    local UIS          = game:GetService("UserInputService")
    local Players      = game:GetService("Players")

    local aimTarget     = nil
    local frameCamera   = nil
    local smoothRot     = nil
    local wasAiming     = false
    local namecallHook  = nil
    local suppressRedirect = false

    local AIM_KEY = CFG.aimbotKey or Enum.KeyCode.Q

    ----------------------------------------------------------------
    -- FOV circle (guarded: never let a missing Drawing API kill the module)
    ----------------------------------------------------------------
    local fovCircle = nil
    do
        local ok, circle = pcall(function() return Drawing.new("Circle") end)
        if ok and circle then
            fovCircle = circle
            pcall(function()
                fovCircle.NumSides  = 64
                fovCircle.Thickness = CFG.fovThickness or 1
                fovCircle.Filled    = false
                fovCircle.Transparency = 1
                fovCircle.Visible   = false
            end)
        else
            warn("[HE] Drawing API unavailable — FOV circle disabled")
        end
    end

    ----------------------------------------------------------------
    -- Wall check setup
    ----------------------------------------------------------------
    local wallParams = RaycastParams.new()
    wallParams.FilterType = Enum.RaycastFilterType.Exclude
        or Enum.RaycastFilterType.Blacklist
    wallParams.IgnoreWater = true

    ----------------------------------------------------------------
    -- Helpers
    ----------------------------------------------------------------
    local function isAlive(char)
        if not char or not char.Parent then return false end
        local h = char:FindFirstChildOfClass("Humanoid")
        return h ~= nil and h.Health > 0
    end

    local function sameTeam(player)
        if not CFG.teamCheck then return false end
        local mine = LocalPlayer.Team
        return mine ~= nil and mine == player.Team
    end

    -- Performed with redirects suppressed so the silent-aim hook does not
    -- bend our line-of-sight rays toward the previous frame's target.
    local function hasLineOfSight(part, camera)
        if not CFG.aimbotWallCheck then return true end
        local myChar = LocalPlayer.Character
        wallParams.FilterDescendantsInstances = myChar and { myChar } or {}

        local origin = camera.CFrame.Position
        local dir    = part.Position - origin

        local prev = suppressRedirect
        suppressRedirect = true
        local res = workspace:Raycast(origin, dir, wallParams)
        suppressRedirect = prev

        if res == nil then return true end
        return res.Instance:IsDescendantOf(part.Parent)
    end

    local function findTarget(screenCenter, camera)
        local best, bestDist = nil, math.huge
        local maxDist = (CFG.maxDistance and CFG.maxDistance > 0)
            and CFG.maxDistance or math.huge
        local fov = CFG.aimbotFov or 0

        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and not sameTeam(player) then
                local char = player.Character
                if isAlive(char) then
                    local part = char:FindFirstChild(CFG.targetPart or "Head")
                              or char:FindFirstChild("HumanoidRootPart")

                    if part and part:IsA("BasePart") then
                        local ok, vp, on = pcall(
                            camera.WorldToViewportPoint, camera, part.Position)

                        if ok and on then
                            local screenDist = (Vector2.new(vp.X, vp.Y) - screenCenter).Magnitude
                            local worldDist  = (part.Position - camera.CFrame.Position).Magnitude

                            if screenDist < fov
                            and screenDist < bestDist
                            and worldDist <= maxDist then
                                -- only pay for a raycast when this candidate
                                -- would actually replace the current best
                                if hasLineOfSight(part, camera) then
                                    bestDist = screenDist
                                    best     = part
                                end
                            end
                        end
                    end
                end
            end
        end

        return best
    end

    ----------------------------------------------------------------
    -- Silent aim: __namecall hook
    ----------------------------------------------------------------
    local function redirectRay(origin, direction)
        if suppressRedirect or not CFG.silentAimEnabled then
            return origin, direction
        end

        local t = aimTarget
        if not t or not t.Parent then return origin, direction end

        local delta = t.Position - origin
        if delta.Magnitude < 1e-3 then return origin, direction end

        -- Point at the target and never shorten the ray: if the target is
        -- farther away than the caller's original length, the old version
        -- fell short and missed.
        return origin, delta.Unit * math.max(direction.Magnitude, delta.Magnitude)
    end

    local function setupSilentAim()
        if type(getrawmetatable)   ~= "function"
        or type(setreadonly)       ~= "function"
        or type(getnamecallmethod) ~= "function"
        or type(newcclosure)       ~= "function" then
            warn("[HE] Silent aim requires getrawmetatable/setreadonly/" ..
                 "getnamecallmethod/newcclosure — not available on this executor")
            return
        end

        local mt = getrawmetatable(game)
        if type(mt) ~= "table" or type(mt.__namecall) ~= "function" then
            warn("[HE] Silent aim: game metatable has no __namecall")
            return
        end

        setreadonly(mt, false)

        local oldNamecall = mt.__namecall
        mt.__namecall = newcclosure(function(self, ...)
            if self == workspace then
                local method = getnamecallmethod()

                if method == "Raycast" then
                    local origin, direction = ...
                    if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" then
                        local o, d = redirectRay(origin, direction)
                        if d ~= direction then
                            return oldNamecall(self, o, d, select(3, ...))
                        end
                    end
                elseif method == "FindPartOnRay"
                    or method == "FindPartOnRayWithIgnoreList"
                    or method == "FindPartOnRayWithWhitelist" then
                    local ray = ...
                    if typeof(ray) == "Ray" then
                        local o, d = redirectRay(ray.Origin, ray.Direction)
                        if d ~= ray.Direction then
                            return oldNamecall(self, Ray.new(o, d), select(2, ...))
                        end
                    end
                end
            end

            return oldNamecall(self, ...)
        end)

        setreadonly(mt, true)
        namecallHook = { mt = mt, orig = oldNamecall }
        print("[HE] Silent aim: __namecall hook active")
    end

    local okSetup, setupErr = pcall(setupSilentAim)
    if not okSetup then
        warn("[HE] Silent aim setup failed: " .. tostring(setupErr))
    end

    ----------------------------------------------------------------
    -- Aiming state
    ----------------------------------------------------------------
    local function stopAiming()
        if wasAiming then
            wasAiming = false
            UIS.MouseDeltaSensitivity = 1
        end
        smoothRot = nil
    end

    ----------------------------------------------------------------
    -- Public API
    ----------------------------------------------------------------
    return {
        resolveTarget = function(masterEnabled, screenCenter, camera)
            frameCamera = camera or workspace.CurrentCamera

            local cam = frameCamera
            if not cam then
                aimTarget = nil
                return
            end

            local keyDown = UIS:IsKeyDown(AIM_KEY)
                        and UIS:GetFocusedTextBox() == nil
            local wantAim = masterEnabled
                        and keyDown
                        and (CFG.aimbotEnabled or CFG.silentAimEnabled)

            if wantAim then
                aimTarget = findTarget(screenCenter, cam)
            else
                aimTarget = nil
            end
        end,

        -- dt is the render step's deltaTime, forwarded by the loader.
        tick = function(dt)
            dt = dt or (1 / 60)

            if not CFG.aimbotEnabled or not aimTarget or not aimTarget.Parent then
                stopAiming()
                return
            end

            local cam = frameCamera or workspace.CurrentCamera
            if not cam then return end

            if not wasAiming then
                wasAiming = true
                smoothRot = nil
                -- Stops the camera module's mouse-driven rotation so it stops
                -- re-writing a stale orientation underneath us.
                UIS.MouseDeltaSensitivity = 0
            end

            local origin = cam.CFrame.Position
            local target = aimTarget.Position
            local dir    = target - origin
            if dir.Magnitude < 1e-3 then return end

            -- Avoid the degenerate roll when looking near-vertically.
            local up = (math.abs(dir.Unit.Y) > 0.999) and Vector3.zAxis or Vector3.yAxis
            local targetCFrame = CFrame.lookAt(origin, target, up)

            if CFG.aimbotSmooth <= 0.01 then
                cam.CFrame = targetCFrame
                smoothRot  = nil
            else
                -- Exponential smoothing on rotation only; position is pinned
                -- to the live camera origin so movement does not lag.
                smoothRot = smoothRot or cam.CFrame.Rotation
                local alpha = 1 - math.exp(-dt / math.max(CFG.aimbotSmooth, 1e-4))
                smoothRot = smoothRot:Lerp(targetCFrame.Rotation, math.clamp(alpha, 0, 1))
                cam.CFrame = CFrame.new(origin) * smoothRot
            end
        end,

        updateFovCircle = function(masterEnabled, screenCenter)
            if not fovCircle then return end
            fovCircle.Visible  = (not not masterEnabled)
                             and (not not CFG.aimbotEnabled)
                             and (not not CFG.showFovCircle)
            fovCircle.Position = screenCenter
            fovCircle.Radius   = CFG.aimbotFov or 0
            fovCircle.Color    = CFG.fovColor or Color3.new(1, 1, 1)
        end,

        teardown = function()
            stopAiming()
            aimTarget = nil
            frameCamera = nil

            if namecallHook then
                pcall(setreadonly, namecallHook.mt, false)
                namecallHook.mt.__namecall = namecallHook.orig
                pcall(setreadonly, namecallHook.mt, true)
                namecallHook = nil
            end

            if fovCircle then
                pcall(function() fovCircle:Remove() end)
                fovCircle = nil
            end
        end,
    }
end
