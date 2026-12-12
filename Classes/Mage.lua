-- LiteRotation/Classes/Mage.lua
-- The Mage kit. Rank IDs, fallback costs and cast times are WoW Forever's, as recorded in Hekili_Mage/Mage.lua
-- (Arcane Wrath, Frostfire Bolt, Ice Lance and Arcane Blast are Forever's own). Damage comes from the tooltips.
--
-- Fireball and Pyroblast leave a short burn on the target (Fireball's lasts 4, 6 or 8 s by rank, Pyroblast's 12 s).
-- Arcane Missiles is a channel of 3, 4 or 5 s by rank; its tooltip gives the damage a second. Fire Blast and Ice
-- Lance share one cooldown. Presence of Mind makes the next cast instant and Missile Barrage makes Arcane Missiles
-- free, when the player's auras are readable.
--
-- Off by default: Arcane Blast (each cast raises the next one's cost; the stacks are not modelled).
-- Not modelled: AoE and close-range spells (Arcane Explosion, Cone of Cold, Blast Wave, Blizzard, Flamestrike, Frost
-- Nova: they have no target to range-check), Evocation, the armors and shields, Clearcasting, Heating Up, Fingers of
-- Frost, Arcane Power, Combustion.

local _, ns = ...
local LR = ns.LR
local T = ns.Tooltip
local N, num = T.N, T.num

local MISSILES_TIME = { 3, 4, 5, 5, 5, 5, 5, 5 }

-- Arcane Missiles: "causing 26 Arcane damage each second for 3 sec" (or "every 1 sec"). The general parse reads the
-- per-missile number as a direct hit too; a channel's total is the per-second damage times its length.
local function missilesParse(s, text)
    local t = (text or ""):gsub("[\r\n]+", " ")
    local dur = MISSILES_TIME[s.rank] or 5
    s.def.channel = dur -- only your highest rank is ever scanned
    local per = t:match(N .. "[%a ]-damage each second") or t:match(N .. "[%a ]-damage every 1 sec")
    if per then
        s.dot, s.dotDur = num(per) * dur, dur
    elseif s.direct and not s.dot then
        s.dot, s.dotDur = s.direct * dur, dur -- "causing 26 Arcane damage" a missile, one a second
    end
    s.direct = nil
    s.tipOk = s.dot ~= nil
    s.fullCost = s.cost
end

LR:RegisterKit("MAGE", {
    spells = {
        frostbolt = {
            kind = "spell",
            ranks = { 116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304 },
            cost = { 25, 35, 50, 65, 100, 130, 160, 195, 225, 260, 290 },
            cast = { 1.5, 1.8, 2.2, 2.6, 3, 3, 3, 3, 3, 3, 3 },
            travel = true,
        },
        fireball = {
            kind = "spell",
            ranks = { 133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306 },
            cost = { 30, 45, 65, 95, 140, 185, 220, 260, 305, 350, 395, 410 },
            cast = { 1.5, 2, 2.5, 3, 3.5, 3.5, 3.5, 3.5, 3.5, 3.5, 3.5, 3.5 },
            debuff = "fireball",
            dotDur = { 4, 6, 6, 8, 8, 8, 8, 8, 8, 8, 8, 8 },
            travel = true,
        },
        arcane_missiles = {
            kind = "channel",
            ranks = { 5143, 5144, 5145, 8416, 8417, 10211, 10212, 25345 },
            cost = { 85, 140, 235, 320, 410, 500, 595, 655 },
            channel = 5, -- set from your rank by missilesParse
            parse = missilesParse,
        },
        fire_blast = {
            kind = "spell",
            ranks = { 2136, 2137, 2138, 8412, 8413, 10197, 10199 },
            cost = { 40, 75, 115, 165, 220, 280, 340 },
            cast = 0,
            cd = 8,
            cdGroup = "fire_blast", -- shared with Ice Lance
        },
        scorch = {
            kind = "spell",
            ranks = { 2948, 8444, 8445, 8446, 10205, 10206, 10207 },
            cost = { 50, 65, 80, 100, 115, 135, 150 },
            cast = 1.5,
        },
        pyroblast = {
            kind = "spell",
            ranks = { 11366, 12505, 12522, 12523, 12524, 12525, 12526, 18809 },
            cost = { 125, 150, 195, 240, 285, 335, 385, 440 },
            cast = 6,
            debuff = "pyroblast",
            dotDur = 12,
            travel = true,
        },
        arcane_wrath = { -- Forever's own
            kind = "spell",
            ranks = { 1326079, 1326080, 1326081, 1326082 },
            cost = { 140, 220, 305, 395 },
            cast = 3.5,
            cd = 6,
            travel = true,
        },
        frostfire_bolt = { -- Forever's own
            kind = "spell",
            ranks = { 401502, 1237312, 1237313 },
            cost = { 205, 285, 370 },
            cast = 3,
            debuff = "frostfire_bolt", -- counts its burn if the tooltip names one
            travel = true,
        },
        ice_lance = { -- Forever's own
            kind = "spell",
            ranks = { 1312002, 400640, 1240044, 1240045, 1240046, 1240047 },
            cost = { 45, 55, 70, 105, 120, 160 },
            cast = 0,
            cd = 8,
            cdGroup = "fire_blast",
            travel = true,
        },
        arcane_blast = { -- Forever's own
            kind = "spell",
            ranks = { 400574, 1239696, 1239697, 1239699, 1239700 },
            cast = 1.5,
        },
        shoot = {
            kind = "wand",
            ranks = { 5019 },
            cost = 0,
            cast = 0,
            gcd = false,
            prepare = function(s)
                s.tipOk = true -- its damage is the wand's, read at each update
            end,
        },
    },

    defaultsOff = { arcane_blast = true },

    -- Presence of Mind: the next cast is instant. Missile Barrage: Arcane Missiles costs nothing.
    procs = { presence_of_mind = 12043, missile_barrage = 400589 },

    Snapshot = function(snap, _, lr)
        if snap.procs.presence_of_mind then
            for _, s in ipairs(lr.spells or {}) do
                if s.def.kind == "spell" then
                    s.castNow = 0
                end
            end
        end
        local missiles = lr.spellByKey and lr.spellByKey.arcane_missiles
        if missiles and missiles.fullCost then
            missiles.cost = snap.procs.missile_barrage and 0 or missiles.fullCost
        end
    end,
})
