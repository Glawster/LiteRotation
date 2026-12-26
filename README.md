# LiteRotation

Three small tools for WoW Forever, in one addon:

- **Rotation.** Suggests your next spell by simulating a few casts ahead using only the spells you know, scored by
  the damage in their tooltips. Because it reads your spellbook, it adapts as you level and learn new spells or
  ranks, with no per-level priority lists to maintain.
- **Bag trim.** `/trash` deletes the least valuable item in your bags, with no confirmation, while keeping anything
  you'd regret losing.
- **Party quests.** `/qs` starts the game's Party Sync and shares quests the game will let you share. The other
  player does not need LiteRotation to receive a share or to answer the Party Sync prompt.

`/lrot` is the rotation. `/trash` (or `/bagtrim`) is the bag. `/qs` (or `/questsync`) is the party. Each keeps its
own settings: `LiteRotationDB`, `BagTrimDB` and `QuestSyncDB`.

On retail the game guides the rotation. That copy shows no spell icon. `/qs` and `/trash` work the same on both
clients, and `/lrot` on retail says the game is guiding.

## Useful commands

| Command | What it does |
|---|---|
| `/lrot unlock` | Drag the rotation icon. `/lrot lock` fixes it in place. |
| `/lrot spells` | Show the spells the rotation can see, and which are turned off. |
| `/lrot toggle <spell>` | Turn one of those spells on or off, for example `/lrot toggle death_coil`. |
| `/trash peek` | Show free bag slots, and the next items `/trash` would delete, without deleting anything. |
| `/trash` | Delete the least valuable item, then show bag space and what is next. |
| `/trash keep` | Show the keep list. Type `/trash keep` and shift-click items to protect them. |
| `/qs` | Show how full the quest log is, whether Party Sync is on, and which quests someone is missing. |
| `/qs sync` | Ask the party to start Party Sync. `/qs stop` asks to turn it off. |
| `/qs share` | Share every quest someone in the party lacks. |
| `/qs clean` | Free one quest-log slot. Grey quests go first. Quests ready to hand in stay. |
| `/qs peek` | Show what each drop group would abandon. Nothing is dropped. |
| `/qs order` | Show the drop order. `/qs order pvp down` moves a group later. |
| `/qs zone` | List zones to drop. `/qs zone The Barrens` adds one. |

The full lists are under [Commands](#commands), [Free a bag slot](#free-a-bag-slot) and [Party quests](#party-quests).

It is meant for leveling. At level 60, a tuned priority helper such as Hekili Forever (which uses wowsims-derived
priority lists) will do better, because it accounts for talents, procs and gear that a tooltip-based model ignores.

## Supported classes

| Class | Spells it considers | Notes |
|---|---|---|
| **Warlock** | Shadow Bolt, Immolate, Corruption, Bane of Agony, Siphon Life, Drain Life, Searing Pain, Incinerate, Conflagrate, Wrack, Life Tap, your wand | Typically keeps Bane of Agony, Corruption and Immolate up, then wands or casts Shadow Bolt depending on mana, with Life Tap when nearly out. Off by default: Death Coil, Shadowburn, Soul Fire, Drain Soul. |
| **Paladin** | Seal of Righteousness, Seal of Command, Judgement, Holy Strike, Exorcism, Hammer of Wrath, Holy Shock | Keeps a seal up and judges it on cooldown. On Forever Judgement doesn't consume the seal. Exorcism's early ranks only on Undead and Demons; Hammer of Wrath only when the game says it's usable (target below 20%). Off by default: Consecration. |
| **Hunter** | Hunter's Mark, Serpent Sting, Arcane Shot, Aimed Shot, Raptor Strike, Mongoose Bite | Auto Shot runs by itself; Hunter's Mark counts as its attack power bonus while the target lives; Aimed Shot is charged for the Auto Shot time its cast costs. Shots or strikes are left out when the game says they're out of range. Off by default: Multi-Shot. |
| **Druid** | Caster/Moonkin: Wrath, Starfire, Moonfire, Insect Swarm. Cat: Claw, Rake, Shred, Rip, Ferocious Bite. Bear: Maul, Swipe, Primal Bite, Lacerate, Demoralizing Roar, Enrage | Recommends for the form you're in and never suggests shifting. Demoralizing Roar counts as the damage it prevents while the target lives; Enrage as the rage it gives. Off by default: Shred (it needs you behind the target, which the addon can't see). |
| **Warrior** | Heroic Strike, Mortal Strike, Bloodthirst, Slam, Battle Shout, Demoralizing Shout, Victory Rush; Battle: Overpower, Rend, Execute; Defensive: Revenge, Shield Slam, Rend; Berserker: Whirlwind, Execute | Recommends for the stance you're in and never suggests swapping. Overpower, Revenge, Victory Rush, Execute and Shield Slam are offered when the game says they're usable. Execute is worth more the more rage you have. Battle Shout counts for its whole duration; Demoralizing Shout as the damage it prevents while the target lives. Off by default: Cleave, Thunder Clap. |
| **Mage** | Frostbolt, Fireball, Arcane Missiles, Fire Blast, Scorch, Pyroblast, Arcane Wrath, Frostfire Bolt, Ice Lance, your wand | Casts your best bolt, weaving in Fire Blast or Ice Lance (they share a cooldown) and wanding when mana runs low. Presence of Mind and Missile Barrage are used when the game shows them. Off by default: Arcane Blast. AoE and close-range spells, Evocation, armors and shields are not modelled. |
| **Shaman** | Lightning Bolt, Earth Shock, Flame Shock, Frost Shock, Stormstrike | The three shocks share one cooldown, so it picks the best shock for the slot. Off by default: Chain Lightning, Fire Nova. Weapon imbues, Lightning Shield and totems are not modelled. |

Other classes load the addon but stay idle. The Warlock kit is the most complete; the other kits
depend more on tooltip wording that hasn't been checked in game yet, so `/lrot spells` is the first thing to run.

## How it works

1. **Your spells.** On login, and whenever your spellbook or gear changes, it finds the highest rank you know of each
   spell in the class kit and reads its cost, cast time and cooldown from the game.
2. **Tooltip damage.** It reads damage from each spell's tooltip text. English client only. It understands:
   - direct damage ("13 to 18 Shadow damage") and damage over time ("40 damage over 12 sec")
   - per-tick effects ("10 health every 1 sec … Lasts 5 sec")
   - weapon strikes ("27 additional damage", "225% damage plus 54", "increases ranged damage by 70"), which add your
     weapon's average hit
   - combo-point finishers, one line per point ("1 point: 50-66 damage")
   - attack power bonuses (Hunter's Mark) and Life Tap's "Converts X health into Y mana"
   - Paladin seals: the damage added to each swing, and the damage the seal's Judgement deals
3. **What it tracks.** WoW Forever hides many values from addons, so the addon keeps its own record from your casts:
   - your cast in progress, the global cooldown and your cooldowns
   - your DoTs and marks on each target (the target's debuffs can't be read in combat) and your seal
   - your mana, energy or rage: the game's value when readable, otherwise an estimate kept within the range implied by
     which spells the game says you can afford. Rage income is estimated from your weapon.
   - combo points: the game's count when readable, otherwise counted from your builders and finishers
   - your weapon's damage and speed, remembered from whenever the game last showed them
   - how long the target will live: target health is hidden, so this is a guess per mob type that you can tune
4. **The simulation.** It tries every sequence of 3 actions from your enabled spells (plus your wand) and picks the one
   with the best damage per second:
   - direct hits count if they land before the target is expected to die
   - DoT ticks count up to the DoT's end or the target's death; refreshing a DoT early loses its remaining ticks
   - a seal counts for its whole duration, since it carries on to the next mob
   - next-swing attacks (Raptor Strike, Maul) are off the global cooldown and worth their bonus over a normal swing
   - spending power counts against a sequence and regenerating it counts for one, valued at your filler's damage per
     point and more heavily as your power runs low
   - combo points count for most of their share of a full finisher, so builders aren't undervalued
   - healing (Drain Life, Siphon Life) counts for a sequence and health spent (Life Tap) against it

## The display

One icon shows the next spell to cast. It turns **red** while you're out of range and **green** while the spell
isn't castable yet (its cooldown, or not enough mana, rage or energy). While the display is unlocked, hover over it to
see the planned sequence and its score (when
locked it ignores the mouse, so clicks pass through to the game; use `/lrot log` and `/lrot why` instead).

It shows while you have an attackable target that isn't dead. Use `/lrot unlock` to drag it, then `/lrot lock`.

## Commands

| Command | What it does |
|---|---|
| `/lrot` | List the commands. |
| `/lrot lock` | Lock the display in place. |
| `/lrot unlock` | Unlock the display so you can drag it. |
| `/lrot scale <n>` | Set the display scale, e.g. `/lrot scale 1.2`. |
| `/lrot spells` | List your known spells as the simulator sees them: rank, spell ID, power and cost, cast time, cooldown, tooltip damage (and with your weapon now), combo-point damage, seal numbers, and whether each is turned off or skipped because its tooltip couldn't be read. Ends with your remembered weapon damage and speed. |
| `/lrot log [on\|off]` | Switch the decision log on or off (off by default, which saves a little work each update). While it's on, every spell you cast is recorded with what was recommended at that moment and why. |
| `/lrot why` | Print the decision log: your last 10 casts, oldest first. Each shows the spell (green if it was the recommendation, orange if not, with the score it had), the recommendation and its score, your power (read or estimated), combo points, expected target lifetime, the next-best alternatives and the planned line. |
| `/lrot toggle <spell>` | Turn a spell on or off for recommendations, using the names `/lrot spells` shows, e.g. `/lrot toggle death_coil`. |
| `/lrot ttl <sec>` | Set how long a normal mob is expected to live, in seconds (default 18). |
| `/lrot ttl <type> <sec>` | Set it for one mob type: `normal`, `elite`, `rare`, `rareelite` or `worldboss` (defaults 18, 45, 45, 60, 180). `/lrot ttl` on its own prints the current values. |
| `/lrot mana <w>` | Power weight (default 1.0), used for mana, energy and rage alike. Higher saves power (e.g. more wanding, fewer Shadow Bolts); lower spends it more freely. |
| `/lrot health <w>` | Health weight relative to mana (default 0.8). Lower makes Life Tap more attractive; higher values Drain Life's healing more. |
| `/lrot depth <n>` | How many actions to look ahead, 1 to 4 (default 3). Higher is slower. |
| `/lrot probe` | Show which game values this client lets addons read; hidden ones print as SECRET. Useful for diagnosing bad mana or DoT tracking. |
| `/lrot rescan` | Re-read your spells and tooltips. |

Rotation settings are saved per account in `LiteRotationDB`. The keep list is `BagTrimDB`, and the quest toggles are
`QuestSyncDB`. A keep list or quest toggles saved by the old separate addons stay in those addons' own files; this
copy starts fresh.

### Spells that start turned off

Some spells start off for each class (see the table above): emergency cooldowns, Soul Shard spenders, spells mainly
for groups of mobs, and Shred. Turn any of them on with `/lrot toggle <spell>`.

### Tuning tips

- Mobs dying faster than expected (in a group, or much lower level): lower the lifetime, e.g. `/lrot ttl 10`, so it
  stops suggesting DoTs that won't finish.
- Running out of mana too often: raise the mana weight, e.g. `/lrot mana 1.5`.
- A spell never recommended: check `/lrot spells`; if it says its tooltip couldn't be read, the tooltip wording isn't
  understood yet.

## Free a bag slot

Frees a bag slot in one key press, for the moment your bags fill up out in the world.

1. Type `/trash peek` to see what would go first, without deleting anything.
2. Protect anything on that list you want to keep: type `/trash keep `, shift-click the items, and press Enter.
3. Bind a key: Esc > Options > Keybindings > AddOns > LiteRotation > **Delete least valuable item**.
4. When your bags are full, press the key (or type `/trash`). It prints what it deleted, how full the bags are, and the next items.

| Command | What it does |
|---|---|
| `/trash` | Delete the least valuable item, then show bag slots used and free, and the next items |
| `/trash peek` | Show bag slots used and free, then the next five items `/trash` would delete |
| `/trash keep <items>` | Shift-click one or more items after `keep` to add each to the keep list |
| `/trash remove <items>` | Shift-click one or more items after `remove` to take each off the keep list |
| `/trash keep` | Show the keep list |
| `/trash version` | Print the version the game loaded |

The keep list is saved for your whole account, so an item kept on one character is kept on all of them. Adding an
item that is already kept leaves it kept; only `/trash remove` takes it off.

Each item's value is its vendor price times its stack size, so a full stack is worth more than one. Some kinds of
item are worth keeping beyond their price, so their value is weighted up:

| Group | Weight |
|---|---|
| Other items: gear, potions, scrolls, grey junk... | x1 |
| Cooking ingredients (trade goods: meat) | x2 |
| Food and drink | x3 |
| Crafting materials (all other trade goods: cloth, leather, herbs, ore...) | x4 |

The item with the lowest weighted value goes first. Crafting materials are kept over food, food over cooking
ingredients, and all three over other items, but only while prices are close. For example, a Sharp Claw selling for
45c counts as 180c, so it still goes before a green cape selling for 5s 28c.

`/trash peek` shows what is next:

```
BagTrim next to go:
BagTrim 1. [Sharp Claw] x1 (45c, crafting)
BagTrim 2. [Light Hide] x1 (50c, crafting)
BagTrim 3. [Boar Hunter's Cape] x1 (5s 28c, other)
```

Never deleted:

- Items with no vendor price: the hearthstone, quest items, soul shards and keys
- Quest items, class reagents (Ankh, Light Feather, runes...) and ammo
- Profession tools: enchanting rods, mining picks, skinning knives, blacksmith hammers, engineering tools, the
  Philosopher's Stone and fishing poles
- Epic or better items
- Items on the keep list, and locked items
- Anything in a special bag (soul bags, quivers, herb bags)

Everything else can be deleted, including gear you might still want to wear or sell: check `/trash peek` first and
keep what matters.

Limits:

- **It never runs by itself.** The game only lets an addon delete an item when you press a key, click, or type a
  command, so a full bag is not emptied on its own.
- **Not in combat.** `/trash` refuses to delete while you're in combat.
- **Deleted is gone.** There's no undo, and no confirmation by design.
- **Groups come from the game's item categories.** If `/trash peek` puts an item in the wrong group, please
  [open an issue](https://github.com/Glawster/LiteRotation/issues) naming the item.

## Party quests

Keeps a party on the same quests. Party Sync and Share Quest are the game's own tools. Someone without LiteRotation
still gets the normal share window and the normal Party Sync prompt.

1. Join a party.
2. Type `/qs sync` to ask for Party Sync. Everyone else confirms on the game's prompt. While it is on, the party
   works from the quests of whoever is furthest behind.
3. Accept a quest. LiteRotation offers it to the party when the game allows a share. With auto-accept left on, a
   player who also has LiteRotation takes it. Anyone else gets the normal accept window.
4. Type `/qs` to see which of your quests someone is still missing. `/qs share` sends those.

| Command | What it does |
|---|---|
| `/qs` | Quest log space, Party Sync, and which of your quests someone is missing |
| `/qs share` | Share every quest someone lacks, one a second apart |
| `/qs share <quest>` | Share one quest. A title fragment or a quest id |
| `/qs next` | Share the next missing quest |
| `/qs sync` | Ask the party to start Party Sync |
| `/qs stop` | Ask to turn Party Sync off |
| `/qs clean` | Free one quest-log slot, using the drop order |
| `/qs peek` | Show the quests in each drop group. The first ones are what `/qs clean` would drop. Also counts the quests it keeps, and why |
| `/qs zone` | List zones to drop |
| `/qs zone <name>` | Drop quests under that quest-log zone when cleaning |
| `/qs zone remove <name>` | Take a zone off that list |
| `/qs order` | Show the drop order |
| `/qs order <group> up\|down` | Move a group earlier or later, for example `/qs order pvp down` |
| `/qs order <group> <place>` | Move a group to that place, for example `/qs order pvp 8` |
| `/qs order reset` | Restore the starting drop order |
| `/qs auto` | Show auto-share, auto-accept and auto-join |
| `/qs auto share on\|off` | Offer a quest to the party when you accept it (on) |
| `/qs auto accept on\|off` | Take a quest a player shares with you (on) |
| `/qs auto join on\|off` | Answer a Party Sync request for you (off) |
| `/qs version` | Print the version the game loaded |

The key bindings **Share next quest** and **Free a quest slot** are under Esc > Options > Keybindings > AddOns >
LiteRotation. Share sends one quest per press. Free a quest slot runs `/qs clean`.

When the quest log is full, `/qs clean` drops quests until one slot is free. The starting order is:

1. Grey, including a quest you have already started. A quest is grey when the game calls it trivial, or when its
   level is further below you than the game's green range.
2. PvP.
3. Profession.
4. Dungeon, raid, scenario and delve.
5. A zone you named with `/qs zone`. The name is matched against the zone heading in your quest log.
6. A quest outside your current zone with nothing done on it yet.
7. Green, then yellow, then orange, then red. Orange is a quest a few levels above you.

Each quest sits in the first group that fits. A green PvP quest stays in PvP, so `/qs order pvp down` drops that
quest later. `/qs order reset` puts the list back. Within a group, the lowest level quest goes first.

A finished quest that is waiting to be handed in stays. A legendary quest stays, and so does a quest someone in your
party is on, and a quest you have made progress on. Grey quests are still dropped after you have made progress on
them. There is no undo.

Sharing is `C_QuestLog.IsPushableQuest` and `QuestLogPushQuest`, the same call as the Share Quest button. Who already
has a quest comes from `C_QuestLog.IsUnitOnQuest`. Party Sync is `C_QuestSession`. LiteRotation does not keep a
second quest log and does not pass quests through its own chat channel.

Auto-accept runs only when the quest window's giver is a player. Talking to an NPC, or using a quest item, still
opens the normal window.

Limits:

- **The game chooses what can be shared.** Quests started from an item, and anything else it marks as not shareable,
  are skipped. The other player still has to be allowed to take it: level, prerequisites, and not having done it.
- **One accept window.** Shares go out one a second so a second offer does not replace the first. If the client
  refuses a follow-up share, type `/qs share` again or use the key binding.
- **You can only see your own log.** For each quest you have, the addon can ask whether a party member is on it. It
  cannot list quests that only they have. Ask them to share, or turn Party Sync on.
- **Party Sync is the game's mode.** It needs a party, not a raid. The game also refuses it in combat, on a class
  trial, and when someone has not finished the starting quests. While it is on, your log follows the furthest-behind
  member. `/qs stop` asks the game to end it. Auto-join is off so that prompt stays yours.
- **Someone without the addon shares from the quest log.** They do not get `/qs share` or an automatic offer when
  they accept a quest. A share they send with the Share Quest button still arrives as a normal player share.

## Installation

1. Download the zip for your client from the
   [latest release](https://github.com/Glawster/LiteRotation/releases): `LiteRotation-v<version>-forever.zip` or
   `LiteRotation-v<version>-retail.zip`.
2. Extract it into `World of Warcraft/_forever_/Interface/AddOns/` or `_retail_/Interface/AddOns/`, so you end up with
   `.../AddOns/LiteRotation/LiteRotation.toc`.
3. Restart the game (it only looks for new addons at startup) and check that LiteRotation is enabled in the AddOns
   list at character select.

The Forever copy suggests your next spell. The retail copy leaves that to the game's rotation guide and keeps the
bag and quest commands.

The Forever rotation is an early release: the Warlock kit is the most tested, and the other classes depend on
tooltip wording that may differ on Forever. Run `/lrot spells` first, and please
[open an issue](https://github.com/Glawster/LiteRotation/issues) with its output if a spell is listed as skipped.

## Known limits

- English client only (tooltip parsing).
- Single target only; AoE spells are left out or off by default.
- Talents, procs (other than Nightfall's instant Shadow Bolt, when the game lets it be read), spell power and gear
  bonuses are not modelled beyond what the tooltip and cast time already show.
- Resisted DoTs are still counted as applied.
- Pets are ignored, and Druids get no advice on when to shift form.
- Hunter and Paladin melee depends on weapon damage the game may only show out of combat; the last readable value is used.

## Code layout

| File | Purpose |
|---|---|
| `LiteRotation.toc` | Addon manifest. |
| `Core.lua` | Namespace, safe reads of hidden values, settings, class kit registry, spellbook scan. |
| `Tooltip.lua` | Parses damage from tooltip text. |
| `Classes/*.lua` | One kit per class (Warlock, Paladin, Hunter, Druid, Warrior, Shaman, Mage): spell ranks, kinds and rules a tooltip can't express. |
| `Log.lua` | The decision log behind `/lrot log` and `/lrot why`. |
| `State.lua` | Tracks casts, cooldowns, DoTs, mana and target lifetime; builds the snapshot for the simulation. |
| `Sim.lua` | The look-ahead search and scoring (plain Lua, no game calls). |
| `UI.lua` | The icon display. |
| `Commands.lua` | The `/lrot` commands. |
| `Bindings.xml` | Key bindings: delete the least valuable item, and share the next quest. |
| `BagTrim/Core.lua` | Finds the least valuable bag item and deletes it. |
| `BagTrim/Commands.lua` | The `/trash` commands. |
| `QuestSync/Plan.lua` | Which quests to share. Plain Lua, no game calls. |
| `QuestSync/Core.lua` | Asks the game for Party Sync and Share Quest. |
| `QuestSync/Events.lua` | Forwards quest and party events. |
| `QuestSync/Commands.lua` | The `/qs` commands. |

Adding a class means writing one `Classes/<Class>.lua` kit and listing it in `LiteRotation.toc`.

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for released versions.

## Licence

MIT: see [LICENSE](LICENSE).
