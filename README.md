# FAA - Forever Admin Assistant

Raid admin tools for **World of Warcraft: Forever**.

Open the options with `/faa` or the minimap icon. Notes, Visual Maps, Invites, Auto Set, Inspection, Cooldowns, Logging and Import/Export are under **Raid Tools** in the sidebar. **General** has the slash commands and the minimap icon, and **Enemy Frames** has **General** and **Config**; click a group to fold it up. Drag the window's bottom right corner to make it larger or smaller (right-click it for normal size). Buttons at the top right open **Version Check**, the **Change Log** and **About** (what FAA does, the Discord link).

The minimap icon has four clicks, and you pick what each one opens under **General**: left-click (options), right-click (notes), Shift + left-click (options) and Shift + right-click (Instance Tracker).

## Features at a glance

- [Invites](#invites): auto-invite by whispered keyword, auto-accept from guild or friends
- [Auto Set](#auto-set): master looter, raid assistants and main tanks set for you
- [Raid notes](#raid-notes): shared Markdown notes, filed by raid
- [Visual Maps](#visual-maps): plan each raid boss on a map of its room
- [Marks bar](#marks-bar): target and ground marks, ready check, role poll and pull timer
- [Buff and Gear Inspection](#buff-and-gear-inspection): who's ready, buffed, repaired and enchanted
- [Auto Mark](#auto-mark): mark mobs with Alt + click
- [Enemy Frames](#enemy-frames): a list of the enemies you're fighting, colored by who has each one
- [Raid cooldowns](#raid-cooldowns): who has battle res, Reincarnation, Soulstone and other cooldowns ready
- [Version Check](#version-check): who in your group has FAA, DBM and PallyPower, and whose is out of date
- [Instance Tracker](#instance-tracker): your runs, runs left this hour, characters and trades
- [Looter](#looter): how much gold you make in a session
- [Combat logging](#combat-logging): turns on and off by itself

## Invites

- **Auto-invite:** anyone who whispers one of your keywords (for example `inv` or `invite`) gets an invite.
  - Choose who can use it: anyone, guild members, or guild members and friends.
  - Choose whether the whole whisper must match the keyword.
  - Choose whether a full party turns into a raid.
- **Auto-accept:** group invites from guild members (or guild members and friends) are accepted for you.

## Auto Set

While you lead a raid, FAA can hand out roles for you. It only adds roles, never removes them.

- **Auto Enable Master Loot:** switches loot to Master Looter when your party becomes a raid.
- **Auto Set Master Looter:** gives master loot to the first person on your priority list who is in the raid (or asks you to pick). A raid warning tells everyone who it is.
- **Auto Set Raid Assistants:** promotes everyone in the guild ranks you pick, plus everyone on your list.
- **Prompt to Set Main Tanks:** when you lead a raid with no main tank, a window lists the raid (tanks first). Click **Set** next to each main tank; the game only allows this by clicking. Open the window any time with **Choose main tanks** or `/faa tanks`.

## Raid notes

Notes are written in [Markdown](#markdown-in-notes) and filed by raid.

- **Push to Raid:** the leader or a raid assistant can push a note to everyone in the group, and it pops up in their notes window. Pushing it again after an edit updates everyone's copy and pops it up again.
- **Edit any note:** leaders and assistants can edit and re-share any note, even one someone else wrote. The note's author can always push updates, even when not leading.
- **Send to one player:** anyone can send a note to a single player, in the group or not. They're asked whether to keep it.
- **Sample notes:** four examples are filed under the raid **Sample**: how notes work, boss assignments, a trash kill order and raid rules. Copy from them, edit them or delete them; deleted samples don't come back.
- **Link a map:** pick a boss under **Map** in the note editor to link its [Visual Map](#visual-maps) to the note, one map per note. The map opens with the note, and the **Map** button on the notes window closes and opens it. Pushing or sending the note sends its map too; push the note again after changing the map.
- **Import/Export** (under Raid Tools): tick notes, and [maps](#visual-maps), to export them as text you can copy, or to delete them all at once (Select all / Select none). The filter above the list shows only notes or only maps; changing it unticks what it hides. Paste exported notes into the box and click **Import**; a note with the same title as one you have replaces it.
- **Notes window:** move, resize and lock it, make its background see-through and change the text size. Its menu lists your notes by raid so you can switch between them.

## Visual Maps

A planner for every boss in Barrow Deeps, Hyjal Summit and Onyxia's Lair, on a map of the room seen from above. It's under **Raid Tools** > **Visual Maps**. Changes are saved as you make them, one plan per boss.

- **Place pieces:** pick **Raider**, **Role**, **Mark**, **Area**, **Arrow** or **Note**, then click the map. For an arrow, drag from its start to its tip.
- **Abilities:** the panel beside the window lists the boss's abilities with the game's own icons and descriptions. Click one, then click the map.
- **Change pieces:** drag a piece to move it. Right-click it to name it, change its radius (in yards) or color, or delete it.
- **Move the map:** drag it to move around and use the mouse wheel to zoom. The view is saved with the plan, so raiders see the part you chose. **Reset view** goes back to the boss.
- **Phases:** up to 6. **+ phase** copies the one you're on. Right-click a phase to rename, move, empty or delete it. **Play** shows them in order and reads each one's name and notes aloud; click it again to stop.
- **Voice:** Play uses the game's own text to speech, at the speed from the game's Text to Speech options (under Accessibility) and FAA's own volume, full unless you lower it. Only you hear it. The **Voice** button on the maps window turns it on and off; right-click it, or use **Menu** > **Voice**, to pick one of your computer's voices, set the **Volume**, or **How to add a voice** for how to get more. On Windows the game only finds SAPI 5 ("Desktop") voices, not the ones added in Windows' Settings. **Automatic** prefers natural-sounding ones when you have any.
- **Push to Raid:** the leader or a raid assistant can push a plan to everyone in the group, and it pops up in their maps window. **Send** sends it to one player, who is asked whether to keep it. Both need FAA 2.7.0 or newer on their side.
- **Plans you get** are kept beside your own and never replace it, unless you pick **Use as my plan** in the maps window's menu.
- **Import/Export** (under Raid Tools): tick maps to export them as text, for example to post on Discord, or paste exported maps in. An imported map replaces your plan for that boss.
- **Maps window:** `/faa maps` opens it. Move, resize and lock it, make its background see-through and change the text size. Its menu lists your plans and the ones shared with you.

The maps are the game's own pictures, already in your game folder, so they add nothing to the download. Where each boss stands was read off those pictures and can be some yards off; drag the boss if it is.

## Marks bar

One panel with a row of group buttons and two rows of marks.

**Who sees it**

- In a group or raid, only the **leader and assistants** see the bar.
- **Show in a raid** is on by default. Turn on **Show in a party** too to see the bar in 5-player groups. With both off, the bar always shows, even solo.

**What's on it**

- **TARGET row:** the eight raid icons. Left-click marks your target, right-click removes its mark. The **x** tile removes every target mark.
- **GROUND row:** the eight world markers, each beside the target icon with the same symbol and drawn on a glowing ring in its color so they're easy to tell from target marks. Left-click, then click the ground to place one; right-click removes it. The **x** tile removes them all.
- **Group buttons:** Ready (ready check), Buffs (opens Buff Inspection), Set Roles (asks everyone to choose a role) and Pull (left-click starts the countdown, right-click cancels it).
- **FAA logo:** opens the options tab you choose.

**Countdown sounds** play when anyone starts a countdown, with a tick at 5 and 4 seconds and the start sound again at 3, 2 and 1. You can turn them off.

**Layout options** (Mark Bar tab):

| Option | What it does |
| --- | --- |
| Vertical layout | Stacks the bar: logo, group buttons, then TARGET and GROUND as two columns |
| Compact | Drops the logo and row labels; stacked buttons show just their icons |
| Buttons at the bottom | Puts the group buttons under the marks |
| Buttons | Hides any of the group buttons |

## Buff and Gear Inspection

Both share one window as two tabs, and their settings are on the **Inspection** tab of the options. Anyone can open it at any time. On ready checks it pops up for leaders and assistants, and for everyone when the raid leader ticks **Pop up for all Raiders**. Drag the window's bottom right corner to make it larger or smaller; right-click the corner for normal size.

**Buff Inspection** pops up when a ready check starts (anyone can turn the pop-up off for themselves). Once everyone answers (or time runs out), it fades out and closes after 15 seconds; change the time, or set 0 to keep it open, on the **Inspection** tab. Each player gets a row showing:

- their ready answer
- food, flask and elixirs (hover to list them)
- weapon stones or oils (from FAA users; both hands when dual wielding)
- class buffs: Intellect, Fortitude, Spirit, Shadow Protection, Mark of the Wild and four Blessings (Kings, Might, Wisdom and Light)
- durability (from FAA users; others show a dash)

Only buffs that matter are counted. If your raid doesn't need food, flasks, elixirs or weapon enhancements, untick them under **Required consumables** on the **Inspection** tab. Tick **Flask or Elixirs** there to pass anyone with a flask, or with 2 elixirs (you can change the number) and no flask. Buffs that do nothing for a class (like Intellect on a Warrior) are ignored, and only buffs your group can give count: no Intellect without a mage, and only as many Blessings as you have Paladins.

**Custom flasks and elixirs:** to check for specific ones instead of any flask or elixir, tick **Use custom sets by class, spec and raid** on the **Inspection** tab and click **Edit custom sets**. A window opens beside the options: pick a raid, class and spec, then tick what they should have.

- Pick one flask, and every elixir they need. Once you tick a flask, the others are grayed out; untick it to change it.
- Elixirs that raise the same stat don't stack, so those are grayed out too: hover one to see what it clashes with. Two elixirs that only share the 2% crit (such as Mongoose and Grizzly) are allowed: you lose the second crit, not its stat.
- A set can be for one raid or **All raids**, and for one spec or **All specs**. Each player is checked against the closest one: the raid you're in before All raids, then their spec before All specs. Raid sets only count while you're inside that raid.
- Players no set covers follow **Required consumables**. Turn custom sets off and everyone does; your sets are kept.
- **Compact view** names the flask and elixirs a player is missing. In the full view, hover their Flask or Elixirs cell to see their set and what's missing.
- A player's spec is the talent tree with the most points. FAA 2.5.0 or newer sends it; other players are inspected when they're near you and out of combat. Until it's known, only their class's **All specs** set applies. Feral Druid tanks and cats share a tree, so they share a set.
- **Clear this set** empties the raid, class and spec you're looking at. **Clear all sets** empties every one (it asks first).
- To share all your sets, use the row under **Edit custom sets**: type a name (or leave it empty for your target) and click **Send**, or click **Share with Raid** if you lead the group or are a raid assistant. They need FAA 2.5.0 or newer. Each player is asked first: accepting replaces all of their own sets and turns custom sets on.

**With [PallyPower](https://www.curseforge.com/wow/addons/pally-power):** if you have it and Blessings are assigned in it, each player is checked for exactly the Blessings assigned to them, including single-player assignments. FAA only reads the assignments, and reads them again every time it checks buffs. Without PallyPower, or with nothing assigned, Blessings are counted as above. Salvation and Sanctuary are never checked, even when assigned. The **Inspection** tab says whether PallyPower was found.

The ring around the inside of the window is **green** when everyone has every buff that counts and **red** when anyone is missing one. No ring means someone can't be checked (offline, out of range or in combat) and no one else is missing anything.

**Compact view** switches from the full grid (columns grouped under each class's icon) to a buff count plus only the missing buffs. With PallyPower assignments, each missing Blessing is followed by the first name of the Paladin assigned to it.

**Gear Inspection** shows everyone's gear with each item's level on its icon. Enchantable pieces are outlined:

- **green:** enchanted
- **red:** not enchanted
- **orange:** enchanted with something that likely doesn't suit the class, such as caster stats on Warriors and Rogues, physical stats on Mages, Priests and Warlocks, or Strength or caster stats on Hunters

Armor kits count as enchants. An Enchants column counts how many are done.

## Auto Mark

Hold **Alt** and left-click a mob to mark it. Change the modifier (Alt, Ctrl or Shift), or turn it off, on the **Auto Mark** tab.

- **Mark order:** each click gives the next mark in your order: Skull, Cross, Square, Moon, Triangle, Diamond, Circle, Star. Untick any you don't use. Mobs that already have a mark are skipped (checked out of combat).
- **Fixed marks:** always give a mob the same mark. Click **Edit fixed marks** to open a window beside the options with a row per target: its name and a dropdown for its mark. **Add target** adds a row and the **x** removes one.

The game allows one mark per click.

## Enemy Frames

A compact list of the enemies your group is fighting, one thin line each. It's off by default: turn it on under **Enemy Frames** > **General**, with `/faa enemies`, or with a minimap click.

- **Colors:** green when a tank (or a pet) has the enemy, red when someone else does, blue when it's in combat without a target (usually crowd controlled), and yellow when it's idle. You can change them all.
- **Tanks** are players with the tank role or set as main tank. In a group without one, everything you fight is red. Solo, everything you fight is green.
- **Which enemies:** those in combat, plus your target and focus. On General you can show only elites and bosses, or leave out enemies that are gray to you.
- **List or squares:** untick **Compact list** on General for squares like the raid frames' instead. **List width** is under it.
- **Casts:** in the list, a strip fills under the line and the spell's name takes the right label's place. Squares have a cast bar with the name.
- **Glow:** an enemy's line or square glows gold while it casts a spell that can be interrupted, whether or not your own interrupt is ready.
- **Debuffs and buffs:** up to 5 of each, with their time left and stacks: yours first, then ones you can apply, then the rest. The list has debuffs beside it on the right and buffs on the left, so it stays clear of the screen's edges by the room they need. Squares have debuffs at the bottom right and buffs at the top right.
- **Show your focus on top** (General, off by default) puts your focus on a line of its own above the others. It shows there even without a nameplate. In places where the game hides from addons which nameplate is your focus, it also stays in its usual spot.
- **Raid marks** show on the left.
- **Crowd control:** the icon and time left of the longest crowd control on the enemy.
- **Tooltip:** level, type, health, target and status, then every debuff and buff on the enemy with its time left, buffs in green.
- **Labels** (Config): pick the text on the left and on the right (on squares, the left of the first line and the right of the second), using `[name]`, `[level]`, `[%]`, `[health]`, `[maxhealth]`, `[target]`, `[type]` and `[threat]`. For example, `[%]%` shows 100%, and `[health] ([%]%)` shows 12,000 (100%).
- **Only my debuffs** (Config, off by default) shows just the debuffs you put on the enemy. Everyone else's are in the tooltip.
- **Number, size and corner of debuffs and buffs** (Config): pick how many of each show (0 to 5), and make the icons bigger or smaller. The tooltip still lists them all. In the list they're never higher than the line; a bigger text size makes lines higher. On squares you also pick a corner for each kind. There they stay inside the square and behind the text, so with bigger icons fewer fit; a wider square fits more. If you pick the same corner for both, the buffs go above or below the debuffs.
- **Look** (Config): number, size and spacing, squares in a row and their size, scale, font, texture, colors and background. **Show test enemies** on General lets you set it up without a fight.

Good to know:

- Enemy nameplates must be on. The game only shows addons enemies that have a nameplate on your screen.
- The game doesn't let addons count who targets an enemy in a raid, so there's no count.

## Raid cooldowns

A small window that shows, for each cooldown you track, who in the group has it and when it's ready. It's off by default: turn it on from the **Cooldowns** tab or with `/faa cd`.

- **What it tracks:** Rebirth, Reincarnation and Soulstone are ticked by default. You can also track Innervate, Tranquility, Mana Tide Totem, Divine Intervention, Lay on Hands, Blessing of Protection, Fear Ward, Power Infusion, Evocation, Shield Wall, Last Stand, Challenging Shout and Challenging Roar.
- **Each spell** shows how many holders are ready (for example `2/3`), then one line per player: **Ready**, the time left, **Dead**, **Offline**, or a missing reagent (**No seed**, **No Ankh**, **No stone**, **No Symbol**). A warlock's line also shows who has their soulstone.
- **Click a spell** to post who has it ready to raid or party chat.
- **Right-click** the window to pick spells, lock it, open the options or hide it.
- **Moving it:** drag it any time, even in combat, unless you lock it.

Where the times come from:

| Player | What FAA knows |
| --- | --- |
| Runs FAA 1.0.3 or later | Their own FAA sends their exact cooldowns (talents included), missing reagents and soulstone target. From 2.4.0, seeds, Ankhs and Symbols don't count as missing for players with **Reagent Economy** in the Legacy Tree. |
| Doesn't run FAA | A cast the game shows starts the spell's usual cooldown, marked `~` (talents can make it shorter). Who has a spell is worked out from class, level and race; talent spells (Mana Tide, Power Infusion, Last Stand) appear once used. |

Good to know:

- WoW: Forever doesn't let addons read the combat log, so FAA can't see every cast the way older Classic addons do.
- During boss fights the game holds addon messages, so updates from FAA users arrive when the fight ends. Casts the game shows still count right away.
- Dead or offline players don't count as ready. Reincarnation still counts while the shaman is dead.

## Version Check

The **Version Check** button at the top right of the options lists everyone in your group with their versions of FAA, **DBM Core** and **DBM - Forever and Vanilla**, compared with yours, and of **PallyPower**. Out-of-date players come first, then those missing something, then everyone who's current.

- **Green** is the same as yours or newer, **orange** is older, and **-** means none was seen.
- **FAA:** opening the page asks everyone's FAA, so answers take a few seconds; reopen it to ask again.
- **DBM:** you need DBM yourself. Every DBM tells the group its versions when someone joins, and FAA reads them from your DBM, so players without FAA show too. If you don't have DBM - Forever and Vanilla, others' versions show but aren't compared.
- **PallyPower:** only paladins can be out of date or missing it, compared with the newest version in your group, so you don't need it yourself. Other classes' versions show in gray and are never a problem. PallyPower doesn't share its version, so FAA does: players without FAA 2.6.0 or newer show **-**.
- During boss fights new answers wait until the fight ends.

## Instance Tracker

A log of what you do in instances, on every character. It's off by default: turn it on from the **Instance Tracker** tab, then open the window with `/faa runs` or by shift-right-clicking the minimap icon. Click a row to open its details in a window beside the list. While it's off it records nothing.

- **Runs:** every dungeon, raid and battleground run with time inside, kills, XP, looted money, reputation, honor, your levels in and out, who was in your dungeon group, and the rare and better items that dropped with who won each one.
- **Runs this hour:** the game lets you reset and enter each dungeon 5 times an hour. Entering a dungeon tells you which run this is and, at the limit, when you can start another. Change the number in the options if Blizzard changes the limit.
- **Run summary:** shown when you leave, to you or in party chat, with the parts you pick (including XP per hour and runs to your next level).
- **Resets:** when you lead a group and reset instances, FAA tells the group.
- **Characters:** level, XP, rested XP, money, bag space, durability, professions, class reagents and saved raids for each character, as of its last login.
- **Trades:** who you traded with, and the money and items each way.

Good to know:

- **Same run or a new one?** Forever hides from addons which copy of a dungeon you're in. Going back in within 30 minutes counts as the same run, unless the instance was reset or you left your group. A raid you're saved to is one run for the week. Right-click a run to merge it with the one before, split it or delete it.
- **Instance ID:** a raid run's details show its ID once you're saved to it, and a character's visits with the same ID are always one run (so it can't be split). The game doesn't give addons an ID for dungeons.
- FAA only sees a reset if you did it, or if your group leader runs FAA with the tracker on.
- The hourly count adds up all your characters. Blizzard hasn't said whether its limit is per character or per account, so this is the safe reading.
- Kills are the ones that gave you XP or that the game credits to your party, whichever is more.
- FAA keeps your last 50 instances, all characters together. Change it with **Instances to keep** on the tab (10 to 500); the oldest are deleted when you next enter an instance. It also keeps your last 300 trades.
- Loot lists what players got while you were inside, and items everyone passed on. When the raid uses **Gargul** to award loot and you have Gargul installed, each item shows who Gargul awarded it to; other items show who looted them, as before. Hover an item for its tooltip.

## Looter

Counts the gold you make in a session. Open **Looter** in the sidebar of `/faa` and click **Open Looter**, or pick it for a minimap click. In the window, **Start** begins a session, **Pause** stops it, and **Reset** saves it in the history and starts over. A session lasts through `/reload` and logging out.

- **Looted gold:** coins you loot (your share in a group) and quest gold. Money from vendors, mail and the auction house isn't counted.
- **Vendor price:** what the items you loot or get from quests sell for at a vendor. Crafted items don't count.
- **Auctionator price** (with Auctionator installed): the same items at their Auctionator price, or the vendor price when that's higher. Items that bind when picked up always count at the vendor price.
- **Trades** (turn on **Count trades** on the tab): while a session is counting, money and items you get in a trade add to the totals, and what you give away subtracts from them. Items count at the same prices as loot.
- **Vendor total:** looted gold plus the vendor price of your items, and trades.
- **Auctionator total** (with Auctionator installed): looted gold plus the Auctionator price of your items, and trades.
- **Per hour:** the Auctionator total over the time counted, or the vendor total without Auctionator. Paused time doesn't count.
- The window lists every item looted, most valuable first. Hover one for its tooltip.
- **Loot history** (on the tab): opens your past sessions in a window beside the options: when and where each began, its time and total. Click one for its totals and items, right-click it to delete it. Sessions are saved on **Reset** and when a new instance starts one. The last 25 are kept, for all characters; change that on the tab.
- **Looter window:** move it, drag its bottom right corner to resize it, and use its **Menu** to change the opacity and text size, lock it, or move the items looted to the right or left of the totals (or hide them).
- Items aren't counted while a vendor, mail, bank, guild bank or auction house window is open, since what you buy or take out isn't loot.
- **Start and end with each instance** (needs the Instance Tracker on): entering an instance starts a fresh session and leaving ends it. Each run's details in the Instance Tracker show its looted gold, item prices, trades, totals and gold per hour.

## Combat logging

Logging turns on in raids (and in dungeons, if you choose) and off when you leave. It also turns on the game's Advanced Combat Logging, which log sites need.

## Slash commands

| Command | What it does |
| --- | --- |
| `/faa` | Open or close the options |
| `/faa notes` | Open or close the notes window |
| `/faa maps` | Open or close the maps window |
| `/faa inspect` | Gear Inspection |
| `/faa buffs` | Buff Inspection |
| `/faa ml` | Set the master looter now |
| `/faa tanks` | Choose main tanks |
| `/faa cd` | Turn the cooldown tracker on or off |
| `/faa runs` | Open or close the Instance Tracker |
| `/faa enemies` | Turn Enemy Frames on or off |
| `/faa pull 10` | Pull timer in seconds (0 cancels) |

## Markdown in notes

Each line of a note stays its own line. In the note editor, the **Icons** and **Raid members** buttons insert an icon code or a group member's name at the cursor.

| Type this | To get |
| --- | --- |
| `#`, `##`, `###` | Headings |
| `- item` / `1. item` | Bullets / numbered lines |
| `> quote` | A quote |
| `---` | A divider |
| ```` ``` ```` | A code block |
| `**bold**`, `*italic*`, `` `code` `` | Inline styles |
| `{star}` `{circle}` `{diamond}` `{triangle}` `{moon}` `{square}` `{cross}` `{skull}` | Raid icons (`{rt1}`–`{rt8}` and `{x}` also work) |
| `{tank}` `{healer}` `{melee}` `{ranged}` | Role icons (`{dps}` in older notes shows the melee icon) |
| `{warrior}` `{paladin}` `{hunter}` `{rogue}` `{priest}` `{shaman}` `{mage}` `{warlock}` `{druid}` | Class icons |

Good to know:

- Group members' names show in their class color: the full name (`First Last`), or the first name alone when no one else in the group shares it. Colors update as people join.
- The game's fonts have no bold or italic, so bold shows in gold, italic in light blue and code in light green.
- Icons are FAA's own pictures in `Assets/Emoji`, drawn at the height of the line.

## Names in WoW: Forever

Forever has no realms. Every character has a first name and a surname, and only the pair is unique. FAA always uses full names (`First Last`), so two raiders who share a first name are never mixed up. This covers note sharing and leader checks, the Auto Set lists, invites and Gear Inspection.

## How FAA follows the game's rules

- Notes, maps and other addon messages go out in small parts, a few per second. While the game locks chat messaging (boss encounters), they wait.
- Whispers whose text or sender the game keeps secret are skipped. FAA never reads secret values.
- The cooldown tracker skips casts and cooldowns the game keeps secret, and reads only your own cooldowns. Other players' times come from their FAA or from casts the game shows.
- Enemy Frames hands secret names, health, marks, casts, debuffs and buffs straight to the game's own text, bars and icons to show, and never reads them.
- The marks bar uses secure buttons, so moving, resizing, showing or hiding it waits until combat ends.

## Bugs, features and questions

Join the FAA Discord: https://discord.gg/Xja4mR87Bk (the link is also under **About** in game, at the top right of the options).

## Credits

Auto Mark is adapted from *Auto Marker by Felix - Mouseover Raid Marks for Tanks* by Felix Helleckes, used under the MIT License (its copyright and license notice are in LICENSE). Thank you, Felix!

The Looter counts gold the way *MoneyLooter* by Will0w7 does (MIT License). FAA's code is its own, written from how MoneyLooter works. Thank you, Will0w7!

Which of the game's pictures make up the maps in Visual Maps, and where each goes, is from *Dungeon Planner* by xdk78, used under the MIT License (its copyright and license notice are in LICENSE). Thank you, xdk78!

## Disclaimer

FAA was made with the assistance and use of Claude AI by Anthropic, which helped write its code and documentation.
