-- BagTrim slash commands and key binding labels.
--   /trash               delete the least valuable item
--   /trash peek          show the next few items /trash would delete, without deleting
--   /trash keep <items>  shift-click one or more items in: adds each to the keep list (never deleted)
--   /trash remove <items> takes each item off the keep list
--   /trash keep          list the keep list
--   /trash version       print the version the game loaded

local BT = BagTrim

BINDING_HEADER_BAGTRIM = "BagTrim"
BINDING_NAME_BAGTRIM_DELETE = "Delete least valuable item"

local function Peek()
    local list = BT.Candidates()
    if #list == 0 then
        BT.Print("nothing safe to delete.")
        return
    end
    BT.Print("next to go:")
    for i = 1, math.min(5, #list) do
        local c = list[i]
        BT.Print(("%d. %s x%d (%s, %s)"):format(i, c.link, c.count, BT.Money(c.value), BT.TIER_NAMES[c.tier]))
    end
end

-- Item IDs named in the text: every shift-clicked link, or else plain numbers. Each ID once, in order.
local function ItemIDs(text)
    local ids, seen = {}, {}
    local function add(idText)
        local id = tonumber(idText)
        if id and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    for idText in (text or ""):gmatch("item:(%d+)") do
        add(idText)
    end
    -- Links carry other numbers too, so plain IDs are read only when there are no links.
    if #ids == 0 then
        for idText in (text or ""):gmatch("%d+") do
            add(idText)
        end
    end
    return ids
end

local function ListKeep()
    local any = false
    for id in pairs(BT.DB().keep) do
        local _, link = BT.GetItemInfo(id)
        BT.Print("keeping " .. (link or ("item " .. id)))
        any = true
    end
    if not any then
        BT.Print("keep list is empty. Use /trash keep and shift-click items.")
    end
end

-- Put each named item on the keep list (protect = true) or take it off (protect = false).
-- Repeating an item never undoes it: keep only adds, remove only removes.
local function SetKept(arg, protect)
    local keep = BT.DB().keep
    local ids = ItemIDs(arg)
    if #ids == 0 then
        if protect then
            ListKeep()
        else
            BT.Print("shift-click the items to remove after /trash remove.")
        end
        return
    end
    for _, itemID in ipairs(ids) do
        local _, link = BT.GetItemInfo(itemID)
        local name = link or ("item " .. itemID)
        if protect then
            BT.Print(("%s %s."):format(name, keep[itemID] and "is already kept" or "added to the keep list"))
            keep[itemID] = true
        else
            BT.Print(
                ("%s %s."):format(name, keep[itemID] and "removed from the keep list" or "was not on the keep list")
            )
            keep[itemID] = nil
        end
    end
end

-- The version from the .toc the game loaded, so a stale deploy shows up.
local function AddonVersion()
    local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return getMetadata and getMetadata("LiteRotation", "Version") or "unknown"
end

SLASH_BAGTRIM1, SLASH_BAGTRIM2 = "/trash", "/bagtrim"
SlashCmdList["BAGTRIM"] = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" then
        BT.DeleteCheapest()
    elseif cmd == "peek" then
        Peek()
    elseif cmd == "keep" then
        SetKept(rest, true)
    elseif cmd == "remove" then
        SetKept(rest, false)
    elseif cmd == "version" then
        BT.Print("version " .. AddonVersion() .. ".")
    else
        BT.Print(
            "/trash deletes the cheapest item; /trash peek; /trash keep or /trash remove <shift-click items>; /trash version."
        )
    end
end
