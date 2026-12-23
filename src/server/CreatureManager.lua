--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local RemoteEvents = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteEvents"))
local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
local EconomyManager = require(script.Parent:WaitForChild("EconomyManager"))
local HabitatManager = require(script.Parent:WaitForChild("HabitatManager"))
local SeasonalManager = require(script.Parent:WaitForChild("SeasonalManager"))

local CreatureManager = {}

local function getQuestManager()
    return require(script.Parent:WaitForChild("QuestManager"))
end

-- Helper functions for creature management
local function isFiniteNumber(value: any): boolean
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Play creature interaction sound effects with server-authoritative audio routing
local function playCreatureSound(
    player: Player,
    soundEffect: string,
    volume: number,
    pitch: number
)
    -- Use the player's sound service path for audioclient capability
    local soundService = player:FindFirstChildOfClass("SoundService")
    if not soundService then
        return
    end

    local sound = Instance.new("Sound")
    sound.SoundId = "rbxassetid://" .. soundEffect
    sound.Volume = volume
    sound.Pitch = pitch
    sound.Parent = soundService

    -- Play immediately and destroy after completion
    sound:Play()
    sound.Ended:Connect(function()
        sound:Destroy()
    end)
end

local function getItemName(resouceNodeId: string): string?
    local def = Constants.RESOURCE_NODES[resouceNodeId]
    if def then
        return def.name
    end
    return resouceNodeId
end

-- Helper function to immediately apply seasonal effects to a creature
local function creatureManager_applySeasonalEffects(model: Model, humanoid: Humanoid)
    local seasonalEffects = SeasonalManager.getCreatureSeasonalEffects(model.Parent)

    -- Apply seasonal mood bonus
    local currentMood = model:GetAttribute("BaseMood") or 0
    local appliedMoodBonus = seasonalEffects.moodBonus
    model:SetAttribute("Mood", math.clamp(currentMood + appliedMoodBonus, -100, 100))

    -- Apply seasonal speed multiplier and jump intensity from creature's base stats
    -- Retrieve base stats that were already stored in attributes
    local baseSpeed = model:GetAttribute("BaseWalkSpeed")
    local baseJumpPower = model:GetAttribute("BaseJumpPower")

    if baseSpeed ~= nil and baseJumpPower ~= nil then
        humanoid.WalkSpeed = math.clamp(baseSpeed * seasonalEffects.speedMultiplier, 0, 30)
        humanoid.JumpPower = baseJumpPower * seasonalEffects.jumpMultiplier
    end

    -- Store base mood for future seasonal reapplication
    model:SetAttribute("BaseMood", currentMood)
end

-- Per-player creature registry: [UserId] -> { [creatureId] -> Model }
local playerCreatures: { [number]: { [string]: Model } } = {}

-- Creature interaction cooldown (seconds)
local CREATURE_REQUEST_INTERVAL = 0.5
local lastCreatureRequestAt: { [number]: number } = {}

function CreatureManager.getHabitatBounds(habitat: Folder): (Vector3, Vector3)
    local baseOffset = habitat:GetAttribute("BaseOffset") or Vector3.new(0, 0, 0)
    local min = baseOffset + Vector3.new(-45, 1, -45)
    local max = baseOffset + Vector3.new(45, 50, 45)
    return min, max
end

-- Validate creature definition and behavior structure
local function validateCreature(creatureId: string): boolean
    local def = Constants.CREATURES[creatureId]
    if not def then
        warn("Creature type not found: " .. tostring(creatureId))
        return false
    end

    if type(def.behavior) ~= "table" then
        warn("Creature definition missing or invalid behavior: " .. tostring(creatureId))
        return false
    end

    if type(def.behavior.mode) ~= "string" or def.behavior.mode == "" then
        warn("Creature behavior missing or invalid mode: " .. tostring(creatureId))
        return false
    end

    if def.behavior.wanderRadius == nil then
        warn("Creature missing wanderRadius: " .. tostring(creatureId))
        return false
    end

    if
        type(def.behavior.moveInterval) ~= "number"
        or def.behavior.moveInterval < 0
        or def.behavior.moveInterval ~= def.behavior.moveInterval
    then
        warn("Creature has invalid moveInterval: " .. tostring(creatureId))
        return false
    end

    if def.behavior.jumpInterval ~= nil then
        if
            type(def.behavior.jumpInterval) ~= "number"
            or def.behavior.jumpInterval < 0
            or def.behavior.jumpInterval ~= def.behavior.jumpInterval
        then
            warn("Creature has invalid jumpInterval: " .. tostring(creatureId))
            return false
        end
    end

    if def.behavior.hoverHeight ~= nil then
        if
            type(def.behavior.hoverHeight) ~= "number"
            or def.behavior.hoverHeight < 0
            or def.behavior.hoverHeight ~= def.behavior.hoverHeight
        then
            warn("Creature has invalid hoverHeight: " .. tostring(creatureId))
            return false
        end
    end

    if
        type(def.requiredFlora) ~= "number"
        or def.requiredFlora < 0
        or def.requiredFlora ~= def.requiredFlora
    then
        warn("Creature has invalid requiredFlora: " .. tostring(creatureId))
        return false
    end

    if
        type(def.requiredWater) ~= "number"
        or def.requiredWater < 0
        or def.requiredWater ~= def.requiredWater
    then
        warn("Creature has invalid requiredWater: " .. tostring(creatureId))
        return false
    end

    if
        type(def.bellReward) ~= "number"
        or def.bellReward < 0
        or def.bellReward ~= def.bellReward
    then
        warn("Creature has invalid bellReward: " .. tostring(creatureId))
        return false
    end

    if type(def.name) ~= "string" or def.name == "" then
        warn("Creature has invalid name: " .. tostring(creatureId))
        return false
    end

    return true
end

local function idleBehavior(
    model: Model,
    humanoid: Humanoid,
    root: BasePart,
    creatureId: string,
    habitat: Folder
)
    local behavior = Constants.CREATURES[creatureId].behavior
    local lastMoveTime = 0
    local lastJumpTime = 0
    local minBound, maxBound = CreatureManager.getHabitatBounds(habitat)
    local appliedSeasonKey: string? = nil
    local appliedMoodBonus = 0
    local baseMood = model:GetAttribute("Mood") or 0
    local baseWalkSpeed = humanoid.WalkSpeed
    local baseJumpPower = humanoid.JumpPower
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

        local now = os.time()

        -- Apply seasonal effects whenever the current season changes
        local currentSeasonKey = SeasonalManager.getCurrentSeason()
        if currentSeasonKey ~= appliedSeasonKey then
            appliedSeasonKey = currentSeasonKey
            local seasonalEffects = SeasonalManager.getCreatureSeasonalEffects(habitat)

            -- Apply seasonal mood bonus from the creature's base mood
            local currentMood = model:GetAttribute("Mood") or 0
            baseMood = currentMood - appliedMoodBonus
            appliedMoodBonus = seasonalEffects.moodBonus
            model:SetAttribute("Mood", math.clamp(baseMood + appliedMoodBonus, -100, 100))

            -- Apply seasonal speed multiplier and jump intensity from innate base values
            humanoid.WalkSpeed = math.clamp(baseWalkSpeed * seasonalEffects.speedMultiplier, 0, 30)
            humanoid.JumpPower = baseJumpPower * seasonalEffects.jumpMultiplier

            -- Seasonal activity frequency adjusts movement cadence
            moveInterval = behavior.moveInterval
            if seasonalEffects.activityInterval then
                moveInterval = math.max(0.5, moveInterval + seasonalEffects.activityInterval)
            end
        end

        if behavior.jumpInterval and now - lastJumpTime >= behavior.jumpInterval then
            lastJumpTime = now
            humanoid.Jump = true
        end

        local mood = model:GetAttribute("Mood") or 0

        -- Happy creatures (mood > 50) move faster
        if mood > 50 then
            moveInterval = math.max(0.5, moveInterval * 0.5)
        -- Sad creatures (mood < -50) move slower
        elseif mood < -50 then
            moveInterval = moveInterval * 2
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

            -- Keep within habitat bounds
            targetPos = Vector3.new(
                math.clamp(targetPos.X, minBound.X, maxBound.X),
                math.clamp(targetPos.Y, minBound.Y, maxBound.Y),
                math.clamp(targetPos.Z, minBound.Z, maxBound.Z)
            )

            humanoid:MoveTo(targetPos)
        end
    end
end

local function createCreatureModel(
    creatureId: string,
    position: Vector3,
    habitat: Folder,
    ownerUserId: number
): Model?
    if not validateCreature(creatureId) then
        warn("Cannot create creature: invalid or malformed definition: " .. tostring(creatureId))
        return nil
    end

    local def = Constants.CREATURES[creatureId]
    local model = Instance.new("Model")
    model.Name = creatureId .. "_" .. tostring(ownerUserId)
    model:SetAttribute("CreatureId", creatureId)
    model:SetAttribute("OwnerUserId", ownerUserId)
    model:SetAttribute("Behavior", def.behavior.mode)
    model:SetAttribute("BaseMood", 0)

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

    -- Create visual body based on creature type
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
    humanoid.Parent = model

    -- Set base stats for each creature type
    local baseSpeed, baseJumpPower
    if creatureId == "bunny" then
        baseSpeed = 8
        baseJumpPower = 25
    else
        baseSpeed = 6
        baseJumpPower = 15
    end
    humanoid.WalkSpeed = baseSpeed
    humanoid.JumpPower = baseJumpPower
    model:SetAttribute("BaseWalkSpeed", baseSpeed)
    model:SetAttribute("BaseJumpPower", baseJumpPower)
    model:SetAttribute("BaseMood", 0)

    if creatureId == "bunny" then
        -- Bunny: round body with ears
        body.Size = Vector3.new(2, 1.5, 2)
        body.Position = position
        body.BrickColor = BrickColor.new("Light gray")
        body.Material = Enum.Material.SmoothPlastic
        body.Shape = Enum.PartType.Ball

        -- Ears
        for i = -1, 1, 2 do
            local ear = Instance.new("Part")
            ear.Name = "Ear" .. (i == -1 and "L" or "R")
            ear.Size = Vector3.new(0.4, 1.2, 0.4)
            ear.Position = position + Vector3.new(i * 0.7, 1.8, 0)
            ear.Anchored = false
            ear.CanCollide = false
            ear.Massless = true
            ear.BrickColor = BrickColor.new("Light gray")
            ear.Material = Enum.Material.SmoothPlastic
            ear.Parent = model

            local weld = Instance.new("WeldConstraint")
            weld.Part0 = body
            weld.Part1 = ear
            weld.Parent = ear
        end

        -- Tail
        local tail = Instance.new("Part")
        tail.Name = "Tail"
        tail.Size = Vector3.new(0.6, 0.6, 0.6)
        tail.Position = position + Vector3.new(0, 0.5, -1.3)
        tail.Anchored = false
        tail.CanCollide = false
        tail.Massless = true
        tail.BrickColor = BrickColor.new("White")
        tail.Material = Enum.Material.SmoothPlastic
        tail.Shape = Enum.PartType.Ball
        tail.Parent = model

        local tailWeld = Instance.new("WeldConstraint")
        tailWeld.Part0 = body
        tailWeld.Part1 = tail
        tailWeld.Parent = tail
    elseif creatureId == "sprite" then
        -- Dew Sprite: glowing ethereal form
        body.Size = Vector3.new(1.5, 2.5, 1.5)
        body.Position = position + Vector3.new(0, 1.25, 0)
        body.BrickColor = BrickColor.new("Cyan")
        body.Material = Enum.Material.Neon
        body.Shape = Enum.PartType.Ball
        body.Transparency = 0.3

        -- Glowing particle effect
        local sparkle = Instance.new("ParticleEmitter")
        sparkle.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(100, 255, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 255, 255)),
        })
        sparkle.Size = NumberSequence.new(0.8, 1.5)
        sparkle.Transparency = NumberSequence.new(0.2, 0.8)
        sparkle.Lifetime = NumberRange.new(0.5, 1.5)
        sparkle.Rate = 20
        sparkle.Speed = NumberRange.new(0.5, 2)
        sparkle.SpreadAngle = Vector2.new(180, 180)
        sparkle.Parent = body

        -- Light
        local light = Instance.new("PointLight")
        light.Color = Color3.fromRGB(100, 255, 255)
        light.Range = 10
        light.Brightness = 2
        light.Parent = body

        humanoid.WalkSpeed = 6
        model:SetAttribute("BaseWalkSpeed", 6)
    elseif creatureId == "leafling" then
        -- Leafling: small leafy creature
        body.Size = Vector3.new(1, 1.8, 1)
        body.Position = position + Vector3.new(0, 0.9, 0)
        body.BrickColor = BrickColor.new("Lime green")
        body.Material = Enum.Material.SmoothPlastic
        body.Shape = Enum.PartType.Block

        -- Leaf on head
        local leaf = Instance.new("Part")
        leaf.Name = "Leaf"
        leaf.Size = Vector3.new(1.2, 0.2, 1.2)
        leaf.Position = position + Vector3.new(0, 1.9, 0)
        leaf.Anchored = false
        leaf.CanCollide = false
        leaf.Massless = true
        leaf.BrickColor = BrickColor.new("Forest green")
        leaf.Material = Enum.Material.SmoothPlastic
        leaf.Parent = model
        local leafWeld = Instance.new("WeldConstraint")
        leafWeld.Part0 = body
        leafWeld.Part1 = leaf
        leafWeld.Parent = leaf

        humanoid.WalkSpeed = 5
        humanoid.JumpPower = 12
        model:SetAttribute("BaseWalkSpeed", 5)
        model:SetAttribute("BaseJumpPower", 12)
    elseif creatureId == "tortoise" then
        -- Pebble Tortoise: slow, rocky shell
        body.Size = Vector3.new(2.5, 1.2, 2.5)
        body.Position = position + Vector3.new(0, 0.6, 0)
        body.BrickColor = BrickColor.new("Medium stone grey")
        body.Material = Enum.Material.Slate
        body.Shape = Enum.PartType.Ball

        -- Shell pattern
        local shell = Instance.new("Part")
        shell.Name = "Shell"
        shell.Size = Vector3.new(2.2, 1, 2.2)
        shell.Position = position + Vector3.new(0, 1.1, 0)
        shell.Anchored = false
        shell.CanCollide = false
        shell.Massless = true
        shell.BrickColor = BrickColor.new("Dark stone grey")
        shell.Material = Enum.Material.Slate
        shell.Shape = Enum.PartType.Ball
        shell.Parent = model
        local shellWeld = Instance.new("WeldConstraint")
        shellWeld.Part0 = body
        shellWeld.Part1 = shell
        shellWeld.Parent = shell

        humanoid.WalkSpeed = 3
        humanoid.JumpPower = 8
        model:SetAttribute("BaseWalkSpeed", 3)
        model:SetAttribute("BaseJumpPower", 8)
    elseif creatureId == "finch" then
        -- Cloud Finch: small bird
        body.Size = Vector3.new(1, 0.8, 1)
        body.Position = position + Vector3.new(0, 2, 0)
        body.BrickColor = BrickColor.new("Bright yellow")
        body.Material = Enum.Material.SmoothPlastic
        body.Shape = Enum.PartType.Ball

        -- Wings
        for i = -1, 1, 2 do
            local wing = Instance.new("Part")
            wing.Name = "Wing" .. (i == -1 and "L" or "R")
            wing.Size = Vector3.new(0.8, 0.2, 0.5)
            wing.Position = position + Vector3.new(i * 0.6, 2.1, 0)
            wing.Anchored = false
            wing.CanCollide = false
            wing.Massless = true
            wing.BrickColor = BrickColor.new("Cool yellow")
            wing.Material = Enum.Material.SmoothPlastic
            wing.Parent = model
            local wingWeld = Instance.new("WeldConstraint")
            wingWeld.Part0 = body
            wingWeld.Part1 = wing
            wingWeld.Parent = wing
        end

        humanoid.WalkSpeed = 4
        humanoid.JumpPower = 30
        model:SetAttribute("BaseWalkSpeed", 4)
        model:SetAttribute("BaseJumpPower", 30)
    end

    -- Add ProximityPrompt for interaction
    local prompt = Instance.new("ProximityPrompt")
    prompt.ActionText = "Pet"
    prompt.ObjectText = def.name
    prompt.HoldDuration = 0.5
    prompt.Parent = body

    -- Weld body to root
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = root
    weld.Part1 = body
    weld.Parent = root

    -- Parent to habitat's Creatures folder (create if needed)
    local creaturesFolder = habitat:FindFirstChild("Creatures")
    if not creaturesFolder then
        creaturesFolder = Instance.new("Folder")
        creaturesFolder.Name = "Creatures"
        creaturesFolder.Parent = habitat
    end
    model.Parent = creaturesFolder

    -- Start idle behavior scoped to habitat
    -- Immediately apply seasonal effects to ensure correct performance at spawn
    creatureManager_applySeasonalEffects(model, humanoid)

    -- Start idle behavior scoped to habitat
    task.spawn(function()
        idleBehavior(model, humanoid, root, creatureId, habitat)
    end)

    return model
end

function CreatureManager.checkDiscoveries(player: Player)
    local data = DataStoreManager.getSession(player)
    if not data then
        return
    end

    local habitat = HabitatManager.getHabitat(player)
    if not habitat then
        return
    end

    -- Calculate flora density (planted plots or items) and water
    local floraCount = 0
    local waterTotal = 0
    for _, plot in pairs(data.plots) do
        if plot.seedId ~= nil then
            floraCount += 1
        end
        waterTotal += plot.waterCount
    end

    for creatureId, def in pairs(Constants.CREATURES) do
        local skip = false

        if not data.creaturesDiscovered[creatureId] then
            -- Check for proximity-based discovery notifications
            -- Only show when we've made meaningful progress toward the requirements
            if
                floraCount > 0
                and waterTotal > 0
                and (floraCount < def.requiredFlora or waterTotal < def.requiredWater)
            then
                local plantsNeeded = math.max(0, def.requiredFlora - floraCount)
                local waterNeeded = math.max(0, def.requiredWater - waterTotal)

                -- Build contextual notification with actionable guidance
                local actions = {}
                if plantsNeeded > 0 then
                    table.insert(
                        actions,
                        plantsNeeded == 1 and "Plant one" or ("Plant " .. plantsNeeded)
                    )
                end
                if waterNeeded > 0 then
                    table.insert(
                        actions,
                        waterNeeded == 1 and "Water it" or ("Water " .. waterNeeded .. "x")
                    )
                end

                -- Fire discovery-proximity notification to guide player
                local favoriteFood = def.favoriteFood
                        and string.format("Favorite food: %s ", def.favoriteFood)
                    or ""
                local favoriteToy = def.favoriteToy
                        and string.format("Favorite toy: %s ", def.favoriteToy)
                    or ""
                RemoteEvents.Notification:FireClient(
                    player,
                    "You're close to discovering! The "
                        .. def.name
                        .. " wants: "
                        .. table.concat(actions, " and ")
                        .. favoriteFood
                        .. favoriteToy
                )
            end

            if not skip and floraCount >= def.requiredFlora and waterTotal >= def.requiredWater then
                if not validateCreature(creatureId) then
                    warn(
                        "Skipping creature discovery for malformed definition: "
                            .. tostring(creatureId)
                    )
                    skip = true
                end

                if not skip then
                    data.creaturesDiscovered[creatureId] = true
                    if
                        not getQuestManager().checkAndNotifyProgress(player, "discover", creatureId)
                    then
                        warn(
                            "Failed to record creature quest progress for user "
                                .. tostring(player.UserId)
                        )
                    end

                    -- Apply visual discovery effect for better player feedback
                    CreatureManagerflashVisibleCreature(model, def.name)

                    -- Apply seasonal event bonus to creature discovery reward
                    local baseRewardBells = def.bellReward
                    local combinedConfig = SeasonalManager.getCombinedConfig(player)
                    local bonusMultiplier = combinedConfig.creatureBonuses[creatureId] or 1
                    local finalRewardBells = math.floor(baseRewardBells * bonusMultiplier)
                    EconomyManager.addBells(player, finalRewardBells)

                    -- Spawn creature in the player's habitat
                    local baseOffset = habitat:GetAttribute("BaseOffset") or Vector3.new(0, 0, 0)
                    local spawnPos = baseOffset
                        + Vector3.new(math.random(-10, 10), 3, math.random(-10, 10))
                    local model = createCreatureModel(creatureId, spawnPos, habitat, player.UserId)

                    -- Track this creature for the player
                    if model then
                        if not playerCreatures[player.UserId] then
                            playerCreatures[player.UserId] = {}
                        end
                        playerCreatures[player.UserId][creatureId] = model
                    end

                    RemoteEvents.SyncData:FireClient(player, data)
                    RemoteEvents.CreatureDiscovered:FireClient(player, creatureId)

                    local bonusText = ""
                    if finalRewardBells > baseRewardBells then
                        bonusText = " (+"
                            .. tostring(finalRewardBells - baseRewardBells)
                            .. " seasonal bonus!)"
                    end
                    RemoteEvents.Notification:FireClient(
                        player,
                        "Discovered new creature: " .. def.name .. "!" .. bonusText
                    )
                end
            end
        end
    end
end

function CreatureManager.restoreCreatures(player: Player, habitat: Folder, data: any)
    if not data or not data.creaturesDiscovered then
        return
    end

    if not playerCreatures[player.UserId] then
        playerCreatures[player.UserId] = {}
    end

    local baseOffset = habitat:GetAttribute("BaseOffset") or Vector3.new(0, 0, 0)

    for creatureId, discovered in pairs(data.creaturesDiscovered) do
        if discovered and Constants.CREATURES[creatureId] then
            -- Spawn a creature for each discovered type
            local spawnPos = baseOffset + Vector3.new(math.random(-10, 10), 3, math.random(-10, 10))
            local model = createCreatureModel(creatureId, spawnPos, habitat, player.UserId)
            if model then
                -- Immediately apply seasonal effects to restored creatures
                local humanoid = model:FindFirstChildOfClass("Humanoid")
                if humanoid then
                    creatureManager_applySeasonalEffects(model, humanoid)
                end
                playerCreatures[player.UserId][creatureId] = model
            end
        end
    end
end

function CreatureManager.cleanupPlayer(player: Player)
    local creatures = playerCreatures[player.UserId]
    if creatures then
        for _, model in pairs(creatures) do
            if model and model.Parent then
                model:Destroy()
            end
        end
        playerCreatures[player.UserId] = nil
    end
end

-- Create feeding effect visualization
local function createFeedingEffect(target: BasePart)
    local effect = Instance.new("ParticleEmitter")
    effect.Color = ColorSequence.new(Color3.new(0.5, 1, 0.5))
    effect.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.2),
        NumberSequenceKeypoint.new(0.5, 0.8),
        NumberSequenceKeypoint.new(1, 0),
    })
    effect.Lifetime = NumberRange.new(0.5)
    effect.Rate = 20
    effect.Speed = NumberRange.new(5, 10)
    effect.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.5, 0.5),
        NumberSequenceKeypoint.new(1, 1),
    })
    effect.Parent = target

    for _ = 1, 5 do
        local part = Instance.new("Part")
        part.Name = "FeedingEffect"
        part.Size = Vector3.new(0.3, 0.3, 0.3)
        part.Shape = Enum.PartType.Ball
        part.Material = Enum.Material.SmoothPlastic
        part.Color = Color3.new(0.5, 1, 0.5)
        part.Anchored = true
        part.CanCollide = false
        part.Position = target.Position
            + Vector3.new(math.random(-2, 2), math.random(-1, 2), math.random(-2, 2))
        part.Parent = target

        task.delay(0.5, function()
            if part and part.Parent then
                part.Anchored = false
                part.Velocity =
                    Vector3.new((math.random() - 0.5) * 10, 8, (math.random() - 0.5) * 10)
                part.Parent = workspace

                game:GetService("Debris"):AddItem(part, 0.5)
            end
        end)
    end

    task.delay(0.5, function()
        if effect and effect.Parent then
            effect.Parent = nil
        end
    end)
end

-- Create visual effect for successful creature play interaction
local function createPlayEffect(creatureModel: Model, isFavoriteToy: boolean)
    -- Target a prominent body part for centering
    local rootPart = creatureModel.PrimaryPart
        or creatureModel:FindFirstChild("Body")
        or creatureModel:FindFirstChildWhichIsA("BasePart")

    if not rootPart then
        warn(
            "Could not find suitable part for play effect on creature model: "
                .. tostring(creatureModel.Name)
        )
        return
    end

    local playColor = if isFavoriteToy then Color3.new(1, 0.92, 0.4) else Color3.new(1, 0.65, 0.82)
    local playEmoji = if isFavoriteToy then "🌟" else "🎉"

    -- Create burst particle emitter
    local particleEmitter = Instance.new("ParticleEmitter")
    particleEmitter.Color = ColorSequence.new(playColor)
    particleEmitter.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.3),
        NumberSequenceKeypoint.new(0.5, 1),
        NumberSequenceKeypoint.new(1, 0),
    })
    particleEmitter.Lifetime = NumberRange.new(0.8)
    particleEmitter.Rate = 0
    particleEmitter.Speed = NumberRange.new(8, 15)
    particleEmitter.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.4, 0.3),
        NumberSequenceKeypoint.new(1, 1),
    })
    particleEmitter.LightEmission = 0.8
    particleEmitter.Parent = rootPart

    -- Create 20 burst particles
    for _ = 1, 20 do
        local vector = Vector3.new(math.random(-10, 10), math.random(2, 15), math.random(-10, 10))
        particleEmitter:Emit(1, playColor)
    end

    -- Add floating text notification in world space
    local textLabel = Instance.new("SurfaceGui")
    textLabel.Face = Enum.NormalId.Top
    textLabel.Adornee = rootPart
    textLabel.ZIndex = 20
    textLabel.ResetOnSpawn = true
    textLabel.Parent = rootPart

    local text = Instance.new("TextLabel")
    text.Text = playEmoji
    text.Size = UDim2.new(0, 60, 0, 60)
    text.Position = UDim2.new(0.5, -30, -1, 20)
    text.BackgroundTransparency = 1
    text.Font = Enum.Font.ArialBold
    text.TextSize = 36
    text.TextColor3 = playColor
    text.TextStrokeColor3 = Color3.new(0, 0, 0)
    text.TextStrokeTransparency = 0.7
    text.Parent = textLabel

    -- Animate and remove
    task.spawn(function()
        local duration = 2
        local startTime = tick()

        while tick() - startTime < duration do
            local progress = (tick() - startTime) / duration
            local currentY = text.AbsolutePosition.Y
            local newY = currentY - 0.05
            text.Position = UDim2.new(0.5, -30, newY, 0)
            text.Transparency = math.clamp(progress * 2, 0, 0.8)
            text.StrokeTransparency = math.clamp(progress * 2, 0, 0.8)
            task.wait()
        end

        if text and text.Parent then
            text:Destroy()
        end
        if particleEmitter and particleEmitter.Parent then
            particleEmitter:Destroy()
        end
        if textLabel and textLabel.Parent then
            textLabel:Destroy()
        end
    end)
end

-- Handle creature interaction (petting/feeding/playing)
local function handleCreatureInteraction(
    player: Player,
    creatureId: string,
    creatureModel: Model,
    actionType: string,
    itemId: string?
): (boolean, string)
    if typeof(player) ~= "Instance" or not player:IsA("Player") then
        return false, "Invalid player"
    end

    -- Creature interaction cooldown
    local nowClock = os.clock()
    local lastRequestAt = lastCreatureRequestAt[player.UserId]
    if lastRequestAt and nowClock - lastRequestAt < CREATURE_REQUEST_INTERVAL then
        return false, "Creature request rate limited"
    end
    lastCreatureRequestAt[player.UserId] = nowClock

    -- Validate session
    local data = DataStoreManager.getSession(player)
    if type(data) ~= "table" then
        return false, "No session"
    end

    -- Validate character
    local character = player.Character
    local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
    local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
    if
        not character
        or not character.Parent
        or not humanoid
        or humanoid.Health <= 0
        or not rootPart
        or not rootPart:IsA("BasePart")
    then
        return false, "Invalid character"
    end

    -- Validate creature exists and is owned by player's habitat
    if not creatureModel or not creatureModel:IsA("Model") then
        return false, "Invalid creature"
    end

    local creatureIdAttr = creatureModel:GetAttribute("CreatureId")
    local ownerUserIdAttr = creatureModel:GetAttribute("OwnerUserId")

    if not creatureIdAttr or not ownerUserIdAttr then
        return false, "Creature attributes missing"
    end

    if ownerUserIdAttr ~= player.UserId then
        return false, "Not your creature"
    end

    if creatureIdAttr ~= creatureId then
        return false, "Creature ID mismatch"
    end

    -- Get player's habitat and check distance
    local habitat = HabitatManager.getHabitat(player)

    if not habitat then
        return false, "Player habitat not found"
    end

    local distance = (rootPart.Position - creatureModel.PrimaryPart.Position).Magnitude
    if distance > 20 then -- Let creatures get closer than plots
        return false, "Too far away from creature"
    end

    -- Validate creature definition
    local def = Constants.CREATURES[creatureIdAttr]
    if not def then
        return false, "Invalid creature type"
    end

    local questManager = getQuestManager()
    local previousFriendshipProgress = questManager.getCurrentProgress(player, "friendship", def.id)
    local previousMultiFriendshipProgress =
        questManager.getCurrentProgress(player, "friendship_multi", def.id)

    local now = os.time() * 1000

    -- Execute interaction with server-authority validation via CreatureRules
    local action: string
    local result: any
    local reason: string?

    if actionType == "feed" then
        action = "feed"
        result, reason = CreatureRules.validateInteraction(data, creatureIdAttr, action, now)
    elseif actionType == "play" then
        action = "play"
        if not itemId then
            return false, "Toy ID required for play action"
        end
        result, reason =
            CreatureRules.validateInteraction(data, creatureIdAttr, action, now, itemId)
    elseif actionType == "music" then
        action = "music"
        result, reason = CreatureRules.validateInteraction(data, creatureIdAttr, action, now)
    elseif actionType == "dance" then
        action = "dance"
        result, reason = CreatureRules.validateInteraction(data, creatureIdAttr, action, now)
    elseif actionType == "groom" then
        action = "groom"
        result, reason = CreatureRules.validateInteraction(data, creatureIdAttr, action, now)
    elseif actionType == "nap" then
        action = "nap"
        result, reason = CreatureRules.validateInteraction(data, creatureIdAttr, action, now)
    end

    if not result or not result.success then
        return false, reason or "Interaction failed"
    end

    -- Trigger feeding effect visualization for successful feed actions
    if actionType == "feed" then
        local bodyPart = creatureModel.PrimaryPart
            or creatureModel:FindFirstChild("Body")
            or creatureModel:FindFirstChildWhichIsA("BasePart")
        if bodyPart then
            createFeedingEffect(bodyPart)
        end
        -- Play happy feeding sound effect
        playCreatureSound(player, 2873458394, 0.4, 1.1) -- Munch/chew sound
    end

    -- Trigger play effect visualization for successful play actions
    if actionType == "play" then
        local isFavoriteToy = itemId == def.favoriteToy
        createPlayEffect(creatureModel, isFavoriteToy)
        RemoteEvents.CreaturePlayEffect:FireClient(player, creatureModel, itemId, isFavoriteToy)
        -- Play cheerful play sound effect
        if isFavoriteToy then
            playCreatureSound(player, 2873458391, 0.5, 1.0) -- Special toy jingle
        else
            playCreatureSound(player, 2873458393, 0.5, 1.0) -- Standard play squeak
        end
    end

    if actionType == "play" then
        if not questManager.checkPlayProgress(player, def.id, itemId == def.favoriteToy) then
            warn(
                "Failed to record favorite-toy quest progress for user " .. tostring(player.UserId)
            )
        end
    end

    if
        not questManager.notifyProgress(player, "friendship", def.id, previousFriendshipProgress)
    then
        warn("Failed to notify friendship progress for user " .. tostring(player.UserId))
    end
    if
        not questManager.notifyProgress(
            player,
            "friendship_multi",
            def.id,
            previousMultiFriendshipProgress
        )
    then
        warn(
            "Failed to notify multi-creature friendship progress for user "
                .. tostring(player.UserId)
        )
    end

    -- Record creature vitality progress for vitality-themed quests
    if not questManager.checkVitalityProgress(player, def.id) then
        warn("Failed to record creature vitality progress for user " .. tostring(player.UserId))
    end

    -- Update mood based on interaction
    local currentMood = creatureModel:GetAttribute("Mood") or 0
    local moodChange = 0
    if actionType == "feed" then
        moodChange = 5
    elseif actionType == "play" then
        moodChange = 10
    elseif actionType == "dance" then
        moodChange = 8
    elseif actionType == "nap" then
        moodChange = 12
    else
        moodChange = 2
    end

    -- Add a small friendship mood boost if creature is "happy" (mood > 50) when interacting
    if currentMood > 50 then
        moodChange = moodChange + 2
    end

    creatureModel:SetAttribute("Mood", math.clamp(currentMood + moodChange, -100, 100))

    -- Handle friendship level up rewards (or bonus rewards)
    if result.friendshipRewards then
        local rewards = result.friendshipRewards
        if rewards.bells and rewards.bells > 0 then
            EconomyManager.addBells(player, rewards.bells)
        end
        if rewards.items then
            for rewardItemId, amount in pairs(rewards.items) do
                EconomyManager.addItem(player, rewardItemId, amount)
            end
        end
    end

    -- Build notification message
    local message = ""
    if actionType == "feed" then
        local isFavorite = (def.favoriteFood == itemId)
        local reward = isFavorite and 20 or 5
        EconomyManager.addBells(player, reward)

        message = "Fed "
            .. def.name
            .. " some "
            .. tostring(itemId)
            .. "! You earned "
            .. tostring(reward)
            .. " bells."
        if isFavorite then
            message = "Fed " .. def.name .. " their favorite treat! " .. message
        end
    elseif actionType == "play" then
        local isFavoriteToy = (def.favoriteToy == itemId)
        local reward = isFavoriteToy and 15 or 5
        EconomyManager.addBells(player, reward)

        message = "Played with "
            .. def.name
            .. " using "
            .. tostring(itemId)
            .. "! You earned "
            .. tostring(reward)
            .. " bells."
        if isFavoriteToy then
            message = "Played with " .. def.name .. " using their favorite toy! " .. message
        end
    elseif actionType == "dance" then
        message = def.name .. " is dancing happily with you!"
    elseif actionType == "groom" then
        message = "Grooming " .. def.name .. ". They look much cleaner now!"
    else
        -- Pet interaction message
        local names = def.petNames
            or { "Fluffy", "Wiggles", "Snuggles", "Bouncy", "Sparkles", "Paws" }
        local randomIndex = math.random(1, #names)
        local randomName = names[randomIndex]

        message = "Petting " .. def.name .. ": " .. randomName .. "!"
    end

    -- Add friendship progress info to message
    if result.friendshipProgress then
        message = message .. " (Friendship Level " .. tostring(result.friendshipProgress) .. ")"
        if result.friendshipRewards then
            if result.friendshipLevelUp then
                message = message
                    .. " 🎉 Level Up! +"
                    .. tostring(result.friendshipRewards.bells)
                    .. " Bells"
            end
            if result.friendshipRewards.items then
                for rewardItemId, amount in pairs(result.friendshipRewards.items) do
                    message = message .. ", " .. tostring(amount) .. "x " .. rewardItemId
                end
            end
        end
    end

    RemoteEvents.SyncData:FireClient(player, data)
    RemoteEvents.Notification:FireClient(player, message)

    -- Play interaction-specific sound effects
    if actionType == "dance" then
        playCreatureSound(player, 2873458399, 0.4, 1.0) -- Celebratory party sound
    elseif actionType == "groom" then
        playCreatureSound(player, 2873458392, 0.3, 0.9) -- Gentle grooming sound
    elseif actionType == "nap" then
        playCreatureSound(player, 2873458390, 0.3, 0.8) -- Sleepy/calming lullaby
    elseif actionType == "music" then
        playCreatureSound(player, 2873458396, 0.4, 1.0) -- Melodic musical sound
    elseif actionType == "read" then
        playCreatureSound(player, 2873458395, 0.25, 1.0) -- Gentle reading whisper
    end

    return true, "Success"
end

-- Handle creature deletion/removal
local function handleCreatureRemoval(
    player: Player,
    _creatureId: string,
    creatureModel: Model
): (boolean, string)
    -- Validate player
    if typeof(player) ~= "Instance" or not player:IsA("Player") then
        return false, "Invalid player"
    end

    -- Validate creature model
    if not creatureModel or not creatureModel:IsA("Model") then
        return false, "Invalid creature"
    end

    -- Validate session
    local data = DataStoreManager.getSession(player)
    if type(data) ~= "table" then
        return false, "No session"
    end

    -- Validate creature attributes
    local creatureIdAttr = creatureModel:GetAttribute("CreatureId")
    local ownerUserIdAttr = creatureModel:GetAttribute("OwnerUserId")

    if not creatureIdAttr or not ownerUserIdAttr then
        return false, "Creature attributes missing"
    end

    -- Validate ownership
    if ownerUserIdAttr ~= player.UserId then
        return false, "Not your creature"
    end

    -- Verify creature exists in owner's discovered list
    if not data.creaturesDiscovered[creatureIdAttr] then
        return false, "Creature not discovered"
    end

    -- Get creature instance and destroy it
    local model, success = pcall(function()
        if creatureModel.PrimaryPart then
            creatureModel.PrimaryPart.Anchored = false
        end
        creatureModel:Destroy()
        return true
    end)

    if not success or not model then
        return false, "Failed to destroy creature"
    end

    -- Record deletion in session data
    data.creaturesDiscovered[creatureIdAttr] = false

    -- Remove from runtime registry
    if playerCreatures[player.UserId] and playerCreatures[player.UserId][creatureIdAttr] then
        playerCreatures[player.UserId][creatureIdAttr] = nil
    end

    -- Notify player
    RemoteEvents.Notification:FireClient(player, "Removed creature: " .. creatureIdAttr)

    return true, "Success"
end

function CreatureManager.init()
    -- Set up creature interaction handlers
    RemoteEvents.InteractCreature.OnServerInvoke = function(
        player: Player,
        creatureId: string,
        creatureModel: Model
    )
        return handleCreatureInteraction(player, creatureId, creatureModel, "pet")
    end
    RemoteEvents.FeedCreature.OnServerInvoke = function(
        player: Player,
        creatureId: string,
        creatureModel: Model,
        foodId: string
    )
        return handleCreatureInteraction(player, creatureId, creatureModel, "feed", foodId)
    end
    RemoteEvents.PlayWithCreature.OnServerInvoke = function(
        player: Player,
        creatureId: string,
        creatureModel: Model,
        toyId: string
    )
        return handleCreatureInteraction(player, creatureId, creatureModel, "play", toyId)
    end
    RemoteEvents.MusicCreature.OnServerInvoke = function(
        player: Player,
        creatureId: string,
        creatureModel: Model
    )
        return handleCreatureInteraction(player, creatureId, creatureModel, "music")
    end
    RemoteEvents.DanceCreature.OnServerInvoke = function(
        player: Player,
        creatureId: string,
        creatureModel: Model
    )
        return handleCreatureInteraction(player, creatureId, creatureModel, "dance")
    end
    RemoteEvents.GroomCreature.OnServerInvoke = function(
        player: Player,
        creatureId: string,
        creatureModel: Model
    )
        return handleCreatureInteraction(player, creatureId, creatureModel, "groom")
    end
    RemoteEvents.NapCreature.OnServerInvoke = function(
        player: Player,
        creatureId: string,
        creatureModel: Model
    )
        return handleCreatureInteraction(player, creatureId, creatureModel, "nap")
    end
    RemoteEvents.ReadCreature.OnServerInvoke = function(
        player: Player,
        creatureId: string,
        creatureModel: Model
    )
        return handleCreatureInteraction(player, creatureId, creatureModel, "read")
    end
    RemoteEvents.RemoveCreature.OnServerInvoke = function(
        player: Player,
        creatureId: string,
        creatureModel: Model
    )
        return handleCreatureRemoval(player, creatureId, creatureModel)
    end
end

-- Register resource for nearby creature attraction (reserved for future enhancements)
function CreatureManager.registerResourceAttract(nodeId: string, cooldownSeconds: number)
    -- Placeholder for future resource clustering and attraction behavior
    _ = nodeId
    _ = cooldownSeconds
end

-- Handle resource-attracted feeding behavior
function CreatureManager.handleResourceFeed(
    habitat: Folder,
    nodeId: string,
    readyAt: number
): boolean
    if not habitat or not habitat:IsDescendantOf(workspace) then
        return false
    end

    if type(nodeId) ~= "string" or nodeId == "" then
        return false
    end

    if not isFiniteNumber(readyAt) or readyAt < 0 or readyAt ~= readyAt or readyAt % 1 ~= 0 then
        return false
    end

    -- Get resource position with this nodeId
    local ResourceManager = require(script.Parent.Parent:WaitForChild("ResourceManager"))
    local nodePosition = ResourceManager.getResourcePosition(nodeId)
    if not nodePosition or type(nodePosition) ~= "Vector3" then
        return false
    end

    -- Find creatures gathered within 6 studs of the resource
    local foundCreatures = 0

    for creatureId, model in pairs(playerCreatures or {}) do
        if
            model
            and model:IsDescendantOf(habitat)
            and model.PrimaryPart
            and model:GetAttribute("CreatureId") == creatureId
        then
            local rootPart = model.PrimaryPart
            local distance = (rootPart.Position - nodePosition).Magnitude

            if distance <= 6 then
                foundCreatures += 1

                -- Try to feed this creature
                local success, reason = pcall(function()
                    return handleCreatureInteraction(
                        nil, -- Resource-driven, not direct player interaction
                        creatureId,
                        model,
                        "feed",
                        nodeId
                    )
                end)

                if success and not reason then
                    -- Success visual feedback - creature feeding effect
                    createFeedingEffect(rootPart)

                    -- Play feeding sound effect for habitat-level wildlife observation
                    -- Using the same happy munch sound as direct feeding
                    if habitat then
                        -- Find hosting player for audio capability (habitat owner)
                        local ownerId = habitat:GetAttribute("OwnerUserId")
                        if ownerId and typeof(ownerId) == "number" then
                            local players = game:GetService("Players")
                            local hostingPlayer = players:GetPlayerByUserId(ownerId)
                            if hostingPlayer then
                                playCreatureSound(hostingPlayer, 2873458394, 0.3, 1.0)
                            end
                        end
                    end

                    -- Resource-attracted feeding always uses the "feed" action type
                    -- (hardcoded at the handleCreatureInteraction call site), so the
                    -- play-effect branch is unreachable here. No player-specific
                    -- notification is triggered since the feeding is habitat-level.
                    -- Local observation of wildlife can be rendered on client for the
                    -- hosting player via creature proximity events.

                    return true -- Only one creature feeds once per resource cycle
                end
            end
        end
    end

    return foundCreatures > 0
end

-- Flash visible creature model on discovery for player confirmation feedback
function CreatureManager.flashVisibleCreature(model: Model)
    if not model or not model:IsDescendantOf(workspace) then
        return
    end

    -- Find the primary body part of the creature
    local bodyPart = model.PrimaryPart or model:FindFirstChild("Body")
    if not bodyPart then
        bodyPart = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
    end

    if not bodyPart then
        return
    end

    -- Create a transient color shift effect
    local originalColor = bodyPart.Color
    local flashColor = Color3.fromRGB(255, 255, 200)

    bodyPart.Color = flashColor

    task.delay(1, function()
        if bodyPart and bodyPart.Parent then
            bodyPart.Color = originalColor
        end
    end)

    -- Emit a brief sound effect
    local notificationSound = Instance.new("Sound")
    notificationSound.SoundId = "rbxassetid://1200000000" -- Placeholder sound ID
    if notificationSound.SoundId == "rbxassetid://1200000000" then
        -- Use workspace sound as fallback if sound ID fails
        game:GetService("Workspace").Sound:Destroy()
        local wsSound = Instance.new("Sound")
        wsSound.SoundId = "rbxassetid://2610000000" -- Positive discovery sound
        wsSound.Volume = 0.25
        wsSound.PlaybackSpeed = 1.2
        wsSound.Parent = bodyPart
        wsSound:Play()

        task.delay(0.5, function()
            if wsSound and wsSound.Parent then
                wsSound:Destroy()
            end
        end)
    else
        notificationSound.Volume = 0.25
        notificationSound.PlaybackSpeed = 1.2
        notificationSound.Parent = bodyPart
        notificationSound:Play()

        task.delay(0.5, function()
            if notificationSound and notificationSound.Parent then
                notificationSound:Destroy()
            end
        end)
    end
end

return CreatureManager
