--!strict

local SeasonalEventRules = {}

local MINUTES_PER_DAY = 24 * 60

local function isLeapYear(year: number): boolean
    return year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
end

local function getUtcYearAndStartMinutes(time: number): (number, number)
    local daysSinceEpoch = math.floor(time / MINUTES_PER_DAY)
    local remainingDays = daysSinceEpoch
    local year = 1970

    while true do
        local daysInYear = if isLeapYear(year) then 366 else 365
        if remainingDays < daysInYear then
            break
        end
        remainingDays -= daysInYear
        year += 1
    end

    return year, (daysSinceEpoch - remainingDays) * MINUTES_PER_DAY
end

local function getMonthLengths(year: number): { number }
    return {
        31,
        if isLeapYear(year) then 29 else 28,
        31,
        30,
        31,
        30,
        31,
        31,
        30,
        31,
        30,
        31,
    }
end

function SeasonalEventRules.getUtcMonth(time: number): number
    local year, yearStartMinutes = getUtcYearAndStartMinutes(time)
    local remainingDays = math.floor((time - yearStartMinutes) / MINUTES_PER_DAY)

    for month, daysInMonth in ipairs(getMonthLengths(year)) do
        if remainingDays < daysInMonth then
            return month
        end
        remainingDays -= daysInMonth
    end

    return 12
end

function SeasonalEventRules.getAnnualWindow(
    time: number,
    month: number,
    day: number,
    durationMinutes: number
): (number?, number?)
    local year, yearStartMinutes = getUtcYearAndStartMinutes(time)
    local monthLengths = getMonthLengths(year)
    if month < 1 or month > #monthLengths or day < 1 or day > monthLengths[month] then
        return nil, nil
    end

    local startDate = yearStartMinutes
    for currentMonth = 1, month - 1 do
        startDate += monthLengths[currentMonth] * MINUTES_PER_DAY
    end
    startDate += (day - 1) * MINUTES_PER_DAY

    return startDate, startDate + durationMinutes
end

function SeasonalEventRules.canClaimQuestBonus(participation: any, activationId: number): boolean
    return type(participation) == "table"
        and participation.activationId == activationId
        and participation.questCompleted == true
        and type(participation.rewardsClaimed) == "table"
        and participation.rewardsClaimed.quest_bonus ~= true
end

function SeasonalEventRules.hasDiscoveredEventCreature(
    event: any,
    discoveredCreatures: any
): boolean
    if type(event) ~= "table" or type(discoveredCreatures) ~= "table" then
        return false
    end

    if
        type(event.specialCreature) == "string"
        and discoveredCreatures[event.specialCreature] == true
    then
        return true
    end

    if type(event.creatureBonuses) == "table" then
        for creatureId, multiplier in pairs(event.creatureBonuses) do
            if
                type(creatureId) == "string"
                and type(multiplier) == "number"
                and multiplier > 1
                and discoveredCreatures[creatureId] == true
            then
                return true
            end
        end
    end

    return false
end

return SeasonalEventRules
