local _, ns = ...

--------------------------------------------------------------------------------
-- Change log
-- Every version's changes, newest first, shown by the Change Log button on
-- the options window (see Options.lua). Addons can't read files from disk in
-- game, so the history lives here; CHANGELOG.md in the repo has the same
-- text. Add a new version at the top of both on each release.
-- Each version: version, date (YYYY-MM-DD) and its added, changed, removed
-- and fixed lists (any may be left out).
--------------------------------------------------------------------------------
ns.CHANGELOG = {
  { version = "2.7.2", date = "2026-12-31",
    added = {
      "Modern look for all of FAA's windows and the marks bar: flat and dark, with thin gray lines. Tick Modern look at the top of the options window, left of Version Check, then click Reload now. Off by default: the classic look stays unless you change it.",
      "Looter: two gold per hour lines, one at vendor prices and one at auction prices. Click a line to open its breakdown: looted gold, item prices, trades and total. Both are closed at first.",
      "Looter: a button on the window hides the looted items, which shrinks it to the totals, and shows them again at the size you had.",
      "Auto Set: a Set raid assistants now button, which says in chat who was set.",
    },
    changed = {
      "Looter: Pause, Reset and Menu share one row, the top right shows where the session began, and the session time counts in seconds.",
    },
    fixed = {
      "Auto Set: raid assistants by guild rank are set wherever the raider is. FAA could only read the rank of players near you.",
      "Options: notes under checkboxes no longer creep to the left, and the Looter tab's text is shorter.",
      "Visual Maps: the thin lines across the maps, where two map pictures meet, are gone.",
    },
  },
  { version = "2.7.1", date = "2026-12-29",
    removed = {
      "Visual Maps: the voice that read your plans aloud on Play, with its Voice button and menu. Play now shows each phase for 3 seconds.",
    },
  },
  { version = "2.7.0", date = "2026-12-29",
    added = {
      "Visual Maps (new under Raid Tools): plan each boss in Barrow Deeps, Hyjal Summit and Onyxia's Lair on a map of its room, seen from above.",
      "Visual Maps: place raiders in class color, roles, raid marks, areas in yards, arrows and notes. Drag a piece to move it; right-click it to name it, change its radius or color, or delete it.",
      "Visual Maps: each boss's abilities are listed beside the map with the game's own icons and descriptions. Click one, then click the map.",
      "Visual Maps: split a plan into up to 6 phases and play them in order. Play reads each phase's name and notes aloud; the Voice button on the maps window turns that on and off, and right-clicking it picks the voice and shows how to add more. Undo and Redo go back up to 30 steps.",
      "Visual Maps: Push to Raid (leader or assistants) pops your plan up for everyone, or Send it to one player, who is asked first. They need FAA 2.7.0 or newer. A plan you get never replaces your own.",
      "Visual Maps: a maps window for the fight, which you can move, resize, lock and see through. Open it with /faa maps, Show in window or a minimap click.",
      "Import/Export: export and import your Visual Maps plans too, alone or together with notes, to share them outside the game. A filter at the top lists only notes or only maps. An imported map replaces your plan for that boss.",
      "Notes: link a boss's map to a note with the new Map setting in the note editor, one map per note. The map opens with the note; the Map button on the notes window closes and opens it.",
      "Notes: when you push or send a note, its map goes with it and opens with the note for everyone who gets it.",
    },
  },
  { version = "2.6.0", date = "2026-12-28",
    added = {
      "Version Check: also shows everyone's version of PallyPower. Only paladins are marked out of date, or missing it, compared with the newest version in your group. For other classes it just shows, in gray.",
      "Version Check: you don't need PallyPower yourself to check it, but players need FAA 2.6.0 or newer for theirs to show.",
      "Looter: a Loot history button on the Looter tab of /faa opens your past sessions in a window beside the options, with when and where each began, its time and total. Click one for its totals and every item looted; right-click to delete it.",
      "Looter: sessions are saved when you click Reset, or when a new instance starts one. It keeps the last 25, for all your characters; change that with \"Sessions to keep\" on the same tab.",
    },
    changed = {
      "Version Check: the last column is now called Status, and says Up to date instead of Same as yours.",
    },
    fixed = {
      "Looter: when you reset while counting, or enter an instance, time from the old session no longer carries over to the new one.",
    },
  },
  { version = "2.5.0", date = "2026-12-27",
    added = {
      "Custom flasks and elixirs for Buff Inspection: choose exactly which flasks and elixirs to check for, by raid, class and spec. Tick \"Use custom sets by class, spec and raid\" on the Inspection tab of /faa, then click Edit custom sets. Off by default, and with it off nothing changes.",
      "Custom sets: pick one flask, and every elixir they need. Elixirs that raise the same stat don't stack, so once you tick one, the others are grayed out. Make a set for one raid or all of them, and for one spec or the whole class; the closest one is used. Players without a set follow Required consumables.",
      "Custom sets: Clear this set empties the one you're editing; Clear all sets empties every one.",
      "Share your custom sets, under Edit custom sets: Send them to your target or a name, or Share with Raid if you lead or assist. Players are asked before using them, since they replace their own.",
      "Buff Inspection: with custom sets on, Compact view names the missing flask and elixirs. In the full view, hover the cell.",
      "Specs come from talents: sent by FAA 2.5.0 or newer, or read by inspecting nearby players out of combat.",
      "The options window and the Inspection window (Buff and Gear Inspection) can be made larger or smaller: drag the bottom right corner. Right-click it for normal size. Each remembers its size.",
    },
    changed = {
      "Options: General is one page again, with the slash commands and minimap icon settings. What FAA does and the Discord link moved to the new About button at the top right.",
    },
    removed = {
      "Buff Inspection: the Blessing of Sanctuary column, even when PallyPower assigns it.",
    },
  },
  { version = "2.4.0", date = "2026-12-26",
    added = {
      "Enemy Frames (new in the sidebar of /faa, off by default): a compact list of the enemies you're fighting. Green: a tank has it. Red: someone else does. Blue: it's in combat without a target, usually crowd controlled. You need enemy nameplates on.",
      "Enemy Frames: each enemy has its health, raid mark, casts, crowd control with time left, and up to 5 debuffs and 5 buffs, yours first. Hover one for its level, type, target and every debuff and buff.",
      "Enemy Frames: an enemy glows while it casts a spell that can be interrupted.",
      "Enemy Frames: prefer raid-frame style squares? Turn off \"Compact list\" on the General page.",
      "Enemy Frames: your focus can show above the others (off by default).",
      "Enemy Frames > Config: size, spacing, font, colors, labels (such as health as 100% or 12,000 (100%)), and which debuffs and buffs show. \"Show test enemies\" on the General page lets you set it up without a fight.",
      "Enemy Frames: gray (low-level) enemies show too, unless you turn that off.",
      "/faa enemies turns Enemy Frames on or off, and the minimap icon's clicks can too.",
      "Version Check: also shows everyone's versions of DBM Core and DBM - Forever and Vanilla, compared with yours. It works for players without FAA too, but you need DBM yourself.",
    },
    changed = {
      "Options: FAA Versions is now the Version Check button at the top right, next to Change Log, instead of a page under Raid Tools.",
      "Options: General is now two pages, Information and Config. Under Raid Tools, Notes is first and Import/Export last.",
    },
    fixed = {
      "Cooldowns: no more \"No seed\", \"No Ankh\" or \"No Symbol\" for players with Reagent Economy in the Legacy Tree. They need this version too.",
    },
  },
  { version = "2.3.2", date = "2026-12-25",
    changed = {
      "Looter: two totals instead of one, in the window and in the Instance Tracker's run details. Vendor total is your looted gold plus the vendor price of your items; Auctionator total is your looted gold plus their Auctionator price. Trades count in both, if you have \"Count trades\" on.",
      "Looter: gold per hour uses the Auctionator total, or the vendor total if you don't use Auctionator prices.",
    },
  },
  { version = "2.3.1", date = "2026-12-22",
    added = {
      "Looter: the window can now be resized by dragging its bottom right corner, like the notes window. It remembers its size and place.",
      "Looter: a Menu button in the window sets its opacity and text size, and locks it in place.",
      "Looter: the window's Menu can move the list of items looted to the right or left of the totals, or hide it.",
      "Looter: \"Count trades\" (new option, off by default) adds what you get in trades to the session's total and subtracts what you give away.",
      "Instance Tracker: a raid run's details now show its instance ID, once you're saved to that raid. Visits with the same ID are merged into one run. The game doesn't give addons an ID for dungeons.",
    },
    changed = {
      "Looter: the vendor price of your loot is now listed above its Auctionator price, in the window and in the Instance Tracker's run details. The total still uses the higher price of each item.",
    },
  },
  { version = "2.3.0", date = "2026-12-21",
    added = {
      "Looter (new tab in /faa): see how much gold you make in a session. It counts looted coins, quest gold and the value of the items you loot, and shows the total and gold per hour. Start, pause or reset a session in its window, which also lists your loot, most valuable first.",
      "Looter: items count at their vendor price, or at their Auctionator price when that's higher (if you have Auctionator).",
      "Looter: \"Start and end with each instance\" (needs the Instance Tracker on) starts a fresh session when you enter an instance and ends it when you leave. Each run in the Instance Tracker then shows its looted gold, item value, total and gold per hour.",
      "The minimap icon's clicks can open the Looter window.",
    },
  },
  { version = "2.2.1", date = "2026-12-21",
    added = {
      "Instance Tracker: if your raid awards loot with Gargul and you have Gargul installed, each item in a run's loot shows who Gargul awarded it to, even when the master looter looted it and traded it on. Changing or undoing an award in Gargul updates it too. Items Gargul didn't award show who looted them, as before.",
      "Instance Tracker: hover an item in a run's loot (or a trade) to see its tooltip.",
    },
    removed = {
      "Buff Inspection: the Blessing of Salvation column. Salvation no longer counts as missing, even when PallyPower assigns it.",
    },
  },
  { version = "2.2.0", date = "2026-12-20",
    added = {
      "Import/Export (new tab under Raid Tools in /faa): tick notes and click Export to get them as text you can copy and share, or paste notes in and click Import. An imported note replaces your note with the same title. You can also delete many notes at once, with Select all or just the ones you tick.",
    },
    changed = {
      "Notes: \"Share with group\" is now Push to Raid.",
      "Notes: a pushed note now pops up in everyone's notes window, and so does every update you push after editing it. Before, only a new note opened, and only for raiders who had it turned on.",
    },
    removed = {
      "The \"Open when the leader shares a note\" option in the notes window's menu. Pushed notes always open.",
    },
    fixed = {
      "Buff Inspection no longer causes a stream of \"Auras cannot be accessed when secret\" errors when the window is open in combat. Buffs the game hides in combat show as unknown, as before.",
    },
  },
  { version = "2.1.0", date = "2026-12-19",
    added = {
      "Raid Cooldowns: under Soulstone, see who in the group has a Soulstone on them and how long it has left, from anyone's stone, FAA or not. It shows in the window (in compact view, in the Soulstone tooltip) and when you click Soulstone to post to chat. In combat the game can hide buffs, so a stone used mid-fight may stay listed until the fight ends.",
    },
    fixed = {
      "Leaving a raid, or giving away raid lead, during combat no longer causes an \"action blocked\" error from the Set Main Tanks window. The window also no longer tries to come back after combat if you're no longer leading.",
      "Raid Cooldowns: an FAA user's cooldown now shows for the rest of the raid as soon as they use it, even in combat, instead of only after the fight. In boss fights the game holds addon messages until the fight ends, as before.",
      "Raid Cooldowns: times are right even when a report had to wait for a boss fight to end. Before, the time left counted from when the report arrived, so it showed longer than it really was.",
      "Raid Cooldowns: a player who joins mid-fight, or whose name the game hadn't loaded yet, no longer goes missing from the window until their cooldowns change.",
      "Raid Cooldowns: with the window showing before you join a group, you now get everyone's cooldowns when you join.",
    },
  },
  { version = "2.0.0", date = "2026-12-17",
    added = {
      "Buff Inspection works with the PallyPower addon. When you have PallyPower and blessings are assigned in it, each player is checked for exactly the blessings assigned to them, including single-player assignments. FAA only reads the assignments, and checks them again every time it checks buffs.",
      "PallyPower status (Inspection tab): says whether the addon was found, so you know if FAA can check its assignments.",
      "Required consumables (Inspection tab): untick Food, Flask, Elixirs or Weapon enhancement if your raid doesn't need it, and Buff Inspection never counts it as missing.",
      "Flask or Elixirs (Inspection tab, off by default): a raider passes with a flask, or with 2 elixirs and no flask. You can change how many elixirs it takes.",
      "Buff Inspection: a ring around the inside of the window is green when everyone has every buff that counts, and red when anyone is missing one. No ring means someone can't be checked (offline, out of range or in combat) and no one else is missing anything.",
      "Buff Inspection: a Blessing of Sanctuary column. It only counts for players assigned it in PallyPower.",
    },
    changed = {
      "With PallyPower assignments, the compact view names each missing blessing and the paladin assigned to it, like \"Kings (Uther)\", instead of a count. Long lists wrap onto more lines. Without PallyPower, or with nothing assigned, blessings are counted as before: one per paladin in the group.",
    },
  },
  { version = "1.0.7", date = "2026-12-16",
    added = {
      "Instance Tracker (new tab, off by default; open it with /faa runs or Shift + right-click on the minimap icon). Logs your last 50 dungeon, raid and battleground runs across all characters. You can change how many it keeps.",
      "Click a run for its details: time, kills, XP, money, reputation, honor, your group, and every rare or better drop with who won it. Right-click to merge, split or delete runs.",
      "Entering a dungeon tells you which run this hour it is and, at the limit (5 per dungeon), when you can start another.",
      "A run summary when you leave: to you, to party chat, or off.",
      "When you reset instances as group leader, FAA tells the group.",
      "Characters and Trades lists: money, bags, durability, professions and saved raids for each character, and who you traded with.",
      "FAA Versions tab: everyone in your group with their FAA version, out-of-date players first. Replaces the FAA column in Gear Inspection.",
      "Minimap icon: pick what each click opens, with or without Shift (General tab).",
      "Notes: a {ranged} role icon.",
    },
    changed = {
      "Notes: the {dps} icon is now {melee}. Notes that use {dps} still show it.",
      "Options: Invites, Auto Set, Notes, Inspection, Cooldowns, Logging and FAA Versions are now under Raid Tools in the sidebar. Click it to fold them up.",
    },
  },
  { version = "1.0.6", date = "2026-12-14",
    changed = {
      "Mark Bar: the GROUND row now follows the TARGET row's order, so each world marker sits beside the target icon with the same symbol (skull next to skull, and so on).",
    },
    fixed = {
      "Mark Bar: the x at the end of the TARGET row now removes every target mark (it used to remove only your target's mark).",
    },
  },
  { version = "1.0.5", date = "2026-12-12",
    added = {
      "Raid cooldowns: a compact view (Cooldowns tab, or right-click the window). Each spell takes one line showing how many players have it ready, or the soonest timer when no one does. Hover a spell to see who has it and when it's ready.",
    },
    changed = {
      "Performance: FAA does less work in raids and combat. Buff and Gear Inspection only watch for buff and item updates while their tab is open. The cooldown tracker no longer reads or sends your cooldowns during combat (your own casts still count at once, and exact times reach the group when combat ends), and skips this entirely if you have none of the tracked spells. Its window redraws every second only while a timer is counting down. Addon messages wait quietly through boss fights, and Auto Mark re-reads your fixed marks only when you change them.",
    },
  },
  { version = "1.0.4", date = "2026-12-12",
    changed = {
      "Mark Bar: \"Show in a party\" and \"Show in a raid\" (were \"Only show in group\" and \"Only show in raid\") now work on their own. With both on, the bar shows in parties and raids; before, raid won. With both off, it always shows, even solo.",
      "Buff and Gear Inspection: anyone can now open them by hand (Inspection tab buttons, /faa buffs, the marks bar), not just leaders and assistants. The raid leader's \"Open for all Raiders\" is now \"Pop up for all Raiders\" and only decides who gets the pop-up on ready checks.",
    },
    removed = {
      "Auto Mark: the four key bindings (Mark, Marking mode, Restart the order, Remove the mark) and the \"Mark my target\" and \"Marking mode ends when combat starts\" options. Mark mobs with Alt + left click (or the modifier you pick on the Auto Mark tab). A key you bound to one of them does nothing until you bind it to something else.",
    },
    fixed = {
      "Fixed an error blaming FAA (\"FAA called GetGuildLinkStatus()\") when the guild settings window opened. FAA's questions (keep a shared note, delete a note) now use FAA's own small dialog instead of the game's shared popups, which Blizzard's guild window also uses.",
    },
  },
  { version = "1.0.3", date = "2026-12-12",
    added = {
      "Raid cooldown tracker (new Cooldowns tab, off by default; /faa cd turns it on or off). A small window shows who has each tracked cooldown and when it's ready: Rebirth, Reincarnation and Soulstone by default, plus Innervate, Tranquility, Mana Tide, Divine Intervention, Lay on Hands, Blessing of Protection, Fear Ward, Power Infusion, Evocation, Shield Wall, Last Stand and Challenging Shout and Roar.",
      "Players running FAA 1.0.3 send their exact cooldowns, missing reagents (seed, Ankh, soulstone, Symbol of Divinity) and who has their soulstone. For everyone else, a cast the game shows starts the usual cooldown, marked with ~.",
      "Dead or offline players don't count as ready (a shaman's Reincarnation still does).",
      "Click a spell in the window to post who has it ready to raid or party chat. Right-click for the menu: pick spells, lock, options or hide.",
      "The window can be dragged in combat, or locked in place.",
    },
    changed = {
      "Options: Buff Inspection and Gear Inspection settings moved from the Mark Bar tab to their own Inspection tab, with buttons to open each.",
    },
  },
  { version = "1.0.2", date = "2026-12-09",
    added = {
      "Gear Inspection: players with FAA 1.0.2 now send their own gear, so it shows within a second or two from any distance, with no inspecting. Players without FAA are still inspected.",
      "Gear Inspection: an FAA column shows each player's FAA version: green when current, orange when older than yours, \"-\" when none was seen.",
      "Hover Buff Inspection's Repair header to see where durability comes from. Only players running FAA can report it.",
    },
    changed = {
      "Gear Inspection: reopening the tab shows gear at once. It only re-checks players not seen in the last 5 minutes (Refresh checks everyone). A player who doesn't answer an inspect is tried once more.",
    },
    fixed = {
      "Buff Inspection: durability and weapon stones or oils now update when you open the window or click Refresh, not only on ready checks.",
      "Buff Inspection: buffs that don't count for a class (Spirit or Intellect on a Warrior or Rogue, Might on a caster) now show their icon when the player has them. They still aren't counted or listed as missing.",
    },
  },
  { version = "1.0.1", date = "2026-12-08",
    added = {
      "Buff Inspection now fades out and closes 15 seconds after a ready check ends. Change the time (or set 0 to keep it open) under Inspection window on the Mark Bar tab.",
      "Four sample notes under the raid \"Sample\" (how notes work, boss assignments, trash kill order, raid rules) to copy from or edit. Delete any you don't need.",
      "A Discord link on the General tab (/faa) for bugs, feature requests and questions.",
    },
    changed = {
      "Options: the Mark Bar tab is tidied up and fits the window. Scale, opacity and the inspection close time use compact - / + buttons instead of sliders, and the settings are grouped under Marks bar, Layout, Pull timer and Inspection window.",
      "Auto Mark: fixed marks now have their own window. Click Edit fixed marks to list each target's name with a dropdown for its mark, add targets and remove them. Your existing fixed marks carry over.",
      "The marks bar now only shows in a group or raid for the leader and assistants, the players who can use it.",
      "\"Only show in raid\" is now on by default for the marks bar. If you already use FAA, your current setting is kept.",
      "The README is reorganized into short sections so it's easier to read.",
    },
  },
  { version = "1.0.0", date = "2026-12-07",
    added = {
      "Auto-invite by whispered keyword (anyone, guild, or guild and friends), and auto-accept of invites from guild or friends.",
      "Auto Set: master looter from your priority list, raid assistants by guild rank or name set for you when you lead a raid, and a window to pick main tanks.",
      "Raid notes in Markdown, filed by raid, with raid, role and class icons and group members' names in class colors. The leader or an assistant shares notes with the group and can edit and re-share any note; a note's author can always push updates. Anyone can send a note to one player. The notes window can be moved, resized, locked, faded and its text resized.",
      "Marks bar (wide, vertical or compact): TARGET and GROUND rows (world markers on glowing floor rings), Ready, Buffs, Set Roles and Pull buttons (each can be hidden), countdown sounds (start, 5 to 1), and a logo that opens the options tab you choose.",
      "Inspection window with two tabs, for leaders and assistants (or everyone, if the raid leader allows). Buffs pops up on ready checks: ready answers, food, flask, elixirs, weapon stones or oils, the class buffs your group can give, and durability. Gear: item levels, gear, and missing or wrong-for-class enchants.",
      "Auto Mark: a key marks the mob under your mouse with the next mark of your order (Skull, Cross, ...), plus marking mode, Alt+click and fixed marks per mob. Adapted from Auto Marker by Felix (MIT).",
      "Combat logging turns on in raids (and dungeons if you want), with Advanced Combat Logging.",
      "Minimap icon: click for options, right-click for the notes window.",
      "Built for Forever's first and last names, so raiders who share a first name are never mixed up.",
    },
  },
}
