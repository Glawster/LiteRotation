-- LiteRotation/UI.lua
-- One icon: the next spell to cast. Red while out of range, green while it is not castable yet (its cooldown or
-- power). While the game is holding that spell for the next swing (Maul) the icon shows the action bar's checked
-- highlight. Waits and out-of-mana pauses are not shown: the icon shows the spell they lead to. Drag to move while
-- unlocked; /lrot lock to lock it.

local _, ns = ...
local LR = ns.LR

local SIZE = 52

local function makeIcon(parent, size)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(size, size)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -1, 1)
    b.border:SetPoint("BOTTOMRIGHT", 1, -1)
    b.border:SetColorTexture(0, 0, 0, 0.8)
    -- The action bar's checked overlay: a bright frame while the spell is queued or being cast. The classic
    -- highlight is symmetric, so it sits centred on the icon (the retail icon-frame atlas is drawn off-centre).
    b.checked = b:CreateTexture(nil, "OVERLAY")
    b.checked:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    b.checked:SetBlendMode("ADD")
    b.checked:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.checked:SetSize(size, size)
    b.checked:Hide()
    b:Hide()
    return b
end

function LR:CreateUI()
    if self.UsesRotation and not self:UsesRotation() then
        return
    end
    local db = self.db
    local f = CreateFrame("Frame", "LiteRotationFrame", UIParent)
    f:SetSize(SIZE, SIZE)
    f:SetScale(db.scale or 1)
    LR:PlaceFrame(f)
    f:SetMovable(true)
    f:EnableMouse(not db.locked)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        LR:SaveFramePoint(frame)
    end)
    f:SetScript("OnEnter", function(frame)
        local r = LR.result
        if not r or not r.seq[1] then
            return
        end
        GameTooltip:SetOwner(frame, "ANCHOR_TOP")
        GameTooltip:AddLine("LiteRotation")
        if LR.lastSnap and LR.lastSnap.outOfRange then
            GameTooltip:AddLine("Out of range", 1, 0.35, 0.35)
        end
        for i, s in ipairs(r.seq) do
            if s.def.kind ~= "wait" then
                GameTooltip:AddLine(("%d. %s"):format(i, s.name or s.key), 1, 1, 1)
            end
        end
        GameTooltip:AddLine(("%.1f value/sec"):format(r.value), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", GameTooltip_Hide)
    -- The action bar lights its button on this event. Refresh so the highlight matches the key press, not the
    -- next simulation tick.
    f:RegisterEvent("ACTIONBAR_UPDATE_STATE")
    f:SetScript("OnEvent", function()
        LR:ShowResult(LR.result, LR.lastSnap)
    end)

    f.icon = makeIcon(f, SIZE)
    f.icon:SetPoint("CENTER", f, "CENTER", 0, 0)
    self.frame = f
end

-- The display is stored as its centre's offset from the screen's centre, so x = 0 is centred whatever the
-- frame's size or scale.
function LR:PlaceFrame(f)
    local p = self.db.point
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", p[4] or 0, p[5] or 0)
end

function LR:SaveFramePoint(f)
    local x, y = f:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    self.db.point = { "CENTER", "UIParent", "CENTER", x - ux / s, y - uy / s }
    self:PlaceFrame(f)
end

-- Back to the default spot: centred, below your character.
function LR:ResetPosition()
    local d = self.defaults.point
    self.db.point = { d[1], d[2], d[3], d[4], d[5] }
    if self.frame then
        self:PlaceFrame(self.frame)
    end
end

function LR:SetLocked(locked)
    self.db.locked = locked
    if self.frame then
        self.frame:EnableMouse(not locked)
    end
end

-- The first real spell of the planned line, skipping waits (the sim may wait for power or a cooldown first), and
-- whether the line waits before it.
local function nextSpell(result)
    for i, s in ipairs(result.seq) do
        if s.def.kind ~= "wait" then
            return s, i > 1
        end
    end
end

-- True when the game has accepted this spell and is still holding it: queued for the next swing (Maul, Heroic
-- Strike) or a cast in progress. That is the fact the action bar uses to keep the button checked. A name lookup
-- covers another rank of the same spell. False when it is not current; the caller treats an unreadable answer as
-- not current.
local function asked(fn, arg)
    if arg == nil then
        return nil
    end
    return LR.read(fn, arg)
end

local function spellIsCurrent(fn, s)
    if type(fn) ~= "function" then
        return nil
    end
    local on = asked(fn, s.id)
    if on == true or on == 1 then
        return true
    end
    local byName = asked(fn, s.name)
    if byName == true or byName == 1 then
        return true
    end
    if on == nil and byName == nil then
        return nil
    end
    return false
end

function LR.SpellIsCurrent(s)
    if not s then
        return false
    end
    local on = spellIsCurrent(C_Spell and C_Spell.IsCurrentSpell, s)
    if on == nil then
        on = spellIsCurrent(IsCurrentSpell, s)
    end
    return on == true
end

-- Not castable yet: the line waits first, its own cooldown outlasts the GCD or cast under way, or power is short.
local function notReady(s, waits, snap)
    if waits then
        return true
    end
    if not snap then
        return false
    end
    local cd = snap.cds[s.cdKey or s.key] or 0
    return cd > (snap.ready or 0) + 0.05 or (s.cost or 0) > (snap.power or 0)
end

function LR:ShowResult(result, snap)
    local f = self.frame
    if not f then
        return
    end
    local b = f.icon
    local s, waits = nil, false
    if result then
        s, waits = nextSpell(result)
    end
    if not s then
        b:Hide()
        return
    end
    b.tex:SetTexture(s.icon or 134400)
    if snap and snap.outOfRange then
        b.tex:SetVertexColor(1, 0.35, 0.35) -- out of range: red
    elseif notReady(s, waits, snap) then
        b.tex:SetVertexColor(0.35, 1, 0.35) -- not castable yet (cooldown or power): green
    else
        b.tex:SetVertexColor(1, 1, 1)
    end
    b.checked:SetShown(LR.SpellIsCurrent(s))
    b:Show()
end
