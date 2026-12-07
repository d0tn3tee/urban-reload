-- ============================================================
-- [HE] aimbot.lua
-- Factory: (CFG, LocalPlayer) -> { resolveTarget, tick, updateFovCircle, teardown }
--
-- Camera strategy: direct CFrame write at a very late render priority, with
-- manual dt-based smoothing. TweenService is deliberately NOT used: tween
-- interpolation happens on Heartbeat, before RenderStepped, so the camera
-- script wipes it before the frame renders.
--
-- Self-healing: if the camera keeps getting rewritten by something else
-- between frames, the module logs it and falls back to mousemoverel.
-- Set _G.HE_Debug = true for verbose output.
-- ============================================================

return function(CFG, LocalPlayer)

    local UIS     = game:GetService("UserInputService")
    local Players = game:GetService("Players")

    local aimTarget       = nil
    local frameCamera     = nil
    local smoothRot       = nil
    local wasAiming       = false
    local namecallHook    = nil
    local suppressRedirect = false

    local AIM_KEY = CFG.aimbotKey or Enum.KeyCode.Q

    -- overwrite detection / fallback
    local lastWritten   = nil
    local overwriteHits = 0
    local useMouseRel   = false
    local lastDbg       = 0

    local function dbg(...)
        if not _G.HE_Debug then return end
        local now = os.clock()
        if now - lastDbg < 0.5 then return end
        lastDbg = now
        print("[HE][dbg]", ...)
    end

    ----------------------------------------------------------------
    -- FOV circle
    ----------------------------------------------------------------
    local fovCircle = nil
    do
        local ok, circle = pcall(function() return Drawing.new("Circle") end)
        if ok and circle then
            fovCircle = circle
            pcall(function()
                fovCircle.NumSides     = 64
                fovCircle.Thickness    = CFG.fovThickness or 1
                fovCircle.Filled       = false
                fovCircle.Transparency = 1
                fovCircle.Visible      = false
            end)
        else
            warn("[HE] Drawing API unavailable — FOV circle disabled")
        end
    end

    ----------------------------------------------------------------
    -- Wall check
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

    local function hasLineOfSight(part, camera)
        if not CFG.aimbotWallCheck then return true end
        local myChar = LocalPlayer.Character
        wallParams.FilterDescendantsInstances = myChar and { myChar } or {}

        local prev = suppressRedirect
        suppressRedirect = true
        local res = workspace:Raycast(
            camera.CFrame.Position, part.Position - camera.CFrame.Position, wallParams)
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
                            local sd = (Vector2.new(vp.X, vp.Y) - screenCenter).Magnitude
                            local wd = (part.Position - camera.CFrame.Position).Magnitude

                            if sd < fov and sd < bestDist and wd <= maxDist then
                                if hasLineOfSight(part, camera) then
                                    bestDist = sd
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
    -- Silent aim
    ----------------------------------------------------------------
    local function redirectRay(origin, direction)
        if suppressRedirect or not CFG.silentAimEnabled then
            return origin, direction
        end
        local t = aimTarget
        if not t or not t.Parent then return origin, direction end

        local delta = t.Position - origin
        if delta.Magnitude < 1e-3 then return origin, direction end

        return origin, delta.Unit * math.max(direction.Magnitude, delta.Magnitude)
    end

    local function setupSilentAim()
        if type(getrawmetatable)   ~= "function"
        or type(setreadonly)       ~= "function"
        or type(getnamecallmethod) ~= "function"
        or type(newcclosure)       ~= "function" then
            warn("[HE] Silent aim: executor lacks hooking functions")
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
    -- State
    ----------------------------------------------------------------
    local function stopAiming()
        if wasAiming then
            wasAiming = false
            UIS.MouseDeltaSensitivity = 1
        end
        smoothRot   = nil
        lastWritten = nil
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

            aimTarget = wantAim and findTarget(screenCenter, cam) or nil

            if aimTarget then
                dbg("acquired:", aimTarget:GetFullName())
            elseif wantAim then
                dbg("aiming, no target in FOV")
            end
        end,

        tick = function(dt)
            dt = dt or (1 / 60)

            if not CFG.aimbotEnabled or not aimTarget or not aimTarget.Parent then
                stopAiming()
                return
            end

            local cam = frameCamera or workspace.CurrentCamera
            if not cam then return end

            ------------------------------------------------------
            -- Did anything overwrite us since last frame?
            ------------------------------------------------------
            if wasAiming and lastWritten then
                local drift = (cam.CFrame.LookVector - lastWritten.LookVector).Magnitude
                if drift > 0.02 then
                    overwriteHits = overwriteHits + 1
                    if overwriteHits == 20 and not useMouseRel then
                        if type(mousemoverel) == "function" then
                            useMouseRel = true
                            print("[HE] Camera is being overwritten — switching to mousemoverel")
                        else
                            warn("[HE] Camera overwritten and mousemoverel unavailable")
                        end
                    end
                end
            end

            ------------------------------------------------------
            -- mousemoverel fallback path
            ------------------------------------------------------
            if useMouseRel then
                if not wasAiming then
                    wasAiming = true
                    UIS.MouseDeltaSensitivity = 1
                end
                local vp, on = cam:WorldToViewportPoint(aimTarget.Position)
                if on then
                    local center = cam.ViewportSize / 2
                    local d = Vector2.new(vp.X, vp.Y) - center
                    local gain = math.clamp(
                        dt / math.max(CFG.aimbotSmooth, 1e-4), 0, 1)
                    mousemoverel(d.X * gain, d.Y * gain)
                end
                dbg("mousemoverel mode")
                return
            end

            ------------------------------------------------------
            -- Direct CFrame path
            ------------------------------------------------------
            if not wasAiming then
                wasAiming   = true
                smoothRot   = nil
                UIS.MouseDeltaSensitivity = 0
                dbg("camera type:", tostring(cam.CameraType))
            end

            local origin = cam.CFrame.Position
            local target = aimTarget.Position
            local dir    = target - origin
            if dir.Magnitude < 1e-3 then return end

            local up = (math.abs(dir.Unit.Y) > 0.999) and Vector3.zAxis or Vector3.yAxis
            local targetCFrame = CFrame.lookAt(origin, target, up)

            if CFG.aimbotSmooth <= 0.01 then
                cam.CFrame = targetCFrame
                smoothRot  = nil
            else
                smoothRot = smoothRot or cam.CFrame.Rotation
                local alpha = 1 - math.exp(-dt / math.max(CFG.aimbotSmooth, 1e-4))
                smoothRot = smoothRot:Lerp(targetCFrame.Rotation, math.clamp(alpha, 0, 1))
                cam.CFrame = CFrame.new(origin) * smoothRot
            end

            lastWritten = cam.CFrame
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
            aimTarget   = nil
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
