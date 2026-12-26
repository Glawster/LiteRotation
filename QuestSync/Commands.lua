-- QuestSync/Commands.lua
--   /qs                     who is missing which of your quests, and whether Party Sync is on
--   /qs share               share every quest someone in the party lacks
--   /qs share <quest>       share one quest, by title fragment or id
--   /qs next                share the next missing quest (also the key binding)
--   /qs sync                ask the party to start the game's Party Sync
--   /qs stop                ask to turn Party Sync off
--   /qs clean               free one quest-log slot, in the drop order
--   /qs peek                show what each drop group would abandon, without dropping
--   /qs zone                list zones to drop; /qs zone <name> adds one; /qs zone remove <name>
--   /qs order               show the drop order; /qs order <group> up|down|<place>; /qs order reset
--   /qs auto                show auto-share, auto-accept and auto-join
--   /qs auto <which> [on|off]
--   /qs version             the version the game loaded

local _, ns = ...
local QS = ns.QS

BINDING_HEADER_QUESTSYNC = "QuestSync"
BINDING_NAME_QUESTSYNC_SHARE = "Share next quest"
BINDING_NAME_QUESTSYNC_CLEAN = "Free a quest slot"

SLASH_QUESTSYNC1, SLASH_QUESTSYNC2 = "/qs", "/questsync"
SlashCmdList["QUESTSYNC"] = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "status" then
        QS.status()
    elseif cmd == "share" then
        if rest == "" then
            QS.shareMissing()
        else
            QS.shareNamed(rest)
        end
    elseif cmd == "next" then
        QS.shareNext()
    elseif cmd == "sync" or cmd == "start" then
        QS.startSync()
    elseif cmd == "stop" then
        QS.stopSync()
    elseif cmd == "clean" then
        QS.clean()
    elseif cmd == "peek" then
        QS.peek()
    elseif cmd == "zone" then
        QS.zoneCommand(rest)
    elseif cmd == "order" then
        QS.orderCommand(rest)
    elseif cmd == "auto" then
        local which, mode = rest:match("^(%S*)%s*(%S*)$")
        which, mode = (which or ""):lower(), (mode or ""):lower()
        if which == "" then
            QS.showAuto()
        else
            QS.toggle(which, mode)
        end
    elseif cmd == "version" then
        QS.version()
    else
        QS.chat(
            "/qs status; /qs share [quest]; /qs next; /qs sync; /qs stop; /qs clean; /qs peek; /qs zone; /qs order; /qs auto; /qs version."
        )
    end
end
