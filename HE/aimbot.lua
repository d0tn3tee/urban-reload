-- Factory: call with (CFG, LocalPlayer) → returns Aimbot module
return function(CFG, LocalPlayer)

    local UIS     = game:GetService("UserInputService")
    local Players = game:GetService("Players")

    local aimTarget = nil   -- set/cleared by resolveTarget; read by tick + redirectRay
    local saHooked  = {}

    local fovCircle     = Drawing.new("Circle")
    fovCircle.NumSides  = 64
    fovCircle.Thickness = CFG.fovThickness
    fovCircle.Filled    = false
    fovCircle.Visible   = false

    ----------------------------------------------------------------
    -- Helpers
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

    -- camera passed explicitly: avoids stale upvalue during resolveTarget
    local function findTarget(screenCenter, camera)
        local best, bestDist = nil, math.huge
        for _, player in ipairs(Players:GetPlayers()) do
            if player == LocalPlayer or sameTeam(player) then continue end
            local char = player.Character
            if not isAlive(char) then continue end
            local part = char:FindFirstChild(CFG.targetPart)
                      or char:FindFirstChild("HumanoidRootPart")
            if not part then continue end
            local vp, on = camera:WorldToViewportPoint(part.Position)
            if not on then continue end
            local ss = Vector2.new(vp.X, vp.Y)
            local d  = (ss - screenCenter).Magnitude
            if d < CFG.aimbotFov and d < bestDist then
                bestDist = d; best = part
            end
        end
        return best
    end

    ----------------------------------------------------------------
    -- Silent aim: redirect raycasts toward aimTarget
    ----------------------------------------------------------------
    local function redirectRay(origin, direction)
    -- masterEnabled is not in this module's scope; aimTarget is already nil
    -- when master is off (resolveTarget handles that). Check only what we have.
    if not CFG.silentAimEnabled then return origin, direction end
    local t = aimTarget
    if not t or not t.Parent then return origin, direction end
    return origin, (t.Position - origin).Unit * direction.Magnitude
end

    local function setupSilentAim()
        if type(hookfunction) ~= "function" or type(newcclosure) ~= "function" then
            warn("[HE] hookfunction/newcclosure unavailable — silent aim disabled")
            return
        end

        local function tryHook(target, buildHook)
            local orig
            local hook = buildHook(function(...) return orig(...) end)
            local ok, ret = pcall(hookfunction, target, newcclosure(hook))
            if ok and type(ret) == "function" then
                orig = ret
                table.insert(saHooked, { ref = target, orig = ret })
            end
        end

        tryHook(workspace.Raycast, function(call)
            return function(self, origin, direction, ...)
                local o, d = redirectRay(origin, direction)
                return call(self, o, d, ...)
            end
        end)
        tryHook(workspace.FindPartOnRay, function(call)
            return function(self, ray, ...)
                local _, d = redirectRay(ray.Origin, ray.Direction)
                return call(self, Ray.new(ray.Origin, d), ...)
            end
        end)
        tryHook(workspace.FindPartOnRayWithIgnoreList, function(call)
            return function(self, ray, ...)
                local _, d = redirectRay(ray.Origin, ray.Direction)
                return call(self, Ray.new(ray.Origin, d), ...)
            end
        end)
        tryHook(workspace.FindPartOnRayWithWhitelist, function(call)
            return function(self, ray, ...)
                local _, d = redirectRay(ray.Origin, ray.Direction)
                return call(self, Ray.new(ray.Origin, d), ...)
            end
        end)

        if #saHooked > 0 then
            print(string.format("[HE] Silent aim: %d hook(s) active", #saHooked))
        else
            warn("[HE] Silent aim: all hook attempts failed")
        end
    end

    setupSilentAim()

    ----------------------------------------------------------------
    -- Public API
    ----------------------------------------------------------------
    return {
        -- Called first in render loop; resolves shared aimTarget for this frame
        resolveTarget = function(masterEnabled, screenCenter, camera)
            local keyDown = UIS:IsKeyDown(CFG.aimbotKey)
                         and not UIS:GetFocusedTextBox()
            if masterEnabled and keyDown
               and (CFG.aimbotEnabled or CFG.silentAimEnabled) then
                aimTarget = findTarget(screenCenter, camera)
            else
                aimTarget = nil
            end
        end,

        -- Camera lerp; reads workspace.CurrentCamera directly (needs to mutate it)
        tick = function()
            if not CFG.aimbotEnabled or not aimTarget then return end
            local cam     = workspace.CurrentCamera
            local desired = CFrame.lookAt(cam.CFrame.Position, aimTarget.Position)
            cam.CFrame    = cam.CFrame:Lerp(desired, CFG.aimbotSmooth)
        end,

        updateFovCircle = function(masterEnabled, screenCenter)
            fovCircle.Visible  = masterEnabled and CFG.aimbotEnabled and CFG.showFovCircle
            fovCircle.Position = screenCenter
            fovCircle.Radius   = CFG.aimbotFov
            fovCircle.Color    = CFG.fovColor
        end,

        teardown = function()
            aimTarget = nil
            for _, h in ipairs(saHooked) do
                pcall(hookfunction, h.ref, h.orig)
            end
            table.clear(saHooked)
            pcall(function() fovCircle:Remove() end)
        end,
    }
end
