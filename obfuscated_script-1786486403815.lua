local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local MarketPlace = game:GetService("MarketplaceService")

local isMobile = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
local scale = isMobile and 0.55 or 1.0

local Settings = {
    AimbotEnabled = false,
    AimbotAutoEnabled = false,
    WallCheck = false,
    FOVEnabled = false,
    FOVSize = 150,
    FOVOpacity = 0.5,
    ESPEnabled = false,
    ESPColor = Color3.fromRGB(255, 255, 255),
    ESPBoxEnabled = false,
    ESPHealthEnabled = false,
    ESPNameEnabled = false,
    ESPToolEnabled = false,
    ESPDistanceEnabled = false,
    HitboxSize = 1,
    HitboxHead = true,
    HitboxBody = true,
    YOffset = 0,
    Smoothness = 1.0,
    AimKey = Enum.UserInputType.MouseButton2,
    MenuKey = Enum.KeyCode.RightControl,
    AntiAFK = false,
    AntiFreeze = false,
    CrashProtection = false,
    SpeedHack = false,
    SpeedHackValue = 50,
    AntiFall = false,
    Noclip = false,
    JumpDash = false,
    WallClimb = false,
    SpinBot = false,
    SpinBotSpeed = 45,
    BrightnessBoost = false,
    RemoveTextures = false,
    AntiTeam = false,
    AntiTeamColor = false,
    AntiMorto = false,
}

local Cache = {
    LocalChar = nil,
    LocalHumanoid = nil,
    LocalRoot = nil,
    PlayersList = {},
    ESPObjects = {},
    HitboxSizes = {},
    FloatActive = {},
    FloatConnections = {},
    CurrentSpeed = 16,
}

local CONST = {
    FALL_LIMIT = 25,
    FLOAT_SPEED = 2,
    DASH_FORCE = 150,
    MAX_ESP_PLAYERS = 50,
    UPDATE_INTERVAL = 0.05,
}

local canDash = true
local isDashing = false
local HoldingAim = false
local CurrentTarget = nil
local LastPosition = nil
local AFKTimer = 0
local FreezeCheckTimer = 0

local function SafeCall(func)
    local s, r = pcall(func)
    return s, r
end

local function UpdatePlayerCache()
    Cache.PlayersList = Players:GetPlayers()
end

local function IsSameTeam(player)
    if not (Settings.AntiTeam or Settings.AntiTeamColor) then return false end
    if not player or not player.Character then return false end
    
    local localTeam = LocalPlayer.Team
    local targetTeam = player.Team
    
    if Settings.AntiTeam and localTeam and targetTeam and localTeam == targetTeam then
        return true
    end
    
    if Settings.AntiTeamColor and localTeam and targetTeam and localTeam.TeamColor == targetTeam.TeamColor then
        return true
    end
    
    return false
end

local function IsPlayerDead(player)
    if not Settings.AntiMorto then return false end
    if not player or not player.Character then return true end
    
    local hum = player.Character:FindFirstChildOfClass("Humanoid")
    if not hum then return true end
    if hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then return true end
    if hum.Parent and hum.Parent:FindFirstChild("Dead") then return true end
    
    local stateValue = hum:FindFirstChild("State")
    if stateValue and stateValue.Value == "Dead" then return true end
    
    local alive = hum:FindFirstChild("Alive")
    if alive and not alive.Value then return true end
    
    return false
end

local function IsValidTarget(player)
    if player == LocalPlayer then return false end
    if IsSameTeam(player) then return false end
    if IsPlayerDead(player) then return false end
    return true
end

local function ApplyBrightnessBoost()
    if not Settings.BrightnessBoost then 
        SafeCall(function()
            if Lighting.Brightness ~= 1 then
                Lighting.Brightness = 1
                Lighting.Ambient = Color3.new(0, 0, 0)
                Lighting.OutdoorAmbient = Color3.new(0, 0, 0)
                Lighting.FogEnd = 100000
                Lighting.FogStart = 0
                Lighting.GlobalShadows = true
                Lighting.ClockTime = 14
            end
        end)
        return 
    end
    
    SafeCall(function()
        Lighting.Brightness = 1.5
        Lighting.Ambient = Color3.new(0.4, 0.4, 0.4)
        Lighting.OutdoorAmbient = Color3.new(0.5, 0.5, 0.5)
        Lighting.FogEnd = 8000
        Lighting.FogStart = 0
        Lighting.GlobalShadows = false
        Lighting.ClockTime = 15
        Lighting.ExposureCompensation = 1
    end)
end

local TextureRemovalRunning = false
local TextureRemovalThread = nil

local function ProcessTextureRemoval()
    if not Settings.RemoveTextures then 
        TextureRemovalRunning = false
        return 
    end
    
    SafeCall(function()
        local parts = workspace:GetDescendants()
        local processed = 0
        for i = 1, #parts do
            if not TextureRemovalRunning then break end
            processed = processed + 1
            if processed > 50 then 
                task.wait() 
                processed = 0 
            end
            
            local obj = parts[i]
            SafeCall(function()
                if obj:IsA("BasePart") and obj.Material ~= Enum.Material.SmoothPlastic then
                    obj.Material = Enum.Material.SmoothPlastic
                end
                if obj:IsA("Texture") or obj:IsA("Decal") or obj:IsA("SpecialMesh") then
                    obj:Destroy()
                end
            end)
        end
    end)
end

local function StartTextureRemoval()
    if TextureRemovalThread then return end
    TextureRemovalRunning = true
    TextureRemovalThread = task.spawn(function()
        while TextureRemovalRunning and Settings.RemoveTextures do
            ProcessTextureRemoval()
            task.wait(2)
        end
        TextureRemovalThread = nil
    end)
end

local function StopTextureRemoval()
    TextureRemovalRunning = false
    if TextureRemovalThread then 
        SafeCall(function() task.cancel(TextureRemovalThread) end)
        TextureRemovalThread = nil 
    end
end

local function ApplyWorldChanges()
    ApplyBrightnessBoost()
    if Settings.RemoveTextures then 
        StartTextureRemoval() 
    else 
        StopTextureRemoval() 
    end
end

local function ApplyFloat(player)
    SafeCall(function()
        local char = player.Character
        if not char then return end
        
        local hum = char:FindFirstChild("Humanoid")
        local root = char:FindFirstChild("HumanoidRootPart")
        if not hum or not root then return end
        
        if Cache.FloatActive[player] then return end
        Cache.FloatActive[player] = true
        
        local connection
        connection = RunService.Heartbeat:Connect(function()
            if not Settings.AntiFall then
                if connection then connection:Disconnect() end
                Cache.FloatActive[player] = nil
                if hum then hum.PlatformStand = false end
                return
            end
            
            if not player or not player.Character then
                if connection then connection:Disconnect() end
                Cache.FloatActive[player] = nil
                return
            end
            
            local char = player.Character
            local hum = char:FindFirstChild("Humanoid")
            local root = char:FindFirstChild("HumanoidRootPart")
            if not hum or not root then
                if connection then connection:Disconnect() end
                Cache.FloatActive[player] = nil
                return
            end
            
            local velocity = root.AssemblyLinearVelocity
            if velocity.Y >= 0 then
                if connection then connection:Disconnect() end
                Cache.FloatActive[player] = nil
                hum.PlatformStand = false
                return
            end
            
            local fallSpeed = math.abs(velocity.Y)
            if fallSpeed < CONST.FALL_LIMIT then
                if connection then connection:Disconnect() end
                Cache.FloatActive[player] = nil
                hum.PlatformStand = false
                return
            end
            
            root.AssemblyLinearVelocity = Vector3.new(velocity.X, -CONST.FLOAT_SPEED, velocity.Z)
            hum.PlatformStand = true
        end)
        
        Cache.FloatConnections[player] = connection
    end)
end

local function CheckFalls()
    if not Settings.AntiFall then return end
    
    local char = Cache.LocalChar
    if not char then return end
    
    local hum = Cache.LocalHumanoid
    local root = Cache.LocalRoot
    if not hum or not root then return end
    
    local velocity = root.AssemblyLinearVelocity
    local fallSpeed = math.abs(velocity.Y)
    
    if fallSpeed >= CONST.FALL_LIMIT and velocity.Y < 0 and not Cache.FloatActive[LocalPlayer] then
        ApplyFloat(LocalPlayer)
    end
end

local SpinBotRunning = false
local SpinBotConnection = nil

local function StartSpinBot()
    if SpinBotRunning then return end
    SpinBotRunning = true
    
    SpinBotConnection = RunService.Heartbeat:Connect(function()
        if not Settings.SpinBot then 
            StopSpinBot() 
            return 
        end
        
        SafeCall(function()
            local root = Cache.LocalRoot
            if not root then 
                StopSpinBot() 
                return 
            end
            root.CFrame = root.CFrame * CFrame.Angles(0, math.rad(Settings.SpinBotSpeed), 0)
        end)
    end)
end

local function StopSpinBot()
    SpinBotRunning = false
    if SpinBotConnection then 
        SafeCall(function() SpinBotConnection:Disconnect() end)
        SpinBotConnection = nil 
    end
end

local IsWallClimbing = false
local WallClimbConnection = nil

local function StartWallClimb()
    if WallClimbConnection then return end
    
    local char = Cache.LocalChar
    local hum = Cache.LocalHumanoid
    local root = Cache.LocalRoot
    if not char or not hum or not root then return end
    
    IsWallClimbing = false
    
    WallClimbConnection = RunService.Heartbeat:Connect(function()
        if not Settings.WallClimb then
            if WallClimbConnection then 
                WallClimbConnection:Disconnect() 
                WallClimbConnection = nil 
            end
            IsWallClimbing = false
            if Cache.LocalHumanoid then 
                Cache.LocalHumanoid.PlatformStand = false 
            end
            return
        end
        
        SafeCall(function()
            local char = Cache.LocalChar
            local hum = Cache.LocalHumanoid
            local root = Cache.LocalRoot
            if not char or not hum or not root then return end
            
            local moveDirection = hum.MoveDirection
            if moveDirection.Magnitude == 0 then
                if IsWallClimbing then
                    IsWallClimbing = false
                    hum.PlatformStand = false
                end
                return
            end
            
            local rayParams = RaycastParams.new()
            rayParams.FilterType = Enum.RaycastFilterType.Blacklist
            rayParams.FilterDescendantsInstances = {char}
            rayParams.IgnoreWater = true
            
            local wallCheck = workspace:Raycast(root.Position, root.CFrame.LookVector * 3, rayParams)
            
            if wallCheck then
                IsWallClimbing = true
                hum.PlatformStand = true
                root.AssemblyLinearVelocity = Vector3.new(moveDirection.X * 0.5, 25, moveDirection.Z * 0.5)
                root.CFrame = root.CFrame:Lerp(
                    CFrame.lookAlong(root.Position, -wallCheck.Normal, Vector3.new(0, 1, 0)), 
                    0.3
                )
            else
                if IsWallClimbing then
                    IsWallClimbing = false
                    hum.PlatformStand = false
                end
            end
        end)
    end)
end

local function StopWallClimb()
    if WallClimbConnection then 
        SafeCall(function() WallClimbConnection:Disconnect() end)
        WallClimbConnection = nil 
    end
    IsWallClimbing = false
    if Cache.LocalHumanoid then 
        Cache.LocalHumanoid.PlatformStand = false 
    end
end

local function AntiAFK()
    if not Settings.AntiAFK then return end
    local hum = Cache.LocalHumanoid
    local root = Cache.LocalRoot
    if not hum or not root then return end
    
    AFKTimer = AFKTimer + 0.1
    if AFKTimer >= 5 then
        AFKTimer = 0
        SafeCall(function()
            local dir = Vector3.new(math.random(-1, 1), 0, math.random(-1, 1))
            if dir.Magnitude > 0 then dir = dir.Unit end
            local walkSpeed = hum.WalkSpeed
            hum.WalkSpeed = 16
            root.CFrame = CFrame.new(root.Position + dir * 0.5)
            task.wait(0.1)
            hum.WalkSpeed = walkSpeed
        end)
    end
end

local function AntiFreeze()
    if not Settings.AntiFreeze then return end
    local hum = Cache.LocalHumanoid
    local root = Cache.LocalRoot
    if not hum or not root then return end
    
    FreezeCheckTimer = FreezeCheckTimer + 0.1
    if FreezeCheckTimer >= 0.5 then
        FreezeCheckTimer = 0
        if LastPosition then
            local dist = (root.Position - LastPosition).Magnitude
            if dist < 0.01 and hum.MoveDirection.Magnitude > 0 then
                SafeCall(function()
                    hum:Move(Vector3.new(1, 0, 0), true)
                    task.wait(0.05)
                    hum:Move(Vector3.new(-1, 0, 0), true)
                    task.wait(0.05)
                    hum.Jump = true
                end)
            end
        end
        LastPosition = root.Position
    end
end

local function CrashProtection()
    if Settings.CrashProtection then
        SafeCall(function() collectgarbage("collect") end)
    end
end

local function SpeedHack()
    local hum = Cache.LocalHumanoid
    if not hum then return end
    
    if Settings.SpeedHack then
        if hum.WalkSpeed ~= Settings.SpeedHackValue then
            hum.WalkSpeed = Settings.SpeedHackValue
            Cache.CurrentSpeed = Settings.SpeedHackValue
        end
    else
        if hum.WalkSpeed ~= 16 then
            hum.WalkSpeed = 16
            Cache.CurrentSpeed = 16
        end
    end
end

local function PerformDash()
    if not Settings.JumpDash then return end
    if not canDash or isDashing then return end
    
    local root = Cache.LocalRoot
    if not root then return end
    
    canDash = false
    isDashing = true
    
    SafeCall(function()
        local lookVector = root.CFrame.LookVector
        local currentVelocity = root.AssemblyLinearVelocity
        root.AssemblyLinearVelocity = Vector3.new(
            lookVector.X * CONST.DASH_FORCE,
            math.max(currentVelocity.Y, 0),
            lookVector.Z * CONST.DASH_FORCE
        )
    end)
    
    task.wait(0.1)
    canDash = true
    isDashing = false
end

local function GetScreenCenter()
    local viewport = Camera.ViewportSize
    return Vector2.new(viewport.X / 2, viewport.Y / 2)
end

local function GetAimPart(char)
    local head = char:FindFirstChild("Head")
    if head and head.Parent then return head end
    return char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
end

local function GetAimPosition(part)
    if part and part.Name == "Head" then 
        return part.Position - Vector3.new(0, Settings.YOffset, 0) 
    end
    return part and part.Position or Vector3.new()
end

local function IsPlayerVisible(player, part)
    if not Settings.WallCheck then return true end
    if not player or not player.Character then return false end
    
    local targetPart = part or player.Character:FindFirstChild("HumanoidRootPart")
    if not targetPart then return false end
    
    local eyePosition = Camera.CFrame.Position
    
    local targetPosition = targetPart.Position
    
    local direction = (targetPosition - eyePosition)
    local distance = direction.Magnitude
    
    if distance < 2 then return true end
    
    direction = direction.Unit
    
    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Blacklist
    raycastParams.FilterDescendantsInstances = {LocalPlayer.Character, player.Character}
    raycastParams.IgnoreWater = true
    
    local rayResult = workspace:Raycast(eyePosition, direction * distance, raycastParams)
    
    if not rayResult then return true end
    
    local hitInstance = rayResult.Instance
    if hitInstance then
        if hitInstance:IsDescendantOf(player.Character) then
            return true
        end
        
        if LocalPlayer.Character and hitInstance:IsDescendantOf(LocalPlayer.Character) then
            return true
        end
    end
    
    return false
end

local function GetClosestPlayer()
    local screenCenter = GetScreenCenter()
    local closest = nil
    local closestDist = math.huge
    local players = Cache.PlayersList
    
    for i = 1, #players do
        local player = players[i]
        if player == LocalPlayer then continue end
        if not IsValidTarget(player) then continue end
        
        local char = player.Character
        if not char then continue end
        
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then continue end
        
        local part = GetAimPart(char)
        if not part then continue end
        
        if not IsPlayerVisible(player, part) then continue end
        
        local aimPos = GetAimPosition(part)
        local pos, onScreen = Camera:WorldToViewportPoint(aimPos)
        if not onScreen then continue end
        
        local screenDist = (Vector2.new(pos.X, pos.Y) - screenCenter).Magnitude
        if screenDist > Settings.FOVSize then continue end
        
        local dist3D = (part.Position - Camera.CFrame.Position).Magnitude
        if dist3D < closestDist then
            closestDist = dist3D
            closest = {Player = player, Part = part, Position = pos, Distance = dist3D}
        end
    end
    
    return closest
end

local function GetBonePositions(character)
    local bones = {}
    local humanoid = character:FindFirstChild("Humanoid")
    if not humanoid then return bones end
    
    local head = character:FindFirstChild("Head")
    local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
    if not head or not torso then return bones end
    
    local leftArm = character:FindFirstChild("LeftUpperArm") or character:FindFirstChild("LeftArm")
    local rightArm = character:FindFirstChild("RightUpperArm") or character:FindFirstChild("RightArm")
    local leftLeg = character:FindFirstChild("LeftUpperLeg") or character:FindFirstChild("LeftLeg")
    local rightLeg = character:FindFirstChild("RightUpperLeg") or character:FindFirstChild("RightLeg")
    
    local bonePairs = {
        {head, torso}, 
        {torso, leftArm}, 
        {torso, rightArm}, 
        {torso, leftLeg}, 
        {torso, rightLeg}
    }
    
    for _, pair in ipairs(bonePairs) do 
        if pair[1] and pair[2] then 
            table.insert(bones, pair) 
        end 
    end
    
    return bones
end

local function CreateESPDrawingObjects()
    local objects = {
        SkeletonLines = {},
        Box = Drawing.new("Square"),
        Health = Drawing.new("Square"),
        HealthFill = Drawing.new("Square"),
        Name = Drawing.new("Text"),
        Tool = Drawing.new("Text"),
        Distance = Drawing.new("Text"),
        Active = true
    }
    
    for i = 1, 14 do
        local line = Drawing.new("Line")
        line.Thickness = 1.4
        line.Transparency = 0.6
        line.Visible = false
        table.insert(objects.SkeletonLines, line)
    end
    
    local nameObj = objects.Name
    nameObj.Size = 14
    nameObj.Center = true
    nameObj.Font = 3
    nameObj.Outline = true
    nameObj.OutlineColor = Color3.fromRGB(0, 0, 0)
    nameObj.Visible = false
    
    local toolObj = objects.Tool
    toolObj.Size = 12
    toolObj.Center = true
    toolObj.Font = 3
    toolObj.Outline = true
    toolObj.OutlineColor = Color3.fromRGB(0, 0, 0)
    toolObj.Visible = false
    
    local distObj = objects.Distance
    distObj.Size = 12
    distObj.Center = true
    distObj.Font = 3
    distObj.Outline = true
    distObj.OutlineColor = Color3.fromRGB(0, 0, 0)
    distObj.Visible = false
    
    return objects
end

local function ClearESPObjects(objects)
    if not objects then return end
    
    if objects.SkeletonLines then 
        for _, line in ipairs(objects.SkeletonLines) do 
            SafeCall(function() line.Visible = false end) 
        end 
    end
    
    local objTypes = {"Box", "Health", "HealthFill", "Name", "Tool", "Distance"}
    for _, objType in ipairs(objTypes) do 
        if objects[objType] then 
            SafeCall(function() objects[objType].Visible = false end) 
        end 
    end
    
    objects.Active = false
end

local function DestroyESPObjects(objects)
    if not objects then return end
    
    if objects.SkeletonLines then 
        for _, line in ipairs(objects.SkeletonLines) do 
            SafeCall(function() line:Remove() end) 
        end
        objects.SkeletonLines = {}
    end
    
    local objTypes = {"Box", "Health", "HealthFill", "Name", "Tool", "Distance"}
    for _, objType in ipairs(objTypes) do 
        if objects[objType] then 
            SafeCall(function() objects[objType]:Remove() end)
            objects[objType] = nil 
        end 
    end
    
    objects.Active = false
end

local function InitializeESP(player)
    if Cache.ESPObjects[player] then 
        if Cache.ESPObjects[player].Objects then 
            Cache.ESPObjects[player].Objects.Active = true 
        end
        return 
    end
    
    Cache.ESPObjects[player] = {
        Objects = CreateESPDrawingObjects(), 
        Player = player, 
        Active = true
    }
end

local function ClearESP(player)
    if Cache.ESPObjects[player] then 
        if Cache.ESPObjects[player].Objects then 
            DestroyESPObjects(Cache.ESPObjects[player].Objects) 
        end
        Cache.ESPObjects[player] = nil 
    end
end

Players.PlayerRemoving:Connect(function(player) 
    ClearESP(player) 
    if Cache.FloatConnections[player] then
        SafeCall(function() Cache.FloatConnections[player]:Disconnect() end)
        Cache.FloatConnections[player] = nil
    end
    Cache.FloatActive[player] = nil
    if Cache.HitboxSizes[player] then 
        Cache.HitboxSizes[player] = nil 
    end
end)

local COLOR_BG = Color3.fromRGB(0, 0, 0)
local COLOR_PANEL = Color3.fromRGB(8, 8, 8)
local COLOR_PANEL_ALT = Color3.fromRGB(16, 16, 16)
local COLOR_WHITE = Color3.fromRGB(255, 255, 255)
local COLOR_TEXT_DIM = Color3.fromRGB(190, 190, 190)

local WINDOW_SIZE = UDim2.new(0, 760, 0, 480)
local WINDOW_POS = UDim2.new(0.5, -380, 0.5, -240)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SdInternalUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local SplashFrame = Instance.new("Frame")
SplashFrame.Name = "SplashFrame"
SplashFrame.Size = UDim2.new(0, 320, 0, 180)
SplashFrame.Position = UDim2.new(0.5, -160, 0.5, -90)
SplashFrame.AnchorPoint = Vector2.new(0, 0)
SplashFrame.BackgroundColor3 = COLOR_BG
SplashFrame.BackgroundTransparency = 1
SplashFrame.BorderSizePixel = 0
SplashFrame.ZIndex = 10
SplashFrame.Parent = ScreenGui

local SplashCorner = Instance.new("UICorner")
SplashCorner.CornerRadius = UDim.new(0, 12)
SplashCorner.Parent = SplashFrame

local SplashStroke = Instance.new("UIStroke")
SplashStroke.Color = COLOR_WHITE
SplashStroke.Thickness = 1.5
SplashStroke.Transparency = 0.2
SplashStroke.Parent = SplashFrame

local SplashLogo = Instance.new("TextLabel")
SplashLogo.Name = "SplashLogo"
SplashLogo.Size = UDim2.new(1, 0, 0, 50)
SplashLogo.Position = UDim2.new(0, 0, 0, 35)
SplashLogo.BackgroundTransparency = 1
SplashLogo.Font = Enum.Font.GothamBlack
SplashLogo.Text = "SD"
SplashLogo.TextColor3 = COLOR_WHITE
SplashLogo.TextSize = 48
SplashLogo.TextScaled = true
SplashLogo.TextXAlignment = Enum.TextXAlignment.Center
SplashLogo.TextTransparency = 0
SplashLogo.Parent = SplashFrame

local SplashSub = Instance.new("TextLabel")
SplashSub.Name = "SplashSub"
SplashSub.Size = UDim2.new(1, 0, 0, 24)
SplashSub.Position = UDim2.new(0, 0, 0, 95)
SplashSub.BackgroundTransparency = 1
SplashSub.Font = Enum.Font.GothamBold
SplashSub.Text = "I  N  T  E  R  N  A  L"
SplashSub.TextColor3 = COLOR_TEXT_DIM
SplashSub.TextSize = 18
SplashSub.TextXAlignment = Enum.TextXAlignment.Center
SplashSub.TextTransparency = 0
SplashSub.Parent = SplashFrame

local MainWrapper = Instance.new("Frame")
MainWrapper.Name = "MainWrapper"
MainWrapper.Size = WINDOW_SIZE
MainWrapper.Position = WINDOW_POS
MainWrapper.BackgroundTransparency = 1
MainWrapper.Visible = false
MainWrapper.Parent = ScreenGui

local Glow = Instance.new("ImageLabel")
Glow.Name = "Glow"
Glow.BackgroundTransparency = 1
Glow.Image = "rbxassetid://5028857084"
Glow.ImageColor3 = COLOR_WHITE
Glow.ImageTransparency = 0.88
Glow.ScaleType = Enum.ScaleType.Slice
Glow.SliceCenter = Rect.new(24, 24, 276, 276)
Glow.Size = UDim2.new(1, 50, 1, 50)
Glow.Position = UDim2.new(0, -25, 0, -25)
Glow.ZIndex = 0
Glow.Parent = MainWrapper

local MainFrame = Instance.new("CanvasGroup")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(1, 0, 1, 0)
MainFrame.Position = UDim2.new(0, 0, 0, 0)
MainFrame.BackgroundColor3 = COLOR_BG
MainFrame.BorderSizePixel = 0
MainFrame.GroupTransparency = 0
MainFrame.Parent = MainWrapper

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 14)
MainCorner.Parent = MainFrame

local MainStroke = Instance.new("UIStroke")
MainStroke.Color = COLOR_WHITE
MainStroke.Thickness = 1.8
MainStroke.Transparency = 0
MainStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
MainStroke.Parent = MainFrame

local TopBar = Instance.new("Frame")
TopBar.Name = "TopBar"
TopBar.Size = UDim2.new(1, 0, 0, 48)
TopBar.Position = UDim2.new(0, 0, 0, 0)
TopBar.BackgroundTransparency = 1
TopBar.Parent = MainFrame

local TopBarLine = Instance.new("Frame")
TopBarLine.Name = "BottomLine"
TopBarLine.Size = UDim2.new(1, 0, 0, 1)
TopBarLine.Position = UDim2.new(0, 0, 1, 0)
TopBarLine.BackgroundColor3 = COLOR_WHITE
TopBarLine.BackgroundTransparency = 0.8
TopBarLine.BorderSizePixel = 0
TopBarLine.Parent = TopBar

local Logo = Instance.new("TextLabel")
Logo.Name = "Logo"
Logo.BackgroundTransparency = 1
Logo.Size = UDim2.new(0, 60, 0, 38)
Logo.Position = UDim2.new(0, 20, 0.5, -19)
Logo.Font = Enum.Font.GothamBlack
Logo.Text = "SD"
Logo.TextColor3 = COLOR_WHITE
Logo.TextSize = 32
Logo.TextXAlignment = Enum.TextXAlignment.Left
Logo.Parent = TopBar

local Divider = Instance.new("Frame")
Divider.Name = "Divider"
Divider.Size = UDim2.new(0, 1, 0, 26)
Divider.Position = UDim2.new(0, 86, 0.5, -13)
Divider.BackgroundColor3 = COLOR_WHITE
Divider.BackgroundTransparency = 0.4
Divider.BorderSizePixel = 0
Divider.Parent = TopBar

local InternalLabel = Instance.new("TextLabel")
InternalLabel.Name = "InternalLabel"
InternalLabel.BackgroundTransparency = 1
InternalLabel.Size = UDim2.new(0, 260, 0, 28)
InternalLabel.Position = UDim2.new(0, 104, 0.5, -14)
InternalLabel.Font = Enum.Font.GothamBold
InternalLabel.Text = "I  N  T  E  R  N  A  L"
InternalLabel.TextColor3 = COLOR_TEXT_DIM
InternalLabel.TextSize = 20
InternalLabel.TextXAlignment = Enum.TextXAlignment.Left
InternalLabel.Parent = TopBar

local function CreateWindowButton(name, xOffset, iconText, bgColor, iconColor, isClose)
    local btn = Instance.new("TextButton")
    btn.Name = name
    btn.Size = UDim2.new(0, 32, 0, 32)
    btn.Position = UDim2.new(1, xOffset, 0.5, -16)
    btn.BackgroundColor3 = bgColor
    btn.AutoButtonColor = false
    btn.Text = iconText
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 15
    btn.TextColor3 = iconColor
    btn.Parent = TopBar
    
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 7)
    corner.Parent = btn
    
    local stroke = Instance.new("UIStroke")
    stroke.Color = COLOR_WHITE
    stroke.Transparency = bgColor == COLOR_WHITE and 1 or 0
    stroke.Thickness = 1.5
    stroke.Parent = btn
    
    local originalColor = bgColor
    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = isClose and Color3.fromRGB(190, 40, 40)
                or (bgColor == COLOR_WHITE and Color3.fromRGB(220, 220, 220) or Color3.fromRGB(24, 24, 24))
        }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = originalColor
        }):Play()
    end)
    
    return btn
end

local MinimizeBtn = CreateWindowButton("MinimizeButton", -76, "—", COLOR_WHITE, Color3.fromRGB(0, 0, 0), false)
local CloseBtn = CreateWindowButton("CloseButton", -38, "X", COLOR_BG, COLOR_WHITE, true)

local MinimizedButton = Instance.new("TextButton")
MinimizedButton.Name = "MinimizedButton"
MinimizedButton.Size = UDim2.new(0, 44, 0, 44)
MinimizedButton.Position = UDim2.new(0, 20, 0, 100)
MinimizedButton.BackgroundColor3 = COLOR_BG
MinimizedButton.Text = "SD"
MinimizedButton.TextColor3 = COLOR_WHITE
MinimizedButton.TextSize = 18
MinimizedButton.Font = Enum.Font.GothamBold
MinimizedButton.Visible = false
MinimizedButton.Parent = ScreenGui

local MinimizedCorner = Instance.new("UICorner")
MinimizedCorner.CornerRadius = UDim.new(1, 0)
MinimizedCorner.Parent = MinimizedButton

local MinimizedStroke = Instance.new("UIStroke")
MinimizedStroke.Color = COLOR_WHITE
MinimizedStroke.Thickness = 1.5
MinimizedStroke.Transparency = 0.3
MinimizedStroke.Parent = MinimizedButton

local draggingMinimized = false
local dragStartPos = nil
local buttonStartPos = nil

MinimizedButton.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        draggingMinimized = true
        dragStartPos = input.Position
        buttonStartPos = MinimizedButton.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if draggingMinimized and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement) then
        local delta = input.Position - dragStartPos
        MinimizedButton.Position = UDim2.new(0, buttonStartPos.X.Offset + delta.X, 0, buttonStartPos.Y.Offset + delta.Y)
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        draggingMinimized = false
    end
end)

MinimizedButton.MouseButton1Click:Connect(function()
    MainWrapper.Visible = true
    MinimizedButton.Visible = false
end)

local function MinimizeMenu()
    MainWrapper.Visible = false
    MinimizedButton.Visible = true
end

MinimizeBtn.MouseButton1Click:Connect(MinimizeMenu)

CloseBtn.MouseButton1Click:Connect(function()
    Settings.AimbotEnabled = false
    Settings.AimbotAutoEnabled = false
    Settings.WallCheck = false
    Settings.FOVEnabled = false
    Settings.ESPEnabled = false
    Settings.ESPBoxEnabled = false
    Settings.ESPHealthEnabled = false
    Settings.ESPNameEnabled = false
    Settings.ESPToolEnabled = false
    Settings.ESPDistanceEnabled = false
    Settings.SpeedHack = false
    Settings.AntiFall = false
    Settings.Noclip = false
    Settings.JumpDash = false
    Settings.WallClimb = false
    Settings.SpinBot = false
    Settings.BrightnessBoost = false
    Settings.RemoveTextures = false
    Settings.AntiAFK = false
    Settings.AntiFreeze = false
    Settings.CrashProtection = false
    Settings.AntiTeam = false
    Settings.AntiTeamColor = false
    Settings.AntiMorto = false
    
    StopSpinBot()
    StopWallClimb()
    StopTextureRemoval()
    ApplyBrightnessBoost()
    
    if Cache.FloatConnections[LocalPlayer] then
        SafeCall(function() Cache.FloatConnections[LocalPlayer]:Disconnect() end)
        Cache.FloatConnections[LocalPlayer] = nil
    end
    Cache.FloatActive[LocalPlayer] = nil
    
    if Cache.LocalHumanoid then 
        Cache.LocalHumanoid.WalkSpeed = 16 
    end
    
    if Cache.LocalChar then
        for _, part in ipairs(Cache.LocalChar:GetDescendants()) do
            if part:IsA("BasePart") then part.CanCollide = true end
        end
    end
    
    for player, _ in pairs(Cache.ESPObjects) do 
        ClearESP(player) 
    end
    Cache.ESPObjects = {}
    
    ScreenGui:Destroy()
end)

local Body = Instance.new("Frame")
Body.Name = "Body"
Body.Size = UDim2.new(1, -32, 1, -74)
Body.Position = UDim2.new(0, 16, 0, 64)
Body.BackgroundTransparency = 1
Body.Parent = MainFrame

local Sidebar = Instance.new("Frame")
Sidebar.Name = "Sidebar"
Sidebar.Size = UDim2.new(0, 168, 1, 0)
Sidebar.Position = UDim2.new(0, 0, 0, 0)
Sidebar.BackgroundColor3 = COLOR_PANEL
Sidebar.BorderSizePixel = 0
Sidebar.Parent = Body

local SidebarCorner = Instance.new("UICorner")
SidebarCorner.CornerRadius = UDim.new(0, 10)
SidebarCorner.Parent = Sidebar

local SidebarStroke = Instance.new("UIStroke")
SidebarStroke.Color = COLOR_WHITE
SidebarStroke.Transparency = 0.15
SidebarStroke.Thickness = 1.5
SidebarStroke.Parent = Sidebar

local SelectedItem = Instance.new("Frame")
SelectedItem.Name = "SelectedItem"
SelectedItem.Size = UDim2.new(1, -16, 0, 40)
SelectedItem.Position = UDim2.new(0, 8, 0, 8)
SelectedItem.BackgroundColor3 = COLOR_PANEL_ALT
SelectedItem.BorderSizePixel = 0
SelectedItem.Parent = Sidebar

local SelectedItemCorner = Instance.new("UICorner")
SelectedItemCorner.CornerRadius = UDim.new(0, 7)
SelectedItemCorner.Parent = SelectedItem

local SelectedItemStroke = Instance.new("UIStroke")
SelectedItemStroke.Color = COLOR_WHITE
SelectedItemStroke.Transparency = 0
SelectedItemStroke.Thickness = 1.5
SelectedItemStroke.Parent = SelectedItem

local SelectedItemLabel = Instance.new("TextLabel")
SelectedItemLabel.Name = "Label"
SelectedItemLabel.BackgroundTransparency = 1
SelectedItemLabel.Size = UDim2.new(1, -20, 1, 0)
SelectedItemLabel.Position = UDim2.new(0, 14, 0, 0)
SelectedItemLabel.Font = Enum.Font.GothamMedium
SelectedItemLabel.Text = "Combat"
SelectedItemLabel.TextColor3 = COLOR_WHITE
SelectedItemLabel.TextSize = 14
SelectedItemLabel.TextXAlignment = Enum.TextXAlignment.Left
SelectedItemLabel.Parent = SelectedItem

local Content = Instance.new("Frame")
Content.Name = "Content"
Content.Size = UDim2.new(1, -180, 1, 0)
Content.Position = UDim2.new(0, 180, 0, 0)
Content.BackgroundColor3 = COLOR_PANEL
Content.BorderSizePixel = 0
Content.Parent = Body

local ContentCorner = Instance.new("UICorner")
ContentCorner.CornerRadius = UDim.new(0, 10)
ContentCorner.Parent = Content

local ContentStroke = Instance.new("UIStroke")
ContentStroke.Color = COLOR_WHITE
ContentStroke.Transparency = 0.15
ContentStroke.Thickness = 1.5
ContentStroke.Parent = Content

local Pages = {}
local CategoryButtons = {}
local CurrentPage = "Combat"

local function ShowPage(name)
    CurrentPage = name
    for pageName, page in pairs(Pages) do
        page.Visible = (pageName == name)
    end
    for btnName, data in pairs(CategoryButtons) do
        local active = (btnName == name)
        local bg = active and COLOR_WHITE or COLOR_PANEL
        local txt = active and COLOR_BG or COLOR_WHITE
        TweenService:Create(data.Button, TweenInfo.new(0.15), {BackgroundColor3 = bg}):Play()
        TweenService:Create(data.Label, TweenInfo.new(0.15), {TextColor3 = txt}):Play()
    end
    SelectedItemLabel.Text = name
end

local function CreateCategoryButton(order, name, displayText)
    local Btn = Instance.new("TextButton")
    Btn.Name = name .. "Btn"
    Btn.Size = UDim2.new(1, -16, 0, 40)
    Btn.Position = UDim2.new(0, 8, 0, 8 + (order - 1) * 46)
    Btn.BackgroundColor3 = (order == 1) and COLOR_WHITE or COLOR_PANEL
    Btn.AutoButtonColor = false
    Btn.Text = ""
    Btn.Parent = Sidebar
    
    local BtnCorner = Instance.new("UICorner")
    BtnCorner.CornerRadius = UDim.new(0, 7)
    BtnCorner.Parent = Btn
    
    local BtnStroke = Instance.new("UIStroke")
    BtnStroke.Color = COLOR_WHITE
    BtnStroke.Transparency = (order == 1) and 0 or 0.15
    BtnStroke.Thickness = (order == 1) and 1.5 or 1.5
    BtnStroke.Parent = Btn
    
    local Label = Instance.new("TextLabel")
    Label.Name = "Label"
    Label.BackgroundTransparency = 1
    Label.Size = UDim2.new(1, -20, 1, 0)
    Label.Position = UDim2.new(0, 14, 0, 0)
    Label.Font = Enum.Font.GothamMedium
    Label.Text = displayText
    Label.TextColor3 = (order == 1) and COLOR_BG or COLOR_WHITE
    Label.TextSize = 14
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Btn
    
    CategoryButtons[name] = {Button = Btn, Label = Label}
    
    Btn.MouseButton1Click:Connect(function()
        ShowPage(name)
    end)
    
    local Page = Instance.new("ScrollingFrame")
    Page.Name = name .. "Page"
    Page.Size = UDim2.new(1, 0, 1, 0)
    Page.BackgroundTransparency = 1
    Page.BorderSizePixel = 0
    Page.ScrollBarThickness = 3
    Page.ScrollBarImageColor3 = Color3.fromRGB(80, 80, 80)
    Page.CanvasSize = UDim2.new(0, 0, 0, 0)
    Page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    Page.Visible = (order == 1)
    Page.Parent = Content
    
    local PageList = Instance.new("UIListLayout")
    PageList.Padding = UDim.new(0, 8)
    PageList.SortOrder = Enum.SortOrder.LayoutOrder
    PageList.Parent = Page
    
    Pages[name] = Page
    
    return Page
end

local function CreateToggle(parent, order, labelText, defaultState, callback)
    local Holder = Instance.new("Frame")
    Holder.Name = labelText .. "Toggle"
    Holder.Size = UDim2.new(1, 0, 0, 36)
    Holder.BackgroundColor3 = COLOR_PANEL_ALT
    Holder.LayoutOrder = order
    Holder.Parent = parent
    
    local HolderCorner = Instance.new("UICorner")
    HolderCorner.CornerRadius = UDim.new(0, 7)
    HolderCorner.Parent = Holder
    
    local Label = Instance.new("TextLabel")
    Label.Name = "Label"
    Label.Size = UDim2.new(1, -70, 1, 0)
    Label.Position = UDim2.new(0, 14, 0, 0)
    Label.BackgroundTransparency = 1
    Label.Font = Enum.Font.GothamMedium
    Label.Text = labelText
    Label.TextColor3 = COLOR_WHITE
    Label.TextSize = 13
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Holder
    
    local Box = Instance.new("Frame")
    Box.Name = "Box"
    Box.Size = UDim2.new(0, 22, 0, 22)
    Box.Position = UDim2.new(1, -34, 0.5, -11)
    Box.BackgroundColor3 = defaultState and COLOR_WHITE or COLOR_PANEL_ALT
    Box.BorderSizePixel = 0
    Box.Parent = Holder
    
    local BoxCorner = Instance.new("UICorner")
    BoxCorner.CornerRadius = UDim.new(1, 0)
    BoxCorner.Parent = Box
    
    local BoxStroke = Instance.new("UIStroke")
    BoxStroke.Color = COLOR_WHITE
    BoxStroke.Transparency = defaultState and 0 or 0.5
    BoxStroke.Thickness = 1.5
    BoxStroke.Parent = Box
    
    local Dot = Instance.new("Frame")
    Dot.Name = "Dot"
    Dot.Size = UDim2.new(0, 12, 0, 12)
    Dot.Position = UDim2.new(0.5, -6, 0.5, -6)
    Dot.BackgroundColor3 = defaultState and COLOR_BG or COLOR_PANEL_ALT
    Dot.BorderSizePixel = 0
    Dot.Parent = Box
    
    local DotCorner = Instance.new("UICorner")
    DotCorner.CornerRadius = UDim.new(1, 0)
    DotCorner.Parent = Dot
    
    local ClickButton = Instance.new("TextButton")
    ClickButton.Name = "ClickButton"
    ClickButton.Size = UDim2.new(1, 0, 1, 0)
    ClickButton.BackgroundTransparency = 1
    ClickButton.Text = ""
    ClickButton.Parent = Holder
    
    local state = defaultState
    
    local function UpdateVisual(animated)
        local goalColor = state and COLOR_WHITE or COLOR_PANEL_ALT
        if animated then
            TweenService:Create(Box, TweenInfo.new(0.15, Enum.EasingStyle.Quad), {BackgroundColor3 = goalColor}):Play()
        else
            Box.BackgroundColor3 = goalColor
        end
        Dot.BackgroundColor3 = state and COLOR_BG or COLOR_PANEL_ALT
        BoxStroke.Transparency = state and 0 or 0.5
    end
    UpdateVisual(false)
    
    ClickButton.MouseButton1Click:Connect(function()
        state = not state
        UpdateVisual(true)
        callback(state)
    end)
    
    return Holder
end

local function CreateSlider(parent, order, labelText, min, max, default, suffix, callback)
    suffix = suffix or ""
    local Holder = Instance.new("Frame")
    Holder.Name = labelText .. "Slider"
    Holder.Size = UDim2.new(1, 0, 0, 52)
    Holder.BackgroundColor3 = COLOR_PANEL_ALT
    Holder.LayoutOrder = order
    Holder.Parent = parent
    
    local HolderCorner = Instance.new("UICorner")
    HolderCorner.CornerRadius = UDim.new(0, 7)
    HolderCorner.Parent = Holder
    
    local Label = Instance.new("TextLabel")
    Label.Name = "Label"
    Label.Size = UDim2.new(1, -90, 0, 16)
    Label.Position = UDim2.new(0, 14, 0, 8)
    Label.BackgroundTransparency = 1
    Label.Font = Enum.Font.GothamMedium
    Label.Text = labelText
    Label.TextColor3 = COLOR_WHITE
    Label.TextSize = 13
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Holder
    
    local ValueLabel = Instance.new("TextLabel")
    ValueLabel.Name = "Value"
    ValueLabel.Size = UDim2.new(0, 60, 0, 16)
    ValueLabel.Position = UDim2.new(1, -74, 0, 8)
    ValueLabel.BackgroundTransparency = 1
    ValueLabel.Font = Enum.Font.GothamBold
    ValueLabel.Text = tostring(default) .. suffix
    ValueLabel.TextColor3 = COLOR_WHITE
    ValueLabel.TextSize = 13
    ValueLabel.TextXAlignment = Enum.TextXAlignment.Right
    ValueLabel.Parent = Holder
    
    local Track = Instance.new("Frame")
    Track.Name = "Track"
    Track.Size = UDim2.new(1, -28, 0, 4)
    Track.Position = UDim2.new(0, 14, 0, 34)
    Track.BackgroundColor3 = COLOR_BG
    Track.BorderSizePixel = 0
    Track.Parent = Holder
    
    local TrackCorner = Instance.new("UICorner")
    TrackCorner.CornerRadius = UDim.new(1, 0)
    TrackCorner.Parent = Track
    
    local Fill = Instance.new("Frame")
    Fill.Name = "Fill"
    local initialPct = (default - min) / (max - min)
    Fill.Size = UDim2.new(initialPct, 0, 1, 0)
    Fill.BackgroundColor3 = COLOR_WHITE
    Fill.BorderSizePixel = 0
    Fill.Parent = Track
    
    local FillCorner = Instance.new("UICorner")
    FillCorner.CornerRadius = UDim.new(1, 0)
    FillCorner.Parent = Fill
    
    local Knob = Instance.new("TextButton")
    Knob.Name = "Knob"
    Knob.Size = UDim2.new(0, 14, 0, 14)
    Knob.AnchorPoint = Vector2.new(0.5, 0.5)
    Knob.Position = UDim2.new(initialPct, 0, 0.5, 0)
    Knob.BackgroundColor3 = COLOR_WHITE
    Knob.AutoButtonColor = false
    Knob.Text = ""
    Knob.ZIndex = 2
    Knob.Parent = Track
    
    local KnobCorner = Instance.new("UICorner")
    KnobCorner.CornerRadius = UDim.new(1, 0)
    KnobCorner.Parent = Knob
    
    local dragging = false
    
    local function SetFromX(xPos)
        local relative = math.clamp((xPos - Track.AbsolutePosition.X) / Track.AbsoluteSize.X, 0, 1)
        local value = math.floor(min + (max - min) * relative + 0.5)
        Fill.Size = UDim2.new(relative, 0, 1, 0)
        Knob.Position = UDim2.new(relative, 0, 0.5, 0)
        ValueLabel.Text = tostring(value) .. suffix
        callback(value)
    end
    
    Knob.MouseButton1Down:Connect(function() dragging = true end)
    
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            SetFromX(input.Position.X)
        end
    end)
    
    Track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            SetFromX(input.Position.X)
        end
    end)
    
    return Holder
end

local CombatPage = CreateCategoryButton(1, "Combat", "Combat")
local PlayerPage = CreateCategoryButton(2, "Player", "Player")
local MovementPage = CreateCategoryButton(3, "Movement", "Moviment")
local TrollPage = CreateCategoryButton(4, "Troll", "Troll")
local WorldPage = CreateCategoryButton(5, "World", "World")
local ProtectionPage = CreateCategoryButton(6, "Protection", "Proteção")
local ConfigPage = CreateCategoryButton(7, "Config", "Config")

local function CreateKeyBinder(parent, order, labelText, defaultKey, callback)
    local Holder = Instance.new("Frame")
    Holder.Name = labelText .. "KeyHolder"
    Holder.Size = UDim2.new(1, 0, 0, 38)
    Holder.BackgroundColor3 = COLOR_PANEL_ALT
    Holder.LayoutOrder = order
    Holder.Parent = parent
    
    local HolderCorner = Instance.new("UICorner")
    HolderCorner.CornerRadius = UDim.new(0, 7)
    HolderCorner.Parent = Holder
    
    local Label = Instance.new("TextLabel")
    Label.Name = "Label"
    Label.Size = UDim2.new(1, -130, 1, 0)
    Label.Position = UDim2.new(0, 14, 0, 0)
    Label.BackgroundTransparency = 1
    Label.Font = Enum.Font.GothamMedium
    Label.Text = labelText
    Label.TextColor3 = COLOR_WHITE
    Label.TextSize = 13
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Holder
    
    local Button = Instance.new("TextButton")
    Button.Name = "Button"
    Button.Size = UDim2.new(0, 120, 0, 26)
    Button.Position = UDim2.new(1, -134, 0.5, -13)
    Button.BackgroundColor3 = COLOR_BG
    Button.BorderSizePixel = 0
    Button.Text = tostring(defaultKey):gsub("Enum%.KeyCode%.", ""):gsub("Enum%.UserInputType%.", "")
    Button.TextColor3 = COLOR_WHITE
    Button.Font = Enum.Font.GothamBold
    Button.TextSize = 13
    Button.Parent = Holder
    
    local ButtonCorner = Instance.new("UICorner")
    ButtonCorner.CornerRadius = UDim.new(0, 5)
    ButtonCorner.Parent = Button
    
    local listening = false
    
    Button.MouseButton1Click:Connect(function()
        listening = true
        Button.BackgroundColor3 = COLOR_WHITE
        Button.TextColor3 = COLOR_BG
        Button.Text = "•••"
    end)
    
    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if not listening or gameProcessed then return end
        
        if input.UserInputType == Enum.UserInputType.Keyboard then
            listening = false
            Button.BackgroundColor3 = COLOR_BG
            Button.TextColor3 = COLOR_WHITE
            Button.Text = tostring(input.KeyCode):gsub("Enum%.KeyCode%.", "")
            callback(input.KeyCode)
        elseif input.UserInputType == Enum.UserInputType.MouseButton1 or 
               input.UserInputType == Enum.UserInputType.MouseButton2 or 
               input.UserInputType == Enum.UserInputType.MouseButton3 then
            listening = false
            Button.BackgroundColor3 = COLOR_BG
            Button.TextColor3 = COLOR_WHITE
            local name = tostring(input.UserInputType):gsub("Enum%.UserInputType%.", "")
            if name == "MouseButton1" then name = "Botão Esquerdo"
            elseif name == "MouseButton2" then name = "Botão Direito"
            elseif name == "MouseButton3" then name = "Botão do Meio" end
            Button.Text = name
            callback(input.UserInputType)
        end
    end)
    
    return Holder
end

CreateKeyBinder(ConfigPage, 1, "Tecla do Menu", Settings.MenuKey, function(key)
    Settings.MenuKey = key
end)

CreateKeyBinder(ConfigPage, 2, "Tecla do Aimbot", Settings.AimKey, function(key)
    Settings.AimKey = key
end)

local ServerInfoHolder = Instance.new("Frame")
ServerInfoHolder.Name = "ServerInfoHolder"
ServerInfoHolder.Size = UDim2.new(1, 0, 0, 76)
ServerInfoHolder.BackgroundColor3 = COLOR_PANEL_ALT
ServerInfoHolder.LayoutOrder = 3
ServerInfoHolder.Parent = ConfigPage

local ServerInfoCorner = Instance.new("UICorner")
ServerInfoCorner.CornerRadius = UDim.new(0, 7)
ServerInfoCorner.Parent = ServerInfoHolder

local PlayerAvatar = Instance.new("ImageLabel")
PlayerAvatar.Name = "Avatar"
PlayerAvatar.Size = UDim2.new(0, 48, 0, 48)
PlayerAvatar.Position = UDim2.new(0, 12, 0.5, -24)
PlayerAvatar.BackgroundColor3 = COLOR_BG
PlayerAvatar.BorderSizePixel = 0
PlayerAvatar.Image = Players:GetUserThumbnailAsync(LocalPlayer.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size420x420)
PlayerAvatar.Parent = ServerInfoHolder

local AvatarCorner = Instance.new("UICorner")
AvatarCorner.CornerRadius = UDim.new(1, 0)
AvatarCorner.Parent = PlayerAvatar

local AvatarStroke = Instance.new("UIStroke")
AvatarStroke.Color = COLOR_WHITE
AvatarStroke.Thickness = 1.5
AvatarStroke.Transparency = 0.3
AvatarStroke.Parent = PlayerAvatar

local PlayerNameLabel = Instance.new("TextLabel")
PlayerNameLabel.Name = "PlayerName"
PlayerNameLabel.Size = UDim2.new(1, -80, 0, 18)
PlayerNameLabel.Position = UDim2.new(0, 70, 0, 8)
PlayerNameLabel.BackgroundTransparency = 1
PlayerNameLabel.Font = Enum.Font.GothamBold
PlayerNameLabel.Text = LocalPlayer.Name
PlayerNameLabel.TextColor3 = COLOR_WHITE
PlayerNameLabel.TextSize = 14
PlayerNameLabel.TextXAlignment = Enum.TextXAlignment.Left
PlayerNameLabel.Parent = ServerInfoHolder

local GameNameLabel = Instance.new("TextLabel")
GameNameLabel.Name = "GameName"
GameNameLabel.Size = UDim2.new(1, -80, 0, 16)
GameNameLabel.Position = UDim2.new(0, 70, 0, 28)
GameNameLabel.BackgroundTransparency = 1
GameNameLabel.Font = Enum.Font.GothamMedium
SafeCall(function()
    GameNameLabel.Text = MarketPlace:GetProductInfo(game.PlaceId).Name or "Jogo Desconhecido"
end)
GameNameLabel.TextColor3 = COLOR_TEXT_DIM
GameNameLabel.TextSize = 12
GameNameLabel.TextXAlignment = Enum.TextXAlignment.Left
GameNameLabel.Parent = ServerInfoHolder

local StatusHolder = Instance.new("Frame")
StatusHolder.Name = "StatusHolder"
StatusHolder.Size = UDim2.new(1, -80, 0, 18)
StatusHolder.Position = UDim2.new(0, 70, 0, 48)
StatusHolder.BackgroundTransparency = 1
StatusHolder.Parent = ServerInfoHolder

local StatusDot = Instance.new("Frame")
StatusDot.Name = "Dot"
StatusDot.Size = UDim2.new(0, 8, 0, 8)
StatusDot.Position = UDim2.new(0, 0, 0.5, -4)
StatusDot.BackgroundColor3 = Color3.fromRGB(0, 255, 100)
StatusDot.BorderSizePixel = 0
StatusDot.Parent = StatusHolder

local StatusDotCorner = Instance.new("UICorner")
StatusDotCorner.CornerRadius = UDim.new(1, 0)
StatusDotCorner.Parent = StatusDot

local StatusDotGlow = Instance.new("Frame")
StatusDotGlow.Name = "Glow"
StatusDotGlow.Size = UDim2.new(0, 14, 0, 14)
StatusDotGlow.Position = UDim2.new(0, -3, 0.5, -7)
StatusDotGlow.BackgroundColor3 = Color3.fromRGB(0, 255, 100)
StatusDotGlow.BackgroundTransparency = 0.6
StatusDotGlow.BorderSizePixel = 0
StatusDotGlow.Parent = StatusHolder

local StatusDotGlowCorner = Instance.new("UICorner")
StatusDotGlowCorner.CornerRadius = UDim.new(1, 0)
StatusDotGlowCorner.Parent = StatusDotGlow

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Name = "Label"
StatusLabel.Size = UDim2.new(1, -16, 1, 0)
StatusLabel.Position = UDim2.new(0, 16, 0, 0)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Font = Enum.Font.GothamBold
StatusLabel.Text = "Script Ativo"
StatusLabel.TextColor3 = Color3.fromRGB(0, 255, 100)
StatusLabel.TextSize = 12
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.Parent = StatusHolder

local DiscordHolder = Instance.new("Frame")
DiscordHolder.Name = "DiscordHolder"
DiscordHolder.Size = UDim2.new(1, 0, 0, 46)
DiscordHolder.BackgroundColor3 = COLOR_PANEL_ALT
DiscordHolder.LayoutOrder = 4
DiscordHolder.Parent = ConfigPage

local DiscordCorner = Instance.new("UICorner")
DiscordCorner.CornerRadius = UDim.new(0, 7)
DiscordCorner.Parent = DiscordHolder

local DiscordIcon = Instance.new("TextLabel")
DiscordIcon.Name = "Icon"
DiscordIcon.Size = UDim2.new(0, 28, 0, 28)
DiscordIcon.Position = UDim2.new(0, 14, 0.5, -14)
DiscordIcon.BackgroundTransparency = 1
DiscordIcon.Font = Enum.Font.GothamBlack
DiscordIcon.Text = "D"
DiscordIcon.TextColor3 = Color3.fromRGB(88, 101, 242)
DiscordIcon.TextSize = 18
DiscordIcon.Parent = DiscordHolder

local DiscordLabel = Instance.new("TextLabel")
DiscordLabel.Name = "Label"
DiscordLabel.Size = UDim2.new(1, -130, 0, 16)
DiscordLabel.Position = UDim2.new(0, 50, 0, 6)
DiscordLabel.BackgroundTransparency = 1
DiscordLabel.Font = Enum.Font.GothamMedium
DiscordLabel.Text = "Copiar Discord"
DiscordLabel.TextColor3 = COLOR_WHITE
DiscordLabel.TextSize = 13
DiscordLabel.TextXAlignment = Enum.TextXAlignment.Left
DiscordLabel.Parent = DiscordHolder

local DiscordSub = Instance.new("TextLabel")
DiscordSub.Name = "Sub"
DiscordSub.Size = UDim2.new(1, -130, 0, 14)
DiscordSub.Position = UDim2.new(0, 50, 0, 24)
DiscordSub.BackgroundTransparency = 1
DiscordSub.Font = Enum.Font.GothamMedium
DiscordSub.Text = "Clique para copiar o convite"
DiscordSub.TextColor3 = COLOR_TEXT_DIM
DiscordSub.TextSize = 10
DiscordSub.TextXAlignment = Enum.TextXAlignment.Left
DiscordSub.Parent = DiscordHolder

local DiscordButton = Instance.new("TextButton")
DiscordButton.Name = "CopyBtn"
DiscordButton.Size = UDim2.new(0, 100, 0, 30)
DiscordButton.Position = UDim2.new(1, -114, 0.5, -15)
DiscordButton.BackgroundColor3 = Color3.fromRGB(88, 101, 242)
DiscordButton.AutoButtonColor = false
DiscordButton.Text = "COPY"
DiscordButton.TextColor3 = COLOR_WHITE
DiscordButton.Font = Enum.Font.GothamBold
DiscordButton.TextSize = 13
DiscordButton.Parent = DiscordHolder

local DiscordBtnCorner = Instance.new("UICorner")
DiscordBtnCorner.CornerRadius = UDim.new(0, 7)
DiscordBtnCorner.Parent = DiscordButton

DiscordButton.MouseButton1Click:Connect(function()
    local DISCORD_LINK = "https://discord.gg/rPBjQZcUNb"
    setclipboard(DISCORD_LINK)
    local originalText = DiscordButton.Text
    DiscordButton.Text = "✓ COPIADO"
    DiscordButton.BackgroundColor3 = Color3.fromRGB(0, 200, 100)
    task.wait(1.2)
    DiscordButton.Text = originalText
    DiscordButton.BackgroundColor3 = Color3.fromRGB(88, 101, 242)
end)

DiscordButton.MouseEnter:Connect(function()
    TweenService:Create(DiscordButton, TweenInfo.new(0.15), {
        BackgroundColor3 = Color3.fromRGB(108, 121, 255)
    }):Play()
end)

DiscordButton.MouseLeave:Connect(function()
    TweenService:Create(DiscordButton, TweenInfo.new(0.15), {
        BackgroundColor3 = Color3.fromRGB(88, 101, 242)
    }):Play()
end)

local ColorHolder = Instance.new("Frame")
ColorHolder.Name = "ColorHolder"
ColorHolder.Size = UDim2.new(1, 0, 0, 96)
ColorHolder.BackgroundColor3 = COLOR_PANEL_ALT
ColorHolder.LayoutOrder = 7
ColorHolder.Parent = PlayerPage

local ColorHolderCorner = Instance.new("UICorner")
ColorHolderCorner.CornerRadius = UDim.new(0, 7)
ColorHolderCorner.Parent = ColorHolder

local ColorLabel = Instance.new("TextLabel")
ColorLabel.Name = "Label"
ColorLabel.Size = UDim2.new(1, -28, 0, 16)
ColorLabel.Position = UDim2.new(0, 14, 0, 8)
ColorLabel.BackgroundTransparency = 1
ColorLabel.Font = Enum.Font.GothamMedium
ColorLabel.Text = "Cor do ESP"
ColorLabel.TextColor3 = COLOR_WHITE
ColorLabel.TextSize = 13
ColorLabel.TextXAlignment = Enum.TextXAlignment.Left
ColorLabel.Parent = ColorHolder

local SwatchRow1 = Instance.new("Frame")
SwatchRow1.Name = "SwatchRow1"
SwatchRow1.Size = UDim2.new(1, -28, 0, 32)
SwatchRow1.Position = UDim2.new(0, 14, 0, 32)
SwatchRow1.BackgroundTransparency = 1
SwatchRow1.Parent = ColorHolder

local SwatchList1 = Instance.new("UIListLayout")
SwatchList1.FillDirection = Enum.FillDirection.Horizontal
SwatchList1.Padding = UDim.new(0, 6)
SwatchList1.SortOrder = Enum.SortOrder.LayoutOrder
SwatchList1.Parent = SwatchRow1

local SwatchRow2 = Instance.new("Frame")
SwatchRow2.Name = "SwatchRow2"
SwatchRow2.Size = UDim2.new(1, -28, 0, 32)
SwatchRow2.Position = UDim2.new(0, 14, 0, 64)
SwatchRow2.BackgroundTransparency = 1
SwatchRow2.Parent = ColorHolder

local SwatchList2 = Instance.new("UIListLayout")
SwatchList2.FillDirection = Enum.FillDirection.Horizontal
SwatchList2.Padding = UDim.new(0, 6)
SwatchList2.SortOrder = Enum.SortOrder.LayoutOrder
SwatchList2.Parent = SwatchRow2

local SwatchColors = {
    Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 0, 0), Color3.fromRGB(0, 255, 60),
    Color3.fromRGB(0, 140, 255), Color3.fromRGB(255, 230, 0), Color3.fromRGB(255, 0, 200),
    Color3.fromRGB(255, 165, 0), Color3.fromRGB(128, 0, 255), Color3.fromRGB(0, 255, 255),
    Color3.fromRGB(255, 20, 147), Color3.fromRGB(0, 255, 127), Color3.fromRGB(255, 140, 0),
    Color3.fromRGB(148, 0, 211), Color3.fromRGB(0, 191, 255), Color3.fromRGB(255, 105, 180),
    Color3.fromRGB(50, 205, 50),
}

local SwatchButtons = {}

local function SelectSwatch(color)
    Settings.ESPColor = color
    for _, data in ipairs(SwatchButtons) do
        data.Stroke.Transparency = (data.Color == color) and 0 or 0.8
    end
end

for i, color in ipairs(SwatchColors) do
    local Swatch = Instance.new("TextButton")
    Swatch.Name = "Swatch" .. i
    Swatch.Size = UDim2.new(0, 26, 0, 26)
    Swatch.LayoutOrder = i
    Swatch.BackgroundColor3 = color
    Swatch.AutoButtonColor = false
    Swatch.Text = ""
    Swatch.Parent = (i <= 8) and SwatchRow1 or SwatchRow2
    
    local SwatchCorner = Instance.new("UICorner")
    SwatchCorner.CornerRadius = UDim.new(1, 0)
    SwatchCorner.Parent = Swatch
    
    local SwatchStroke = Instance.new("UIStroke")
    SwatchStroke.Color = COLOR_WHITE
    SwatchStroke.Thickness = 2
    SwatchStroke.Transparency = (color == Settings.ESPColor) and 0 or 0.8
    SwatchStroke.Parent = Swatch
    
    table.insert(SwatchButtons, {Color = color, Stroke = SwatchStroke})
    
    Swatch.MouseButton1Click:Connect(function()
        SelectSwatch(color)
    end)
end

CreateToggle(CombatPage, 1, "Ativar Aimbot (PC)", Settings.AimbotEnabled, function(state) Settings.AimbotEnabled = state end)
CreateToggle(CombatPage, 2, "Aimbot Automático (Mobile)", Settings.AimbotAutoEnabled, function(state) Settings.AimbotAutoEnabled = state end)
CreateToggle(CombatPage, 3, "Wall Check", Settings.WallCheck, function(state) Settings.WallCheck = state end)
CreateToggle(CombatPage, 4, "FOV Visual", Settings.FOVEnabled, function(state) Settings.FOVEnabled = state end)
CreateSlider(CombatPage, 5, "Tamanho do FOV", 50, 400, Settings.FOVSize, "px", function(value) Settings.FOVSize = value end)
CreateSlider(CombatPage, 6, "Opacidade do FOV", 0, 100, math.floor(Settings.FOVOpacity * 100), "%", function(value) Settings.FOVOpacity = value / 100 end)
CreateSlider(CombatPage, 7, "Suavidade", 1, 100, math.floor(Settings.Smoothness * 35), "%", function(value) Settings.Smoothness = value / 100 end)
CreateSlider(CombatPage, 8, "Offset Y (0=Cabeça)", 0, 50, Settings.YOffset * 10, "", function(value) Settings.YOffset = value / 10 end)
CreateToggle(CombatPage, 9, "SpinBot", Settings.SpinBot, function(state) Settings.SpinBot = state; if state then StartSpinBot() else StopSpinBot() end end)
CreateSlider(CombatPage, 10, "Velocidade do SpinBot", 10, 1000, Settings.SpinBotSpeed, "°", function(value) Settings.SpinBotSpeed = value; if Settings.SpinBot then StopSpinBot(); StartSpinBot() end end)
CreateToggle(CombatPage, 11, "Anti-Team", Settings.AntiTeam, function(state) Settings.AntiTeam = state end)
CreateToggle(CombatPage, 12, "Anti-TeamColor", Settings.AntiTeamColor, function(state) Settings.AntiTeamColor = state end)
CreateToggle(CombatPage, 13, "Anti-Morto", Settings.AntiMorto, function(state) Settings.AntiMorto = state end)

CreateToggle(PlayerPage, 1, "ESP Skeleton", Settings.ESPEnabled, function(state) Settings.ESPEnabled = state end)
CreateToggle(PlayerPage, 2, "ESP Box 2D", Settings.ESPBoxEnabled, function(state) Settings.ESPBoxEnabled = state end)
CreateToggle(PlayerPage, 3, "ESP Health Bar", Settings.ESPHealthEnabled, function(state) Settings.ESPHealthEnabled = state end)
CreateToggle(PlayerPage, 4, "ESP Name", Settings.ESPNameEnabled, function(state) Settings.ESPNameEnabled = state end)
CreateToggle(PlayerPage, 5, "ESP Tool", Settings.ESPToolEnabled, function(state) Settings.ESPToolEnabled = state end)
CreateToggle(PlayerPage, 6, "ESP Distance", Settings.ESPDistanceEnabled, function(state) Settings.ESPDistanceEnabled = state end)

local HitboxHolder = Instance.new("Frame")
HitboxHolder.Name = "HitboxHolder"
HitboxHolder.Size = UDim2.new(1, 0, 0, 112)
HitboxHolder.BackgroundColor3 = COLOR_PANEL_ALT
HitboxHolder.LayoutOrder = 8
HitboxHolder.Parent = PlayerPage

local HitboxHolderCorner = Instance.new("UICorner")
HitboxHolderCorner.CornerRadius = UDim.new(0, 7)
HitboxHolderCorner.Parent = HitboxHolder

local HitboxTitle = Instance.new("TextLabel")
HitboxTitle.Name = "Title"
HitboxTitle.Size = UDim2.new(1, -28, 0, 16)
HitboxTitle.Position = UDim2.new(0, 14, 0, 8)
HitboxTitle.BackgroundTransparency = 1
HitboxTitle.Font = Enum.Font.GothamMedium
HitboxTitle.Text = "HitBox Expander"
HitboxTitle.TextColor3 = COLOR_WHITE
HitboxTitle.TextSize = 13
HitboxTitle.TextXAlignment = Enum.TextXAlignment.Left
HitboxTitle.Parent = HitboxHolder

local ControlRow = Instance.new("Frame")
ControlRow.Name = "ControlRow"
ControlRow.Size = UDim2.new(1, -28, 0, 32)
ControlRow.Position = UDim2.new(0, 14, 0, 32)
ControlRow.BackgroundTransparency = 1
ControlRow.Parent = HitboxHolder

local BtnMinus = Instance.new("TextButton")
BtnMinus.Name = "Minus"
BtnMinus.Size = UDim2.new(0, 30, 0, 30)
BtnMinus.Position = UDim2.new(0, 0, 0, 0)
BtnMinus.BackgroundColor3 = COLOR_BG
BtnMinus.AutoButtonColor = false
BtnMinus.Font = Enum.Font.GothamBold
BtnMinus.Text = "−"
BtnMinus.TextColor3 = COLOR_WHITE
BtnMinus.TextSize = 18
BtnMinus.Parent = ControlRow

local BtnMinusCorner = Instance.new("UICorner")
BtnMinusCorner.CornerRadius = UDim.new(0, 7)
BtnMinusCorner.Parent = BtnMinus

local ValueDisplay = Instance.new("TextLabel")
ValueDisplay.Name = "Value"
ValueDisplay.Size = UDim2.new(0, 60, 0, 30)
ValueDisplay.Position = UDim2.new(0, 38, 0, 0)
ValueDisplay.BackgroundTransparency = 1
ValueDisplay.Font = Enum.Font.GothamBold
ValueDisplay.Text = tostring(Settings.HitboxSize)
ValueDisplay.TextColor3 = COLOR_WHITE
ValueDisplay.TextSize = 16
ValueDisplay.Parent = ControlRow

local BtnPlus = Instance.new("TextButton")
BtnPlus.Name = "Plus"
BtnPlus.Size = UDim2.new(0, 30, 0, 30)
BtnPlus.Position = UDim2.new(0, 106, 0, 0)
BtnPlus.BackgroundColor3 = COLOR_BG
BtnPlus.AutoButtonColor = false
BtnPlus.Font = Enum.Font.GothamBold
BtnPlus.Text = "+"
BtnPlus.TextColor3 = COLOR_WHITE
BtnPlus.TextSize = 18
BtnPlus.Parent = ControlRow

local BtnPlusCorner = Instance.new("UICorner")
BtnPlusCorner.CornerRadius = UDim.new(0, 7)
BtnPlusCorner.Parent = BtnPlus

local PartRow = Instance.new("Frame")
PartRow.Name = "PartRow"
PartRow.Size = UDim2.new(1, -28, 0, 30)
PartRow.Position = UDim2.new(0, 14, 0, 76)
PartRow.BackgroundTransparency = 1
PartRow.Parent = HitboxHolder

local function CreatePartToggle(parent, xOffset, labelText, settingKey)
    local Btn = Instance.new("TextButton")
    Btn.Name = settingKey .. "Btn"
    Btn.Size = UDim2.new(0, 90, 0, 26)
    Btn.Position = UDim2.new(0, xOffset, 0, 0)
    Btn.BackgroundColor3 = Settings[settingKey] and COLOR_WHITE or COLOR_BG
    Btn.AutoButtonColor = false
    Btn.Font = Enum.Font.GothamBold
    Btn.Text = labelText
    Btn.TextColor3 = Settings[settingKey] and COLOR_BG or COLOR_WHITE
    Btn.TextSize = 12
    Btn.Parent = parent
    
    local BtnC = Instance.new("UICorner")
    BtnC.CornerRadius = UDim.new(0, 6)
    BtnC.Parent = Btn
    
    Btn.MouseButton1Click:Connect(function()
        Settings[settingKey] = not Settings[settingKey]
        local active = Settings[settingKey]
        TweenService:Create(Btn, TweenInfo.new(0.15), {
            BackgroundColor3 = active and COLOR_WHITE or COLOR_BG
        }):Play()
        Btn.TextColor3 = active and COLOR_BG or COLOR_WHITE
    end)
end

CreatePartToggle(PartRow, 0, "Cabeça", "HitboxHead")
CreatePartToggle(PartRow, 98, "Corpo", "HitboxBody")

local function UpdateHitboxDisplay()
    ValueDisplay.Text = string.format("%.1f", Settings.HitboxSize)
end

BtnMinus.MouseButton1Click:Connect(function()
    Settings.HitboxSize = math.max(0.5, math.floor((Settings.HitboxSize - 0.5) * 10 + 0.5) / 10)
    UpdateHitboxDisplay()
end)

BtnPlus.MouseButton1Click:Connect(function()
    Settings.HitboxSize = math.min(5, math.floor((Settings.HitboxSize + 0.5) * 10 + 0.5) / 10)
    UpdateHitboxDisplay()
end)

CreateToggle(MovementPage, 1, "Speed Hack (Risco)", Settings.SpeedHack, function(state)
    Settings.SpeedHack = state
    if not state and Cache.LocalHumanoid then
        Cache.LocalHumanoid.WalkSpeed = 16
        Cache.CurrentSpeed = 16
    end
end)

CreateSlider(MovementPage, 2, "Velocidade", 20, 100, Settings.SpeedHackValue, " studs", function(value) 
    Settings.SpeedHackValue = value 
    if Settings.SpeedHack and Cache.LocalHumanoid then
        Cache.LocalHumanoid.WalkSpeed = value
        Cache.CurrentSpeed = value
    end
end)

CreateToggle(MovementPage, 3, "Anti-Queda", Settings.AntiFall, function(state) Settings.AntiFall = state; if not state then 
    if Cache.FloatConnections[LocalPlayer] then
        SafeCall(function() Cache.FloatConnections[LocalPlayer]:Disconnect() end)
        Cache.FloatConnections[LocalPlayer] = nil
    end
    Cache.FloatActive[LocalPlayer] = nil
end end)

CreateToggle(MovementPage, 4, "Wall Climb (Risco)", Settings.WallClimb, function(state) Settings.WallClimb = state; if state then StartWallClimb() else StopWallClimb() end end)

CreateToggle(TrollPage, 1, "Noclip (Risco)", Settings.Noclip, function(state)
    Settings.Noclip = state
    if Cache.LocalChar then
        for _, part in ipairs(Cache.LocalChar:GetDescendants()) do
            if part:IsA("BasePart") then 
                part.CanCollide = not state 
            end
        end
    end
end)

CreateToggle(TrollPage, 2, "Jump Dash", Settings.JumpDash, function(state) Settings.JumpDash = state end)

CreateToggle(WorldPage, 1, "Brilho Suave (Dia Claro)", Settings.BrightnessBoost, function(state) Settings.BrightnessBoost = state; ApplyWorldChanges() end)
CreateToggle(WorldPage, 2, "Remover Texturas (Otimização)", Settings.RemoveTextures, function(state) Settings.RemoveTextures = state; ApplyWorldChanges() end)

CreateToggle(ProtectionPage, 1, "Anti-AFK", Settings.AntiAFK, function(state) Settings.AntiAFK = state; if state then AFKTimer = 0 end end)
CreateToggle(ProtectionPage, 2, "Anti-Freeze", Settings.AntiFreeze, function(state) Settings.AntiFreeze = state end)
CreateToggle(ProtectionPage, 3, "Crash Protection", Settings.CrashProtection, function(state) Settings.CrashProtection = state end)

ShowPage("Combat")

local dragging = false
local dragStart = nil
local startPos = nil

TopBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPos = MainWrapper.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        MainWrapper.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

task.spawn(function()
    TweenService:Create(SplashFrame, TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
        BackgroundTransparency = 0
    }):Play()
    
    TweenService:Create(SplashLogo, TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
        TextTransparency = 0
    }):Play()
    
    TweenService:Create(SplashSub, TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
        TextTransparency = 0
    }):Play()
    
    task.wait(0.8)
    
    TweenService:Create(SplashFrame, TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
        BackgroundTransparency = 1
    }):Play()
    
    TweenService:Create(SplashLogo, TweenInfo.new(0.3), {
        TextTransparency = 1
    }):Play()
    
    TweenService:Create(SplashSub, TweenInfo.new(0.3), {
        TextTransparency = 1
    }):Play()
    
    task.wait(0.3)
    SplashFrame:Destroy()
    
    MainWrapper.Visible = true
    TweenService:Create(MainFrame, TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
        GroupTransparency = 0
    }):Play()
    TweenService:Create(Glow, TweenInfo.new(0.3), {
        ImageTransparency = 0.88
    }):Play()
end)

local function SetupKeyListeners()
    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end
        
        if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Settings.MenuKey then
            if MainWrapper.Visible then 
                MinimizeMenu()
            else 
                MainWrapper.Visible = true
                MinimizedButton.Visible = false
            end
        end
        
        if Settings.AimbotEnabled and input.UserInputType == Settings.AimKey then
            HoldingAim = true
        end
        
        if Settings.JumpDash and input.KeyCode == Enum.KeyCode.Space and not gameProcessed then
            PerformDash()
        end
    end)
    
    UserInputService.InputEnded:Connect(function(input, gameProcessed)
        if not Settings.AimbotEnabled then return end
        if input.UserInputType == Settings.AimKey then
            HoldingAim = false
            CurrentTarget = nil
            TargetDraw.Visible = false
        end
    end)
end

SetupKeyListeners()

LocalPlayer.CharacterAdded:Connect(function(char)
    Cache.LocalChar = char
    Cache.LocalHumanoid = char:FindFirstChild("Humanoid")
    Cache.LocalRoot = char:FindFirstChild("HumanoidRootPart")
    
    task.wait(0.5)
    local hum = Cache.LocalHumanoid
    if hum then
        hum.StateChanged:Connect(function(oldState, newState)
            if Settings.JumpDash and newState == Enum.HumanoidStateType.Jumping then 
                PerformDash()
            end
        end)
    end
end)

if LocalPlayer.Character then
    Cache.LocalChar = LocalPlayer.Character
    Cache.LocalHumanoid = Cache.LocalChar:FindFirstChild("Humanoid")
    Cache.LocalRoot = Cache.LocalChar:FindFirstChild("HumanoidRootPart")
    
    if Cache.LocalHumanoid then
        Cache.LocalHumanoid.StateChanged:Connect(function(oldState, newState)
            if Settings.JumpDash and newState == Enum.HumanoidStateType.Jumping then 
                PerformDash()
            end
        end)
    end
end

local FOVCircle = Drawing.new("Circle")
FOVCircle.Visible = false
FOVCircle.Color = Color3.fromRGB(255, 255, 255)
FOVCircle.Thickness = 1.4
FOVCircle.NumSides = 64
FOVCircle.Transparency = 1 - Settings.FOVOpacity
FOVCircle.Filled = false

local TargetDraw = Drawing.new("Circle")
TargetDraw.Thickness = 2.5
TargetDraw.NumSides = 32
TargetDraw.Filled = false
TargetDraw.ZIndex = 5
TargetDraw.Color = Color3.fromRGB(255, 50, 50)
TargetDraw.Visible = false
TargetDraw.Transparency = 0.5

local function MainLoop()
    SafeCall(function()
        if not Cache.LocalChar or not Cache.LocalChar.Parent then
            Cache.LocalChar = LocalPlayer.Character
            if Cache.LocalChar then
                Cache.LocalHumanoid = Cache.LocalChar:FindFirstChild("Humanoid")
                Cache.LocalRoot = Cache.LocalChar:FindFirstChild("HumanoidRootPart")
            end
        end
        
        UpdatePlayerCache()
        
        if Settings.Noclip and Cache.LocalChar then
            for _, part in ipairs(Cache.LocalChar:GetDescendants()) do
                if part:IsA("BasePart") then 
                    part.CanCollide = false 
                end
            end
        end
        
        AntiAFK()
        AntiFreeze()
        CrashProtection()
        SpeedHack() 
        
        if Settings.FOVEnabled then
            FOVCircle.Visible = true
            FOVCircle.Position = GetScreenCenter()
            FOVCircle.Radius = Settings.FOVSize
            FOVCircle.Transparency = 1 - Settings.FOVOpacity
        else
            FOVCircle.Visible = false
        end
        
        if Settings.AimbotEnabled and HoldingAim then
            local valid = false
            if CurrentTarget then
                local char = CurrentTarget.Player.Character
                if char then
                    local hum = char:FindFirstChildOfClass("Humanoid")
                    if hum and hum.Health > 0 and IsValidTarget(CurrentTarget.Player) then
                        local part = GetAimPart(char)
                        if part and IsPlayerVisible(CurrentTarget.Player, part) then
                            local aimPos = GetAimPosition(part)
                            local pos, onScreen = Camera:WorldToViewportPoint(aimPos)
                            if onScreen then
                                local sd = (Vector2.new(pos.X, pos.Y) - GetScreenCenter()).Magnitude
                                if sd <= Settings.FOVSize then
                                    valid = true
                                    CurrentTarget.Part = part
                                    CurrentTarget.Position = pos
                                    CurrentTarget.Distance = (part.Position - Camera.CFrame.Position).Magnitude
                                end
                            end
                        end
                    end
                end
            end
            
            if not valid then 
                CurrentTarget = GetClosestPlayer() 
            end
            
            if CurrentTarget then
                local part = CurrentTarget.Part
                if part and part.Parent then
                    local aimPos = GetAimPosition(part)
                    local targetCF = CFrame.new(Camera.CFrame.Position, aimPos)
                    local smoothFactor = math.clamp(Settings.Smoothness, 0.01, 1)
                    
                    if smoothFactor >= 0.9 then
                        Camera.CFrame = targetCF
                    else
                        Camera.CFrame = Camera.CFrame:Lerp(targetCF, smoothFactor * 1.5)
                    end
                    
                    local pos, onScreen = Camera:WorldToViewportPoint(aimPos)
                    if onScreen then
                        TargetDraw.Position = Vector2.new(pos.X, pos.Y)
                        TargetDraw.Radius = math.clamp(500 / pos.Z, 5, 30)
                        TargetDraw.Visible = true
                    else
                        TargetDraw.Visible = false
                    end
                else
                    CurrentTarget = nil
                    TargetDraw.Visible = false
                end
            else
                TargetDraw.Visible = false
            end
        else
            if not Settings.AimbotAutoEnabled then
                CurrentTarget = nil
                TargetDraw.Visible = false
            end
        end
        
        if Settings.AimbotAutoEnabled then
            local target = GetClosestPlayer()
            if target then
                local part = target.Part
                if part and part.Parent then
                    local aimPos = GetAimPosition(part)
                    local targetCF = CFrame.new(Camera.CFrame.Position, aimPos)
                    local smoothFactor = math.clamp(Settings.Smoothness, 0.01, 1)
                    
                    if smoothFactor >= 0.9 then
                        Camera.CFrame = targetCF
                    else
                        Camera.CFrame = Camera.CFrame:Lerp(targetCF, smoothFactor * 1.5)
                    end
                    
                    local pos, onScreen = Camera:WorldToViewportPoint(aimPos)
                    if onScreen then
                        TargetDraw.Position = Vector2.new(pos.X, pos.Y)
                        TargetDraw.Radius = math.clamp(500 / pos.Z, 5, 30)
                        TargetDraw.Visible = true
                    else
                        TargetDraw.Visible = false
                    end
                end
            else
                TargetDraw.Visible = false
            end
        end
        
        local hasESP = Settings.ESPEnabled or Settings.ESPBoxEnabled or Settings.ESPHealthEnabled or 
                      Settings.ESPNameEnabled or Settings.ESPToolEnabled or Settings.ESPDistanceEnabled
        
        for _, player in ipairs(Cache.PlayersList) do
            if player ~= LocalPlayer then
                if hasESP and IsValidTarget(player) then
                    if not Cache.ESPObjects[player] then 
                        InitializeESP(player)
                    elseif Cache.ESPObjects[player].Objects and not Cache.ESPObjects[player].Objects.Active then
                        Cache.ESPObjects[player].Objects.Active = true
                    end
                else
                    if Cache.ESPObjects[player] then 
                        ClearESP(player) 
                    end
                end
            end
        end
        
        if Settings.ESPEnabled then
            for _, plr in ipairs(Cache.PlayersList) do
                if plr == LocalPlayer or not plr.Character or not IsValidTarget(plr) then
                    if Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                        for _, line in ipairs(Cache.ESPObjects[plr].Objects.SkeletonLines) do
                            SafeCall(function() line.Visible = false end)
                        end
                    end
                    continue
                end
                
                if not Cache.ESPObjects[plr] or not Cache.ESPObjects[plr].Objects then 
                    InitializeESP(plr) 
                end
                
                local humanoid = plr.Character:FindFirstChild("Humanoid")
                if not (humanoid and humanoid.Health > 0) then
                    if Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                        for _, line in ipairs(Cache.ESPObjects[plr].Objects.SkeletonLines) do
                            SafeCall(function() line.Visible = false end)
                        end
                    end
                    continue
                end
                
                local isTarget = CurrentTarget and CurrentTarget.Player == plr
                local bones = GetBonePositions(plr.Character)
                
                if #bones > 0 and Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    local lines = Cache.ESPObjects[plr].Objects.SkeletonLines
                    for i, bonePair in ipairs(bones) do
                        local partA, partB = bonePair[1], bonePair[2]
                        local line = lines[i]
                        if line then
                            SafeCall(function()
                                local posA = Camera:WorldToViewportPoint(partA.Position)
                                local posB = Camera:WorldToViewportPoint(partB.Position)
                                if posA.Z > 0 and posB.Z > 0 then
                                    line.From = Vector2.new(posA.X, posA.Y)
                                    line.To = Vector2.new(posB.X, posB.Y)
                                    line.Color = isTarget and Color3.fromRGB(255, 0, 0) or Settings.ESPColor
                                    line.Thickness = isTarget and 2.5 or 1.8
                                    line.Transparency = 0.4
                                    line.Visible = true
                                else
                                    line.Visible = false
                                end
                            end)
                        end
                    end
                    
                    for i = #bones + 1, 14 do
                        if lines[i] then 
                            SafeCall(function() lines[i].Visible = false end) 
                        end
                    end
                end
            end
        else
            for _, plr in ipairs(Cache.PlayersList) do
                if Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    for _, line in ipairs(Cache.ESPObjects[plr].Objects.SkeletonLines) do
                        SafeCall(function() line.Visible = false end)
                    end
                end
            end
        end
        
        if Settings.ESPBoxEnabled or Settings.ESPHealthEnabled or Settings.ESPNameEnabled or 
           Settings.ESPToolEnabled or Settings.ESPDistanceEnabled then
            for _, plr in ipairs(Cache.PlayersList) do
                if plr == LocalPlayer or not IsValidTarget(plr) then
                    if Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                        SafeCall(function()
                            Cache.ESPObjects[plr].Objects.Box.Visible = false
                            Cache.ESPObjects[plr].Objects.Health.Visible = false
                            Cache.ESPObjects[plr].Objects.HealthFill.Visible = false
                            Cache.ESPObjects[plr].Objects.Name.Visible = false
                            Cache.ESPObjects[plr].Objects.Tool.Visible = false
                            Cache.ESPObjects[plr].Objects.Distance.Visible = false
                        end)
                    end
                    continue
                end
                
                if not Cache.ESPObjects[plr] or not Cache.ESPObjects[plr].Objects then 
                    InitializeESP(plr) 
                end
                
                local char = plr.Character
                if not char then
                    if Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                        SafeCall(function()
                            Cache.ESPObjects[plr].Objects.Box.Visible = false
                            Cache.ESPObjects[plr].Objects.Health.Visible = false
                            Cache.ESPObjects[plr].Objects.HealthFill.Visible = false
                            Cache.ESPObjects[plr].Objects.Name.Visible = false
                            Cache.ESPObjects[plr].Objects.Tool.Visible = false
                            Cache.ESPObjects[plr].Objects.Distance.Visible = false
                        end)
                    end
                    continue
                end
                
                local humanoid = char:FindFirstChild("Humanoid")
                if not humanoid or humanoid.Health <= 0 then
                    if Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                        SafeCall(function()
                            Cache.ESPObjects[plr].Objects.Box.Visible = false
                            Cache.ESPObjects[plr].Objects.Health.Visible = false
                            Cache.ESPObjects[plr].Objects.HealthFill.Visible = false
                            Cache.ESPObjects[plr].Objects.Name.Visible = false
                            Cache.ESPObjects[plr].Objects.Tool.Visible = false
                            Cache.ESPObjects[plr].Objects.Distance.Visible = false
                        end)
                    end
                    continue
                end
                
                local head = char:FindFirstChild("Head")
                local root = char:FindFirstChild("HumanoidRootPart")
                if not head or not root then
                    if Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                        SafeCall(function()
                            Cache.ESPObjects[plr].Objects.Box.Visible = false
                            Cache.ESPObjects[plr].Objects.Health.Visible = false
                            Cache.ESPObjects[plr].Objects.HealthFill.Visible = false
                            Cache.ESPObjects[plr].Objects.Name.Visible = false
                            Cache.ESPObjects[plr].Objects.Tool.Visible = false
                            Cache.ESPObjects[plr].Objects.Distance.Visible = false
                        end)
                    end
                    continue
                end
                
                local headPos = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.5, 0))
                local rootPos = Camera:WorldToViewportPoint(root.Position)
                
                if headPos.Z <= 0 or rootPos.Z <= 0 then
                    if Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                        SafeCall(function()
                            Cache.ESPObjects[plr].Objects.Box.Visible = false
                            Cache.ESPObjects[plr].Objects.Health.Visible = false
                            Cache.ESPObjects[plr].Objects.HealthFill.Visible = false
                            Cache.ESPObjects[plr].Objects.Name.Visible = false
                            Cache.ESPObjects[plr].Objects.Tool.Visible = false
                            Cache.ESPObjects[plr].Objects.Distance.Visible = false
                        end)
                    end
                    continue
                end
                
                local dist = (head.Position - Camera.CFrame.Position).Magnitude
                local scaleFactor = math.clamp(800 / dist, 0.4, 2.5)
                local height = math.abs(headPos.Y - rootPos.Y) * 1.2 * scaleFactor
                local width = height * 0.35
                local boxX = headPos.X - width / 2
                local boxY = headPos.Y - height * 0.15
                local espColor = Settings.ESPColor
                local textYOffset = 0
                
                if Settings.ESPBoxEnabled and Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function()
                        local box = Cache.ESPObjects[plr].Objects.Box
                        box.Visible = true
                        box.Size = Vector2.new(width, height)
                        box.Position = Vector2.new(boxX, boxY)
                        box.Color = espColor
                        box.Thickness = 1.8
                        box.Transparency = 0.6
                        box.Filled = false
                    end)
                elseif Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function() Cache.ESPObjects[plr].Objects.Box.Visible = false end)
                end
                
                if Settings.ESPHealthEnabled and Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function()
                        local healthPercent = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
                        local barWidth = 6
                        local barHeight = height * 0.9
                        local barX = boxX - barWidth - 4
                        local barY = boxY + (height - barHeight) / 2
                        
                        local healthBar = Cache.ESPObjects[plr].Objects.Health
                        healthBar.Visible = true
                        healthBar.Size = Vector2.new(barWidth, barHeight)
                        healthBar.Position = Vector2.new(barX, barY)
                        healthBar.Color = Color3.fromRGB(10, 10, 10)
                        healthBar.Thickness = 1
                        healthBar.Transparency = 0.4
                        healthBar.Filled = true
                        
                        local healthFill = Cache.ESPObjects[plr].Objects.HealthFill
                        local healthColor = healthPercent > 0.6 and Color3.fromRGB(0, 255, 100) or 
                                          (healthPercent > 0.3 and Color3.fromRGB(255, 200, 0) or Color3.fromRGB(255, 50, 50))
                        local fillHeight = barHeight * healthPercent
                        
                        healthFill.Visible = true
                        healthFill.Size = Vector2.new(barWidth - 2, fillHeight - 2)
                        healthFill.Position = Vector2.new(barX + 1, barY + barHeight - fillHeight + 1)
                        healthFill.Color = healthColor
                        healthFill.Thickness = 0
                        healthFill.Transparency = 0.2
                        healthFill.Filled = true
                    end)
                elseif Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function()
                        Cache.ESPObjects[plr].Objects.Health.Visible = false
                        Cache.ESPObjects[plr].Objects.HealthFill.Visible = false
                    end)
                end
                
                if Settings.ESPNameEnabled and Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function()
                        local nameObj = Cache.ESPObjects[plr].Objects.Name
                        nameObj.Visible = true
                        nameObj.Text = plr.Name
                        nameObj.Color = espColor
                        nameObj.Position = Vector2.new(headPos.X, boxY - 20)
                        textYOffset = textYOffset - 16
                    end)
                elseif Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function() Cache.ESPObjects[plr].Objects.Name.Visible = false end)
                end
                
                if Settings.ESPToolEnabled and Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function()
                        local tool = char:FindFirstChildOfClass("Tool")
                        local toolName = tool and tool.Name or "No Tool"
                        local toolObj = Cache.ESPObjects[plr].Objects.Tool
                        toolObj.Visible = true
                        toolObj.Text = toolName
                        toolObj.Color = Color3.fromRGB(255, 200, 100)
                        toolObj.Position = Vector2.new(headPos.X, boxY + height + textYOffset)
                    end)
                elseif Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function() Cache.ESPObjects[plr].Objects.Tool.Visible = false end)
                end
                
                if Settings.ESPDistanceEnabled and Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function()
                        local distance = (root.Position - Camera.CFrame.Position).Magnitude
                        local distanceText = string.format("%.1fm", distance)
                        local distObj = Cache.ESPObjects[plr].Objects.Distance
                        distObj.Visible = true
                        distObj.Text = distanceText
                        distObj.Color = Color3.fromRGB(150, 200, 255)
                        local toolOffset = Settings.ESPToolEnabled and 16 or 0
                        distObj.Position = Vector2.new(headPos.X, boxY + height + textYOffset + toolOffset)
                    end)
                elseif Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function() Cache.ESPObjects[plr].Objects.Distance.Visible = false end)
                end
            end
        else
            for _, plr in ipairs(Cache.PlayersList) do
                if Cache.ESPObjects[plr] and Cache.ESPObjects[plr].Objects then
                    SafeCall(function()
                        Cache.ESPObjects[plr].Objects.Box.Visible = false
                        Cache.ESPObjects[plr].Objects.Health.Visible = false
                        Cache.ESPObjects[plr].Objects.HealthFill.Visible = false
                        Cache.ESPObjects[plr].Objects.Name.Visible = false
                        Cache.ESPObjects[plr].Objects.Tool.Visible = false
                        Cache.ESPObjects[plr].Objects.Distance.Visible = false
                    end)
                end
            end
        end
        
        for _, plr in ipairs(Cache.PlayersList) do
            if plr ~= LocalPlayer and plr.Character and IsValidTarget(plr) then
                if Settings.HitboxSize ~= 1 and (Settings.HitboxHead or Settings.HitboxBody) then
                    if not Cache.HitboxSizes[plr] then 
                        Cache.HitboxSizes[plr] = {} 
                    end
                    
                    local char = plr.Character
                    local parts = {}
                    
                    if Settings.HitboxHead then
                        local h = char:FindFirstChild("Head")
                        if h then table.insert(parts, h) end
                    end
                    
                    if Settings.HitboxBody then
                        for _, pName in ipairs({"UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart"}) do
                            local p = char:FindFirstChild(pName)
                            if p then table.insert(parts, p) end
                        end
                    end
                    
                    for _, part in ipairs(parts) do
                        if not Cache.HitboxSizes[plr][part] then 
                            Cache.HitboxSizes[plr][part] = part.Size 
                        end
                        part.Size = Cache.HitboxSizes[plr][part] * Settings.HitboxSize
                    end
                else
                    if Cache.HitboxSizes[plr] and plr.Character then
                        for part, origSize in pairs(Cache.HitboxSizes[plr]) do
                            if part and part.Parent then 
                                part.Size = origSize 
                            end
                        end
                    end
                    Cache.HitboxSizes[plr] = nil
                end
            end
        end
        
        ApplyWorldChanges()
    end)
end

local HeartbeatConnection = RunService.Heartbeat:Connect(function() 
    SafeCall(CheckFalls) 
end)

local RenderConnection = RunService.RenderStepped:Connect(MainLoop)

game:BindToClose(function()
    StopTextureRemoval()
    ApplyBrightnessBoost()
    StopWallClimb()
    StopSpinBot()
    
    for player, _ in pairs(Cache.ESPObjects) do 
        ClearESP(player) 
    end
    Cache.ESPObjects = {}
    
    if RenderConnection then 
        RenderConnection:Disconnect() 
        RenderConnection = nil 
    end
    if HeartbeatConnection then 
        HeartbeatConnection:Disconnect() 
        HeartbeatConnection = nil 
    end
end)
