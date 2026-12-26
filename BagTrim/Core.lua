-- BagTrim core: find the least valuable item in the bags and delete it.
-- Value is vendor sell price x stack size, weighted up for crafting, food and cooking items so they are
-- kept over other items of similar value (see BT.TIER_WEIGHTS). Anything that could be costly to lose is never a candidate
-- (see IsProtected), so "least valuable" means "cheapest thing you could sell".

BagTrim = BagTrim or {}
local BT = BagTrim

-- Item class IDs (Classic numbering, which Forever uses).
local CLASS_CONSUMABLE, SUBCLASS_FOOD_DRINK = 0, 5
local CLASS_TRADE_GOODS, SUBCLASS_COOKING = 7, 8 -- trade goods are crafting materials; subclass 8 is meat for cooking
local CLASS_REAGENT = 5 -- class reagents: Ankh, Light Feather, Flash Powder, runes...
local CLASS_PROJECTILE = 6 -- arrows and bullets
local CLASS_QUEST = 12
-- Forever files some class reagents (Light Feather, Ankh...) as Miscellaneous > Reagent instead of class 5.
local CLASS_MISC, SUBCLASS_MISC_REAGENT = 15, 1
local CLASS_WEAPON, SUBCLASS_FISHING_POLE = 2, 20
local QUALITY_EPIC = 4

-- Tools a profession needs in your bags. The game files them as plain weapons or crafting materials worth a few
-- copper, so by price alone they would be among the first to go.
local PROFESSION_TOOLS = {
    [6218] = true, -- Runed Copper Rod
    [6339] = true, -- Runed Silver Rod
    [11130] = true, -- Runed Golden Rod
    [11145] = true, -- Runed Truesilver Rod
    [16207] = true, -- Runed Arcanite Rod
    [2901] = true, -- Mining Pick
    [1819] = true, -- Gouging Pick
    [7005] = true, -- Skinning Knife
    [2709] = true, -- Pip's Skinner
    [5956] = true, -- Blacksmith Hammer
    [6219] = true, -- Arclight Spanner
    [10498] = true, -- Gyromatic Micro-Adjustor
    [9149] = true, -- Philosopher's Stone
}

-- Newer clients dropped the global GetItemInfo; shared with Commands.lua.
BT.GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfo = BT.GetItemInfo

-- Saved variables are ready only after ADDON_LOADED; until then use an empty keep list.
function BT.DB()
    BagTrimDB = BagTrimDB or {}
    BagTrimDB.keep = BagTrimDB.keep or {}
    return BagTrimDB
end

-- Why an item must never be deleted, or nil when it may be. The reason is shown by /trash peek.
function BT.IsProtected(slotInfo, sellPrice, classID, quality, subclassID)
    if slotInfo.isLocked then
        return "locked"
    end
    if BT.DB().keep[slotInfo.itemID] then
        return "on keep list"
    end
    -- No vendor price covers the hearthstone, quest items, soul shards and keys: they can't be valued.
    if not sellPrice or sellPrice <= 0 then
        return "no sell price"
    end
    if classID == CLASS_QUEST then
        return "quest item"
    end
    if classID == CLASS_REAGENT or (classID == CLASS_MISC and subclassID == SUBCLASS_MISC_REAGENT) then
        return "class reagent"
    end
    if classID == CLASS_PROJECTILE then
        return "ammo"
    end
    if PROFESSION_TOOLS[slotInfo.itemID] or (classID == CLASS_WEAPON and subclassID == SUBCLASS_FISHING_POLE) then
        return "profession tool"
    end
    if (quality or 0) >= QUALITY_EPIC then
        return "epic or better"
    end
    return nil
end

-- Groups weight the price instead of ordering strictly: crafting is kept over food, food over cooking, and
-- all three over other items, but only while prices are close. A 45c claw (x4 = 180c) still goes before a
-- 5s cape. Everything stays deletable.
BT.TIER_NAMES = { [0] = "other", [1] = "cooking", [2] = "food", [3] = "crafting" }
BT.TIER_WEIGHTS = { [0] = 1, [1] = 2, [2] = 3, [3] = 4 }

-- Food and drink: the Food & Drink subclass, or a consumable whose use spell is Food or Drink
-- (some Classic data files food under the plain consumable subclass).
local function IsFood(itemID, classID, subclassID)
    if classID ~= CLASS_CONSUMABLE then
        return false
    end
    if subclassID == SUBCLASS_FOOD_DRINK then
        return true
    end
    local GetItemSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    local spell = GetItemSpell and GetItemSpell(itemID)
    return spell == "Food" or spell == "Drink"
end

function BT.Tier(itemID, classID, subclassID)
    if classID == CLASS_TRADE_GOODS then
        return subclassID == SUBCLASS_COOKING and 1 or 3
    end
    if IsFood(itemID, classID, subclassID) then
        return 2
    end
    return 0
end

-- Every deletable item in the normal bags, in delete order: lowest weighted value (price x group weight) first.
-- Special bags (soul bags, quivers, herb bags) are skipped, like Scrap does.
function BT.Candidates()
    local list = {}
    for bag = 0, NUM_BAG_SLOTS do
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        if family == 0 then
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID then
                    -- Item info can be missing if the client hasn't cached it yet; skip rather than guess.
                    local name, _, quality, _, _, _, _, _, _, _, sellPrice, classID, subclassID =
                        GetItemInfo(info.itemID)
                    if name and not BT.IsProtected(info, sellPrice, classID, quality, subclassID) then
                        local count = info.stackCount or 1
                        list[#list + 1] = {
                            bag = bag,
                            slot = slot,
                            itemID = info.itemID,
                            link = info.hyperlink or name,
                            count = count,
                            quality = quality or 0,
                            value = sellPrice * count,
                            tier = BT.Tier(info.itemID, classID, subclassID),
                        }
                        local entry = list[#list]
                        entry.score = entry.value * BT.TIER_WEIGHTS[entry.tier]
                    end
                end
            end
        end
    end
    -- Lowest weighted value first. On a tie: the less-kept group, the lower quality, the smaller stack,
    -- then bag order, so the choice never depends on the sort's whims.
    table.sort(list, function(a, b)
        if a.score ~= b.score then
            return a.score < b.score
        end
        if a.tier ~= b.tier then
            return a.tier < b.tier
        end
        if a.quality ~= b.quality then
            return a.quality < b.quality
        end
        if a.count ~= b.count then
            return a.count < b.count
        end
        if a.bag ~= b.bag then
            return a.bag < b.bag
        end
        return a.slot < b.slot
    end)
    return list
end

function BT.Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99BagTrim|r " .. text)
end

-- A plain non-negative number, or nil when the answer is missing or hidden.
local function plainCount(n)
    if type(n) ~= "number" then
        return nil
    end
    local ok, fine = pcall(function()
        return n >= 0
    end)
    if not ok or not fine then
        return nil
    end
    return n
end

-- Empty slots in one bag, from the items actually there. nil when the bag will not say.
-- The slot just deleted still holds its item until the next bag update, so it counts as empty.
local function emptySlots(bag, slots, freedBag, freedSlot)
    local infoFn = C_Container.GetContainerItemInfo
    if type(infoFn) ~= "function" then
        return nil
    end
    local free = 0
    for slot = 1, slots do
        if bag == freedBag and slot == freedSlot then
            free = free + 1
        else
            local ok, info = pcall(infoFn, bag, slot)
            if not ok then
                return nil
            end
            local occupied = (type(info) == "table" and info.itemID ~= nil) or (type(info) ~= "table" and info ~= nil)
            if not occupied then
                free = free + 1
            end
        end
    end
    return free
end

--- Free and total slots across the backpack, the equipped bags, and the reagent bag when one is fitted.
--- freedBag/freedSlot is the slot a delete just emptied. The free-slot count can still say 0.
function BT.BagSpace(freedBag, freedSlot)
    if type(C_Container) ~= "table" or type(C_Container.GetContainerNumSlots) ~= "function" then
        return nil, nil
    end
    local last = type(NUM_BAG_SLOTS) == "number" and NUM_BAG_SLOTS or 4
    local free, total = 0, 0
    -- Bag 5 is the retail reagent bag. A client without it returns no slots.
    for bag = 0, math.max(last, 5) do
        local okSlots, slots = pcall(C_Container.GetContainerNumSlots, bag)
        slots = okSlots and plainCount(slots) or nil
        if slots and slots > 0 then
            total = total + slots
            local n = emptySlots(bag, slots, freedBag, freedSlot)
            if n == nil and type(C_Container.GetContainerNumFreeSlots) == "function" then
                local okFree, freeSlots = pcall(C_Container.GetContainerNumFreeSlots, bag)
                n = okFree and plainCount(freeSlots) or nil
                if bag == freedBag and freedSlot ~= nil then
                    n = (n or 0) + 1
                end
            end
            if n and n > 0 then
                if n > slots then
                    n = slots
                end
                free = free + n
            end
        end
    end
    if total < 1 then
        return nil, nil
    end
    return free, total
end

--- "64 of 80 bag slots used, 16 free."
function BT.SpaceLine(free, total)
    if type(free) ~= "number" or type(total) ~= "number" or total < 1 then
        return nil
    end
    if free < 0 then
        free = 0
    end
    if free > total then
        free = total
    end
    return ("%d of %d bag slots used, %d free."):format(total - free, total, free)
end

function BT.ReportSpace(freedBag, freedSlot)
    local line = BT.SpaceLine(BT.BagSpace(freedBag, freedSlot))
    if line then
        BT.Print(line)
    end
end

--- The next items /trash would delete. skipBag/skipSlot is the slot just deleted: the bag can still
--- report it until the next bag update.
function BT.ReportNext(skipBag, skipSlot)
    local list = BT.Candidates()
    if skipBag ~= nil then
        local rest = {}
        for _, c in ipairs(list) do
            if c.bag ~= skipBag or c.slot ~= skipSlot then
                rest[#rest + 1] = c
            end
        end
        list = rest
    end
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

function BT.Peek()
    BT.ReportSpace()
    BT.ReportNext()
end

-- Copper as "24g 6s 1c", each part in its coin's colour; zero parts are left out.
-- Our own formatter, because Forever has no GetCoinTextureString.
local COIN_PARTS = {
    { size = 10000, suffix = "g", colour = "ffd700" },
    { size = 100, suffix = "s", colour = "c7c7cf" },
    { size = 1, suffix = "c", colour = "eda55f" },
}

function BT.Money(copper)
    copper = math.floor(copper or 0)
    local parts = {}
    for _, coin in ipairs(COIN_PARTS) do
        local amount = math.floor(copper / coin.size)
        copper = copper - amount * coin.size
        if amount > 0 then
            parts[#parts + 1] = ("|cff%s%d%s|r"):format(coin.colour, amount, coin.suffix)
        end
    end
    if #parts == 0 then
        return "|cffeda55f0c|r"
    end
    return table.concat(parts, " ")
end

-- Delete the cheapest candidate. DeleteCursorItem is protected: it only works from a key press,
-- click or typed slash command, which is how this is always called.
function BT.DeleteCheapest()
    if InCombatLockdown() then
        BT.Print("not in combat.")
        BT.ReportSpace()
        return
    end
    local target = BT.Candidates()[1]
    if not target then
        BT.Print("nothing safe to delete.")
        BT.ReportSpace()
        return
    end
    ClearCursor()
    C_Container.PickupContainerItem(target.bag, target.slot)
    -- Make sure the cursor holds what we chose before deleting, so a moved item is never destroyed by mistake.
    local cursorType, cursorID = GetCursorInfo()
    if cursorType ~= "item" or cursorID ~= target.itemID then
        ClearCursor()
        BT.Print("bags changed, try again.")
        BT.ReportSpace()
        return
    end
    local ok = pcall(DeleteCursorItem)
    if not ok then
        ClearCursor()
        BT.Print("the game refused the delete; use a key binding or type /trash.")
        BT.ReportSpace()
        return
    end
    BT.Print(("deleted %s x%d (%s)."):format(target.link, target.count, BT.Money(target.value)))
    BT.ReportSpace(target.bag, target.slot)
    BT.ReportNext(target.bag, target.slot)
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name == "LiteRotation" then
        BT.DB()
        self:UnregisterEvent("ADDON_LOADED")
    end
end)
