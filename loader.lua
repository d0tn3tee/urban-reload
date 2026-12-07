-- ============================================================
-- [HE] Loader — HTTP edition
-- Execute in your executor:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/d0tn3tee/urban-reload/refs/heads/main/loader.lua"))()
--
-- Safe to re-execute: any previous instance is torn down first, so the
-- namecall hook and render binding never stack.
-- ============================================================

local BASE = "https://raw.githubusercontent.com/d0tn3tee/urban-reload/refs/heads/main/HE/"

-- Roll back a previous run before touching anything global
if _G.HE_Cleanup then
    pcall(_G.HE_Cleanup)
    _G.HE_Cleanup = nil
end

local function load(name)
    local url = BASE .. name
    local ok, content = pcall(game.HttpGet, game, url)
    assert(ok and type(content) == "string" and #content > 0,
        string.format("[HE] Failed to fetch '%s' — check the file exists on main branch\nError: %s", name, tostring(content)))
    local fn, err = loadstring(content, "@" .. name)
    assert(fn, string.format("[HE] Parse error in '%s': %s", name, tostring(err)))
    return fn()
end

------------------------------------------------------------------------
-- Boot
------------------------------------------------------------------------
local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    LocalPlayer = Players.LocalPlayer
end

-- Anything that may already be half-installed if this run fails partway
local boot = {
    esp    = nil,
    aimbot = nil,
    ui     = nil,
    conns  = {},
}

local function rollback()
    if boot.ui then pcall(boot.ui.cleanup) end
    if boot.aimbot then pcall(boot.aimbot.teardown) end
    if boot.esp then pcall(boot.esp.freeAll) end
    for _, c in ipairs(boot.conns) do pcall(c.Disconnect, c) end
    table.clear(boot.conns)
end

local okBoot, bootErr = pcall(function()
    local CFG = load("config.lua")

    boot.esp    = load("esp.lua")(CFG, LocalPlayer)
    boot.aimbot = load("aimbot.lua")(CFG, LocalPlayer)

    local masterEnabled = true

    boot.ui = load("ui.lua")(CFG, {
        masterEnabled = function()  return masterEnabled end,
        toggleMaster  = function()
            masterEnabled = not masterEnabled
            if not masterEnabled then boot.esp.hideAll() end
        end,
        onESPOff = function() boot.esp.hideAll() end,
    })

    ----------------------------------------------------------------
    -- Player management
    ----------------------------------------------------------------
    table.insert(boot.conns, Players.PlayerAdded:Connect(function(p)
        boot.esp.addPlayer(p)
    end))
    table.insert(boot.conns, Players.PlayerRemoving:Connect(function(p)
        boot.esp.removePlayer(p)
    end))
    for _, p in ipairs(Players:GetPlayers()) do boot.esp.addPlayer(p) end

    ----------------------------------------------------------------
    -- Render loop — binds AFTER Roblox's camera script so our CFrame sticks
    ----------------------------------------------------------------
    local RENDER_NAME = "HE_Main"

    pcall(RunService.UnbindFromRenderStep, RunService, RENDER_NAME)

    RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
        local cam = workspace.CurrentCamera
        if not cam then return end

        local screenCenter = cam.ViewportSize / 2

        boot.aimbot.resolveTarget(masterEnabled, screenCenter, cam)
        boot.esp.updateAll(masterEnabled, cam)
        boot.aimbot.tick(dt)
        boot.aimbot.updateFovCircle(masterEnabled, screenCenter)
    end)

    ----------------------------------------------------------------
    -- Cleanup
    ----------------------------------------------------------------
    _G.HE_Cleanup = function()
        pcall(RunService.UnbindFromRenderStep, RunService, RENDER_NAME)
        pcall(boot.aimbot.teardown)
        pcall(boot.esp.freeAll)
        pcall(boot.ui.cleanup)
        for _, c in ipairs(boot.conns) do pcall(c.Disconnect, c) end
        table.clear(boot.conns)
        _G.HE_Cleanup = nil
        print("[HE] Unloaded.")
    end
end)

if not okBoot then
    rollback()
    error("[HE] Boot failed: " .. tostring(bootErr))
end

print("[HE] Loaded — Insert: show/hide UI | Q (hold): aim / silent")
