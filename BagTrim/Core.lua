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
local QUALITY_EPIC = 4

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
        return
    end
    local target = BT.Candidates()[1]
    if not target then
        BT.Print("nothing safe to delete.")
        return
    end
    ClearCursor()
    C_Container.PickupContainerItem(target.bag, target.slot)
    -- Make sure the cursor holds what we chose before deleting, so a moved item is never destroyed by mistake.
    local cursorType, cursorID = GetCursorInfo()
    if cursorType ~= "item" or cursorID ~= target.itemID then
        ClearCursor()
        BT.Print("bags changed, try again.")
        return
    end
    local ok = pcall(DeleteCursorItem)
    if not ok then
        ClearCursor()
        BT.Print("the game refused the delete; use a key binding or type /trash.")
        return
    end
    BT.Print(("deleted %s x%d (%s)."):format(target.link, target.count, BT.Money(target.value)))
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name == "LiteRotation" then
        BT.DB()
        self:UnregisterEvent("ADDON_LOADED")
    end
end)
