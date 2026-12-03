--=============================================================
--  URBAN.SYS — WINDUI SKIN
--  drop-in reskin: WindUI-style dark theme, squircle corners, blue accent
--  loads AFTER urban_sys.lua, reads _G/getgenv().UrbanSys.gui
--=============================================================
--!nocheck

local SK = {
    bg       = Color3.fromRGB(16, 16, 16),    -- WindUI Dark Background
    panel    = Color3.fromRGB(24, 24, 27),    -- WindUI Dark Accent/panel
    card     = Color3.fromRGB(42, 42, 44),    -- WindUI ElementBackground
    line     = Color3.fromRGB(255, 255, 255), -- stroke base, used w/ transparency
    text     = Color3.fromRGB(255, 255, 255),
    dim      = Color3.fromRGB(161, 161, 161), -- WindUI Placeholder
    accent   = Color3.fromRGB(0, 145, 255),   -- WindUI Slider/Checkbox blue
    accentTx = Color3.fromRGB(255, 255, 255),
    danger   = Color3.fromRGB(244, 105, 95),  -- WindUI close-button red
    radius   = UDim.new(0, 18),               -- WindUI squircle radius reads bigger than plain rounded
    radiusSm = UDim.new(0, 14),
    radiusPill = UDim.new(1, 0),
}

local function corner(inst, r)
    local c = inst:FindFirstChildOfClass("UICorner")
    if not c then
        c = Instance.new("UICorner")
        c.Parent = inst
    end
    c.CornerRadius = r or SK.radius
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
            if child.BackgroundTransparency and child.BackgroundTransparency > 0.85
                and child.Size.Y.Offset <= 2 then
                child.Visible = false -- strip terminal scanline rows, same as white skin
            elseif child.BackgroundColor3 == Color3.fromRGB(45, 48, 219) then
                child.BackgroundColor3 = SK.accent -- slider fill reads C.green at creation; keep accent, don't flatten to panel
            else
                child.BackgroundColor3 = SK.panel
                corner(child, SK.radiusSm)
                softStroke(child, SK.line, 1, 0.9)
            end
        elseif child:IsA("ScrollingFrame") then
            child.BackgroundColor3 = SK.bg
            child.ScrollBarImageColor3 = SK.dim
        elseif child:IsA("TextButton") then
            child.BackgroundTransparency = 1
            child.TextColor3 = SK.dim
            child.Font = Enum.Font.GothamMedium
        elseif child:IsA("TextLabel") then
            local wasGreen = child.TextColor3 == Color3.fromRGB(45, 48, 219)
                or child.TextColor3 == Color3.fromRGB(57, 255, 20)
            child.TextColor3 = wasGreen and SK.accent or SK.dim
            child.Font = Enum.Font.Gotham
        elseif child:IsA("UIStroke") then
            child.Color = SK.accent
            child.Transparency = 0.75
        end
        skinRecursive(child)
    end
end

local function applySkin(gui)
    if not gui then
        warn("[URBAN.SYS WindUI skin] no gui handle passed — nothing to skin")
        return false
    end

    local main = gui:FindFirstChildWhichIsA("Frame", false) -- direct child only; recursive search
    if not main then                                         -- grabs nested scanline frame first
        warn("[URBAN.SYS WindUI skin] couldn't find root frame")
        return false
    end

    main.BackgroundColor3 = SK.bg
    corner(main, SK.radius)
    softStroke(main, SK.accent, 1, 0.8) -- WindUI's subtle accent-tinted window edge

    for _, s in ipairs(main:GetDescendants()) do
        if s:IsA("UIStroke") then
            s.Color = SK.accent
            s.Transparency = 0.8
            s.Thickness = 1
        end
    end

    skinRecursive(main)

    -- header is urban_sys's 2nd Frame child of main (1st is the scanline container, added first);
    -- FindFirstChild("Frame") would grab the scanline frame instead, so walk children by order.
    local header
    do
        local frames = 0
        for _, c in ipairs(main:GetChildren()) do
            if c:IsA("Frame") then
                frames = frames + 1
                if frames == 2 then header = c; break end
            end
        end
    end
    if header then
        header.BackgroundColor3 = SK.panel
        header.BackgroundTransparency = 0
    end

    for _, d in ipairs(main:GetDescendants()) do
        if d:IsA("TextLabel") or d:IsA("TextButton") then
            if d.Text == "URBAN.SYS v2.0" then
                d.TextColor3 = SK.text
                d.Font = Enum.Font.GothamBold
            end
            if d.Text == "_" then
                d.Visible = false -- blinking terminal cursor, no place in WindUI's flat header
            end
        end
    end

    -- live rebind: urban_sys repaints button .Text on every click (tab pills, toggles, cycles),
    -- so a one-shot colour pass desyncs after the first interaction. Same pattern as white_skin.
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

    -- sliders: urban_sys's fill bar reads off C.green at creation time, so a one-shot repaint of
    -- track/fill colours is enough — slider.lua repaints fill.Size itself on drag, never fill.Color.
    for _, frame in ipairs(main:GetDescendants()) do
        if frame:IsA("Frame") and frame.BackgroundColor3 == Color3.fromRGB(226, 228, 231) then
            frame.BackgroundColor3 = SK.card -- slider track
        end
    end

    for _, b in ipairs(main:GetDescendants()) do
        if b:IsA("TextButton") and b.Text == "[UNLOAD]" then
            b.BackgroundColor3 = SK.bg
            b.TextColor3 = SK.danger
            corner(b, SK.radiusSm)
            softStroke(b, SK.danger, 1, 0.5)
        elseif b:IsA("TextButton") and b.Text == "[HIDE]" then
            b.BackgroundColor3 = SK.bg
            b.TextColor3 = SK.dim
            corner(b, SK.radiusSm)
            softStroke(b, SK.line, 1, 0.85)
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
    warn("[URBAN.SYS WindUI skin] urban_sys.lua must be loaded first — UrbanSys.gui not found after 4s wait")
    return
end

applySkin(handle.gui)

return SK
