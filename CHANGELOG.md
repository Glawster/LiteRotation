# Changelog

## 0.7.0 - 2026-12-15

- Bag trim and party quests now live in LiteRotation. `/trash` frees a bag slot; `/qs` starts Party Sync and shares
  quests the game will share. The old BagTrim and QuestSync addons are retired.
- `/lrot`, `/trash` and `/qs` keep their own commands. Delete least valuable item and Share next quest stay the same
  key bindings.
- A keep list or quest toggles saved by the separate addons are not copied across. Set them again here.

## 0.6.0 - 2026-12-12

- Mage kit: Frostbolt, Fireball, Arcane Missiles, Fire Blast, Scorch,
  Pyroblast, Arcane Wrath, Frostfire Bolt, Ice Lance and your wand, with
  Presence of Mind and Missile Barrage. Arcane Blast is off by default.
- The icon lights up like an action button while the game holds the spell
  for your next swing (Maul, Heroic Strike) or is casting it. The highlight
  sits centred on the icon.
- The display is centred on the screen again: its saved spot is kept as an
  offset from the screen's centre, and an older saved spot is reset once.
  `/lrot center` moves it back.
- `/lrot version` prints the version the game loaded.
- Paladin: your seal is read from your buffs when the game shows them, and the
  seal you already have is never recommended again (another seal still is).

## 0.5.0

- The display is one icon: the next spell. Red while out of range, green while
  it isn't castable yet. The wait clock, mana potion, cooldown swirl and the
  two follow-up icons are gone; hover the unlocked display for the full plan.
- Hunter's Mark is recommended even when its tooltip names no number (its
  bonus comes from its rank).
- Hunter's Mark is no longer recommended again while it is up. Its two-minute
  bonus was valued in full when pricing mana, so every shot looked like a loss
  and the cheap re-mark won. An effect that is up and would gain nothing from
  a recast (a mark, a seal, a DoT refreshed early) is never recommended.
- Hunter's Mark is read from the target whenever the game shows its auras (out
  of combat at least), so a mark cast before a /reload counts. `/lrot probe`
  says whether the mark on your target is readable.
- Druid Bear: Demoralizing Roar and Enrage. Warrior: Demoralizing Shout.

## 0.4.1

- Out of range no longer shows the out-of-mana potion. The display keeps
  showing what to cast, tinted red, until you are in range; hovering it says
  "Out of range".

## 0.4.0

- Warrior and Shaman kits.
- Spells can share a cooldown (the Shaman's shocks).
- Tooltips: "weapon damage plus N" and "N% of your attack power" are read;
  attack power bonuses are found even with other numbers in the sentence.

## 0.3.0

- Out of mana shows a mana potion icon instead of the wait clock.
- `/lrot why` prints a decision log of your last 10 casts: what was recommended
  and why. `/lrot log` switches the log on or off (off by default).

## 0.2.0

- Paladin, Hunter and Druid kits.
- Energy, rage and combo points; weapon strikes, next-swing attacks, seals,
  range and reactive-spell checks.
- The repository is the addon folder (cloned into `_forever_/Interface/AddOns`).

## 0.1.0

- Warlock kit: look-ahead simulation scored by tooltip damage.
