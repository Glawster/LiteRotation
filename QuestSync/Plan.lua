-- QuestSync/Plan.lua
-- Which quests to share, and whether an offer came from a player. Pure Lua: no game calls, so the
-- decisions run under pytest outside the client. The client still decides whether a share is legal
-- and whether Party Sync may start; this only chooses what to ask it.

local _, ns = ...
ns = ns or {}

local Plan = {}
ns.Plan = Plan

-- A player GUID from UnitGUID is "Player-...". Anything else (creature, item, missing) is not a party share.
local PLAYER_GUID_PREFIX = "Player-"

---------------------------------------------------------------------------------------------------------------------
-- quest log
---------------------------------------------------------------------------------------------------------------------

--- Split the player's quests into ones worth sharing and ones the game will not share.
--- `onQuest(name, questID)` is true when that member has it, false when they do not, nil when unknown.
--- A quest is needed when someone is confirmed missing, or when every member is unknown (let the game filter).
--- No members means nothing to do: sharing requires a party.
function Plan.classify(quests, memberNames, onQuest)
    local shares, blocked = {}, {}
    if #memberNames == 0 then
        return shares, blocked
    end
    for _, quest in ipairs(quests) do
        local missing, unknown = {}, 0
        for _, name in ipairs(memberNames) do
            local on = onQuest(name, quest.questID)
            if on == false then
                missing[#missing + 1] = name
            elseif on ~= true then
                unknown = unknown + 1
            end
        end
        local needed = #missing > 0 or unknown == #memberNames
        if needed then
            local row = {
                questID = quest.questID,
                title = quest.title,
                missing = missing,
                unknown = unknown == #memberNames,
            }
            if quest.pushable then
                shares[#shares + 1] = row
            else
                blocked[#blocked + 1] = row
            end
        end
    end
    return shares, blocked
end

--- One quest from a typed id or a title fragment. The third return is the list when several titles match.
function Plan.matchQuest(quests, query)
    if type(query) ~= "string" or query == "" then
        return nil, "empty"
    end
    local id = tonumber(query)
    if id then
        for _, quest in ipairs(quests) do
            if quest.questID == id then
                return quest
            end
        end
        return nil, "none"
    end
    local needle = query:lower()
    local found = {}
    for _, quest in ipairs(quests) do
        if quest.title and quest.title:lower():find(needle, 1, true) then
            found[#found + 1] = quest
        end
    end
    if #found == 1 then
        return found[1]
    end
    if #found == 0 then
        return nil, "none"
    end
    return nil, "many", found
end

---------------------------------------------------------------------------------------------------------------------
-- offers
---------------------------------------------------------------------------------------------------------------------

--- True only when the quest frame's giver is a player. No unit (an item, an area) stays on the normal window.
function Plan.offerFromPlayer(guid, unitIsPlayer)
    if unitIsPlayer then
        return true
    end
    return type(guid) == "string" and guid:sub(1, #PLAYER_GUID_PREFIX) == PLAYER_GUID_PREFIX
end

--- QUEST_ACCEPTED is (questID) on Forever and retail, and (questLogIndex, questID) on older clients.
function Plan.questAcceptedID(first, second)
    if type(second) == "number" and second > 0 then
        return second
    end
    if type(first) == "number" and first > 0 then
        return first
    end
    return nil
end

function Plan.shouldAcceptOffer(autoAccept, fromPlayer)
    return autoAccept == true and fromPlayer == true
end

--- Skip a quest we just took from someone else, or we would offer it straight back.
function Plan.shouldAutoShare(autoShare, questID, sharedToUs)
    if autoShare ~= true or type(questID) ~= "number" then
        return false
    end
    return sharedToUs[questID] ~= true
end

---------------------------------------------------------------------------------------------------------------------
-- share queue
---------------------------------------------------------------------------------------------------------------------

--- Append rows whose quest is not already waiting. The accept window holds one quest, so the queue is sent slowly.
function Plan.queueAdd(queue, rows)
    local seen = {}
    for _, item in ipairs(queue) do
        seen[item.questID] = true
    end
    local added = {}
    for _, row in ipairs(rows) do
        if row.questID and not seen[row.questID] then
            seen[row.questID] = true
            local item = { questID = row.questID, title = row.title, missing = row.missing }
            queue[#queue + 1] = item
            added[#added + 1] = item
        end
    end
    return added
end

function Plan.queueTake(queue)
    if #queue == 0 then
        return nil
    end
    return table.remove(queue, 1)
end

--- Drop quests shared moments ago, so one key press does not offer the same quest again before anyone can accept.
function Plan.skipRecent(rows, recent, now, seconds)
    local fresh = {}
    for _, row in ipairs(rows) do
        local at = recent[row.questID]
        if not at or (now - at) >= seconds then
            fresh[#fresh + 1] = row
        end
    end
    return fresh
end

return Plan
