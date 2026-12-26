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

--- True when the log would show the quest grey: the game says it is trivial, or its level is more than
--- `greenRange` below the player. A level of 0 or less is not a low-level quest (scaling and unknown levels).
function Plan.tooLow(quest, playerLevel, greenRange)
    if quest.trivial == true then
        return true
    end
    local level = quest.level
    if type(level) ~= "number" or level <= 0 then
        return false
    end
    if type(playerLevel) ~= "number" or type(greenRange) ~= "number" then
        return false
    end
    return (playerLevel - level) > greenRange
end

--- Drop a grey or low-level quest. One that is ready to hand in stays, and so does one the game will not abandon.
function Plan.shouldDrop(quest, playerLevel, greenRange)
    if quest.complete == true or quest.canAbandon == false then
        return false
    end
    return Plan.tooLow(quest, playerLevel, greenRange)
end

--- Lowest level first, so the most outdated quest goes when the game only allows one abandon per key press.
function Plan.questsToDrop(quests, playerLevel, greenRange)
    local drop, kept = {}, {}
    for _, quest in ipairs(quests) do
        if quest.complete == true and Plan.tooLow(quest, playerLevel, greenRange) then
            kept[#kept + 1] = quest
        elseif Plan.shouldDrop(quest, playerLevel, greenRange) then
            drop[#drop + 1] = quest
        end
    end
    table.sort(drop, function(a, b)
        return (a.level or 0) < (b.level or 0)
    end)
    return drop, kept
end

-- Drop groups, first to last. A player can reorder this. Each quest belongs to one group, decided below,
-- so moving "pvp" later keeps every PvP quest with that group.
local DEFAULT_ORDER = {
    "grey",
    "pvp",
    "profession",
    "dungeon",
    "zone",
    "away",
    "green",
    "yellow",
    "orange",
    "red",
}

local KIND_LABEL = {
    grey = "grey",
    pvp = "pvp",
    profession = "profession",
    dungeon = "dungeon",
    zone = "named zone",
    away = "another zone",
    green = "green",
    yellow = "yellow",
    orange = "orange",
    red = "red",
}

local KIND_ALIAS = {
    gray = "grey",
    another = "away",
}

local KIND = {}
for _, kind in ipairs(DEFAULT_ORDER) do
    KIND[kind] = true
end

-- The quest log's colours from the level gap the client has used for years.
local RED_AT = 5
local ORANGE_AT = 3
local YELLOW_AT = -2

local TAG_NAMES = {
    pvp = { "PvP" },
    profession = { "Profession" },
    instance = { "Dungeon", "Raid", "Raid10", "Raid25", "Heroic", "Scenario", "Delve" },
    legendary = { "Legendary" },
}

--- A fresh copy, so a saved list can be reordered without changing the starting one.
function Plan.defaultOrder()
    local copy = {}
    for index, kind in ipairs(DEFAULT_ORDER) do
        copy[index] = kind
    end
    return copy
end

function Plan.kindLabel(kind)
    return KIND_LABEL[kind] or kind
end

--- "gray" and "another" are accepted. Anything else unknown stays unknown.
function Plan.resolveKind(name)
    if type(name) ~= "string" then
        return nil
    end
    local kind = name:lower()
    kind = KIND_ALIAS[kind] or kind
    if KIND[kind] then
        return kind
    end
    return nil
end

--- Keep a saved order, drop names that are not groups, and put any new group on the end.
function Plan.normalizeOrder(order)
    local seen, result = {}, {}
    if type(order) == "table" then
        for _, name in ipairs(order) do
            local kind = Plan.resolveKind(name)
            if kind and not seen[kind] then
                seen[kind] = true
                result[#result + 1] = kind
            end
        end
    end
    for _, kind in ipairs(DEFAULT_ORDER) do
        if not seen[kind] then
            result[#result + 1] = kind
        end
    end
    return result
end

--- Move one group up, down, or to a 1-based place. The returned list is always a full order.
function Plan.moveKind(order, name, where)
    local updated = Plan.normalizeOrder(order)
    local kind = Plan.resolveKind(name)
    if not kind then
        return updated, "unknown"
    end
    local index
    for place, id in ipairs(updated) do
        if id == kind then
            index = place
            break
        end
    end
    local dest
    if where == "up" then
        dest = index - 1
    elseif where == "down" then
        dest = index + 1
    elseif type(where) == "number" then
        dest = math.floor(where)
    else
        return updated, "bad"
    end
    if dest < 1 then
        dest = 1
    end
    if dest > #updated then
        dest = #updated
    end
    if dest ~= index then
        table.remove(updated, index)
        table.insert(updated, dest, kind)
    end
    return updated, dest == index and "same" or "ok"
end

local function trimmed(name)
    if type(name) ~= "string" then
        return ""
    end
    return name:match("^%s*(.-)%s*$") or ""
end

--- The header title contains a saved zone name. Matching is case-insensitive and plain.
function Plan.zoneListed(zone, zones)
    local haystack = trimmed(zone):lower()
    if haystack == "" or type(zones) ~= "table" then
        return false
    end
    for _, name in ipairs(zones) do
        local needle = trimmed(name):lower()
        if needle ~= "" and haystack:find(needle, 1, true) then
            return true
        end
    end
    return false
end

function Plan.addZone(zones, name)
    if type(zones) ~= "table" then
        zones = {}
    end
    name = trimmed(name)
    if name == "" then
        return zones, "empty"
    end
    local key = name:lower()
    for _, existing in ipairs(zones) do
        if type(existing) == "string" and existing:lower() == key then
            return zones, "have"
        end
    end
    zones[#zones + 1] = name
    return zones, "ok"
end

--- Remove the one saved name that contains this text. Two matches are left for the player to pick.
function Plan.removeZone(zones, name)
    if type(zones) ~= "table" then
        zones = {}
    end
    local needle = trimmed(name):lower()
    if needle == "" then
        return zones, "empty"
    end
    local hits = {}
    for index, existing in ipairs(zones) do
        if type(existing) == "string" and existing:lower():find(needle, 1, true) then
            hits[#hits + 1] = index
        end
    end
    if #hits == 0 then
        return zones, "missing"
    end
    if #hits > 1 then
        return zones, "many"
    end
    table.remove(zones, hits[1])
    return zones, "ok"
end

--- True when both names are known and neither contains the other. A missing name is not "somewhere else".
function Plan.outsideZone(zone, current)
    local here = trimmed(zone):lower()
    local player = trimmed(current):lower()
    if here == "" or player == "" or here == player then
        return false
    end
    if here:find(player, 1, true) or player:find(here, 1, true) then
        return false
    end
    return true
end

--- Red, orange, yellow, green, or grey from the level gap. No level means no colour.
function Plan.questColor(level, playerLevel, greenRange)
    if type(level) ~= "number" or level <= 0 then
        return nil
    end
    if type(playerLevel) ~= "number" or type(greenRange) ~= "number" then
        return nil
    end
    local gap = level - playerLevel
    if gap >= RED_AT then
        return "red"
    end
    if gap >= ORANGE_AT then
        return "orange"
    end
    if gap >= YELLOW_AT then
        return "yellow"
    end
    if (playerLevel - level) <= greenRange then
        return "green"
    end
    return "grey"
end

local function tagListed(tagID, tagName, names, enumTags)
    for _, name in ipairs(names) do
        if type(tagName) == "string" and tagName:lower() == name:lower() then
            return true
        end
        if type(enumTags) == "table" and tagID ~= nil and enumTags[name] == tagID then
            return true
        end
    end
    return false
end

--- Profession is a tradeskill line. There is no profession tag on this client; the name is only a fallback.
function Plan.tagFlags(tagID, tagName, tradeskill, enumTags)
    local profession = type(tradeskill) == "number" and tradeskill > 0
    if not profession then
        profession = tagListed(tagID, tagName, TAG_NAMES.profession, enumTags)
    end
    return {
        pvp = tagListed(tagID, tagName, TAG_NAMES.pvp, enumTags),
        profession = profession,
        instance = tagListed(tagID, tagName, TAG_NAMES.instance, enumTags),
        legendary = tagListed(tagID, tagName, TAG_NAMES.legendary, enumTags),
    }
end

--- The group this quest is dropped with, or nil when it stays. Tags win over colour, so a green PvP quest
--- stays in pvp when that group moves. Grey is the exception that still includes a quest you have started.
function Plan.dropKind(quest, ctx)
    if type(quest) ~= "table" or type(ctx) ~= "table" then
        return nil
    end
    if quest.complete == true or quest.canAbandon == false or quest.partyOn == true or quest.legendary == true then
        return nil
    end
    if Plan.tooLow(quest, ctx.playerLevel, ctx.greenRange) then
        return "grey"
    end
    if quest.progress == true then
        return nil
    end
    if quest.pvp then
        return "pvp"
    end
    if quest.profession then
        return "profession"
    end
    if quest.instance then
        return "dungeon"
    end
    if Plan.zoneListed(quest.zone, ctx.zones) then
        return "zone"
    end
    -- Colour and other zones need every objective still at zero. An unknown log stays put.
    if quest.progress ~= false then
        return nil
    end
    if Plan.outsideZone(quest.zone, ctx.currentZone) then
        return "away"
    end
    return Plan.questColor(quest.level, ctx.playerLevel, ctx.greenRange)
end

--- How many abandons leave one free slot. An unknown cap frees one slot. A log that already has room frees none.
function Plan.slotsNeeded(count, cap)
    if type(count) ~= "number" or count < 1 then
        return 0
    end
    if type(cap) ~= "number" or cap < 1 then
        return 1
    end
    local need = count - cap + 1
    if need < 1 then
        return 0
    end
    return need
end

local function byLevel(a, b)
    local aLevel = type(a.level) == "number" and a.level or 0
    local bLevel = type(b.level) == "number" and b.level or 0
    if aLevel ~= bLevel then
        return aLevel < bLevel
    end
    local aTitle = type(a.title) == "string" and a.title:lower() or ""
    local bTitle = type(b.title) == "string" and b.title:lower() or ""
    return aTitle < bTitle
end

--- Hand-ins that would have been dropped are counted so the chat can say they were left.
local function handInWouldDrop(quest, ctx)
    if quest.complete ~= true then
        return false
    end
    local standIn = {}
    for key, value in pairs(quest) do
        standIn[key] = value
    end
    standIn.complete = nil
    return Plan.dropKind(standIn, ctx) ~= nil
end

--- Every drop group that has a quest, in the player's order. Lowest level first inside a group.
function Plan.dropGroups(quests, ctx, order)
    local grouped, kept = {}, 0
    for _, quest in ipairs(quests or {}) do
        if handInWouldDrop(quest, ctx) then
            kept = kept + 1
        end
        local kind = Plan.dropKind(quest, ctx)
        if kind then
            grouped[kind] = grouped[kind] or {}
            local bucket = grouped[kind]
            bucket[#bucket + 1] = quest
        end
    end
    for _, bucket in pairs(grouped) do
        table.sort(bucket, byLevel)
    end
    local groups = {}
    for _, kind in ipairs(Plan.normalizeOrder(order)) do
        local bucket = grouped[kind]
        if bucket and #bucket > 0 then
            for _, quest in ipairs(bucket) do
                quest.reason = kind
            end
            groups[#groups + 1] = { kind = kind, quests = bucket }
        end
    end
    return groups, kept
end

--- Why every quest outside the drop groups stays, counted by reason, so a preview can account for the whole log.
function Plan.keptReasons(quests, ctx)
    local kept = { total = 0, handIn = 0, party = 0, started = 0, other = 0 }
    for _, quest in ipairs(quests or {}) do
        if not Plan.dropKind(quest, ctx) then
            local reason = "other"
            if quest.complete == true then
                reason = "handIn"
            elseif quest.partyOn == true then
                reason = "party"
            elseif quest.progress == true then
                reason = "started"
            end
            kept[reason] = kept[reason] + 1
            kept.total = kept.total + 1
        end
    end
    return kept
end

--- "keeping 5: 1 ready to hand in, 4 started." Nil when nothing is kept.
function Plan.keptText(kept)
    if kept.total == 0 then
        return nil
    end
    local parts = {}
    for _, row in ipairs({
        { kept.handIn, "ready to hand in" },
        { kept.party, "your party is on" },
        { kept.started, "started" },
        { kept.other, "not safe to drop" },
    }) do
        if row[1] > 0 then
            parts[#parts + 1] = ("%d %s"):format(row[1], row[2])
        end
    end
    return ("keeping %d: %s."):format(kept.total, table.concat(parts, ", "))
end

--- The first `need` quests in the player's group order. Lowest level first inside a group.
function Plan.questsToFree(quests, ctx, order, need)
    local groups, kept = Plan.dropGroups(quests, ctx, order)
    local drop = {}
    if type(need) ~= "number" or need < 1 then
        return drop, kept
    end
    for _, group in ipairs(groups) do
        for _, quest in ipairs(group.quests) do
            drop[#drop + 1] = quest
            if #drop >= need then
                return drop, kept
            end
        end
    end
    return drop, kept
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
