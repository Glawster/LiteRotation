-- QuestSync/Core.lua
-- Glue over two things the Forever client already does:
--   Party Sync (C_QuestSession) keeps the party's quests on the furthest-behind member.
--   Quest sharing (C_QuestLog.IsPushableQuest + QuestLogPushQuest) offers a quest you have.
-- QuestSync chooses when to ask. It does not keep its own copy of anyone's quest log.

local _, ns = ...
local QS = {}
ns.QS = QS
_G.QuestSync = QS

local Plan = ns.Plan

-- One second apart: the other player's accept window only holds one quest, and a second share replaces it.
QS.SHARE_GAP = 1
-- Long enough for a share to be accepted and for IsUnitOnQuest to catch up, short enough to retry a decline.
QS.RECENT_SECONDS = 30

QS.queue = {}
QS.recent = {}
QS.sharedToUs = {} -- quests just taken from a player; the matching QUEST_ACCEPTED must not be shared back
QS.accepting = {}
QS.acceptFailed = {}
QS.pumping = false
QS.joinSent = false

local DEFAULTS = {
    autoShare = true, -- offer a quest to the party when you accept it
    autoAccept = true, -- take a quest a player shares, and leave NPC and item quests alone
    autoJoin = false, -- Party Sync rewrites the log, so the game's own prompt stays unless this is on
}

local issecret = _G.issecretvalue or function()
    return false
end

---------------------------------------------------------------------------------------------------------------------
-- chat and settings
---------------------------------------------------------------------------------------------------------------------

function QS.chat(fmt, ...)
    local text = fmt
    -- A quest title with a % must not throw out of the chat line.
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, fmt, ...)
        text = ok and formatted or fmt
    end
    DEFAULT_CHAT_FRAME:AddMessage("|cffffcc66QuestSync|r " .. text)
end

function QS.db()
    QuestSyncDB = QuestSyncDB or {}
    for key, value in pairs(DEFAULTS) do
        if QuestSyncDB[key] == nil then
            QuestSyncDB[key] = value
        end
    end
    return QuestSyncDB
end

function QS.version()
    local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = getMetadata and getMetadata("LiteRotation", "Version") or "unknown"
    QS.chat("version %s.", version)
end

---------------------------------------------------------------------------------------------------------------------
-- game reads
---------------------------------------------------------------------------------------------------------------------

local function plain(value)
    if issecret(value) then
        return nil
    end
    return value
end

--- First two results of fn, or nils when the call errors or the value is secret. Forever hides some unit data.
function QS.read(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, first, second = pcall(fn, ...)
    if not ok then
        return nil
    end
    return plain(first), plain(second)
end

local function field(tableValue, key)
    if type(tableValue) ~= "table" or issecret(tableValue) then
        return nil
    end
    local ok, value = pcall(function()
        return tableValue[key]
    end)
    if not ok then
        return nil
    end
    return plain(value)
end

--- Party or raid members other than the player. Party Sync itself refuses a raid; sharing does not.
function QS.partyMembers()
    local members = {}
    if not QS.read(IsInGroup) then
        return members
    end
    local raid = QS.read(IsInRaid)
    local count = raid and (QS.read(GetNumGroupMembers) or 0) or (QS.read(GetNumSubgroupMembers) or 0)
    for i = 1, count do
        local unit = raid and ("raid" .. i) or ("party" .. i)
        if not QS.read(UnitIsUnit, unit, "player") then
            local name, realm = QS.read(UnitName, unit)
            if name and realm and realm ~= "" then
                name = name .. "-" .. realm
            end
            if name then
                members[#members + 1] = { unit = unit, name = name }
            end
        end
    end
    return members
end

-- Collapsed zone headers hide their quests from GetInfo. Open them for the scan, then close the same titles.
local function expandHeaders()
    local titles = {}
    if type(ExpandQuestHeader) ~= "function" then
        return titles
    end
    local index, guard = 1, 0
    while guard < 500 do
        guard = guard + 1
        local num = QS.read(C_QuestLog.GetNumQuestLogEntries) or 0
        if index > num then
            break
        end
        local info = QS.read(C_QuestLog.GetInfo, index)
        if field(info, "isHeader") and field(info, "isCollapsed") then
            local title = field(info, "title")
            if title then
                titles[#titles + 1] = title
            end
            pcall(ExpandQuestHeader, index)
        end
        index = index + 1
    end
    return titles
end

local function restoreHeaders(titles)
    if #titles == 0 or type(CollapseQuestHeader) ~= "function" then
        return
    end
    local wanted = {}
    for _, title in ipairs(titles) do
        wanted[title] = true
    end
    local num = QS.read(C_QuestLog.GetNumQuestLogEntries) or 0
    for index = num, 1, -1 do
        local info = QS.read(C_QuestLog.GetInfo, index)
        local title = field(info, "title")
        if field(info, "isHeader") and title and wanted[title] and not field(info, "isCollapsed") then
            pcall(CollapseQuestHeader, index)
        end
    end
end

function QS.quests()
    if type(C_QuestLog) ~= "table" then
        return {}
    end
    local collapsed = expandHeaders()
    local list = {}
    local num = QS.read(C_QuestLog.GetNumQuestLogEntries) or 0
    for index = 1, num do
        local info = QS.read(C_QuestLog.GetInfo, index)
        local questID = field(info, "questID")
        local title = field(info, "title")
        -- Headers, hidden tracking quests and world quests are not things you hand to a party.
        local skip = field(info, "isHeader")
            or field(info, "isHidden")
            or field(info, "isTask")
            or field(info, "isBounty")
            or field(info, "isInternalOnly")
        if questID and questID > 0 and title and not skip then
            list[#list + 1] = {
                questID = questID,
                title = title,
                pushable = QS.read(C_QuestLog.IsPushableQuest, questID) == true,
            }
        end
    end
    restoreHeaders(collapsed)
    return list
end

--- true, false, or nil when the client will not say. nil is not the same as "they don't have it".
function QS.memberOnQuest(unit, questID)
    local on = QS.read(C_QuestLog and C_QuestLog.IsUnitOnQuest, unit, questID)
    if on == true then
        return true
    end
    if on == false then
        return false
    end
    return nil
end

function QS.review()
    local members = QS.partyMembers()
    local names, units = {}, {}
    for _, member in ipairs(members) do
        names[#names + 1] = member.name
        units[member.name] = member.unit
    end
    return Plan.classify(QS.quests(), names, function(name, questID)
        local unit = units[name]
        if not unit then
            return nil
        end
        return QS.memberOnQuest(unit, questID)
    end)
end

---------------------------------------------------------------------------------------------------------------------
-- sharing
---------------------------------------------------------------------------------------------------------------------

--- Ask the game to share one quest. The selection is left on it: pushing reads the selected quest, and putting
--- the old selection back immediately can cancel the offer. Returns false when the call itself is refused.
function QS.pushQuest(questID)
    if type(C_QuestLog) ~= "table" or type(C_QuestLog.SetSelectedQuest) ~= "function" then
        return false
    end
    if type(QuestLogPushQuest) ~= "function" then
        return false
    end
    if not pcall(C_QuestLog.SetSelectedQuest, questID) then
        return false
    end
    return pcall(QuestLogPushQuest)
end

function QS.enqueue(rows)
    return Plan.queueAdd(QS.queue, rows)
end

local function markShared(questID)
    QS.recent[questID] = QS.read(GetTime) or 0
end

local function sayShare(item)
    if item.missing and #item.missing > 0 then
        QS.chat("sharing %s, missing from %s.", item.title, table.concat(item.missing, ", "))
    else
        QS.chat("sharing %s.", item.title)
    end
end

--- Send the next queued quest. `fromTimer` is set for the follow-ups: those are not a key press, and Forever
--- may only allow QuestLogPushQuest from a command, click or key binding.
function QS.pump(fromTimer)
    local item = Plan.queueTake(QS.queue)
    if not item then
        QS.pumping = false
        return
    end
    if not QS.read(IsInGroup) then
        QS.queue = {}
        QS.pumping = false
        QS.chat("left the group, stopped sharing.")
        return
    end
    if not QS.pushQuest(item.questID) then
        QS.pumping = false
        if fromTimer then
            table.insert(QS.queue, 1, item)
            QS.chat("type /qs share again to share %s. The game only shares from a command or a key.", item.title)
        else
            QS.queue = {}
            QS.chat("the game refused to share %s.", item.title)
        end
        return
    end
    markShared(item.questID)
    sayShare(item)
    if #QS.queue == 0 or type(C_Timer) ~= "table" or type(C_Timer.After) ~= "function" then
        QS.pumping = false
        if #QS.queue > 0 then
            QS.chat("type /qs share again for the next quest.")
        end
        return
    end
    QS.pumping = true
    C_Timer.After(QS.SHARE_GAP, function()
        QS.pump(true)
    end)
end

function QS.beginPump()
    if QS.pumping or #QS.queue == 0 then
        return
    end
    QS.pumping = true
    QS.pump(false)
end

function QS.freshShares()
    local shares = QS.review()
    return Plan.skipRecent(shares, QS.recent, QS.read(GetTime) or 0, QS.RECENT_SECONDS)
end

local function dropQueued(questID)
    local kept = {}
    for _, item in ipairs(QS.queue) do
        if item.questID ~= questID then
            kept[#kept + 1] = item
        end
    end
    QS.queue = kept
end

function QS.shareMissing()
    if not QS.read(IsInGroup) then
        QS.chat("join a party first.")
        return
    end
    local fresh = QS.freshShares()
    if #fresh == 0 then
        local shares = QS.review()
        if #shares == 0 then
            QS.chat("nobody is missing a quest the game will share.")
        else
            QS.chat("already sharing those. Name one to send it again: /qs share <quest>.")
        end
        return
    end
    local added = QS.enqueue(fresh)
    if #added == 0 then
        QS.chat("still sharing.")
        return
    end
    QS.beginPump()
end

function QS.shareNamed(query)
    if not QS.read(IsInGroup) then
        QS.chat("join a party first.")
        return
    end
    local quest, reason, many = Plan.matchQuest(QS.quests(), query)
    if reason == "many" then
        QS.chat('several quests match "%s":', query)
        for i = 1, math.min(8, #many) do
            QS.chat("%s (%d).", many[i].title, many[i].questID)
        end
        return
    end
    if not quest then
        QS.chat('no quest in your log matches "%s".', query)
        return
    end
    if not quest.pushable then
        QS.chat("the game will not share %s.", quest.title)
        return
    end
    local added = QS.enqueue({ { questID = quest.questID, title = quest.title, missing = {} } })
    if #added == 0 then
        QS.chat("already sharing %s.", quest.title)
        return
    end
    QS.beginPump()
end

--- One quest, from the key binding. Each press is a hardware event, so this still works if a timer cannot share.
function QS.shareNext()
    if not QS.read(IsInGroup) then
        QS.chat("join a party first.")
        return
    end
    local fresh = QS.freshShares()
    local row = fresh[1]
    if not row then
        QS.chat("nobody is missing a quest the game will share.")
        return
    end
    if not QS.pushQuest(row.questID) then
        QS.chat("the game refused to share %s.", row.title)
        return
    end
    markShared(row.questID)
    dropQueued(row.questID)
    sayShare(row)
end

function QS.onQuestAccepted(first, second)
    local questID = Plan.questAcceptedID(first, second)
    if not questID then
        return
    end
    if QS.sharedToUs[questID] then
        QS.sharedToUs[questID] = nil
        return
    end
    local saved = QS.db()
    if not Plan.shouldAutoShare(saved.autoShare, questID, QS.sharedToUs) then
        return
    end
    if not QS.read(IsInGroup) then
        return
    end
    if QS.read(C_QuestLog and C_QuestLog.IsPushableQuest, questID) ~= true then
        return
    end
    local title = QS.read(C_QuestLog.GetTitleForQuestID, questID) or ("quest " .. questID)
    QS.enqueue({ { questID = questID, title = title, missing = {} } })
    QS.beginPump()
end

---------------------------------------------------------------------------------------------------------------------
-- accepting a share
---------------------------------------------------------------------------------------------------------------------

function QS.offerFromPlayer()
    local guid = QS.read(UnitGUID, "questnpc")
    local isPlayer = QS.read(UnitIsPlayer, "questnpc")
    return Plan.offerFromPlayer(guid, isPlayer and true or false)
end

local function takeOffer(acceptFn)
    local questID = QS.read(GetQuestID)
    if not Plan.shouldAcceptOffer(QS.db().autoAccept, QS.offerFromPlayer()) then
        return
    end
    -- The detail event can fire again before the first accept returns. A second call would accept
    -- twice, or clear the mark that stops us offering the quest straight back.
    if questID and (QS.accepting[questID] or QS.sharedToUs[questID]) then
        return
    end
    if questID then
        QS.accepting[questID] = true
        QS.sharedToUs[questID] = true
    end
    local ok = pcall(acceptFn)
    if questID then
        QS.accepting[questID] = nil
    end
    if ok then
        return
    end
    local alreadyOn = questID and QS.read(C_QuestLog and C_QuestLog.IsOnQuest, questID)
    if questID then
        QS.sharedToUs[questID] = nil
    end
    if alreadyOn or (questID and QS.acceptFailed[questID]) then
        return
    end
    if questID then
        QS.acceptFailed[questID] = true
    end
    QS.chat("the game left the accept window up.")
end

function QS.acceptOffer()
    if type(AcceptQuest) == "function" then
        takeOffer(AcceptQuest)
    end
end

function QS.confirmOffer()
    if type(ConfirmAcceptQuest) == "function" then
        takeOffer(ConfirmAcceptQuest)
    end
end

---------------------------------------------------------------------------------------------------------------------
-- party sync
---------------------------------------------------------------------------------------------------------------------

function QS.sessionState()
    local session = C_QuestSession
    if type(session) ~= "table" or type(session.HasJoined) ~= "function" then
        return "unavailable"
    end
    if QS.read(session.HasJoined) then
        return "on"
    end
    if QS.read(session.Exists) then
        return "pending"
    end
    return "off"
end

function QS.startSync()
    local session = C_QuestSession
    if type(session) ~= "table" or type(session.RequestSessionStart) ~= "function" then
        QS.chat("this client has no Party Sync.")
        return
    end
    if QS.read(session.HasJoined) then
        QS.chat("Party Sync is already on.")
        return
    end
    if not QS.read(IsInGroup) then
        QS.chat("join a party first.")
        return
    end
    if QS.read(IsInRaid) then
        QS.chat("Party Sync does not run in a raid. Sharing still works.")
        return
    end
    if not QS.read(session.CanStart) then
        QS.chat("the game will not start Party Sync right now.")
        return
    end
    if not pcall(session.RequestSessionStart) then
        QS.chat("the game refused to start Party Sync.")
        return
    end
    QS.chat("asked the party to turn on Party Sync. Each member confirms on the game's prompt.")
end

function QS.stopSync()
    local session = C_QuestSession
    if type(session) ~= "table" or type(session.RequestSessionStop) ~= "function" then
        QS.chat("this client has no Party Sync.")
        return
    end
    if not QS.read(session.HasJoined) then
        QS.chat("Party Sync is not on.")
        return
    end
    if not QS.read(session.CanStop) then
        QS.chat("the game will not turn Party Sync off right now.")
        return
    end
    if not pcall(session.RequestSessionStop) then
        QS.chat("the game refused to turn Party Sync off.")
        return
    end
    QS.chat("asked to turn Party Sync off.")
end

--- Opt-in. The game's confirm dialog is the default, because Party Sync replaces your log until it ends.
function QS.maybeJoin()
    if QS.joinSent or not QS.db().autoJoin then
        return
    end
    local session = C_QuestSession
    if type(session) ~= "table" or type(session.SendSessionBeginResponse) ~= "function" then
        return
    end
    if QS.read(session.HasJoined) then
        return
    end
    local details = QS.read(session.GetSessionBeginDetails)
    local name = field(details, "name")
    if not name then
        return
    end
    if not pcall(session.SendSessionBeginResponse, true) then
        return
    end
    QS.joinSent = true
    QS.chat("joined %s's Party Sync.", name)
end

---------------------------------------------------------------------------------------------------------------------
-- status
---------------------------------------------------------------------------------------------------------------------

local SESSION_LINE = {
    on = "Party Sync is on",
    pending = "Party Sync is waiting for the party",
    off = "Party Sync is off",
    unavailable = "Party Sync is not on this client",
}

function QS.status()
    local saved = QS.db()
    QS.chat(
        "%s. Auto-share %s, auto-accept %s, auto-join %s.",
        SESSION_LINE[QS.sessionState()] or "Party Sync is off",
        saved.autoShare and "on" or "off",
        saved.autoAccept and "on" or "off",
        saved.autoJoin and "on" or "off"
    )
    if not QS.read(IsInGroup) then
        QS.chat("you are not in a party.")
        return
    end
    local shares, blocked = QS.review()
    if #shares == 0 and #blocked == 0 then
        QS.chat("the party is on every quest you have.")
        return
    end
    local shown = 0
    for _, row in ipairs(shares) do
        if shown >= 12 then
            break
        end
        shown = shown + 1
        if row.unknown then
            QS.chat("%s can be shared.", row.title)
        else
            QS.chat("%s is missing from %s.", row.title, table.concat(row.missing, ", "))
        end
    end
    if #shares - shown > 0 then
        QS.chat("and %d more.", #shares - shown)
    end
    if #shares > 0 then
        QS.chat("/qs share sends %s.", #shares == 1 and "it" or "them")
    end
    if #blocked > 0 then
        QS.chat("the game will not share %d %s someone is missing.", #blocked, #blocked == 1 and "quest" or "quests")
    end
end

local TOGGLES = { share = "autoShare", accept = "autoAccept", join = "autoJoin" }

function QS.showAuto()
    local saved = QS.db()
    QS.chat(
        "auto-share %s, auto-accept %s, auto-join %s.",
        saved.autoShare and "on" or "off",
        saved.autoAccept and "on" or "off",
        saved.autoJoin and "on" or "off"
    )
end

function QS.toggle(name, mode)
    local key = TOGGLES[name]
    if not key then
        QS.chat("use /qs auto share, /qs auto accept, or /qs auto join.")
        return
    end
    if mode ~= "" and mode ~= "on" and mode ~= "off" then
        QS.chat("use on or off.")
        return
    end
    local saved = QS.db()
    if mode == "on" then
        saved[key] = true
    elseif mode == "off" then
        saved[key] = false
    else
        saved[key] = not saved[key]
    end
    QS.chat("auto-%s is %s.", name, saved[key] and "on" or "off")
    if name == "join" and saved[key] then
        QS.maybeJoin()
    end
end

---------------------------------------------------------------------------------------------------------------------
-- events
---------------------------------------------------------------------------------------------------------------------

function QS.onEvent(event, ...)
    if event == "ADDON_LOADED" then
        if ... == "LiteRotation" then
            QS.db()
        end
    elseif event == "QUEST_DETAIL" then
        QS.acceptOffer()
    elseif event == "QUEST_ACCEPT_CONFIRM" then
        QS.confirmOffer()
    elseif event == "QUEST_ACCEPTED" then
        QS.onQuestAccepted(...)
    elseif event == "QUEST_SESSION_CREATED" or event == "QUEST_SESSION_MEMBER_CONFIRM" then
        QS.maybeJoin()
    elseif event == "QUEST_SESSION_JOINED" or event == "QUEST_SESSION_LEFT" or event == "QUEST_SESSION_DESTROYED" then
        QS.joinSent = false
    end
end
