local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

if PlayerGui:FindFirstChild("ic3HubUI") then PlayerGui.ic3HubUI:Destroy() end

if isfile and isfile("ic3_Config.json") then
    pcall(function() delfile("ic3_Config.json") end)
end

local Theme = {
    Background = Color3.fromRGB(10, 10, 14),
    TopBar = Color3.fromRGB(14, 14, 20),
    Accent = Color3.fromRGB(135, 120, 255), 
    AccentDark = Color3.fromRGB(90, 80, 180),
    Text = Color3.fromRGB(220, 220, 220),
    SubText = Color3.fromRGB(160, 160, 170),
    ElementBg = Color3.fromRGB(22, 22, 30),
    SectionBg = Color3.fromRGB(18, 18, 25),
    Outline = Color3.fromRGB(40, 40, 55)
}

local Settings = {
    -- Silent Aim
    SilentAim = false,
    FOV = 200,
    FOVMode = "Mobile",
    NoRecoil = false,
    
    -- Camera Lock (Aimbot)
    Aimbot = false,
    AimbotFOV = 250,
    AimbotSmoothness = 0.25, -- 0.1 is fast, 0.5 is slow/smooth
    
    -- Player
    InfJump = false,
    JumpPower = 20,
    
    -- ESP
    ESP_Enabled = false,
    ESP_Box = false,
    ESP_Skeleton = false,
    ESP_Head = false,
    ESP_Name = false,
    ESP_Distance = false,
    ESP_Health = false,
    ESP_Highlight = false,
    ESP_Tracer = false,
    MaxESPDistance = 500,
    ESP_Rainbow = false,
    RainbowSpeed = 5,
}

local ConfigFile = "ic3_Config.json"
local function SaveConfig()
    if writefile then 
        pcall(function() 
            local saveData = {}
            for k, v in pairs(Settings) do
                if typeof(v) == "Color3" then saveData[k] = {v.R * 255, v.G * 255, v.B * 255}
                else saveData[k] = v end
            end
            writefile(ConfigFile, HttpService:JSONEncode(saveData)) 
        end) 
    end
end

local function LoadConfig()
    if isfile and isfile(ConfigFile) then
        pcall(function()
            local data = HttpService:JSONDecode(readfile(ConfigFile))
            for k, v in pairs(data) do
                if Settings[k] ~= nil then
                    if k == "AccentColor" and type(v) == "table" then
                        Settings[k] = Color3.fromRGB(v[1] or 135, v[2] or 120, v[3] or 255)
                    else
                        Settings[k] = v
                    end
                end
            end
        end)
    end
end
LoadConfig()

local ClientHitboxes
pcall(function()
    ClientHitboxes = require(game:GetService("ReplicatedStorage").Weapons.ClientHitboxes)
end)

local CS, CFG
pcall(function()
    local Weapons = ReplicatedStorage:WaitForChild("Weapons", 5)
    if Weapons then
        CS = require(Weapons:WaitForChild("ClientState"))
        CFG = require(Weapons:WaitForChild("Config"))
    end
end)

local function GetFOVCenter()
    if Settings.FOVMode == "PC" then 
        return UserInputService:GetMouseLocation()
    else 
        return Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2) 
    end
end

local function GetClosestTarget(maxDist)
    local center = GetFOVCenter()
    local bestPos, bestDist = nil, maxDist or Settings.FOV
    
    if not ClientHitboxes or not ClientHitboxes.folders then return nil end
    
    for char, folder in pairs(ClientHitboxes.folders) do
        if typeof(char) == "Instance" and char:IsA("Model") and char ~= LocalPlayer.Character then
            local head = folder and folder:FindFirstChild("Head")
            local hum = char:FindFirstChildOfClass("Humanoid")
            
            if head and hum and hum.Health > 0 and char:GetAttribute("Downed") ~= true then
                local sp, onScreen = Camera:WorldToViewportPoint(head.Position)
                if onScreen then
                    local dist = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                    if dist < bestDist then
                        bestPos, bestDist = head.Position, dist
                    end
                end
            end
        end
    end
    return bestPos
end

local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
    local method = getnamecallmethod()
    if not checkcaller() and method == "ViewportPointToRay" and rawequal(self, Camera) then
        local ray = oldNamecall(self, ...)
        if Settings.SilentAim then
            local targetPos = GetClosestTarget(Settings.FOV)
            if targetPos then
                return Ray.new(ray.Origin, (targetPos - ray.Origin).Unit)
            end
        end
        return ray
    end
    return oldNamecall(self, ...)
end))

RunService:BindToRenderStep("ic3NoRecoil", Enum.RenderPriority.Camera.Value - 1, function()
    if Settings.NoRecoil and CS then
        CS.RecoilPitch = 0
        CS.RecoilYaw = 0
        CS.Spread = 0
        CS.SpreadRest = 0
        CS.SpreadMultiplier = 0
        if CFG and CFG.Global then
            pcall(function() CFG.Global.BloomScale = 0 end)
        end
    end
end)

UserInputService.JumpRequest:Connect(function()
    if Settings.InfJump and LocalPlayer.Character then
        local hum = LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.JumpPower = Settings.JumpPower
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end)

local r15Bones = {{"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"}, {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}}
local r6Bones = {{"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"}, {"Torso", "Left Leg"}, {"Torso", "Right Leg"}}
local espCache = {}

local function createESP(plr)
    if plr == LocalPlayer then return end
    local data = {}
    
    data.Box = {}
    for i = 1, 4 do table.insert(data.Box, Drawing.new("Line")) end
    
    data.Skeleton = {}
    for i = 1, 15 do table.insert(data.Skeleton, Drawing.new("Line")) end
    
    data.HBg = Drawing.new("Line"); data.HBg.Thickness = 2; data.HBg.Color = Color3.new(0,0,0)
    data.HBar = Drawing.new("Line"); data.HBar.Thickness = 2
    
    data.Tracker = Drawing.new("Line"); data.Tracker.Thickness = 1.5
    data.Dot = Drawing.new("Circle"); data.Dot.Thickness = 1; data.Dot.Filled = true
    data.Name = Drawing.new("Text"); data.Name.Size = 14; data.Name.Center = true; data.Name.Outline = true
    data.Dist = Drawing.new("Text"); data.Dist.Size = 12; data.Dist.Center = true; data.Dist.Outline = true
    
    espCache[plr] = data
end

for _, p in pairs(Players:GetPlayers()) do createESP(p) end
Players.PlayerAdded:Connect(createESP)
Players.PlayerRemoving:Connect(function(p)
    if espCache[p] then
        for _, l in pairs(espCache[p].Box) do l:Remove() end
        for _, l in pairs(espCache[p].Skeleton) do l:Remove() end
        espCache[p].HBg:Remove(); espCache[p].HBar:Remove()
        espCache[p].Tracker:Remove(); espCache[p].Dot:Remove()
        espCache[p].Name:Remove(); espCache[p].Dist:Remove()
        espCache[p] = nil
    end
end)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ic3HubUI"
ScreenGui.Parent = PlayerGui
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999

local ToggleUIBtn = Instance.new("TextButton")
ToggleUIBtn.Parent = ScreenGui
ToggleUIBtn.Size = UDim2.new(0, 110, 0, 32)
ToggleUIBtn.Position = UDim2.new(0, 20, 0, 100)
ToggleUIBtn.BackgroundColor3 = Theme.Accent
ToggleUIBtn.TextColor3 = Theme.Background
ToggleUIBtn.Text = "Toggle UI"
ToggleUIBtn.Font = Enum.Font.GothamBold
ToggleUIBtn.TextSize = 12
ToggleUIBtn.BorderSizePixel = 0
Instance.new("UICorner", ToggleUIBtn).CornerRadius = UDim.new(0, 2)
Instance.new("UIStroke", ToggleUIBtn).Color = Theme.AccentDark

local MainFrame = Instance.new("Frame")
MainFrame.Parent = ScreenGui
MainFrame.Size = UDim2.new(0, 660, 0, 380)
MainFrame.Position = UDim2.new(0.5, -330, 0.5, -190)
MainFrame.BackgroundColor3 = Theme.Background
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Visible = true
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 4)
Instance.new("UIStroke", MainFrame).Color = Theme.Outline

local TopBar = Instance.new("Frame")
TopBar.Parent = MainFrame
TopBar.Size = UDim2.new(1, 0, 0, 36)
TopBar.BackgroundColor3 = Theme.TopBar
TopBar.BorderSizePixel = 0

local Title = Instance.new("TextLabel")
Title.Parent = TopBar
Title.Size = UDim2.new(1, 0, 1, 0)
Title.BackgroundTransparency = 1
Title.Text = "IC3 HUB"
Title.TextColor3 = Theme.Text
Title.Font = Enum.Font.GothamBold
Title.TextSize = 13

local SubTitle = Instance.new("TextLabel")
SubTitle.Parent = TopBar
SubTitle.Size = UDim2.new(0, 200, 1, 0)
SubTitle.Position = UDim2.new(1, -210, 0, 0)
SubTitle.BackgroundTransparency = 1
SubTitle.Text = "made by a femboy :3"
SubTitle.TextColor3 = Theme.Accent
SubTitle.Font = Enum.Font.GothamBold
SubTitle.TextSize = 12
SubTitle.TextXAlignment = Enum.TextXAlignment.Right

local dragging, dragInput, dragStart, startPos
TopBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = MainFrame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

local isOpen = true
ToggleUIBtn.MouseButton1Click:Connect(function()
    isOpen = not isOpen
    MainFrame.Visible = isOpen
end)

local TabContainer = Instance.new("Frame")
TabContainer.Parent = MainFrame
TabContainer.Size = UDim2.new(1, -20, 0, 30)
TabContainer.Position = UDim2.new(0, 10, 0, 42)
TabContainer.BackgroundTransparency = 1
local TabLayout = Instance.new("UIListLayout", TabContainer)
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.Padding = UDim.new(0, 2)

local function CreateTab(name, isActive)
    local btn = Instance.new("TextButton")
    btn.Parent = TabContainer
    btn.Size = UDim2.new(0, 85, 1, 0)
    btn.BackgroundColor3 = isActive and Theme.Background or Theme.ElementBg
    btn.TextColor3 = isActive and Theme.Text or Theme.SubText
    btn.Text = name
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.BorderSizePixel = 0
    local stroke = Instance.new("UIStroke", btn)
    stroke.Color = isActive and Theme.Accent or Theme.Outline
    return btn
end

local TabCombat = CreateTab("Combat", true)
local TabPlayer = CreateTab("Player", false)
local TabVisuals = CreateTab("Visuals", false)
local TabSettings = CreateTab("Settings", false)

local ContentFrame = Instance.new("Frame")
ContentFrame.Parent = MainFrame
ContentFrame.Size = UDim2.new(1, -20, 1, -85)
ContentFrame.Position = UDim2.new(0, 10, 0, 76)
ContentFrame.BackgroundColor3 = Theme.Background
ContentFrame.BorderSizePixel = 0
Instance.new("UIStroke", ContentFrame).Color = Theme.Outline

local function CreatePage()
    local page = Instance.new("Frame")
    page.Parent = ContentFrame
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.Visible = false
    return page
end

local PageCombat = CreatePage()
local PagePlayer = CreatePage()
local PageVisuals = CreatePage()
local PageSettings = CreatePage()

local function SwitchTab(clickedTab, page)
    for _, p in pairs({PageCombat, PagePlayer, PageVisuals, PageSettings}) do p.Visible = false end
    for _, t in pairs({TabCombat, TabPlayer, TabVisuals, TabSettings}) do
        t.TextColor3 = Theme.SubText
        t.BackgroundColor3 = Theme.ElementBg
        t.UIStroke.Color = Theme.Outline
    end
    page.Visible = true
    clickedTab.TextColor3 = Theme.Text
    clickedTab.BackgroundColor3 = Theme.Background
    clickedTab.UIStroke.Color = Theme.Accent
end

TabCombat.MouseButton1Click:Connect(function() SwitchTab(TabCombat, PageCombat) end)
TabPlayer.MouseButton1Click:Connect(function() SwitchTab(TabPlayer, PagePlayer) end)
TabVisuals.MouseButton1Click:Connect(function() SwitchTab(TabVisuals, PageVisuals) end)
TabSettings.MouseButton1Click:Connect(function() SwitchTab(TabSettings, PageSettings) end)
SwitchTab(TabCombat, PageCombat)

local function CreateColumn(parent, xPos)
    local frame = Instance.new("Frame")
    frame.Parent = parent
    frame.Size = UDim2.new(0.5, -5, 1, -10)
    frame.Position = UDim2.new(0, xPos, 0, 5)
    frame.BackgroundTransparency = 1
    local layout = Instance.new("UIListLayout", frame)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    return frame
end

local function CreateSectionLabel(parent, text)
    local container = Instance.new("Frame")
    container.Parent = parent
    container.Size = UDim2.new(1, 0, 0, 24)
    container.BackgroundColor3 = Theme.SectionBg
    container.BorderSizePixel = 0
    Instance.new("UIStroke", container).Color = Theme.Outline
    local lbl = Instance.new("TextLabel")
    lbl.Parent = container
    lbl.Size = UDim2.new(1, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Theme.Text
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 11
    return container
end

local function CreateCheckbox(parent, text, default, callback)
    local frame = Instance.new("Frame")
    frame.Parent = parent
    frame.Size = UDim2.new(1, 0, 0, 22)
    frame.BackgroundTransparency = 1
    local box = Instance.new("TextButton")
    box.Parent = frame
    box.Size = UDim2.new(0, 14, 0, 14)
    box.Position = UDim2.new(0, 5, 0.5, -7)
    box.BackgroundColor3 = default and Theme.Accent or Theme.ElementBg
    box.Text = ""
    box.BorderSizePixel = 0
    Instance.new("UIStroke", box).Color = default and Theme.Accent or Theme.Outline
    local label = Instance.new("TextLabel")
    label.Parent = frame
    label.Size = UDim2.new(1, -30, 1, 0)
    label.Position = UDim2.new(0, 24, 0, 0)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 11
    label.TextXAlignment = Enum.TextXAlignment.Left
    
    local state = default
    box.MouseButton1Click:Connect(function()
        state = not state
        box.BackgroundColor3 = state and Theme.Accent or Theme.ElementBg
        box.UIStroke.Color = state and Theme.Accent or Theme.Outline
        if callback then callback(state) end
        SaveConfig()
    end)
    return frame
end

local function CreateSlider(parent, text, min, max, default, suffix, callback)
    local frame = Instance.new("Frame")
    frame.Parent = parent
    frame.Size = UDim2.new(1, 0, 0, 36)
    frame.BackgroundTransparency = 1
    local label = Instance.new("TextLabel")
    label.Parent = frame
    label.Size = UDim2.new(1, 0, 0, 14)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Theme.Text
    label.Font = Enum.Font.Gotham
    label.TextSize = 11
    label.TextXAlignment = Enum.TextXAlignment.Left
    local track = Instance.new("Frame")
    track.Parent = frame
    track.Size = UDim2.new(1, 0, 0, 18)
    track.Position = UDim2.new(0, 0, 0, 16)
    track.BackgroundColor3 = Theme.ElementBg
    track.BorderSizePixel = 0
    Instance.new("UIStroke", track).Color = Theme.Outline
    local fill = Instance.new("Frame")
    fill.Parent = track
    fill.Size = UDim2.new((default - min) / (max - min), 0, 1, 0)
    fill.BackgroundColor3 = Theme.Accent
    fill.BorderSizePixel = 0
    local valText = Instance.new("TextLabel")
    valText.Parent = track
    valText.Size = UDim2.new(1, -10, 1, 0)
    valText.Position = UDim2.new(0, 5, 0, 0)
    valText.BackgroundTransparency = 1
    valText.Text = tostring(default) .. (suffix or "")
    valText.TextColor3 = Theme.Background
    valText.Font = Enum.Font.GothamBold
    valText.TextSize = 11
    valText.TextXAlignment = Enum.TextXAlignment.Right
    valText.ZIndex = 2
    
    local function updateTextColor(pos) if pos > 0.7 then valText.TextColor3 = Theme.Background else valText.TextColor3 = Theme.Text end end
    local dragging = false
    local function update(input)
        local pos = math.clamp((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local val = math.floor(min + ((max - min) * pos))
        fill.Size = UDim2.new(pos, 0, 1, 0)
        valText.Text = tostring(val) .. (suffix or "")
        updateTextColor(pos)
        if callback then callback(val) end
        SaveConfig()
    end
    updateTextColor((default - min) / (max - min))
    track.InputBegan:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = true; update(input) end end)
    UserInputService.InputEnded:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end end)
    UserInputService.InputChanged:Connect(function(input) if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then update(input) end end)
    return frame
end

local function CreateButton(parent, text, callback)
    local btn = Instance.new("TextButton")
    btn.Parent = parent
    btn.Size = UDim2.new(1, 0, 0, 24)
    btn.BackgroundColor3 = Theme.ElementBg
    btn.TextColor3 = Theme.Text
    btn.Text = text
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 11
    btn.BorderSizePixel = 0
    Instance.new("UIStroke", btn).Color = Theme.Outline
    btn.MouseButton1Click:Connect(callback)
    return btn
end

local CombatCol1 = CreateColumn(PageCombat, 5)
local CombatCol2 = CreateColumn(PageCombat, 335)

CreateSectionLabel(CombatCol1, "Camera Lock (Aimbot)")
CreateCheckbox(CombatCol1, "Enable Aimbot (Hold RMB)", Settings.Aimbot, function(v) Settings.Aimbot = v end)
CreateSlider(CombatCol1, "Aimbot FOV", 50, 800, Settings.AimbotFOV, " px", function(v) Settings.AimbotFOV = v end)
CreateSlider(CombatCol1, "Smoothness", 1, 100, math.floor(Settings.AimbotSmoothness * 100), "%", function(v) Settings.AimbotSmoothness = v / 100 end)

CreateSectionLabel(CombatCol2, "Silent Aim")
CreateCheckbox(CombatCol2, "Enable Silent Aim", Settings.SilentAim, function(v) Settings.SilentAim = v end)
CreateSlider(CombatCol2, "Silent FOV", 50, 800, Settings.FOV, " px", function(v) Settings.FOV = v end)

local FOVModeBtn
FOVModeBtn = CreateButton(CombatCol2, "FOV Mode: " .. Settings.FOVMode, function()
    if Settings.FOVMode == "Mobile" then Settings.FOVMode = "PC" else Settings.FOVMode = "Mobile" end
    FOVModeBtn.Text = "FOV Mode: " .. Settings.FOVMode
    SaveConfig()
end)

CreateSectionLabel(CombatCol2, "Weapon Mods")
CreateCheckbox(CombatCol2, "No Recoil & No Spread", Settings.NoRecoil, function(v) Settings.NoRecoil = v end)

local PlayerCol1 = CreateColumn(PagePlayer, 5)
CreateSectionLabel(PlayerCol1, "Exploits")
CreateCheckbox(PlayerCol1, "Infinite Jump", Settings.InfJump, function(v) Settings.InfJump = v end)
CreateSlider(PlayerCol1, "Jump Power", 0, 30, Settings.JumpPower, "", function(v) Settings.JumpPower = v end)

local JumpWarning = Instance.new("TextLabel")
JumpWarning.Parent = PlayerCol1
JumpWarning.Size = UDim2.new(1, 0, 0, 30)
JumpWarning.BackgroundTransparency = 1
JumpWarning.TextColor3 = Color3.fromRGB(200, 150, 150)
JumpWarning.Font = Enum.Font.Gotham
JumpWarning.TextSize = 10
JumpWarning.TextWrapped = true
JumpWarning.TextXAlignment = Enum.TextXAlignment.Left
JumpWarning.Text = "⚠️ If you spam it too much you will hit a resync, but it technically does work."

local VisCol1 = CreateColumn(PageVisuals, 5)
local VisCol2 = CreateColumn(PageVisuals, 335)

CreateSectionLabel(VisCol1, "ESP Toggles")
CreateCheckbox(VisCol1, "Enable ESP", Settings.ESP_Enabled, function(v) Settings.ESP_Enabled = v end)
CreateCheckbox(VisCol1, "Box ESP", Settings.ESP_Box, function(v) Settings.ESP_Box = v end)
CreateCheckbox(VisCol1, "Skeleton ESP", Settings.ESP_Skeleton, function(v) Settings.ESP_Skeleton = v end)
CreateCheckbox(VisCol1, "Head ESP (Dot)", Settings.ESP_Head, function(v) Settings.ESP_Head = v end)
CreateCheckbox(VisCol1, "Name ESP", Settings.ESP_Name, function(v) Settings.ESP_Name = v end)
CreateCheckbox(VisCol1, "Distance ESP", Settings.ESP_Distance, function(v) Settings.ESP_Distance = v end)
CreateCheckbox(VisCol1, "Health Bar", Settings.ESP_Health, function(v) Settings.ESP_Health = v end)
CreateCheckbox(VisCol1, "Chams (Highlight)", Settings.ESP_Highlight, function(v) Settings.ESP_Highlight = v end)
CreateCheckbox(VisCol1, "Tracer Lines", Settings.ESP_Tracer, function(v) Settings.ESP_Tracer = v end)

CreateSectionLabel(VisCol2, "ESP Settings")
CreateCheckbox(VisCol2, "Rainbow ESP", Settings.ESP_Rainbow, function(v) Settings.ESP_Rainbow = v end)
CreateSlider(VisCol2, "Max ESP Dist", 50, 2000, Settings.MaxESPDistance, "m", function(v) Settings.MaxESPDistance = v end)
CreateSlider(VisCol2, "Rainbow Speed", 1, 10, Settings.RainbowSpeed, "", function(v) Settings.RainbowSpeed = v end)

local SettingsCol1 = CreateColumn(PageSettings, 5)
CreateSectionLabel(SettingsCol1, "Socials")
CreateButton(SettingsCol1, "📋 Copy Discord Link", function()
    if setclipboard then
        setclipboard("https://discord.gg/dvUGaZDDaJ")
        print("Discord copied!")
    end
end)
CreateSectionLabel(SettingsCol1, "Client")

local RenderConnection
local FOVCircle = Drawing.new("Circle")
FOVCircle.Thickness = 1; FOVCircle.Filled = false; FOVCircle.Transparency = 0.5; FOVCircle.NumSides = 64

CreateButton(SettingsCol1, "Unload Hub", function() 
    if FOVCircle then FOVCircle:Remove() end
    for plr, data in pairs(espCache) do
        for _, l in pairs(data.Box) do l:Remove() end
        for _, l in pairs(data.Skeleton) do l:Remove() end
        data.HBg:Remove(); data.HBar:Remove()
        data.Tracker:Remove(); data.Dot:Remove()
        data.Name:Remove(); data.Dist:Remove()
    end
    espCache = {}
    if RenderConnection then RenderConnection:Disconnect() end
    ScreenGui:Destroy() 
end)

RenderConnection = RunService.RenderStepped:Connect(function()
    local rainbowColor = Color3.fromHSV((tick() * (Settings.RainbowSpeed / 10)) % 1, 1, 1)
    local currentColor = Settings.ESP_Rainbow and rainbowColor or Theme.Accent
    
    -- Aimbot Logic (Camera Lock)
    if Settings.Aimbot and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
        local targetPos = GetClosestTarget(Settings.AimbotFOV)
        if targetPos then
            local lookAt = CFrame.lookAt(Camera.CFrame.Position, targetPos)
            Camera.CFrame = Camera.CFrame:Lerp(lookAt, 1 - Settings.AimbotSmoothness)
        end
    end
    
    FOVCircle.Position = GetFOVCenter()
    FOVCircle.Radius = Settings.SilentAim and Settings.FOV or Settings.AimbotFOV
    FOVCircle.Visible = Settings.SilentAim or Settings.Aimbot
    FOVCircle.Color = currentColor

    for plr, data in pairs(espCache) do
        local char = plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local hrp = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
        local head = char and char:FindFirstChild("Head")
        
        local dist = 0
        if hrp and Camera.CFrame.Position then
            dist = (Camera.CFrame.Position - hrp.Position).Magnitude
        end

        if not Settings.ESP_Enabled or not char or not hum or hum.Health <= 0 or not hrp or not head or dist > Settings.MaxESPDistance then
            for _, l in pairs(data.Box) do l.Visible = false end
            for _, l in pairs(data.Skeleton) do l.Visible = false end
            data.HBg.Visible = false; data.HBar.Visible = false; data.Tracker.Visible = false; data.Dot.Visible = false
            data.Name.Visible = false; data.Dist.Visible = false
            if char and char:FindFirstChild("ic3Highlight") then char.ic3Highlight:Destroy() end
            continue
        end

        local hPos, onScreen = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.5, 0))
        local fPos = Camera:WorldToViewportPoint(hrp.Position - Vector3.new(0, 3, 0))
        
        if onScreen then
            local height = math.abs(hPos.Y - fPos.Y)
            local width = height / 2
            if width < 1 then width = 1 end
            
            local tl = Vector2.new(hPos.X - width/2, hPos.Y)
            local tr = Vector2.new(hPos.X + width/2, hPos.Y)
            local bl = Vector2.new(hPos.X - width/2, fPos.Y)
            local br = Vector2.new(hPos.X + width/2, fPos.Y)

            if Settings.ESP_Box then
                data.Box[1].From = tl; data.Box[1].To = tr; data.Box[1].Visible = true; data.Box[1].Color = currentColor
                data.Box[2].From = tr; data.Box[2].To = br; data.Box[2].Visible = true; data.Box[2].Color = currentColor
                data.Box[3].From = br; data.Box[3].To = bl; data.Box[3].Visible = true; data.Box[3].Color = currentColor
                data.Box[4].From = bl; data.Box[4].To = tl; data.Box[4].Visible = true; data.Box[4].Color = currentColor
            else
                for _, l in pairs(data.Box) do l.Visible = false end
            end

            if Settings.ESP_Skeleton then
                local bones = (char:FindFirstChild("Torso") and not char:FindFirstChild("UpperTorso")) and r6Bones or r15Bones
                for i, bone in ipairs(bones) do
                    local p1 = char:FindFirstChild(bone[1])
                    local p2 = char:FindFirstChild(bone[2])
                    if p1 and p2 and data.Skeleton[i] then
                        local s1, o1 = Camera:WorldToViewportPoint(p1.Position)
                        local s2, o2 = Camera:WorldToViewportPoint(p2.Position)
                        if o1 and o2 then
                            data.Skeleton[i].From = Vector2.new(s1.X, s1.Y); data.Skeleton[i].To = Vector2.new(s2.X, s2.Y)
                            data.Skeleton[i].Color = currentColor; data.Skeleton[i].Visible = true
                        else data.Skeleton[i].Visible = false end
                    elseif data.Skeleton[i] then data.Skeleton[i].Visible = false end
                end
                for i = #bones + 1, #data.Skeleton do if data.Skeleton[i] then data.Skeleton[i].Visible = false end end
            else
                for _, l in pairs(data.Skeleton) do l.Visible = false end
            end

            if Settings.ESP_Head then
                data.Dot.Position = Vector2.new(hPos.X, hPos.Y); data.Dot.Radius = 4; data.Dot.Color = currentColor; data.Dot.Visible = true
            else data.Dot.Visible = false end

            if Settings.ESP_Name then
                data.Name.Text = plr.Name; data.Name.Position = Vector2.new(hPos.X, hPos.Y - 20); data.Name.Color = currentColor; data.Name.Visible = true
            else data.Name.Visible = false end

            if Settings.ESP_Distance then
                data.Dist.Text = math.floor(dist) .. "m"; data.Dist.Position = Vector2.new(hPos.X, fPos.Y + 10); data.Dist.Color = currentColor; data.Dist.Visible = true
            else data.Dist.Visible = false end

            if Settings.ESP_Health then
                local pct = hum.Health / hum.MaxHealth
                local bx = hPos.X - (width/2) - 5
                data.HBg.From = Vector2.new(bx, hPos.Y); data.HBg.To = Vector2.new(bx, fPos.Y); data.HBg.Visible = true
                data.HBar.From = Vector2.new(bx, fPos.Y - (height * pct)); data.HBar.To = Vector2.new(bx, fPos.Y); data.HBar.Visible = true
                data.HBar.Color = Color3.fromRGB(255 * (1-pct), 255 * pct, 0)
            else data.HBg.Visible = false; data.HBar.Visible = false end

            if Settings.ESP_Tracer then
                data.Tracker.From = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y)
                data.Tracker.To = Vector2.new(hPos.X, hPos.Y); data.Tracker.Color = currentColor; data.Tracker.Visible = true
            else data.Tracker.Visible = false end
        else
            for _, l in pairs(data.Box) do l.Visible = false end
            for _, l in pairs(data.Skeleton) do l.Visible = false end
            data.HBg.Visible = false; data.HBar.Visible = false; data.Tracker.Visible = false; data.Dot.Visible = false
            data.Name.Visible = false; data.Dist.Visible = false
        end

        if Settings.ESP_Highlight then
            local hl = char:FindFirstChild("ic3Highlight")
            if not hl then
                hl = Instance.new("Highlight"); hl.Name = "ic3Highlight"; hl.Parent = char
                hl.FillTransparency = 0.5; hl.OutlineTransparency = 0; hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            end
            hl.FillColor = currentColor; hl.OutlineColor = currentColor
        else
            local hl = char:FindFirstChild("ic3Highlight")
            if hl then hl:Destroy() end
        end
    end
end)
