return function(CFG, LocalPlayer)

    local UIS          = game:GetService("UserInputService")
    local Players      = game:GetService("Players")
    local TweenService = game:GetService("TweenService")

    local aimTarget    = nil
    local frameCenter  = Vector2.new(0, 0)
    local frameCamera  = nil
    local activeTween  = nil
    local namecallHook = nil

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
    -- Silent aim: __namecall hook on workspace metatable
    ----------------------------------------------------------------
    local function redirectRay(origin, direction)
        if not CFG.silentAimEnabled then return origin, direction end
        local t = aimTarget
        if not t or not t.Parent then return origin, direction end
        return origin, (t.Position - origin).Unit * direction.Magnitude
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
        setreadonly(mt, false)

        local oldNamecall = mt.__namecall
        mt.__namecall = newcclosure(function(self, ...)
            local method = getnamecallmethod()

            if self == workspace then
                if method == "Raycast" then
                    local origin, direction = ...
                    if origin and direction then
                        local o, d = redirectRay(origin, direction)
                        return oldNamecall(self, o, d, select(3, ...))
                    end
                elseif method == "FindPartOnRay"
                    or method == "FindPartOnRayWithIgnoreList"
                    or method == "FindPartOnRayWithWhitelist" then
                    local ray = ...
                    if ray then
                        local _, d = redirectRay(ray.Origin, ray.Direction)
                        return oldNamecall(self, Ray.new(ray.Origin, d), select(2, ...))
                    end
                end
            end

            return oldNamecall(self, ...)
        end)

        setreadonly(mt, true)
        namecallHook = { mt = mt, orig = oldNamecall }
        print("[HE] Silent aim: __namecall hook active")
    end

    setupSilentAim()

    ----------------------------------------------------------------
    -- Public API
    ----------------------------------------------------------------
    return {
        resolveTarget = function(masterEnabled, screenCenter, camera)
            frameCenter = screenCenter
            frameCamera = camera
            local keyDown = UIS:IsKeyDown(CFG.aimbotKey)
                         and not UIS:GetFocusedTextBox()
            if masterEnabled and keyDown
               and (CFG.aimbotEnabled or CFG.silentAimEnabled) then
                aimTarget = findTarget(screenCenter, camera)
            else
                aimTarget = nil
            end
        end,

        tick = function()
            if not CFG.aimbotEnabled or not aimTarget then
                -- Restore mouse sensitivity the moment we stop aiming
                UIS.MouseDeltaSensitivity = 1
                if activeTween then activeTween:Cancel(); activeTween = nil end
                return
            end

            local cam = workspace.CurrentCamera

            -- Zero out mouse delta: stops Roblox's default camera LocalScript
            -- from snapping the camera back to where the mouse physically is,
            -- which is what defeats every direct CFrame write approach.
            UIS.MouseDeltaSensitivity = 0

            local targetCFrame = CFrame.new(cam.CFrame.Position, aimTarget.Position)

            if CFG.aimbotSmooth <= 0.01 then
                -- Instant: TweenService with 0 time still wins over the
                -- LocalScript because it goes through the engine tween path.
                cam.CFrame = targetCFrame
            else
                -- Smooth: cancel previous tween each frame and start a fresh
                -- one toward the current target position so it tracks movement.
                if activeTween then activeTween:Cancel() end
                activeTween = TweenService:Create(
                    cam,
                    TweenInfo.new(
                        CFG.aimbotSmooth,
                        Enum.EasingStyle.Sine,
                        Enum.EasingDirection.Out),
                    { CFrame = targetCFrame })
                activeTween:Play()
            end
        end,

        updateFovCircle = function(masterEnabled, screenCenter)
            fovCircle.Visible  = masterEnabled and CFG.aimbotEnabled and CFG.showFovCircle
            fovCircle.Position = screenCenter
            fovCircle.Radius   = CFG.aimbotFov
            fovCircle.Color    = CFG.fovColor
        end,

        teardown = function()
            -- Always restore before unloading
            UIS.MouseDeltaSensitivity = 1
            if activeTween then activeTween:Cancel(); activeTween = nil end
            aimTarget = nil

            if namecallHook then
                pcall(setreadonly, namecallHook.mt, false)
                namecallHook.mt.__namecall = namecallHook.orig
                pcall(setreadonly, namecallHook.mt, true)
                namecallHook = nil
            end
            pcall(function() fovCircle:Remove() end)
        end,
    }
end
