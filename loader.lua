-- ============================================================
-- [HE] Loader — HTTP edition
-- Execute in your executor:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/d0tn3tee/urban-reload/refs/heads/main/loader.lua"))()
-- ============================================================

local BASE = "https://raw.githubusercontent.com/d0tn3tee/urban-reload/refs/heads/main/HE/"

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
local Players     = game:GetService("Players")
local RunService  = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

local CFG    = load("config.lua")
local ESP    = load("esp.lua")(CFG, LocalPlayer)
local Aimbot = load("aimbot.lua")(CFG, LocalPlayer)

local masterEnabled = true

local UI = load("ui.lua")(CFG, {
    masterEnabled = function()  return masterEnabled end,
    toggleMaster  = function()
        masterEnabled = not masterEnabled
        if not masterEnabled then ESP.hideAll() end
    end,
    onESPOff = function() ESP.hideAll() end,
})

------------------------------------------------------------------------
-- Player management
------------------------------------------------------------------------
Players.PlayerAdded:Connect(function(p)    ESP.addPlayer(p)    end)
Players.PlayerRemoving:Connect(function(p) ESP.removePlayer(p) end)
for _, p in ipairs(Players:GetPlayers()) do ESP.addPlayer(p) end

------------------------------------------------------------------------
-- Render loop — binds AFTER Roblox's camera script so our CFrame sticks
------------------------------------------------------------------------
local RENDER_NAME = "HE_Main"

RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 1, function()
    local cam          = workspace.CurrentCamera
    local screenCenter = cam.ViewportSize / 2

    Aimbot.resolveTarget(masterEnabled, screenCenter, cam)
    ESP.updateAll(masterEnabled, cam)
    Aimbot.tick()
    Aimbot.updateFovCircle(masterEnabled, screenCenter)
end)

------------------------------------------------------------------------
-- Cleanup
------------------------------------------------------------------------
_G.HE_Cleanup = function()
    RunService:UnbindFromRenderStep(RENDER_NAME)
    Aimbot.teardown()
    ESP.freeAll()
    UI.cleanup()
    print("[HE] Unloaded.")
end

print("[HE] Loaded — Insert: show/hide UI | Q (hold): aim / silent")
