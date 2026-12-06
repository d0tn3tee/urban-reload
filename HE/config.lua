return {
    -- ── ESP ──────────────────────────────────────────────────
    espEnabled       = true,
    showBoxes        = true,
    showNames        = true,
    showHealth       = true,
    showDistance     = true,
    showSkeleton     = false,
    teamCheck        = false,
    maxDistance      = 1000,

    boxColor         = Color3.fromRGB(255,  60,  60),
    boxThickness     = 1,
    nameColor        = Color3.fromRGB(255, 255, 255),
    nameSize         = 14,
    healthHigh       = Color3.fromRGB( 50, 220,  50),
    healthLow        = Color3.fromRGB(220,  50,  50),
    healthBarW       = 4,
    skeletonColor    = Color3.fromRGB(255, 180,   0),
    skeletonThick    = 1,

    -- ── Aimbot ───────────────────────────────────────────────
    aimbotEnabled    = true,
    silentAimEnabled = false,
    aimbotKey        = Enum.KeyCode.Q,
    aimbotFov        = 150,
    aimbotSmooth     = 0.15,
    targetPart       = "Head",
    showFovCircle    = true,
    fovColor         = Color3.fromRGB(255, 255, 255),
    fovThickness     = 1,

    -- ── UI ───────────────────────────────────────────────────
    uiToggleKey      = Enum.KeyCode.Insert,
}
