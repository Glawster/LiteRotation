-- QuestSync/Events.lua
-- The frame only forwards game events. The decisions live in Core.lua.

local _, ns = ...
local QS = ns.QS

local frame = CreateFrame("Frame")
local events = {
    "ADDON_LOADED",
    "QUEST_ACCEPTED",
    "QUEST_ACCEPT_CONFIRM",
    "QUEST_DETAIL",
    "QUEST_SESSION_CREATED",
    "QUEST_SESSION_DESTROYED",
    "QUEST_SESSION_JOINED",
    "QUEST_SESSION_LEFT",
    "QUEST_SESSION_MEMBER_CONFIRM",
}
for _, event in ipairs(events) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, ...)
    QS.onEvent(event, ...)
end)
