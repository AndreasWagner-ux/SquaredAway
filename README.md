# Squared Away [Forever]

A small reminder display for **WoW Forever**, for every class and race. Arcs around your character and icons along them show at a glance whether you are ready for the next fight, and what would be good to have at your current level.

> Early version (alpha). Since 0.40.0 every class, the hunter included, uses the arcs. The old hunter icon bar is gone.

## The arcs

Squared Away draws arcs around your character, from 7 to 5 o'clock, open at the bottom. Class arcs show what matters for your class:

| Class | Arcs (outside to inside) |
|---|---|
| Hunter | Ammo (quiver fill, shots left), aspect, pet (health and happiness) |
| Paladin | Aura, seal (time left), blessing |
| Warrior | Battle Shout |
| Druid | Mark of the Wild (time left), Thorns (time left) |
| Mage | Armor spell: Frost Armor, later Ice Armor or Mage Armor (time left), Arcane Intellect (time left; Arcane Brilliance or another mage's counts too). Both flash with a warning when missing |
| Priest | Power Word: Fortitude, Inner Fire, Divine Spirit, Power Word: Shield (30 seconds, no warning) |
| Warlock | Demon Skin, later Demon Armor (time left), demon (its health) |
| Shaman | Weapon imbue (time left), Lightning Shield or Water Shield |
| Night elf | Elune's Light while it runs |
| Skyborne | Read Leyline: the buff while it runs (border green = can be renewed now, red = on cooldown), then the cooldown |

Arcs and icons follow one order: the class spell you learn first is the outer arc and icon slot 1, the next class spell comes next, and a race ability is always last (innermost arc, the slot after the class icons).

Arcs of spells you have not learned yet are faint grey lines; the icon comes with the spell.

Arc colours for the hunter: Hawk, Beast and Wild aspects blue, Monkey green, Cheetah and Pack yellow, red and flashing when no aspect is active. The pet arc turns red when your pet is missing or dead; in combat a warning appears in the middle of the screen.

## Fixed icon places

The icons sit on fixed places around the arcs, the same for every class. Slot 1 is always the one nearest the open bottom.

| Where | Icons |
|---|---|
| Lower left (from 7 o'clock up) | Class icons in arc order (hunter: ammo, aspect, pet; paladin: seal, aura, blessing; warrior: Battle Shout; druid: Mark of the Wild, Thorns; mage: armor spell, Arcane Intellect; priest: Fortitude, Inner Fire, Divine Spirit, Shield; warlock: demon armor, demon; shaman: weapon imbue, shield), then your race ability (Elune's Light, Blood Fury, Berserking, Eureka!, Read Leyline) |
| Upper left (from 9 o'clock up) | Weapon, food, armor kits, stat buffs, hearthstone |
| Upper right (from 3 o'clock up) | Shaman: earth, fire, water and air totem. Empty for other classes |
| Lower right (from 5 o'clock up) | Bandage, healing potion, mana potion (classes with mana), heals (druid: Healing Touch, Rejuvenation; paladin: Holy Light, Flash of Light; priest: Heal, Flash Heal, Renew; shaman: Healing Wave, Lesser Healing Wave), windstone (Skyborne) always last. No empty slots here: what your character does not have (or what you switch off) gives up its place |

All icons line up on an invisible ring just outside the arcs, so the gaps are even.

- **Thin border:** green = active or ready, red = missing or on cooldown.
- **Click an icon** to use it: food, armor kit, stat buff item, stone, hearthstone, bandage, healing or mana potion, class and race abilities. A click always works on yourself, even when someone else is your target. Food and stat buffs use the item you used last, otherwise the best one in your bags.
- **Hunter:** click the ammo icon at a vendor to buy the best ammo for your weapon and level (whole stacks, never more than your gold allows; weaker ammo only after a confirmation). The aspect icon casts your last aspect. The pet icon calls, revives or heals your pet, whatever is needed.
- **Power Word: Shield (priest):** yellow seconds while it is on you, red seconds when it is gone and you cannot be shielded again yet. A green border means you can cast a new one now, also while the old one still holds.
- **Demon (warlock):** a click summons the demon you used last, or heals it with Health Funnel. Without a demon the number shows your Soul Shards.
- **Weapon imbue and shield (shaman):** coloured by the spell, a click casts the one you used last.
- **Lightning Shield (shaman):** goes away as soon as its three orbs are used up, also in combat. The game does not say in combat which buff ended, so Squared Away counts the orbs; if it miscounts, it is right again after the fight.
- **Totems (shaman):** one icon per element once you know a totem of it, with the time left. Grey when none is standing or it was destroyed. A click sets up the one you used last.
- **Totem in reach (shaman):** while a totem stands, a piece at the bottom closes the outer arc and shows the distance to the nearest one. Green = a totem that protects, heals or strengthens you reaches you, yellow = near the edge (30 yards), red = too far away. In dungeons the game tells no distance, there it often stays off. Switch in the settings.
- **Yards or metres:** the distances to totems and leylines can be shown in metres. Switch in the settings.
- **Weapon:** shows your sharpening stone or weightstone with minutes left, and your weapon skill (yellow while it rises, green when it is at the maximum).
- **Conjured water (mage):** in the upper left right after the food, once you know Conjure Water. Shows how much you carry, red border below 5. Left-click drinks the best one, right-click conjures new water.
- **Conjured food (mage):** right after the water, once you know Conjure Food. The same: how much you carry, red border below 5, left-click eats, right-click conjures new food.
- **Bandage and healing potion:** always shown (the bandage only with the profession First Aid: without it the icon is gone, quadrant 4 closes up and its switch in the settings stays off; WoW itself only says the item cannot be used). If your First Aid is too low for your bandages, the tooltip says which skill you need, for example "Needs First Aid 20 (you have 5)". Bandages need First Aid 1, 20, 50, 75, 100, 125, 150, 175, 200 and 225, from Linen to Heavy Runecloth. Grey with a red border when you have none. After use a red number counts down "Recently Bandaged" or the potion cooldown, also in combat.
- **Mana potion:** shown from level 5 for classes with mana, like the healing potion (grey with a red border without one).
- **Liquid:** while the cooldown runs, the healing potion (red), mana potion (blue) and bandage (linen) icons fill up from the bottom like a flask, with waves and small bubbles and the seconds left on the liquid. In combat it moves more calmly. When it is full, the icon glints once. The windstone gets wind instead. Switch in the settings under Hints.
- **Liquid in the lower left:** race abilities (Read Leyline, Elune's Light, Blood Fury, Berserking, Eureka!) fill up in their arc colour while the cooldown runs, then glint. Buffs (armor, Arcane Intellect, Mark of the Wild, Thorns, Battle Shout, seal, blessing) drain at the very end: the last minute, at most the last third of their time. Hunter: the pet icon shows its health in red while it is hurt, the ammo icon the quiver fill in bronze below half. The same switch as the liquid.
- **Heals:** shown once learned. A click casts the highest rank you know on you; Rejuvenation and Renew show their time left on you. Green border = you can cast it now, red border and grey = you cannot, mostly because you lack the mana.
- **Windstone (Skyborne):** restores health and mana, usable only on Zephras Isle. So the icon only shows there, and only once you carry a windstone; otherwise it is gone, quadrant 4 closes up and its switch in the settings stays off. Shows how many you carry and its own cooldown; while the cooldown runs, wind blows over the icon and calms down toward the end, then a short swirl. Squared Away recognises the isle by its zone name and map.
- **Stat weights per class:** food, scrolls and elixirs are ranked by what your class needs. The stat buff icon checks four stats per class. Buffs from other players count too (Fortitude, Divine Spirit, Arcane Intellect).
- **In combat:** icons turn grey but stay clickable, and timers keep counting.
- **Move a single icon:** shift + drag. `/sqa bogen symbol` puts all icons back.
- **Arc tooltips:** point at an arc for what it shows and its state (time left, active or missing). An idle arc stays as a faint grey line.
- **Range dot:** with an enemy as target, a small dot below your character: green when a ranged pull works (Charge, Shoot, Throw, Auto Shot or a spell), red when not. Below it the ability that works, or too close / too far. Switch in the settings.

## At a vendor

Squared Away sells your grey junk and repairs your gear by itself (repair first). A line in the chat says what it brought or cost. Two switches in the settings, per character. Fieldkit can do the same: each job is done only once, by the addon whose switch is on.

## Skyborne leyline arrow

A round arrow with your racial's icon to the nearest leyline (High Order) or elemental convergence (Windshaper), recently seen ones first, with the distance and when it was last seen. It stays on while your long buff (Attuned or Charged) runs, because you can charge it again at any time; the time left shows below it, and the leyline you just used is skipped for 30 minutes. Left-click casts your racial. Right-click skips a spot for 10 minutes, shift + right-click marks it as not there, shift + drag moves the arrow. Needs the addon Skyborne Leyline & Convergence Marker, enabled for this character; the switch can only be turned on then.

## Potions in your action bars

Potions, elixirs and flasks in any Blizzard action bar fill up with liquid while their cooldown runs, in the colour of the potion itself, with a glint when they are ready. The colours come from the icons of all potions, elixirs and flasks in WoW Forever (item list from ForeverDB.net, https://foreverdb.net). Switch in the settings under Hints: "Liquid in action bar potions".

## Reminders in the middle of the screen

- **Paladin:** arcs flash and a message appears when aura or blessing is missing (after death or login), as soon as you have learned the spell.
- **Druid:** the same for Mark of the Wild (Gift of the Wild from you or another druid counts too). Thorns only warns in combat.
- **Sound for shaman and priest:** a short sound in combat when Lightning Shield, Water Shield or Inner Fire ends or is used up. Switch it off or choose another of five sounds in the settings.
- **Hunter aspect reminder:** a flashing "No aspect active!" while no aspect is active, in and out of combat. It stays away while you are dead or on a flight path.
- **Hunter pet passive reminder:** in a dungeon or raid, a flashing "Set your pet to Passive!" while your pet is not on Passive, out of combat only.

Both hunter reminders can be switched off in the settings.

## Settings

Open the settings with `/sqa`, a right-click on the minimap button, a right-click on the small blue dot at the end of the arc, or Esc > Options > AddOns > Squared Away. There is one window for all classes; it only shows what matters for your class. A badge on top shows your character with the armor and weapons it can use (grey: your class can still learn it). Below it are two tabs, **General** and **Icons**.

- **Arcs:** show or hide, size (60 to 400), opacity, position ("Move the arc" closes the settings and opens a small box with "Center exactly", "Done" and "Cancel"), warning in the middle of the screen.
- **Show in combat** and **Show in dungeons:** switch them off to hide arcs and icons there. The warnings in the middle of the screen still come.
- **Icons:** a picture of your arcs with a switch next to every icon. It only shows what your character can use right now.
- **Hunter:** aspect reminder, pet passive reminder, how much ammo to carry (0 = fill the quiver, or a number of stacks up to the size of your quiver).
- **Shopping list:** open it at mailbox and auction house, open it at a vendor.
- **Minimap button:** on or off.

Every control has a tooltip. The **Info** button (or `/sqa info`) opens a window that explains every icon and colour.

**Blue dot at 5 o'clock:** a small dot at the end of the arc. Left-click hides the arcs (not in combat), right-click opens the settings.

**Saved per character:** arc size and position, icon switches and places, warnings, hunter reminders, ammo stacks, the shopping list, the minimap button, meters or yards and the liquid in the action bars. Learned items are shared by your whole account. After updating from 0.30.0 or older, restart the game once (not just `/reload`), because a new saved file per character was added.

## Shopping list

The shopping list shows what to buy at the auction house for your level: the best food, agility elixir or scroll, one item per stat buff, armor kits for slots that need one, and a sharpening stone. Everything in your bags that is as good as the best item for your level is subtracted. Set how many of each you want to carry in the list window.

At a mailbox, **Fill mail** puts the recipient (saved), a subject and the list into the mail form; you only press Send. Long lists are split into several mails.

**Sell:** below the shopping list, Squared Away lists buff items in your bags that you no longer need. With a vendor open, the "Sell all at vendor" button sells everything on the sell list after a confirmation that shows the total. Items without a vendor price stay in your bags for the auction house.

Open it with the Shopping list button in the settings or `/sqa shop`.

## Languages

Squared Away shows its texts in English or German, depending on your client language. Item names, icons and tooltips always come from the game in your language.

Items and buffs are recognised by their item and spell IDs from ForeverDB, so the checks work in every client language. Only items the addon learns by itself are read from their tooltip text, which works in English and German.

Want another language? Copy the German block in `Locales.lua`, translate the right side, and open a pull request or an issue.

## How it knows items

Squared Away starts with a list of item IDs from ForeverDB.net (food, armor kits, elixirs, scrolls, ammo, bandages, potions), kept in NexusDB, the shared database (a separate download, see Installation). Names, icons and level requirements come from the game itself. It also learns new items by itself whenever you hover over an item, visit a vendor or carry something in your bags.

## Installation

1. Download `SquaredAway-x.y.z.zip` from the [Releases](https://github.com/AndreasWagner-ux/SquaredAway/releases) page.
2. Copy the folder `SquaredAway` to `World of Warcraft\_forever_\Interface\AddOns\`.
3. **Squared Away also needs NexusDB**, the shared database. It is not in this zip: get `NexusDB-x.y.z.zip` from the [NexusDB releases](https://github.com/AndreasWagner-ux/NexusDB/releases) and copy all its folders to the same AddOns folder. Without NexusDB, Squared Away does not load.
4. Restart the game. A /reload is not enough when new folders come in.

## Commands

- `/sqa` settings, `/sqa info` info window, `/sqa shop` shopping list, `/sqa help` all commands.
- `/sqa bogen` (or `/sqa arc`) with `ziehen` (move), `groesse` (size), `hoch`/`runter`/`links`/`rechts`, `deckkraft` (opacity), `warnung`, `symbol` (icons back to their places), `fertigkeit` (what the game reports for your weapon skill), `reset`. `/sqa bogen hilfe` lists them.
- `/sqa sound` plays the shield sound, `/sqa sound 1` to `5` lets you hear the others.
- `/sqa ley reset` brings back all leyline spots marked as not there.

Squared Away prints nothing at login.

## Known limits

- The shopping list and the sell list still rate items like a hunter does. Other classes come later.
- The weaker-kit check compares armor value only.
- Forever's +XP food is detected by the Well Fed buff name. If your client uses a different name, please open an issue.

## Feedback

Found a bug or have an idea? Please open an [issue](https://github.com/AndreasWagner-ux/SquaredAway/issues).

## Credits

Item data from [ForeverDB.net](https://foreverdb.net), kept in [NexusDB](https://github.com/AndreasWagner-ux/NexusDB). ForeverDB is not affiliated with Blizzard Entertainment.

The Skyborne leyline arrow needs the addon [Skyborne Leyline & Convergence Marker](https://www.curseforge.com/wow/addons/sllcm) by tr0tsky and uses its locations and "last seen" sightings. Squared Away adds only the arrow.

## License

GPL-3.0-or-later. See `LICENSE`.
