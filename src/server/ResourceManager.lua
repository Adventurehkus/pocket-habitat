--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local ResourceRules =
    require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ResourceRules"))
local QuestManager = require(script.Parent:WaitForChild("QuestManager"))
local RemoteEvents = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RemoteEvents"))
local EconomyManager = require(script.Parent:WaitForChild("EconomyManager"))
local DataStoreManager = require(script.Parent:WaitForChild("DataStoreManager"))

local ResourceManager = {}

local GATHER_REQUEST_INTERVAL = 0.25
local lastGatherRequestAt: { [number]: number } = {}

local staticNodes = Constants.RESOURCE_NODES

local function getCreatureManager()
    return require(script.Parent:WaitForChild("CreatureManager"))
end

function ResourceManager.init()
    RemoteEvents.GatherResource.OnServerInvoke = function(
        player: Player,
        nodeId: any
    ): (boolean, string)
        local nowClock = os.clock()
        local lastRequestAt = lastGatherRequestAt[player.UserId]
        if lastRequestAt and nowClock - lastRequestAt < GATHER_REQUEST_INTERVAL then
            return false, "Gather request rate limited"
        end
        lastGatherRequestAt[player.UserId] = nowClock

        if typeof(nodeId) ~= "string" then
            return false, "Invalid argument"
        end

        local sessionData = DataStoreManager.getSession(player)
        if not sessionData then
            return false, "No active session"
        end

        local character = player.Character
        local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
        local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
        if
            not character
            or not humanoid
            or humanoid.Health <= 0
            or not rootPart
            or not rootPart:IsA("BasePart")
        then
            return false, "Invalid character"
        end

        -- Find static node template
        local staticNode = nil
        for _, node in ipairs(staticNodes) do
            if node.id == nodeId then
                staticNode = node
                break
            end
        end

        if not staticNode then
            return false, "Node not found"
        end

        -- Calculate cooldown based on resource_efficiency upgrade
        local efficiencyLevel = (sessionData.upgrades and sessionData.upgrades.resource_efficiency)
            or 1
        local cooldownMultiplier = 1.0 - (math.min(efficiencyLevel - 1, 2) * 0.2) -- 0%, 20%, 40% reduction
        local cooldownSeconds =
            math.max(10, math.floor(staticNode.cooldownMinutes * 60 * cooldownMultiplier))

        -- Server-side validation: Verify exact resource Instance ownership and distance
        local HabitatManager = require(script.Parent:WaitForChild("HabitatManager"))
        local habitat = HabitatManager.getHabitat(player)

        if not habitat then
            return false, "Player habitat not found"
        end

        -- Find the actual resource Instance in the player's habitat
        local resourceInstance = nil
        for _, descendant in ipairs(habitat:GetDescendants()) do
            if descendant:IsA("Part") and descendant:GetAttribute("NodeId") == nodeId:lower() then
                resourceInstance = descendant
                break
            end
        end

        if not resourceInstance then
            return false, "Resource node not found in player habitat"
        end

        -- Use the actual resource Instance position, not the template position
        local nodePosition = resourceInstance.Position

        if (rootPart.Position - nodePosition).Magnitude > 30 then
            return false, "Too far away"
        end

        -- cooldownSeconds is already defined at line 71

        local rewardItem = staticNode.type
        local rewardAmount = staticNode.amount
        local currentTimestamp = os.time()
        local granted, grantError = ResourceRules.tryGrantReward(
            sessionData.resourceCooldowns,
            nodeId,
            currentTimestamp,
            currentTimestamp + cooldownSeconds,
            function()
                return EconomyManager.addItem(player, rewardItem, rewardAmount, false)
            end
        )

        if not granted then
            if grantError == "Reward rejected" then
                return false, "Inventory full"
            end
            return false, grantError or "Gather failed"
        end

        getCreatureManager().checkDiscoveries(player)

        -- Register resource for nearby creature attraction
        getCreatureManager().registerResourceAttract(
            nodeId,
            Constants.RESOURCE_NODES[nodeId].cooldownSeconds
        )

        if not QuestManager.checkAndNotifyProgress(player, "gather", rewardItem, rewardAmount) then
            warn("Failed to record gather quest progress for user " .. tostring(player.UserId))
        end

        RemoteEvents.SyncData:FireClient(player, sessionData)

        RemoteEvents.GatherEffect:FireClient(player, nodePosition, rewardItem, rewardAmount)
        RemoteEvents.Notification:FireClient(
            player,
            "Gathered " .. rewardAmount .. " " .. rewardItem .. "!"
        )

        return true, "Success"
    end
end

function ResourceManager.removePlayer(player: Player)
    lastGatherRequestAt[player.UserId] = nil
end

-- Track resource positions for creature attraction: { nodeId -> position: Vector3 }
local resourcePositions: { [string]: Vector3 } = {}

function ResourceManager.trackResourcePosition(nodeId: string, position: Vector3)
    if type(nodeId) ~= "string" or nodeId == "" then
        warn("Invalid resource ID for position tracking: " .. tostring(nodeId))
        return
    end

    if type(position) ~= "Vector3" then
        warn("Invalid position for resource tracking: " .. tostring(position))
        return
    end

    resourcePositions[nodeId] = position
end

function ResourceManager.getResourcePosition(nodeId: string): Vector3?
    return resourcePositions[nodeId]
end

function ResourceManager.clearResourceTrackers()
    clearTable(resourcePositions)
end

return ResourceManager
