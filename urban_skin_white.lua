--=============================================================
--  URBAN.SYS — WHITE SKIN
--  drop-in reskin: white/gray, rounded, pill buttons, soft shadow
--  loads AFTER urban_sys.lua, reads _G/getgenv().UrbanSys.gui
--=============================================================
--!nocheck

local SK = {
    bg       = Color3.fromRGB(246, 247, 248),  -- page background
    panel    = Color3.fromRGB(255, 255, 255),  -- cards / header / tabs strip
    card     = Color3.fromRGB(255, 255, 255),
    line     = Color3.fromRGB(226, 228, 231),  -- hairline borders
    text     = Color3.fromRGB(33, 37, 41),     -- primary text
    dim      = Color3.fromRGB(134, 142, 150),  -- secondary text
    accent   = Color3.fromRGB(45, 48, 219),    -- pill / active highlight (swap for your brand blue)
    accentTx = Color3.fromRGB(255, 255, 255),  -- text on accent pill
    danger   = Color3.fromRGB(220, 60, 60),
    radius   = UDim.new(0, 14),
    radiusSm = UDim.new(0, 10),
    radiusPill = UDim.new(1, 0),
}

local function corner(inst, r)
    if inst:FindFirstChildOfClass("UICorner") then return end
    local c = Instance.new("UICorner")
    c.CornerRadius = r or SK.radius
    c.Parent = inst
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
            -- scanline rows: thin, near-invisible green hairlines from the terminal skin — strip them
            if child.BackgroundTransparency and child.BackgroundTransparency > 0.85
                and child.Size.Y.Offset <= 2 then
                child.Visible = false
            else
                child.BackgroundColor3 = SK.panel
                corner(child, SK.radiusSm)
            end
        elseif child:IsA("ScrollingFrame") then
            child.BackgroundColor3 = SK.bg
            child.ScrollBarImageColor3 = SK.line
        elseif child:IsA("TextButton") then
            child.BackgroundTransparency = 1
            child.TextColor3 = SK.dim
            child.Font = Enum.Font.GothamMedium
        elseif child:IsA("TextLabel") then
            child.TextColor3 = (child.TextColor3 == Color3.fromRGB(57,255,20)) and SK.accent or SK.dim
            child.Font = Enum.Font.Gotham
        elseif child:IsA("UIStroke") then
            child.Color = SK.line
            child.Transparency = 0.4
        end
        skinRecursive(child)
    end
end

local function applySkin(gui)
    if not gui then
        warn("[URBAN.SYS white skin] no gui handle passed — nothing to skin")
        return false
    end

    local main = gui:FindFirstChildWhichIsA("Frame", true)
    if not main then
        warn("[URBAN.SYS white skin] couldn't find root frame")
        return false
    end

    main.BackgroundColor3 = SK.bg
    corner(main, SK.radius)
    softStroke(main, SK.line, 1, 0.2)

    -- drop the hard terminal UIStroke if it's pure green/full-opacity, replace with soft gray
    for _, s in ipairs(main:GetDescendants()) do
        if s:IsA("UIStroke") then
            s.Color = SK.line
            s.Transparency = 0.3
            s.Thickness = 1
        end
    end

    skinRecursive(main)

    -- header bar: flatten to white, no hard bottom rule
    local header = main:FindFirstChild("Frame")
    if header then
        header.BackgroundColor3 = SK.panel
    end

    -- re-pass: title + status text to dark gray, not terminal green
    for _, d in ipairs(main:GetDescendants()) do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            if d.Text == "URBAN.SYS v2.0" then
                d.TextColor3 = SK.text
                d.Font = Enum.Font.GothamBold
            end
            if d.Text == "_" then
                d.Visible = false -- blinking terminal cursor has no place on a clean white header
            end
        end
    end

    -- tab pills + toggle rows repaint on their own Text changes (urban_sys repaints .Text on every
    -- click), so a one-shot pass desyncs after the first interaction — bind live instead.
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

    -- unload / danger button stays legible on white
    for _, b in ipairs(main:GetDescendants()) do
        if b:IsA("TextButton") and b.Text == "[UNLOAD]" then
            b.BackgroundColor3 = SK.bg
            b.TextColor3 = SK.danger
            corner(b, SK.radiusSm)
            softStroke(b, SK.danger, 1, 0.5)
        end
    end

    return true
end

--=============================================================
-- boot: wait for urban_sys's public table, then skin it
--=============================================================
local function findHandle()
    local g = (getgenv and getgenv().UrbanSys) or _G.UrbanSys
    return g
end

local handle = findHandle()
local tries = 0
while not (handle and handle.gui) and tries < 40 do
    task.wait(0.1)
    handle = findHandle()
    tries = tries + 1
end

if not handle or not handle.gui then
    warn("[URBAN.SYS white skin] urban_sys.lua must be loaded first — UrbanSys.gui not found after 4s wait")
    return
end

applySkin(handle.gui)

return SK
