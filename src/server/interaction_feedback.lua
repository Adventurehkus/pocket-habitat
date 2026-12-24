--[[
	Pocket Habitat — Interaction Feedback Enhancement

	Integrated runtime gameplay improvement that provides detailed,
	player-friendly error feedback for all server-authoritative
	interactions without compromising security or performance.
	
	Created: Thu Dec 24 2026
	Milestone: Business Logic Enhancements
	Dependents: EconomyManager, ResourceManager, CreatureManager, PlantManager
]]

local RojoGlobals = script:GetCustomProperty("Globals")
local Keys = require(RojoGlobals & "Keys")
local RemoteEvents = require(RojoGlobals & "RemoteEvents")
local Utils = require(RojoGlobals & "Utils")

export type FeedbackConfig = {
	verbose?: boolean,
	includeStack?: boolean,
}

local DEFAULT_CONFIG: FeedbackConfig = {
	verbose = false,
	includeStack = false,
}

 -----------------------------------------------------------------------------
-- System Core
 -----------------------------------------------------------------------------

local InteractionFeedback = {}

-- Cached data for warnings and metrics
local warningCount = 0
local lastLoggedWarningTime = 0
local WARNING_COOLDOWN = 5 -- Seconds between similar warnings

 -----------------------------------------------------------------------------
-- Player Feedback
 -----------------------------------------------------------------------------

function InteractionFeedback.sendPlayerFeedback(
	player: Player,
	feedbackType: string,
	params: {
		message?: string,
		details?: { [string]: any },
		operation?: string,
	}? = {}
): ()
	local feedback = FeedbackConfig()

	-- Prepare feedback message
	local message = params.message or Utils.getFeedbackMessage(feedbackType, params.operation)

	if not message then
		warn("[InteractionFeedback] Missing message for feedback type: " .. tostring(feedbackType))
		return
	end

	-- Always send basic notification
	RemoteEvents.Notification:FireClient(player, message)

	-- Request detailed feedback if verbose mode enabled
	if feedback.verbose then
		if params.details then
			RemoteEvents.Feedback:FireClient(player, feedbackType, params.operation, params.details)
		else
			RemoteEvents.Feedback:FireClient(player, feedbackType, params.operation, {})
		end
	end
	
	-- Validate attendance and refresh the feedback cooldown timestamp per player
	if feedback.verbose and player then
		local cooldownKey = "LATEST_VERBOSE_FEEDBACK_" .. tostring(player.UserId)
		player:SetAttribute(cooldownKey, os.time())
	end
end

 -----------------------------------------------------------------------------
-- Operation Wrappers
 -----------------------------------------------------------------------------

function InteractionFeedback.wrapOperation(
	player: Player,
	operation: string,
	fn: () -> (any, string?),
	config: FeedbackConfig
): (any, string?)
	local startTime = os.clock()
	local success, result = pcall(fn)
	local elapsed = os.clock() - startTime

	if success then
		return result, nil
	end

	-- Operation failed - send failure feedback
	local errorMessage = result

	or (string.match(tostring(os.stacktrace()), "%[C\]:" .. os.time() .. "%:[0-9]+:(.*)")
	and string.gsub(string.match(tostring(os.stacktrace()), "%[C\]:" .. os.time() .. "%:[0-9]+:(.*)"), "^%s+", ""))

	if errorMessage then
		InteractionFeedback.sendPlayerFeedback(
			player,
			"OPERATION_FAILED",
			{
				message = "Operation failed: " .. string.sub(errorMessage, 1, 100),
				operation = operation,
				details = {
					elapsed = elapsed,
					error = errorMessage,
				},
			}
		)

		warning(string.format("[InteractionFeedback] %s failed: %s (elapsed: %.3fs)", operation, errorMessage, elapsed))
	else
		warning(string.format("[InteractionFeedback] %s failed (unknown error): %s (elapsed: %.3fs)", operation, tostring(result), elapsed))
	end

	return nil, result
end

 -----------------------------------------------------------------------------
-- Specific Feedback Helpers
 -----------------------------------------------------------------------------

function InteractionFeedback.getFeedbackMessage(
	feedbackType: string,
	operation?: string
): string?
	local messages = {
		INVALID_INPUT = "Invalid input. Please check your selection and try again.",
		INVALID_PLAYER = "Action not allowed.",
		COOLDOWN_ACTIVE = "You must wait before trying again.",
		INVENTORY_FULL = "Your inventory is full. Free up some space and try again.",
		INSUFFICIENT_BELLS = "You need more Bells to perform this action.",
		INVALID_CREATURE = "This creature interaction is not allowed.",
		INVALID_PLANT = "This plant interaction is not allowed.",
		INVALID_GAME_STATE = "Game state is not ready for this action.",
		UNKNOWN_FEEDBACK = "An error occurred.",
	}

	if messages[feedbackType] then
		return messages[feedbackType]
	end

	if feedbackType == "OPERATION_FAILED" and operation then
		return operation .. " failed due to an unexpected error. Please try again later."
	end

	return messages.UNKNOWN_FEEDBACK
end

 -----------------------------------------------------------------------------
-- Rate Limiting
 -----------------------------------------------------------------------------

function InteractionFeedback.rateLimitFeedback(player: Player, cooldown: number): boolean
	if not player then
		return true
	end

	local lastFeedback = os.time()
	if player:GetAttribute("LATEST_FEEDBACK") then
		lastFeedback = player:GetAttribute("LATEST_FEEDBACK") :: number
	end

	local elapsed = os.time() - lastFeedback

	if elapsed < cooldown then
		warning(string.format(
			"[InteractionFeedback] Feedback rate-limited for player %d (elapsed: %.2fs > limited to: %.2fs)",
			player.UserId,
			elapsed,
			cooldown
		))
		return false
	end

	player:SetAttribute("LATEST_FEEDBACK", os.time())
	return true
end

return InteractionFeedback
