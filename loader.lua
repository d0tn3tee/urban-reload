-- ============================================================
-- [HE] Loader  —  place in executor workspace root; execute this
-- Requires folder:  HE/  with config.lua, esp.lua, aimbot.lua, ui.lua
-- ============================================================

assert(type(readfile) == "function",
    "[HE] readfile unavailable — executor is not UNC-compatible")

local FOLDER = "HE"

local function load(name)
    local path = FOLDER .. "/" .. name
    local ok, content = pcall(readfile, path)
    assert(ok and type(content) == "string",
        string.format("[HE] Cannot read '%s' — verify HE/ is in your executor workspace", path))
    local fn, err = loadstring(content, "@" .. name)   -- @name surfaces correct file in traces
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

-- masterEnabled: single source of truth, lives here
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
-- Render loop
------------------------------------------------------------------------
local renderConn = RunService.RenderStepped:Connect(function()
    local cam          = workspace.CurrentCamera
    local screenCenter = cam.ViewportSize / 2

    Aimbot.resolveTarget(masterEnabled, screenCenter, cam)  -- 1. resolve target once
    ESP.updateAll(masterEnabled, cam)                        -- 2. draw ESP
    Aimbot.tick()                                            -- 3. camera lerp (aimbot mode)
    Aimbot.updateFovCircle(masterEnabled, screenCenter)      -- 4. draw FOV ring
end)

------------------------------------------------------------------------
-- Cleanup
------------------------------------------------------------------------
_G.HE_Cleanup = function()
    renderConn:Disconnect()
    Aimbot.teardown()   -- unhooks raycasts, removes fovCircle Drawing
    ESP.freeAll()       -- removes all Drawing objects
    UI.cleanup()        -- disconnects UIS connections, destroys ScreenGui
    print("[HE] Unloaded.")
end

print("[HE] Loaded — Insert: show/hide UI | Q (hold): aim / silent")
