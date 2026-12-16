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
  { version = "1.0.7", date = "2026-12-16",
    added = {
      "FAA Versions tab: a scrolling list of everyone in your group with their FAA version, out-of-date players first. It replaces the FAA column in Gear Inspection.",
      "Notes: a {ranged} role icon.",
      "Minimap icon: pick what left-click, right-click, Shift + left-click and Shift + right-click each open (General tab).",
      "Instance Tracker (new tab, off by default; /faa runs or a shift-right-click on the minimap icon opens its window). It logs your dungeon, raid and battleground runs on every character: time inside, kills, XP, looted money, reputation, honor, levels and who was in your dungeon group.",
      "Hourly limit: entering a dungeon tells you which run this hour it is, and when you can start another once you reach the limit (5 per dungeon; adjustable if Blizzard changes it).",
      "Run summary when you leave: shown to you, sent to party chat, or off. Pick which parts it has.",
      "When you reset instances as group leader, FAA tells the group.",
      "Characters tab: level, XP, rested XP, money, bag space, durability, professions, class reagents and saved raids for each character you've logged in.",
      "Trades tab: who you traded with, and the money and items each way.",
      "Click a run, character or trade to open its details beside the list.",
      "Right-click a run to merge it with the one before, split it or delete it. Forever doesn't tell addons which copy of a dungeon you're in, so FAA sometimes has to guess.",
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
