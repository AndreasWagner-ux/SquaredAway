# Squared Away [Forever]

A small reminder bar for **WoW Forever**. It shows at a glance whether you are ready for the next fight, and what would be good to have at your current level.

> Early version (alpha). Hunters use the icon bar described below. All other classes use the new arc display (see "All other classes: the arc"). The hunter moves to the arc in a later version.

## What it checks

| Icon | Green check | Yellow question mark | Red cross |
|---|---|---|---|
| Food | Well Fed, with minute countdown | | Not Well Fed |
| Armor kits | Kit on chest, legs, hands and feet | A slot has a weaker kit than you could use | A slot has no kit |
| Agility (elixir or scroll) | Agility elixir or scroll active, with countdown | | None active |
| Stat buffs | Stamina, Strength, Armor and Intellect all covered by a scroll or elixir (count in the icon, e.g. 4/4) | Some active | None active |
| Ammo (bow, crossbow, gun) | Quiver at least half full (count in the icon) | Under half full | Under 200, or under 15% |
| Pet (hunters) | Summoned and happy | Content | Unhappy, dead or not summoned |

**Aspect reminder (hunters):** while no aspect is active, a flashing "No aspect active!" appears in the middle of the screen, in and out of combat, until you choose one. It stays away while you are dead or on a flight path, and before you have learned your first aspect. Switch it off in the settings or with `/sqa hide aspect`.

**Pet passive reminder (hunters):** in a dungeon or raid, a flashing "Set your pet to Passive!" appears below the aspect reminder while your pet is not on Passive, so it cannot pull by mistake. It only shows out of combat. Switch it off in the settings or with `/sqa hide petpassive`.

**Ammo:** the icon shows how many arrows or bullets you carry and how full your quiver or ammo pouch is. Hover it for the ammo you use, its damage per second, and better ammo for your level. At a vendor that sells ammo for your weapon, the icon shows **+N**: left-click it to buy the best ammo the vendor has for your level, enough to fill the free quiver slots (whole stacks, never more than your gold allows). If the vendor only has weaker ammo than the ammo you shoot, a window explains it and lets you buy it anyway, so you do not run out in the wild. Without a quiver the icon turns yellow and switches every 2 seconds between the count and "No quiver"; two stacks in your bags then count as full. `/sqa ammo 4` carries 4 stacks instead, `/sqa ammo 0` fills the quiver again.

Agility scrolls and elixirs are not part of the stat buffs icon: they share the agility icon with agility elixirs, because the two do not stack.

Hover over an icon to see the best food, kit or elixir/scroll for your level and how many you carry. An agility elixir and an agility scroll do not stack, so only one of them is suggested.

**Stat buffs:** one slot each for Stamina, Strength, Armor and Intellect, filled by a scroll or an elixir (for example Scroll of Stamina or Elixir of Fortitude; health elixirs count as stamina, 10 health = 1 stamina). The icon counts how many are covered (for example 2/4), and the tooltip names each missing one and tells you whether you carry something for it. Elixirs that raise two stats, like Elixir of the Phalanx, count for both. A stat already covered by a class buff (Power Word: Fortitude, Arcane Intellect) counts as done.

**Sharpening stone (off by default):** for your melee weapon only. Shows whether a sharpening stone or weightstone is on your main hand weapon, with a countdown, and suggests the best one for your weapon and level. Switch it on in the settings or with `/sqa show stone`.

The icons hide in combat. Squared Away never buys or uses anything by itself. The only purchase happens when you left-click the ammo icon at a vendor.

## All other classes: the arc

On every class except the hunter, Squared Away draws arcs around your character (from 7 to 5 o'clock, open at the bottom) with icons along them. It also works in combat: icons turn grey but stay clickable, and timers keep counting from the moment you cast.

| Where | Icons |
|---|---|
| 9 o'clock and up | Weapon (sharpening stone or weightstone with minutes, weapon skill such as "23/50" at the top while it is below the cap), food, armor kits, stat buffs, hearthstone |
| 7 o'clock and up | Class and race abilities: Battle Shout (warrior), Elune's Light (night elf) |
| 5 o'clock and up | Emergency items: bandage, healing potion |
| Paladin | Seal, aura and blessing arcs with their icons |

- **Thin border:** green = active or ready, red = missing or on cooldown.
- **Click an icon** to use it: food, armor kit, stat buff item, stone, hearthstone, bandage (on yourself), healing potion, Battle Shout, Elune's Light. Food and stat buffs use the item you used last, otherwise the best one in your bags.
- **Stat weights per class:** food, scrolls and elixirs are ranked by what your class needs (for example Strength, Stamina and Agility for a warrior). The stat buff icon checks four stats per class. Buffs from other players count too (Fortitude as Stamina, Divine Spirit as Spirit, Arcane Intellect as Intellect).
- **Bandage and healing potion:** shown only when you carry one. The number is how many you have; after use the red number counts down "Recently Bandaged" (60 seconds) or the potion cooldown (2 minutes), also in combat.
- **Weapon skill:** read from the game (current and maximum, 5 x your level).
- **Move a single icon:** shift + drag. `/sqa bogen symbol` puts all icons back.
- **Arc commands:** `/sqa bogen` (or `/sqa arc`) with move, size, up/down/left/right, alpha, warning, symbol, reset. `/sqa bogen fertigkeit` shows what the game reports for your weapon skill.
- **Settings:** right-click the minimap button. Switches for every icon, the warning in the middle of the screen, the minimap button and the shopping list.

## Shopping list

The shopping list shows what to buy at the auction house for your level: the best food, agility elixir or scroll, one item per stat buff, armor kits for slots that need one, and a sharpening stone if that icon is on. Everything in your bags that is as good as the best item for your level is subtracted, whichever item it is (for example an agility scroll instead of an elixir with the same agility). Set how many of each you want to carry in the list window.

At a mailbox, **Fill mail** puts the recipient (saved), a subject and the list into the mail form; you only press Send. Long lists are split into several mails.

The list is saved for your whole account. Log in with your auction house character on the same account: the list opens by itself at the auction house and at the mailbox, and `/sqa` opens it. On characters that are not hunters, the shopping list is the only thing Squared Away shows.

Open it with the Shopping list button in the settings or `/sqa shop`. If you do not want it to open by itself at the mailbox and the auction house, switch "Open the shopping list at mailbox and auction house" off in the settings (saved for your whole account).

**Sell:** below the shopping list, Squared Away lists buff items in your bags that you no longer need: food, elixirs, scrolls, stones and armor kits weaker than what you should use at your level, and items that are of no use to a hunter (marked "no use"). Sell them at a vendor or the auction house. With a vendor open, the "Sell all at vendor" button sells everything on the sell list after a confirmation that shows the total. Items without a vendor price stay in your bags for the auction house. At a vendor the list opens by itself when there is something to sell.

## Languages

Squared Away shows its texts in English or German, depending on your client language. Item names, icons and tooltips always come from the game in your language.

Items and buffs are recognised by their item and spell IDs from ForeverDB, so the checks work in every client language. Only items the addon learns by itself (not in the ForeverDB lists) are read from their tooltip text, which works in English and German.

Want another language? Copy the German block in `Locales.lua`, translate the right side, and open a pull request or an issue.

## How it knows items

Squared Away starts with a list of item IDs from ForeverDB.net (food, armor kits, elixirs and scrolls). Names, icons and level requirements come from the game itself, in your client language. It also learns new food, kits and elixirs by itself whenever you hover over an item, visit a vendor or carry something in your bags.

## Installation

1. Download `SquaredAway.zip` from the [Releases](https://github.com/AndreasWagner-ux/SquaredAway/releases) page.
2. Unzip it into your WoW Forever addon folder, so you get `Interface\AddOns\SquaredAway\SquaredAway.toc`.
3. Start the game or type `/reload`.

## Usage

- **Settings:** type `/sqa`, right-click an icon, or open Esc > Options > AddOns > Squared Away. Everything is set in that window: which icons are shown, the aspect reminder, how much ammo to carry, lock the bar, icon size and position. It also has buttons for the database, the shopping list, the info window and a status report in chat.
- **Minimap button:** left-click shows or hides the bar, right-click opens the settings, drag it to move it around the minimap. It shows an arrow for bows and crossbows and a rifle for guns. Switch it off in the settings.
- **Move the bar:** left-click and hold an icon, then drag (unless the bar is locked).
- **Database:** shift + right-click an icon, or the Database button in the settings.
- **Info:** the Info button in the settings, or `/sqa info`, opens a window that explains every icon on the bar, what yellow and red mean for it, and the aspect reminder.

Squared Away prints nothing at login. For players who like typing, the old commands still work; `/sqa help` lists them.

## Known limits

- The weaker-kit check compares armor value only.
- Forever's +XP food is detected by the Well Fed buff name. If your client uses a different name, please open an issue.
- German client: the food check uses the word "satt" from the tooltip.

## Feedback

Found a bug or have an idea? Please open an [issue](https://github.com/AndreasWagner-ux/SquaredAway/issues).

## Credits

Item data from [ForeverDB.net](https://foreverdb.net). The item ID lists in `ItemData.lua` are generated with `tools/build_data.py` from the ForeverDB API. ForeverDB is not affiliated with Blizzard Entertainment.

## License

GPL-3.0-or-later. See `LICENSE`.
