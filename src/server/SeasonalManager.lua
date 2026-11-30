--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local SeasonConstants =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SeasonConstants"))

local SeasonalManager = {}
local seasons = SeasonConstants.SEASONS
local playerEventStatus = {}
local seasonStartTime = os.time()

-- Get the server time in minutes for season calculations
local function getServerTimeMinutes(): number
    return math.floor(os.time() / 60)
end

-- Initialize seasonal tracking
function SeasonalManager.init()
    print("[SeasonalManager] Initializing seasonal tracking")
end

-- Get the current active season
function SeasonalManager.getCurrentSeason(): string
    return SeasonConstants.getCurrentSeason()
end

-- Get combined seasonal effects for creature behavior
-- Returns {speedMultiplier, jumpMultiplier, activityInterval, moodBonus}
function SeasonalManager.getCreatureSeasonalEffects(habitat: Folder): table
    local config = SeasonalManager.getCombinedConfig(nil) -- nil uses current time

    local effects = {
        speedMultiplier = 1.0,
        jumpMultiplier = 1.0,
        activityInterval = 0,
        moodBonus = 0,
    }

    -- Season-based effects (config.name is a display name like "Spring", seasons keys are lowercase)
    local seasonName = (config.name or seasons.SPRING):lower()

    if seasonName == seasons.SPRING then
        -- Spring: Energetic, jumping creatures
        effects.speedMultiplier = 1.3
        effects.jumpMultiplier = 1.5
        effects.moodBonus = 25
    elseif seasonName == seasons.SUMMER then
        -- Summer: Active creatures, faster movement
        effects.speedMultiplier = 1.5
        effects.jumpMultiplier = 1.2
        effects.activityInterval = -0.1 -- More frequent activity
    elseif seasonName == seasons.FALL then
        -- Fall: Balanced but slightly more cautious
        effects.speedMultiplier = 1.0
        effects.jumpMultiplier = 1.0
        effects.moodBonus = -10
    elseif seasonName == seasons.WINTER then
        -- Winter: Slower, more relaxed creatures
        effects.speedMultiplier = 0.7
        effects.jumpMultiplier = 0.6
        effects.activityInterval = 0.5 -- Less frequent activity
    end

    return effects
end

-- Get the current season configuration
function SeasonalManager.getCurrentSeasonConfig(player: Player)
    local season = SeasonalManager.getCurrentSeason()
    local seasonConfig = SeasonConstants.SEASON_CONFIG[season]

    return seasonConfig
end

-- Get the current combined configuration (season + active events)
function SeasonalManager.getCombinedConfig(player: Player): table
    local serverTimeMinutes = getServerTimeMinutes()
    local config = SeasonConstants.getCombinedConfig(serverTimeMinutes)

    return config
end

-- Add seasonal decorations to habitat
function SeasonalManager.addSeasonalDecorations(
    player: Player,
    habitat: Folder,
    seasonName: string,
    level: number
)
    local sessionData = nil

    -- Try to get player session
    local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))
    sessionData = DataStoreManager.getSession(player)

    local normalizedSeasonName = (seasonName or seasons.SPRING):lower()
    local seasonConfig = SeasonConstants.SEASON_CONFIG[normalizedSeasonName]
    if not seasonConfig then
        local result = { no = true, decorations = true }
        return result
    end

    local decorationsFolder = habitat:FindFirstChild("SeasonalDecor")
    if not decorationsFolder then
        decorationsFolder = Instance.new("Folder")
        decorationsFolder.Name = "SeasonalDecor"
        decorationsFolder.Parent = habitat
    end

    local createdDecorations = {}
    local maxDecorations = math.floor(level * 0.5) + 4 -- More decorations at higher levels

    -- Add seasonal decorations based on season
    for decorationName, _ in pairs(seasonConfig.decorations) do
        if #createdDecorations >= maxDecorations then
            break
        end

        if not decorationsFolder:FindFirstChild(decorationName) then
            local decorationPart = Instance.new("Part")
            decorationPart.Name = decorationName
            decorationPart.Size = Vector3.new(1, 1, 1)
            decorationPart.Anchored = true

            -- Season-specific colors
            if normalizedSeasonName == seasons.SPRING then
                decorationPart.BrickColor = BrickColor.new("Bright pink")
                decorationPart.Transparency = 0.3
            elseif normalizedSeasonName == seasons.SUMMER then
                decorationPart.BrickColor = BrickColor.new("Bright yellow")
                decorationPart.Transparency = 0.3
            elseif normalizedSeasonName == seasons.FALL then
                decorationPart.BrickColor = BrickColor.new("Bright orange")
                decorationPart.Transparency = 0.3
            elseif normalizedSeasonName == seasons.WINTER then
                decorationPart.BrickColor = BrickColor.new("Bright white")
                decorationPart.Material = Enum.Material.Snow
                decorationPart.Transparency = 0.2
            end

            -- Position in a circle around the habitat
            local angle = #createdDecorations + 1
            local radius = 6 + (level * 0.3)
            local offsetAngle = angle * (math.pi * 2 / maxDecorations)

            local baseOffset = habitat:GetAttribute("BaseOffset") or Vector3.new(0, 0, 0)
            local x = math.cos(offsetAngle) * radius
            local z = math.sin(offsetAngle) * radius

            decorationPart.Position = Vector3.new(x, 1, z) + baseOffset
            decorationPart.Parent = decorationsFolder

            -- Add a ProximityPrompt for interaction
            local prompt = Instance.new("ProximityPrompt")
            prompt.Parent = decorationPart
            prompt.MaxActivationDistance = 12
            prompt.ActionText = "View"
            prompt.RequiresLineOfSight = false
            prompt.FunctionName = "SeasonalDecor"

            print(
                string.format(
                    "[SeasonalManager] Added %s decoration at (%.2f, %.2f, %.2f)",
                    decorationName,
                    x,
                    z,
                    1
                )
            )

            table.insert(createdDecorations, decorationName)
        end
    end

    if sessionData then
        -- Track performance
        sessionData.seasonalDecorationsCreated = (sessionData.seasonalDecorationsCreated or 0)
            + #createdDecorations

        -- Persist seasonal decoration state
        DataStoreManager.saveSessionData(sessionData)
    end

    return createdDecorations
end

-- Get seasonal decorations for restoration
function SeasonalManager.getSeasonalDecorations(habitat: Folder): { string }
    local decorationsFolder = habitat:FindFirstChild("SeasonalDecor")
    local decorList = {}

    if decorationsFolder then
        for _, descendant in ipairs(decorationsFolder:GetDescendants()) do
            if descendant:IsA("BasePart") then
                table.insert(decorList, descendant.Name)
            end
        end
    end

    return decorList
end

-- Apply seasonal quest reward bonus
function SeasonalManager.getQuestRewardBonus(player: Player): number
    local config = SeasonalManager.getCombinedConfig(player)
    local bonusMultiplier = config.questRewards.multiplier or 1

    return bonusMultiplier
end

-- Get quest reward extra calculation
function SeasonalManager.getQuestRewardExtra(player: Player): number
    local config = SeasonalManager.getCombinedConfig(player)
    local extraBells = config.questRewards.extraBells or 0

    return extraBells
end

-- Apply seasonal creature discovery bonus
function SeasonalManager.getCreatureDiscoveryBonus(player: Player, creatureId: string): number?
    local bonusMultiplier = SeasonConstants.getCreatureBonusMultiplier(creatureId)

    if bonusMultiplier > 1 then
        return bonusMultiplier
    end

    return nil
end

-- Initialize player seasonal state
function SeasonalManager.initializePlayer(player: Player)
    local userId = player.UserId
    if not playerEventStatus[userId] then
        playerEventStatus[userId] = {
            seasonalDecorationsCreated = 0,
            seasonTutorialShown = false,
        }
    end
end

-- Check if player is eligible for seasonal decoration placement
function SeasonalManager.canAddSeasonalDecoration(player: Player): boolean
    local userId = player.UserId
    local status = playerEventStatus[userId]

    if not status then
        return false
    end

    local season = SeasonalManager.getCurrentSeason()

    -- Check if player has assigned habitat
    local HabitatManager = require(script.Parent:WaitForChild("HabitatManager"))
    local habitat = HabitatManager.getHabitat(player)
    local hasHabitat = habitat and habitat:FindFirstChild("SeasonalDecor")

    if hasHabitat then
        return true
    end

    return false
end

-- Get player seasonal decoration count
function SeasonalManager.getPlayerSeasonalDecorationCount(player: Player): number
    local userId = player.UserId
    local status = playerEventStatus[userId]

    return status and status.seasonalDecorationsCreated or 0
end

-- Get next season info (for UI display)
function SeasonalManager.getNextSeasonInfo(): table
    local currentSeason = SeasonalManager.getCurrentSeason()
    local seasonNames = {
        seasons.SPRING,
        seasons.SUMMER,
        seasons.FALL,
        seasons.WINTER,
    }

    local currentIndex = table.find(seasonNames, currentSeason) or 1
    local nextIndex = currentIndex % #seasonNames + 1
    local nextSeasonName = seasonNames[nextIndex]
    local nextSeasonConfig = SeasonConstants.SEASON_CONFIG[nextSeasonName]

    return {
        seasonName = nextSeasonConfig.name,
        description = nextSeasonConfig.description,
        months = nextSeasonConfig.months,
    }
end

-- Cleanup expired event data
function SeasonalManager.cleanupEventData()
    local currentTime = getServerTimeMinutes()

    -- Remove expired records (implement data purging as needed)
    for userId, status in pairs(playerEventStatus) do
        if status.lastEventTime and status.lastEventTime < (currentTime - 30 * 24 * 60) then
            playerEventStatus[userId] = nil
        end
    end
end

return SeasonalManager
