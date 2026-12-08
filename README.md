# FAA - Forever Admin Assistant

Raid admin tools for **World of Warcraft: Forever**. Free, no libraries, MIT-licensed. Open the options with `/faa` or the minimap icon.

FAA takes ideas from Method Raid Tools but shares none of its code.

## Features

- **Auto-invite:** players who whisper one of your keywords (for example `inv` or `invite`) are invited. You choose who can use them: anyone, guild members, or guild members and friends. You also choose whether the whole whisper must match, and whether a full party becomes a raid.
- **Auto-accept:** group invites from guild members, or from guild members and friends, are accepted for you.
- **Auto Set:** while you lead a raid, FAA can set roles for you. **Auto Enable Master Loot** switches loot to Master Looter when your party becomes a raid; **Auto Set Master Looter** then hands it to the first person on your priority list who is there (or asks you to pick), and a raid warning tells everyone who it is. **Auto Set Raid Assistants** promotes everyone in the guild ranks you pick and everyone on your list. **Prompt to Set Main Tanks** opens a window listing the raid (tanks first) when you lead one with no main tank yet: click **Set** next to each main tank (the game only allows it by clicking). **Choose main tanks** (or `/faa tanks`) opens it any time. FAA only adds roles, never removes them.
- **Raid notes:** notes are written in Markdown and filed by raid. The leader or a raid assistant can share a note with the whole group, and can edit any note (even one someone else wrote) and share the changes: everyone's copy updates, the author's included. Anyone can send a note to a single player, in the group or not, who is asked whether to keep it. Sharing an edited note again updates everyone's copy, and the note's author can always push updates, even when they aren't leading.
- **Notes window:** you can move, resize and lock it, make its background see-through and change the text size. Its menu lists your notes by raid so you can switch between them.
- **Marks bar:** one panel with a row of group buttons on top and two labelled rows under it. Any of the group buttons can be hidden (**Buttons** on the Mark Bar tab). A **Vertical layout** option stacks it instead: logo, the group buttons, then TARGET and GROUND as two columns. **Compact** drops the logo and the row labels (stacked buttons show just their icons). **Buttons at the bottom** puts the group buttons under the marks. The TARGET row has the raid icons for marking your target. The GROUND row has the world markers, drawn as each symbol standing on a glowing ring in its color, so target marks and ground marks are easy to tell apart. A row of buttons along the top: Ready, Buffs (opens Buff Inspection), Set Roles (asks everyone to choose their role) and Pull (right-click cancels). Countdown sounds play when anyone starts a countdown, a tick at 5 and 4 seconds left, and the start sound again at 3, 2 and 1 (can be turned off). Clicking the FAA logo on the bar opens the options tab you choose.
- **Buff Inspection** and **Gear Inspection** share one window as two tabs, with Buff Inspection first.
- **Buff Inspection:** a grid pops up when a ready check starts, with a row per player and columns for their ready answer, food, flask, elixirs (hover to list them), weapon stones or oils (from FAA users; both hands when dual wielding), the long-lasting class buffs (Intellect, Fortitude, Spirit, Shadow Protection, Mark of the Wild and the five Blessings; buffs that do nothing for a player's class, like Intellect for a Warrior, are ignored) and durability. Durability comes from each player's FAA, so players without it show a dash. A **Compact view** checkbox switches between the **expanded** grid, with columns grouped under each class's icon, and a **compact** view that shows a buff count and only the missing buffs. Leaders and assistants always see it. The raid leader decides whether raiders see it too, and anyone can turn the pop-up off for themselves. Only buffs your group can give are counted: no Intellect without a mage, and only as many blessings as there are paladins.
- **Gear Inspection:** shows everyone's gear, with each item's level on its icon. Who can open it follows the Buff Inspection setting.
- **Enchants (in Gear Inspection):** each enchantable piece is outlined green (enchanted), red (not enchanted) or orange (enchanted with something that likely doesn't suit the class (caster stats on warriors and rogues, physical stats on mages, priests and warlocks, Strength or caster stats on hunters)). Armor kits count as enchants. An Enchants column counts how many are done.
- **Auto Mark:** set your keys on the Auto Mark tab (click a box, press a key) or in the game's Key Bindings under AddOns > FAA. The Mark key marks the mob under your mouse (or your target) with the next mark of your order: Skull, Cross, Square, Moon, Triangle, Diamond, Circle, Star (untick any you don't use). Marking mode makes every left click on a mob mark it, and Alt + left click marks at any time. Fixed marks (`Ragnaros = skull`, one per line) always give a mob the same mark. One key press or click sets one mark, the game's rule. Adapted from Auto Marker by Felix (MIT, see LICENSE).
- **Combat logging:** logging turns on in raids (and in dungeons if you choose) and turns off when you leave. It also turns on the game's Advanced Combat Logging, which log sites need, if it's off.

## Slash commands

| Command | What it does |
| --- | --- |
| `/faa` | Open or close the options |
| `/faa notes` | Open or close the notes window |
| `/faa inspect` | Gear Inspection |
| `/faa buffs` | Buff Inspection |
| `/faa ml` | Set the master looter now |
| `/faa tanks` | Choose main tanks |
| `/faa pull 10` | Pull timer (seconds; 0 cancels) |

## Markdown in notes

Each line of a note stays its own line. In the note editor, the **Icons** and **Raid members** buttons insert an icon code or a group member's name at the cursor. The supported syntax:

- `#`, `##`, `###` for headings
- `- item` for bullets, and `1. item` for numbered lines
- `> quote` for quotes, and `---` for a divider
- ```` ``` ```` for code blocks
- `**bold**`, `*italic*` and `` `code` `` inline
- Raid icons: `{star}`, `{circle}`, `{diamond}`, `{triangle}`, `{moon}`, `{square}`, `{cross}`, `{skull}` (`{rt1}`–`{rt8}` and `{x}` also work)
- Role icons: `{tank}`, `{healer}`, `{dps}`
- Class icons: `{warrior}`, `{paladin}`, `{hunter}`, `{rogue}`, `{priest}`, `{shaman}`, `{mage}`, `{warlock}`, `{druid}`

Names of people in your group are shown in their class color wherever they appear in a note: the full name (`First Last`), or the first name alone when no one else in the group shares it. Colors update as people join. Icons are FAA's own pictures in `Assets/Emoji`, drawn at the height of the line. The game's fonts have no bold or italic, so FAA shows bold text in gold, italic in light blue and code in light green.

## Names in WoW: Forever

Forever has no realms. Every character has a first name and a surname, and only the pair is unique. FAA always works with full names (`First Last`), so two raiders who share a first name are never mixed up. This applies to:

- note sharing and the leader checks
- the Auto Set lists (master looter, assistants)
- invites
- Gear Inspection

## Notes on the game's rules

- Notes and other addon messages are sent in small parts, a few per second. While the game locks chat messaging (boss encounters), they wait until the lock lifts.
- Whispers whose text or sender the game keeps secret are skipped. FAA never reads secret values.
- The marks bar holds secure world marker buttons. Moving it, resizing it, or showing and hiding it is held until combat ends.

## Credits

Auto Mark is adapted from Auto Marker by Felix - Mouseover Raid Marks for Tanks, by Felix Helleckes, used under the MIT License (its copyright and license notice are in LICENSE). Thank you, Felix!
