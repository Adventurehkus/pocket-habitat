--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local SeasonConstants =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SeasonConstants"))
local SeasonalManager = require(script.Parent:WaitForChild("SeasonalManager"))
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local RemoteEvents = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteEvents"))
local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
local HabitatManager = require(script.Parent:WaitForChild("HabitatManager"))
local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder"))
local CreatureManager = require(script.Parent:WaitForChild("CreatureManager"))
local SeasonalEventRules =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SeasonalEventRules"))

local SeasonalEventManager = {}

-- Active event tracking
local activeEvents: { [string]: { event: any, startTime: number, endTime: number } } = {}
local notifiedEvents: { [string]: { [number]: boolean } } = {}
local eventCheckInterval = 30 -- Check for event changes every 30 seconds

-- Special event creatures (spawned during events)
local eventCreatures: { [number]: { [string]: Model } } = {}

-- Initialize the seasonal event manager
function SeasonalEventManager.init()
    print("[SeasonalEventManager] Initializing seasonal event framework")

    -- Start periodic event check
    local eventCheckTask = task.spawn(function()
        while true do
            task.wait(eventCheckInterval)
            SeasonalEventManager.checkEventStatus()
        end
    end)
    _ = eventCheckTask -- Suppress unused variable warning

    -- Initial check
    SeasonalEventManager.checkEventStatus()

    -- Register remote for claiming event rewards
    RemoteEvents.ClaimEventReward.OnServerInvoke = function(
        player: Player,
        eventId: string,
        rewardType: string
    )
        return SeasonalEventManager.handleClaimEventReward(player, eventId, rewardType)
    end

    -- Register remote for getting active events
    RemoteEvents.GetActiveEvents.OnServerInvoke = function(player: Player)
        return SeasonalEventManager.getActiveEventsForPlayer(player)
    end
end

-- Check for event status changes (start/end)
function SeasonalEventManager.checkEventStatus()
    local serverTimeMinutes = SeasonalManager.getServerTimeMinutes()
    local activeEventList = SeasonConstants.getActiveEvents(serverTimeMinutes)
    local currentActiveIds = {}

    -- Track which events are currently active
    for _, event in ipairs(activeEventList) do
        currentActiveIds[event.id] = true

        -- New event started
        if not activeEvents[event.id] then
            activeEvents[event.id] = {
                event = event,
                startTime = serverTimeMinutes,
                endTime = event.endDate,
            }
            SeasonalEventManager.onEventStart(event)
        end
    end

    -- Check for ended events
    for eventId, eventData in pairs(activeEvents) do
        if not currentActiveIds[eventId] then
            SeasonalEventManager.onEventEnd(eventData.event)
            activeEvents[eventId] = nil
            notifiedEvents[eventId] = nil
        end
    end
end

-- Handle event start
function SeasonalEventManager.onEventStart(event: any)
    print(string.format("[SeasonalEventManager] Event started: %s (%s)", event.name, event.id))

    -- Notify and apply the event to all online players
    for _, player in ipairs(Players:GetPlayers()) do
        SeasonalEventManager.notifyPlayerEventStart(player, event)
        SeasonalEventManager.applyEventToPlayer(player, event)
    end
end

-- Handle event end
function SeasonalEventManager.onEventEnd(event: any)
    print(string.format("[SeasonalEventManager] Event ended: %s (%s)", event.name, event.id))

    -- Notify all online players
    for _, player in ipairs(Players:GetPlayers()) do
        SeasonalEventManager.notifyPlayerEventEnd(player, event)
    end

    -- Clean up event creatures and decorations
    for _, player in ipairs(Players:GetPlayers()) do
        SeasonalEventManager.cleanupEventForPlayer(player, event)
    end
end

-- Notify player of event start
function SeasonalEventManager.notifyPlayerEventStart(player: Player, event: any)
    local notifiedPlayers = notifiedEvents[event.id]
    if not notifiedPlayers then
        notifiedPlayers = {}
        notifiedEvents[event.id] = notifiedPlayers
    end
    if notifiedPlayers[player.UserId] then
        return
    end

    RemoteEvents.Notification:FireClient(
        player,
        string.format("🎉 Seasonal Event Started: %s! %s", event.name, event.description)
    )

    -- Send event data to client for UI
    RemoteEvents.EventStarted:FireClient(player, {
        id = event.id,
        name = event.name,
        description = event.description,
        endTime = event.endDate,
        decorations = event.decorations,
        questRewards = event.questRewards,
        creatureBonuses = event.creatureBonuses,
    })

    notifiedPlayers[player.UserId] = true
end

-- Notify player of event end
function SeasonalEventManager.notifyPlayerEventEnd(player: Player, event: any)
    RemoteEvents.Notification:FireClient(
        player,
        string.format("🎊 Seasonal Event Ended: %s. Thanks for participating!", event.name)
    )

    RemoteEvents.EventEnded:FireClient(player, event.id)
end

-- Apply event effects to a player's habitat
function SeasonalEventManager.applyEventToPlayer(player: Player, event: any)
    local habitat = HabitatManager.getHabitat(player)
    if not habitat then
        return
    end

    local data = DataStoreManager.getSession(player)
    if not data then
        return
    end

    -- Add event-specific decorations
    if event.decorations then
        for decorationType, _ in pairs(event.decorations) do
            SeasonalEventManager.addEventDecoration(habitat, decorationType, event.id)
        end
    end

    -- Spawn special event creature if defined
    if event.specialCreature then
        SeasonalEventManager.spawnEventCreature(player, habitat, event.specialCreature, event.id)
    end

    -- Track event participation
    data.eventParticipation = data.eventParticipation or {}
    local participation = data.eventParticipation[event.id]
    if not participation then
        data.eventParticipation[event.id] = {
            joinedAt = SeasonalManager.getServerTimeMinutes(),
            activationId = event.startDate,
            questCompleted = false,
            rewardsClaimed = {},
        }
    elseif participation.activationId == nil then
        participation.activationId = event.startDate
        participation.questCompleted = false
    elseif participation.activationId ~= event.startDate then
        participation.activationId = event.startDate
        participation.questCompleted = false
        participation.rewardsClaimed = {}
    end

    RemoteEvents.SyncData:FireClient(player, data)
end

function SeasonalEventManager.recordQuestCompletion(player: Player)
    local data = DataStoreManager.getSession(player)
    if not data or type(data.eventParticipation) ~= "table" then
        return
    end

    for _, event in ipairs(SeasonConstants.getActiveEvents(SeasonalManager.getServerTimeMinutes())) do
        local participation = data.eventParticipation[event.id]
        if participation and participation.activationId == event.startDate then
            participation.questCompleted = true
        end
    end
end

function SeasonalEventManager.applyActiveEventsToPlayer(player: Player)
    for _, eventData in pairs(activeEvents) do
        SeasonalEventManager.notifyPlayerEventStart(player, eventData.event)
        SeasonalEventManager.applyEventToPlayer(player, eventData.event)
    end
end

-- Clean up event effects for a player
function SeasonalEventManager.cleanupEventForPlayer(player: Player, event: any)
    local habitat = HabitatManager.getHabitat(player)
    if not habitat then
        return
    end

    -- Remove event decorations
    local decorFolder = habitat:FindFirstChild("SeasonalDecorations")
    if decorFolder then
        for _, child in ipairs(decorFolder:GetDescendants()) do
            if child:IsA("Folder") and child.Name:find(event.id) then
                child:Destroy()
            end
        end
    end

    -- Remove event creature
    if eventCreatures[player.UserId] and eventCreatures[player.UserId][event.id] then
        local model = eventCreatures[player.UserId][event.id]
        if model and model.Parent then
            model:Destroy()
        end
        eventCreatures[player.UserId][event.id] = nil
    end
end

-- Add event-specific decoration to habitat
function SeasonalEventManager.addEventDecoration(
    habitat: Folder,
    decorationType: string,
    eventId: string
)
    local folder = habitat:FindFirstChild("SeasonalDecorations")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "SeasonalDecorations"
        folder.Parent = habitat
    end

    -- Create a unique folder for this event's decorations
    local eventFolder = folder:FindFirstChild("Event_" .. eventId)
    if not eventFolder then
        eventFolder = Instance.new("Folder")
        eventFolder.Name = "Event_" .. eventId
        eventFolder.Parent = folder
    end

    if eventFolder:FindFirstChild("EventDecor_" .. decorationType) then
        return
    end

    -- Generate position
    local position = WorldBuilder.generateSeasonalDecorPosition(habitat, decorationType)
    if not position then
        return
    end

    local decorInstance = Instance.new("Folder")
    decorInstance.Name = "EventDecor_" .. decorationType
    decorInstance.Parent = eventFolder

    local part = Instance.new("Part")
    part.Name = "Event_" .. decorationType
    part.Size = Vector3.new(3, 0.2, 3)
    local baseOffset = habitat:GetAttribute("BaseOffset") or Vector3.zero
    part.Position = position + Vector3.new(0, 0.4, 0) + baseOffset
    part.Anchored = true
    part.BrickColor = BrickColor.new("Bright blue")
    part.Material = Enum.Material.SmoothPlastic
    part.Parent = decorInstance

    -- Add event-specific visual effect
    if decorationType == "extra_flower" then
        part.BrickColor = BrickColor.new("Bright pink")
        part.Material = Enum.Material.Neon
        -- Add particles
        local sparkle = Instance.new("ParticleEmitter")
        sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 180, 255))
        sparkle.Size = NumberSequence.new(0.5)
        sparkle.Transparency = NumberSequence.new(0.3, 0.9)
        sparkle.Lifetime = NumberRange.new(0.5, 1.5)
        sparkle.Rate = 15
        sparkle.Speed = NumberRange.new(0.5, 1.5)
        sparkle.SpreadAngle = Vector2.new(180, 180)
        sparkle.Parent = part
    elseif decorationType == "midnight_sun" then
        part.BrickColor = BrickColor.new("Bright yellow")
        part.Material = Enum.Material.Neon
        part.Shape = Enum.PartType.Ball
        part.Size = Vector3.new(4, 4, 4)
        part.Position = part.Position + Vector3.new(0, 2, 0)
        -- Add light
        local light = Instance.new("PointLight")
        light.Color = Color3.fromRGB(255, 255, 150)
        light.Range = 30
        light.Brightness = 3
        light.Parent = part
    elseif decorationType == "snowman" then
        part.BrickColor = BrickColor.new("Bright white")
        part.Material = Enum.Material.Snow
        -- Add snowman parts
        local head = Instance.new("Part")
        head.Name = "Head"
        head.Size = Vector3.new(2, 2, 2)
        head.Position = part.Position + Vector3.new(0, 2.5, 0)
        head.Anchored = true
        head.BrickColor = BrickColor.new("Bright white")
        head.Material = Enum.Material.Snow
        head.Shape = Enum.PartType.Ball
        head.Parent = decorInstance

        local nose = Instance.new("Part")
        nose.Name = "Nose"
        nose.Size = Vector3.new(0.3, 0.8, 0.3)
        nose.Position = head.Position + Vector3.new(0, 0, 1.2)
        nose.Anchored = true
        nose.BrickColor = BrickColor.new("Bright orange")
        nose.Material = Enum.Material.Neon
        nose.Shape = Enum.PartType.Cylinder
        nose.Orientation = Vector3.new(90, 0, 0)
        nose.Parent = decorInstance
    elseif decorationType == "cocoa_stand" then
        part.BrickColor = BrickColor.new("Brown")
        part.Material = Enum.Material.Wood
        -- Add sign
        local sign = Instance.new("Part")
        sign.Name = "Sign"
        sign.Size = Vector3.new(3, 1, 0.2)
        sign.Position = part.Position + Vector3.new(0, 2.5, 1.5)
        sign.Anchored = true
        sign.BrickColor = BrickColor.new("Bright red")
        sign.Material = Enum.Material.Neon
        sign.Parent = decorInstance
    end

    -- Add ProximityPrompt
    local prompt = WorldBuilder.addSeasonalDecorPrompt(decorationType)
    prompt.Parent = part
    prompt:SetAttribute("EventId", eventId)
end

-- Spawn special event creature
function SeasonalEventManager.spawnEventCreature(
    player: Player,
    habitat: Folder,
    creatureId: string,
    eventId: string
)
    if not Constants.CREATURES[creatureId] then
        warn("[SeasonalEventManager] Special creature not found: " .. creatureId)
        return
    end

    if not eventCreatures[player.UserId] then
        eventCreatures[player.UserId] = {}
    end

    -- Check if already spawned
    if eventCreatures[player.UserId][eventId] then
        return
    end

    local baseOffset = habitat:GetAttribute("BaseOffset") or Vector3.new(0, 0, 0)
    local spawnPos = baseOffset + Vector3.new(math.random(-10, 10), 3, math.random(-10, 10))

    -- Use CreatureManager's createCreatureModel but mark as event creature
    local model = SeasonalEventManager.createEventCreatureModel(
        creatureId,
        spawnPos,
        habitat,
        player.UserId,
        eventId
    )

    if model then
        eventCreatures[player.UserId][eventId] = model
        model:SetAttribute("EventId", eventId)
        model:SetAttribute("IsEventCreature", true)

        RemoteEvents.Notification:FireClient(
            player,
            string.format(
                "✨ A special event creature has appeared: %s!",
                Constants.CREATURES[creatureId].name
            )
        )
        RemoteEvents.EventCreatureSpawned:FireClient(player, creatureId, eventId)
    end
end

-- Create event creature model (similar to CreatureManager.createCreatureModel but with event tagging)
function SeasonalEventManager.createEventCreatureModel(
    creatureId: string,
    position: Vector3,
    habitat: Folder,
    ownerUserId: number,
    eventId: string
): Model?
    local def = Constants.CREATURES[creatureId]
    if not def then
        return nil
    end

    local model = Instance.new("Model")
    model.Name = "Event_" .. creatureId .. "_" .. eventId .. "_" .. tostring(ownerUserId)
    model:SetAttribute("CreatureId", creatureId)
    model:SetAttribute("OwnerUserId", ownerUserId)
    model:SetAttribute("Behavior", def.behavior.mode)
    model:SetAttribute("Mood", 50) -- Event creatures start happy
    model:SetAttribute("IsEventCreature", true)
    model:SetAttribute("EventId", eventId)

    local root = Instance.new("Part")
    root.Name = "HumanoidRootPart"
    root.Size = Vector3.new(2, 2, 2)
    root.Position = position
    root.Anchored = false
    root.CanCollide = false
    root.Massless = false
    root.Transparency = 1
    root.Parent = model
    model.PrimaryPart = root

    -- Create visual body (reuse logic from CreatureManager but with event sparkle)
    local body = Instance.new("Part")
    body.Name = "Body"
    body.Anchored = false
    body.CanCollide = false
    body.Massless = true
    body.Parent = model

    local humanoid = Instance.new("Humanoid")
    humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    humanoid.Health = 100
    humanoid.MaxHealth = 100

    -- Set base speed and jump values, store for seasonal effects
    local baseSpeed = 6
    local baseJumpPower = 15
    if creatureId == "bunny" then
        baseSpeed = 8
        baseJumpPower = 25
    end

    humanoid.WalkSpeed = baseSpeed
    humanoid.JumpPower = baseJumpPower
    model:SetAttribute("BaseWalkSpeed", baseSpeed)
    model:SetAttribute("BaseJumpPower", baseJumpPower)
    model:SetAttribute("BaseMood", 50)
    humanoid.Parent = model

    -- Apply event visual flair
    if creatureId == "bunny" then
        body.Size = Vector3.new(2, 1.5, 2)
        body.Position = position
        body.BrickColor = BrickColor.new("Bright pink") -- Event color
        body.Material = Enum.Material.Neon
        body.Shape = Enum.PartType.Ball

        -- Event sparkle
        local sparkle = Instance.new("ParticleEmitter")
        sparkle.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 150, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
        })
        sparkle.Size = NumberSequence.new(0.6, 1.2)
        sparkle.Transparency = NumberSequence.new(0.2, 0.8)
        sparkle.Lifetime = NumberRange.new(0.5, 1)
        sparkle.Rate = 25
        sparkle.Speed = NumberRange.new(1, 3)
        sparkle.SpreadAngle = Vector2.new(180, 180)
        sparkle.Parent = body

        -- Ears
        for i = -1, 1, 2 do
            local ear = Instance.new("Part")
            ear.Name = "Ear" .. (i == -1 and "L" or "R")
            ear.Size = Vector3.new(0.4, 1.2, 0.4)
            ear.Position = position + Vector3.new(i * 0.7, 1.8, 0)
            ear.Anchored = false
            ear.CanCollide = false
            ear.Massless = true
            ear.BrickColor = BrickColor.new("Bright pink")
            ear.Material = Enum.Material.Neon
            ear.Parent = model
            local weld = Instance.new("WeldConstraint")
            weld.Part0 = body
            weld.Part1 = ear
            weld.Parent = ear
        end
    elseif creatureId == "sprite" then
        body.Size = Vector3.new(1.8, 1.8, 1.8)
        body.Position = position
        body.BrickColor = BrickColor.new("Bright cyan") -- Event color
        body.Material = Enum.Material.Neon
        body.Shape = Enum.PartType.Ball

        -- Event light halo
        local haloLight = Instance.new("PointLight")
        haloLight.Color = Color3.fromRGB(0, 255, 255)
        haloLight.Range = 5
        haloLight.Brightness = 2
        haloLight.Parent = body

        -- Floating dust particles
        local dust = Instance.new("ParticleEmitter")
        dust.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 255, 255)),
        })
        dust.Size = NumberSequence.new(0.3, 0.8)
        dust.Transparency = NumberSequence.new(0.3, 0.8)
        dust.Lifetime = NumberRange.new(1, 2)
        dust.Rate = 10
        dust.Speed = NumberRange.new(0.5, 1.5)
        dust.SpreadAngle = Vector2.new(180, 180)
        dust.Parent = body

        -- Floating transformation
        local floatOffset = Instance.new("IntValue")
        floatOffset.Name = "EventFloatAnim"
        floatOffset.Value = 0
        floatOffset.Parent = model
    elseif creatureId == "leafling" then
        body.Size = Vector3.new(1.6, 2.2, 1.6)
        body.Position = position
        body.BrickColor = BrickColor.new("Bright green") -- Event color
        body.Material = Enum.Material.Neon
        body.Shape = Enum.PartType.Ball

        -- Glowing moss dots
        local moss = Instance.new("ParticleEmitter")
        moss.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(128, 255, 128)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
        })
        moss.Size = NumberSequence.new(0.4, 0.9)
        moss.Transparency = NumberSequence.new(0.2, 0.8)
        moss.Lifetime = NumberRange.new(0.8, 1.5)
        moss.Rate = 12
        moss.Speed = NumberRange.new(0.3, 1)
        moss.SpreadAngle = Vector2.new(180, 180)
        moss.Parent = body

        -- Leaf crown
        for i = 1, 5 do
            local leaf = Instance.new("Part")
            leaf.Name = "EventLeaf_" .. i
            leaf.Size = Vector3.new(0.3, 0.8, 0.3)
            local angle = (i - 1) * (360 / 5)
            leaf.Position = position
                + Vector3.new(math.sin(math.rad(angle)) * 1.1, 1.4, math.cos(math.rad(angle)) * 1.1)
            leaf.Anchored = false
            leaf.CanCollide = false
            leaf.Massless = true
            leaf.BrickColor = BrickColor.new("Lime green")
            leaf.Material = Enum.Material.Neon
            leaf.Orientation = Vector3.new(0, angle, 0)
            leaf.Parent = model
            local weld = Instance.new("WeldConstraint")
            weld.Part0 = body
            weld.Part1 = leaf
            weld.Parent = leaf
        end
    elseif creatureId == "tortoise" then
        body.Size = Vector3.new(2.2, 2.4, 2.2)
        body.Position = position
        body.BrickColor = BrickColor.new("Bright purple") -- Event color
        body.Material = Enum.Material.Neon
        body.Shape = Enum.PartType.Ball

        -- Crystal burst effect
        local crystalSpark = Instance.new("ParticleEmitter")
        crystalSpark.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(200, 150, 255)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 200, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
        })
        crystalSpark.Size = NumberSequence.new(0.4, 0.9)
        crystalSpark.Transparency = NumberSequence.new(0.2, 0.9)
        crystalSpark.Lifetime = NumberRange.new(0.6, 1.2)
        crystalSpark.Rate = 15
        crystalSpark.Speed = NumberRange.new(0.5, 2)
        crystalSpark.SpreadAngle = Vector2.new(180, 180)
        crystalSpark.Parent = body

        -- Crystal shell ring
        local shellRing = Instance.new("Part")
        shellRing.Name = "EventShellRing"
        shellRing.Size = Vector3.new(4, 0.15, 4)
        shellRing.Position = Vector3.new(position.X, position.Y + 1.2, position.Z)
        shellRing.Anchored = false
        shellRing.CanCollide = false
        shellRing.Massless = true
        shellRing.BrickColor = BrickColor.new("Bright purple")
        shellRing.Material = Enum.Material.Neon
        shellRing.Shape = Enum.PartType.Cylinder
        shellRing.Orientation = Vector3.new(90, 0, 0)
        shellRing.Parent = model
        local shellWeld = Instance.new("WeldConstraint")
        shellWeld.Part0 = body
        shellWeld.Part1 = shellRing
        shellWeld.Parent = shellRing
    elseif creatureId == "finch" then
        body.Size = Vector3.new(1.6, 1.6, 1.6)
        body.Position = position
        body.BrickColor = BrickColor.new("Bright yellow") -- Event color
        body.Material = Enum.Material.Neon
        body.Shape = Enum.PartType.Ball

        -- Spectral feather trail
        local featherTrail = Instance.new("ParticleEmitter")
        featherTrail.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 150)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 200, 100)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 128, 50)),
        })
        featherTrail.Size = NumberSequence.new(0.3, 0.8)
        featherTrail.Transparency = NumberSequence.new(0.1, 0.9)
        featherTrail.Lifetime = NumberRange.new(0.5, 1)
        featherTrail.Rate = 20
        featherTrail.Speed = NumberRange.new(1, 2.5)
        featherTrail.SpreadAngle = Vector2.new(180, 180)
        featherTrail.Parent = body

        -- Light wings
        local wingLeft = Instance.new("Part")
        wingLeft.Name = "EventWingL"
        wingLeft.Size = Vector3.new(2.5, 0.1, 0.8)
        wingLeft.Position = position + Vector3.new(-0.8, 0, 0.3)
        wingLeft.Anchored = false
        wingLeft.CanCollide = false
        wingLeft.Massless = true
        wingLeft.BrickColor = BrickColor.new("Bright yellow")
        wingLeft.Material = Enum.Material.Neon
        wingLeft.Orientation = Vector3.new(0, 30, 0)
        wingLeft.Parent = model
        local wingLWeld = Instance.new("WeldConstraint")
        wingLWeld.Part0 = body
        wingLWeld.Part1 = wingLeft
        wingLWeld.Parent = wingLeft

        local wingRight = Instance.new("Part")
        wingRight.Name = "EventWingR"
        wingRight.Size = Vector3.new(2.5, 0.1, 0.8)
        wingRight.Position = position + Vector3.new(0.8, 0, 0.3)
        wingRight.Anchored = false
        wingRight.CanCollide = false
        wingRight.Massless = true
        wingRight.BrickColor = BrickColor.new("Bright yellow")
        wingRight.Material = Enum.Material.Neon
        wingRight.Orientation = Vector3.new(0, -30, 0)
        wingRight.Parent = model
        local wingRWeld = Instance.new("WeldConstraint")
        wingRWeld.Part0 = body
        wingRWeld.Part1 = wingRight
        wingRWeld.Parent = wingRight
    end

    -- Add ProximityPrompt for interaction
    local prompt = Instance.new("ProximityPrompt")
    prompt.ActionText = "Interact"
    prompt.ObjectText = def.name .. " (Event)"
    prompt.HoldDuration = 0.5
    prompt.Parent = body
    prompt:SetAttribute("EventCreature", true)
    prompt:SetAttribute("EventId", eventId)

    -- Weld body to root
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = root
    weld.Part1 = body
    weld.Parent = root

    -- Parent to habitat's Creatures folder
    local creaturesFolder = habitat:FindFirstChild("Creatures")
    if not creaturesFolder then
        creaturesFolder = Instance.new("Folder")
        creaturesFolder.Name = "Creatures"
        creaturesFolder.Parent = habitat
    end
    model.Parent = creaturesFolder

    -- Start idle behavior (reuse from CreatureManager)
    task.spawn(function()
        SeasonalEventManager.eventCreatureIdleBehavior(
            model,
            humanoid,
            root,
            creatureId,
            habitat,
            eventId
        )
    end)

    return model
end

-- Idle behavior for event creatures
function SeasonalEventManager.eventCreatureIdleBehavior(
    model: Model,
    humanoid: Humanoid,
    root: BasePart,
    creatureId: string,
    habitat: Folder,
    eventId: string
)
    local behavior = Constants.CREATURES[creatureId].behavior
    local lastMoveTime = 0
    local appliedSeasonKey: string? = nil
    local appliedMoodBonus = 0
    local baseMood = model:GetAttribute("Mood") or 0
    local minBound, maxBound = CreatureManager.getHabitatBounds(habitat)
    local moveInterval = behavior.moveInterval

    while model.Parent and humanoid.Health > 0 do
        task.wait(1)

        if
            not model:IsDescendantOf(workspace)
            or not humanoid:IsDescendantOf(model)
            or not root:IsDescendantOf(model)
        then
            break
        end

        -- Check if event is still active
        if not activeEvents[eventId] then
            -- Event ended, remove creature
            model:Destroy()
            break
        end

        -- Apply seasonal effects whenever the current season changes
        local currentSeasonKey = SeasonalManager.getCurrentSeason()
        if currentSeasonKey ~= appliedSeasonKey then
            appliedSeasonKey = currentSeasonKey
            local seasonalEffects = SeasonalManager.getCreatureSeasonalEffects(habitat)

            -- Apply seasonal mood bonus from the creature's base mood
            baseMood = baseMood - appliedMoodBonus
            appliedMoodBonus = seasonalEffects.moodBonus
            model:SetAttribute("Mood", math.clamp(baseMood + appliedMoodBonus, -100, 100))

            -- Retrieve base stats stored in attributes
            local baseSpeed = model:GetAttribute("BaseWalkSpeed")
            local baseJumpPower = model:GetAttribute("BaseJumpPower")

            if baseSpeed and baseJumpPower then
                humanoid.WalkSpeed = math.clamp(baseSpeed * seasonalEffects.speedMultiplier, 0, 30)
                humanoid.JumpPower = baseJumpPower * seasonalEffects.jumpMultiplier
            end
        end

        local now = os.time()

        if behavior.jumpInterval and now - lastMoveTime >= behavior.jumpInterval then
            lastMoveTime = now
            humanoid.Jump = true
        end

        if now - lastMoveTime >= moveInterval then
            lastMoveTime = now

            local currentPos = root.Position
            local targetPos = currentPos
                + Vector3.new(
                    math.random(-behavior.wanderRadius, behavior.wanderRadius),
                    0,
                    math.random(-behavior.wanderRadius, behavior.wanderRadius)
                )
            local baseOffset = habitat:GetAttribute("BaseOffset") or Vector3.new(0, 0, 0)
            if behavior.hoverHeight then
                targetPos = Vector3.new(
                    targetPos.X,
                    baseOffset.Y + behavior.hoverHeight + math.random(-1, 1),
                    targetPos.Z
                )
            end

            targetPos = Vector3.new(
                math.clamp(targetPos.X, minBound.X, maxBound.X),
                math.clamp(targetPos.Y, minBound.Y, maxBound.Y),
                math.clamp(targetPos.Z, minBound.Z, maxBound.Z)
            )

            humanoid:MoveTo(targetPos)
        end
    end
end

-- Handle claiming event rewards
function SeasonalEventManager.handleClaimEventReward(
    player: Player,
    eventId: string,
    rewardType: string
): (boolean, string)
    if
        typeof(eventId) ~= "string"
        or #eventId > 64
        or typeof(rewardType) ~= "string"
        or #rewardType > 32
    then
        return false, "Invalid argument"
    end

    if not activeEvents[eventId] then
        SeasonalEventManager.checkEventStatus()
    end

    local event
    local serverTimeMinutes = SeasonalManager.getServerTimeMinutes()
    for _, activeEvent in ipairs(SeasonConstants.getActiveEvents(serverTimeMinutes)) do
        if activeEvent.id == eventId then
            event = activeEvent
            break
        end
    end
    if not event then
        return false, "Event is not active"
    end

    local data = DataStoreManager.getSession(player)
    if not data then
        return false, "No session"
    end

    -- Initialize event participation tracking
    data.eventParticipation = data.eventParticipation or {}
    local participation = data.eventParticipation[eventId]
    if not participation then
        return false, "Did not participate in this event"
    end
    if participation.activationId == nil then
        participation.activationId = event.startDate
        participation.questCompleted = false
    elseif participation.activationId ~= event.startDate then
        return false, "Event participation is invalid"
    end

    -- Check if reward already claimed
    if
        rewardType == "quest_bonus"
        and not SeasonalEventRules.canClaimQuestBonus(participation, event.startDate)
    then
        if participation.rewardsClaimed.quest_bonus then
            return false, "Reward already claimed"
        end
        return false, "Complete a quest during this event first"
    elseif rewardType ~= "quest_bonus" and participation.rewardsClaimed[rewardType] then
        return false, "Reward already claimed"
    end

    if rewardType == "quest_bonus" then
        -- Event quest Bells are claimed once; quest multipliers are applied automatically.
        local bonusBells = event.questRewards and event.questRewards.extraBells or 0
        if bonusBells > 0 then
            data.bells += bonusBells
            participation.rewardsClaimed.quest_bonus = true
            RemoteEvents.SyncData:FireClient(player, data)
            RemoteEvents.Notification:FireClient(
                player,
                "Claimed event quest bonus: +" .. bonusBells .. " Bells!"
            )
            return true, "Success"
        end
        return false, "No quest bonus available"
    elseif rewardType == "creature_bonus" then
        if SeasonalEventRules.hasDiscoveredEventCreature(event, data.creaturesDiscovered) then
            local bonusBells = 100 -- Base bonus
            data.bells += bonusBells
            participation.rewardsClaimed.creature_bonus = true
            RemoteEvents.SyncData:FireClient(player, data)
            RemoteEvents.Notification:FireClient(
                player,
                "Claimed event creature bonus: +" .. bonusBells .. " Bells!"
            )
            return true, "Success"
        end
        return false, "Event creature not discovered"
    elseif rewardType == "participation" then
        -- Participation reward for being online during event
        local participationBells = 50
        data.bells += participationBells
        participation.rewardsClaimed.participation = true
        RemoteEvents.SyncData:FireClient(player, data)
        RemoteEvents.Notification:FireClient(
            player,
            "Event participation reward: +" .. participationBells .. " Bells!"
        )
        return true, "Success"
    end

    return false, "Invalid reward type"
end

-- Get active events for a player (for UI)
function SeasonalEventManager.getActiveEventsForPlayer(player: Player): { [string]: any }
    local serverTimeMinutes = SeasonalManager.getServerTimeMinutes()
    local activeEventList = SeasonConstants.getActiveEvents(serverTimeMinutes)
    local data = DataStoreManager.getSession(player)
    if not data then
        return {}
    end

    local result = {}
    for _, event in ipairs(activeEventList) do
        local participation = data.eventParticipation and data.eventParticipation[event.id]
        local participated = participation and participation.activationId == event.startDate
            or false

        result[event.id] = {
            id = event.id,
            name = event.name,
            description = event.description,
            endTime = event.endDate,
            decorations = event.decorations,
            questRewards = event.questRewards,
            creatureBonuses = event.creatureBonuses,
            specialCreature = event.specialCreature,
            participated = participated,
            rewardsClaimed = if participated then participation.rewardsClaimed else {},
            questCompleted = participated and participation.questCompleted == true or false,
            creatureBonusAvailable = participated
                    and SeasonalEventRules.hasDiscoveredEventCreature(
                        event,
                        data.creaturesDiscovered
                    )
                or false,
        }
    end

    return result
end

-- Apply seasonal event bonuses to quest rewards
function SeasonalEventManager.applyQuestEventBonus(_player: Player, baseBells: number): number
    local serverTimeMinutes = SeasonalManager.getServerTimeMinutes()
    local combinedConfig = SeasonConstants.getCombinedConfig(serverTimeMinutes)

    local multiplier = combinedConfig.questRewards.multiplier or 1
    local seasonConfig = SeasonalManager.getCurrentSeasonConfig(_player)
    local extraBells = seasonConfig.questRewards.extraBells or 0

    return math.floor(baseBells * multiplier) + extraBells
end

-- Apply seasonal event bonus to creature discovery
function SeasonalEventManager.applyCreatureEventBonus(
    _player: Player,
    creatureId: string,
    baseBells: number
): number
    local serverTimeMinutes = SeasonalManager.getServerTimeMinutes()
    local bonusMultiplier =
        SeasonConstants.getCreatureBonusMultiplier(creatureId, serverTimeMinutes)

    return math.floor(baseBells * bonusMultiplier)
end

-- Check if a creature is an event creature
function SeasonalEventManager.isEventCreature(creatureId: string): boolean
    local serverTimeMinutes = SeasonalManager.getServerTimeMinutes()
    local activeEventList = SeasonConstants.getActiveEvents(serverTimeMinutes)

    for _, event in ipairs(activeEventList) do
        if event.specialCreature == creatureId then
            return true
        end
        if event.creatureBonuses and event.creatureBonuses[creatureId] then
            return true
        end
    end

    return false
end

-- Get event creature bonus multiplier
function SeasonalEventManager.getEventCreatureBonus(creatureId: string): number
    local serverTimeMinutes = SeasonalManager.getServerTimeMinutes()
    return SeasonConstants.getCreatureBonusMultiplier(creatureId, serverTimeMinutes)
end

-- Cleanup on player leaving
function SeasonalEventManager.cleanupPlayer(player: Player)
    for _, notifiedPlayers in pairs(notifiedEvents) do
        notifiedPlayers[player.UserId] = nil
    end

    if eventCreatures[player.UserId] then
        for _, model in pairs(eventCreatures[player.UserId]) do
            if model and model.Parent then
                model:Destroy()
            end
        end
        eventCreatures[player.UserId] = nil
    end
end

return SeasonalEventManager
