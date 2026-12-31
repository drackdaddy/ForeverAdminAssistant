--[[
  FAA - Forever Admin Assistant (WoW Forever)
  Raid admin tools: keyword auto-invite and auto-accept (Invites), master
  looter by priority list (MasterLoot), raid assistants set automatically and
  a main tank prompt (AutoRoles), automatic combat logging (Logging),
  shared Markdown raid notes with a notes window (Markdown, Notes), a planner
  on maps of the raid bosses' rooms (MapData, Maps), a marks
  bar with pull timer and ready check (MarksBar), mouseover auto marking
  (AutoMark), custom flasks and elixirs to check for (Consumables), Buff
  Inspection (BuffCheck)
  and Gear Inspection with enchants (Inspect) as tabs of one window
  (Inspection), a list of the group's FAA and DBM versions
  (Versions), a raid cooldown
  tracker (Cooldowns), a log of runs, characters and trades (Tracker), a
  session gold tracker (Looter), a list of the enemies you fight
  (EnemyFrames), a minimap icon (Minimap) and the options window (Options).

  Forever runs the Midnight (12.x) UI engine and its addon restrictions. FAA
  never reads secret values (whispers whose text or sender is secret are
  skipped), never changes secure frames in combat (the marks bar waits for
  combat to end) and pauses addon messages while the game locks chat
  messaging (boss encounters).

  Forever has no realms: every character has a first name and a surname, and
  only the pair is unique. UnitName returns them as two values, and the game
  joins them with its surname separator (a space) wherever it shows or takes
  a full name (whispers, invites, addon message senders). FAA always works
  with full names (ns.FullName) and finds group members by full name
  (ns.UnitByName).

  Code and state shared between files live on the addon namespace (ns); code
  used by one file stays local to it.
]]
local addonName, ns = ...

--------------------------------------------------------------------------------
-- Saved settings
-- SavedVariables (account): FAADB.
-- Defaults are applied once on ADDON_LOADED. Keys from older versions are
-- dropped and invalid choices are reset. ns.db is the table the game saves
-- (FAADB points to it), so every file can keep its own reference to ns.db.
--------------------------------------------------------------------------------
local defaults = {
  minimapOff = false, minimapAngle = 200, -- minimap icon; angle in degrees, counterclockwise from the right
  minimapLeft = "options", minimapRight = "notes", -- what each click on it opens (a key of WINDOWS)
  minimapShiftLeft = "options", minimapShiftRight = "tracker",
  optScale = 1, inspScale = 1, -- size of the options and Inspection windows (1: normal)
  navFolded = {}, -- the options sidebar's groups that are folded up: [name] = true
  -- Invites
  inviteOn = false, inviteWords = { "inv", "invite" }, inviteExact = true, -- keywords, stored lower case
  inviteFrom = "guild", inviteRaid = true, -- who may use them; convert to raid when the party is full
  acceptFrom = "off", -- auto-accept group invites from
  -- Master loot
  mlConvert = false, -- switch loot to Master Looter when the party becomes a raid
  mlAuto = false, mlList = {}, -- then pick the master looter from mlList (names in priority order)
  -- Raid assistants (by guild rank number and/or name) and main tanks
  asstOn = false, asstRanks = {}, asstList = {},
  tankOn = false, -- open the main tank window when a raid you lead has none
  -- Notes: notes[id] = { title, raid, text, from (sender, nil for your own), time }
  notes = {}, noteSeq = 0, noteShown = "",
  noteSamples = false, -- the sample notes were added (see Notes.lua)
  noteAlpha = 0.85, noteLocked = false, noteFontSize = 12, -- noteFontSize: notes text size
  noteWin = { point = "CENTER", x = 320, y = 60, w = 340, h = 320 },
  -- Visual Maps (see Maps.lua): plans by boss encounter ID, yours and those shared with you
  maps = {}, mapShared = {},
  mapAlpha = 0.85, mapLocked = false, mapFontSize = 12, -- its window, like the notes window's
  mapWin = { point = "CENTER", x = -320, y = 60, w = 480, h = 440 },
  -- Marks bar
  barOn = true, barGroupOnly = false, barRaidOnly = true, barLocked = false, barScale = 100,
  barLogo = "tools", -- the options tab the bar's FAA logo opens
  barVertical = false, -- stacked layout instead of the wide one
  barCompact = false, -- no logo or row labels
  barButtonsBottom = false, -- group buttons under the marks instead of over them
  barAlpha = 100, -- the bar's opacity, percent
  -- Auto mark
  amMarks = { true, true, true, true, true, true, true, true }, -- [raid target number] = used
  amModifier = "ALT", -- modifier + left click marks ("OFF": none)
  amEnemies = true, -- only enemies
  amResetCombat = true, amResetIdle = true,
  amRules = "", -- fixed marks, one "Mob Name = skull" per line
  barHide = {}, -- group buttons hidden from the bar: [key] = true (see ns.BAR_BUTTONS)
  barPos = { point = "CENTER", x = 0, y = -220 },
  pullSec = 10, pullSound = true, -- countdown length; play a sound when any countdown starts
  -- Buff Inspection: pop up on ready checks; when leading, raiders see it too
  buffWindow = true, buffOpen = false, buffCompact = false, -- buffCompact: compact view
  buffClose = 15, -- seconds after a ready check ends that the window fades and closes; 0: never
  buffFood = true, buffFlask = true, buffElixir = true, buffWeapon = true, -- the consumables the raid requires
  buffEither = false, buffElixirs = 2, -- a flask, or this many elixirs without one, is enough
  buffCustom = false, buffSets = {}, -- check your own flasks and elixirs by raid, class and spec (see Consumables.lua)
  -- Raid cooldowns: tracker window, its spot, and the spells tracked ([key] = true, see Cooldowns.lua)
  cdOn = false, cdGroupOnly = true, cdLocked = false, cdCompact = false, -- cdCompact: one line per spell
  cdPos = { point = "CENTER", x = -360, y = 80 },
  cdTrack = { rebirth = true, reincarnation = true, soulstone = true },
  -- Instance Tracker (see Tracker.lua for what itRuns, itTrades and itChars hold)
  itOn = false, itMsg = true, -- itMsg: say how many runs this hour on entering a dungeon
  itLimit = 5, -- runs of each dungeon the game allows an hour
  itKeep = 50, -- runs kept in the log, all characters together
  itStats = "self", itStatHide = {}, -- run summary; parts left out: [key] = true (see ns.IT_STATS)
  itReset = true, itTradeMsg = true, -- tell the group about resets; print money traded
  itMine = false, -- the window lists only this character's runs and trades
  itRuns = {}, itTrades = {}, itChars = {},
  -- Looter (see Looter.lua for what lootSes and lootLog hold)
  lootAH = true, -- value items at their Auctionator price when it is higher than the vendor's
  lootAuto = false, -- start and end a session with each instance (with the Instance Tracker on)
  lootModern = true, -- its window's look: the flat style, or the game's dialog style
  lootAlpha = 0.85, lootLocked = false, lootFontSize = 12, -- its window, like the notes window's
  lootItems = "below", -- where the window lists the items: a key of ns.LISTS.lootItems
  lootOpen = {}, -- the gold per hour lines opened up to show their parts: vendor, auction = true
  lootShown = { place = "below", w = 340, h = 400 }, -- lootItems and the window's size before the items were hidden
  lootWin = { point = "CENTER", x = 0, y = 0, w = 340, h = 400 },
  lootTrades = false, -- count what you trade away and get in trades
  lootSes = { on = false, secs = 0, money = 0, value = 0, vendor = 0, trades = 0, vendorTrades = 0, items = {} },
  lootLog = {}, lootKeep = 25, -- the history, and how many sessions it keeps
  -- Enemy Frames (see EnemyFrames.lua)
  efOn = false, efSolo = true, efElite = false, -- efSolo: also outside a group; efElite: only elites and up
  efCompact = true, efListWidth = 200, -- a list instead of squares; px
  efTrivial = true, -- also enemies that are gray to you
  efCC = true, -- crowd control icons
  efFocusTop = false, -- your focus comes first, above the others
  efTip = true, efTipClass = true, -- mouseover tooltip; its target in class color
  efLocked = false, efHideTitle = true, -- efHideTitle: while locked
  efMax = 20, efPer = 5, -- enemies; squares in a row
  efSqWidth = 100, efSqHeight = 62, efGap = 2, efPad = 5, efScale = 100, -- px, then percent
  efDebuffMine = false, -- only your own debuffs show
  efDebuffMax = 5, efDebuffSize = 18, efDebuffPos = "BOTTOMRIGHT", -- how many, px, a square's corner
  efBuffMax = 5, efBuffSize = 12, efBuffPos = "TOPRIGHT",
  efFont = "game", efFontSize = 10, efTexture = "blizzard",
  efColors = { tank = { 0, 0.8, 0.2, 1 }, loose = { 0.9, 0.1, 0.1, 1 }, cc = { 0, 0.6, 0.9, 1 },
    idle = { 0.8, 0.8, 0.4, 1 }, back = { 0, 0, 0, 0.6 }, border = { 0.6, 0.6, 0.6, 0.9 } }, -- r, g, b, opacity
  efSqLeft = "[name]", efSqRight = "[%]%", -- the labels' text
  efPos = { x = 300, y = 600 },
  -- Combat logging
  logOn = false, logDungeons = false, logStarted = false, -- logStarted: FAA turned logging on
}

-- The options window's tabs, in sidebar order: key, name, the group it is
-- under (nil for none) and, when the name says too little without its group,
-- its name in lists. A group's tabs must follow each other.
ns.TABS = {
  { "general", "General" },
  { "notes", "Notes", "Raid Tools" }, { "maps", "Visual Maps", "Raid Tools" },
  { "invites", "Invites", "Raid Tools" }, { "loot", "Auto Set", "Raid Tools" },
  { "inspection", "Inspection", "Raid Tools" }, { "cooldowns", "Cooldowns", "Raid Tools" },
  { "logging", "Logging", "Raid Tools" }, { "noteio", "Import/Export", "Raid Tools" },
  { "tools", "Mark Bar" }, { "marking", "Auto Mark" },
  { "enemies", "General", "Enemy Frames", "Enemy Frames" },
  { "enemylook", "Config", "Enemy Frames", "Enemy Frames Config" },
  { "tracker", "Instance Tracker" }, { "looter", "Looter" },
}

-- What a click on the minimap icon can open: key, name, and the ns function
-- that opens it.
ns.WINDOWS = {
  { "options", "Options", "ToggleOptions" }, { "notes", "Notes", "ToggleNotes" },
  { "maps", "Visual Maps", "ToggleMaps" },
  { "buffs", "Buff Inspection", "OpenBuffCheck" }, { "gear", "Gear Inspection", "OpenInspect" },
  { "cooldowns", "Cooldowns", "ToggleCooldowns" }, { "tracker", "Instance Tracker", "ToggleTracker" },
  { "looter", "Looter", "ToggleLooter" }, { "enemies", "Enemy Frames", "ToggleEnemies" },
  { "tanks", "Main Tanks", "OpenMainTanks" }, { "none", "Nothing" },
}
-- The clicks: setting, name.
ns.MINIMAP_CLICKS = {
  { "minimapLeft", "Left-click" }, { "minimapRight", "Right-click" },
  { "minimapShiftLeft", "Shift + left-click" }, { "minimapShiftRight", "Shift + right-click" },
}

local CORNERS = { { "TOPLEFT", "Top left" }, { "TOPRIGHT", "Top right" }, { "BOTTOMLEFT", "Bottom left" },
  { "BOTTOMRIGHT", "Bottom right" } }

-- Choice lists: saved value and display name. Used by validation and dropdowns.
ns.LISTS = {
  minimapLeft = ns.WINDOWS, minimapRight = ns.WINDOWS, minimapShiftLeft = ns.WINDOWS, minimapShiftRight = ns.WINDOWS,
  barLogo = {}, -- filled below
  inviteFrom = { { "anyone", "Anyone" }, { "guild", "Guild members" }, { "guildfriends", "Guild and friends" } },
  acceptFrom = { { "off", "Never" }, { "guild", "Guild members" }, { "guildfriends", "Guild and friends" } },
  lootItems = { { "below", "Below" }, { "right", "Right" }, { "left", "Left" }, { "hide", "Hidden" } },
  itStats = { { "off", "Nowhere" }, { "self", "Only to me" }, { "group", "Party chat" } },
  efDebuffPos = CORNERS, efBuffPos = CORNERS,
  -- The third value is the file ("game" font: the game's own, for any language).
  efFont = { { "game", "Game default" }, { "friz", "Friz Quadrata", "Fonts\\FRIZQT__.TTF" },
    { "arial", "Arial Narrow", "Fonts\\ARIALN.TTF" }, { "morpheus", "Morpheus", "Fonts\\MORPHEUS.ttf" },
    { "skurri", "Skurri", "Fonts\\skurri.ttf" } },
  efTexture = { { "blizzard", "Blizzard", "Interface\\TargetingFrame\\UI-StatusBar" },
    { "raid", "Raid frames", "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
    { "skills", "Skill bar", "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar" },
    { "flat", "Flat", "Interface\\Buttons\\WHITE8X8" } },
  amModifier = { { "ALT", "Alt" }, { "CTRL", "Ctrl" }, { "SHIFT", "Shift" }, { "OFF", "Off" } },
}

for i, tab in ipairs(ns.TABS) do ns.LISTS.barLogo[i] = { tab[1], tab[4] or tab[2] } end

local db = {}
ns.db = db

-- Copies known keys from saved (the loaded FAADB) into db, fills defaults,
-- fixes invalid choices and makes FAADB point at db. Table defaults are
-- copied so the defaults table is never handed out.
local function LoadDB(saved)
  for k, v in pairs(saved or {}) do
    if defaults[k] ~= nil then db[k] = v end
  end
  for k, v in pairs(defaults) do
    if db[k] == nil then db[k] = type(v) == "table" and CopyTable(v) or v end
  end
  -- A session from before 2.3.1 lacks the newer totals.
  for k, v in pairs(defaults.lootSes) do
    if db.lootSes[k] == nil then db.lootSes[k] = v end
  end
  if db.barLogo == "config" then db.barLogo = "general" end -- a page of its own before 2.5.0
  for key, list in pairs(ns.LISTS) do
    local valid
    for _, o in ipairs(list) do valid = valid or o[1] == db[key] end
    if not valid then db[key] = defaults[key] end
  end
  FAADB = db
end

--------------------------------------------------------------------------------
-- Shared helpers
--------------------------------------------------------------------------------
ns.ACCENT = "8f7bff" -- the logo's violet, for chat output

-- Prints msg to chat with the addon's tag.
function ns.Print(msg)
  print("|cff" .. ns.ACCENT .. "FAA|r: " .. msg)
end

-- A Lua pattern for the start of one of the game's texts, such as "%s dies,
-- you gain %d experience.", capturing each %s and %d. Grammar codes ("|4hour:
-- hours;") match anything.
function ns.Pattern(text)
  text = text:gsub("|%d.-;", "\1"):gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0")
  text = text:gsub("%%%%%d?%%?%$?([sd])", function(kind) return kind == "d" and "(%d+)" or "(.+)" end)
  return "^" .. text:gsub("\1", ".-")
end

local LOOT_MONEY = { ns.Pattern(YOU_LOOT_MONEY), ns.Pattern(LOOT_MONEY_SPLIT) }
-- Coin name patterns (not only at the start of the text) and their copper value.
local COINS = { [ns.Pattern(GOLD_AMOUNT):sub(2)] = 10000, [ns.Pattern(SILVER_AMOUNT):sub(2)] = 100,
  [ns.Pattern(COPPER_AMOUNT):sub(2)] = 1 }

-- The copper you looted, from a CHAT_MSG_MONEY text (0 when it isn't loot).
-- What went to the guild bank, or came as a bonus, is in parentheses.
function ns.LootedMoney(text)
  text = text:gsub("%b()", "")
  local money = text:match(LOOT_MONEY[1]) or text:match(LOOT_MONEY[2])
  local sum = 0
  if not money then return sum end
  for pattern, value in pairs(COINS) do sum = sum + (tonumber(money:match(pattern)) or 0) * value end
  return sum
end

-- Removes value from list.
function ns.Remove(list, value)
  for i, v in ipairs(list) do
    if v == value then
      table.remove(list, i)
      return
    end
  end
end

-- Seconds as "45s", "23m" or "1h 05m".
function ns.Duration(sec)
  sec = math.floor(sec)
  if sec < 60 then return sec .. "s" end
  local m = math.floor(sec / 60)
  return m < 60 and m .. "m" or ("%dh %02dm"):format(math.floor(m / 60), m % 60)
end

-- Copper as text with coin icons size px high (11 when nil), or "-" when
-- there is none. A loss is red with a minus sign.
function ns.Coins(copper, size)
  if copper == 0 then return "-" end
  local text = C_CurrencyInfo.GetCoinTextureString(math.abs(copper), size or 11)
  return copper > 0 and text or "|cffff4040-" .. text .. "|r"
end

-- Server time t as "Dec 28, 20:04".
function ns.Stamp(t) return date("%b %d, %H:%M", t) end

local SEPARATOR = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR

-- unit's full name, "First Last", or nil when there is none or the game keeps
-- it secret (in combat).
function ns.FullName(unit)
  local first, last = UnitName(unit)
  if not first or issecretvalue(first) or issecretvalue(last) then return nil end
  return (last and last ~= "") and first .. SEPARATOR .. last or first
end

-- A name in lower case with single spaces, for comparing names typed by the
-- player with names the game reports.
function ns.Key(name)
  return Ambiguate(strtrim(name), "none"):gsub("%s+", " "):lower()
end

-- Whether full name name matches list entry want: the same full name, or
-- want is a first name alone and name starts with it.
function ns.NameMatches(want, name)
  local key, k = ns.Key(want), ns.Key(name)
  return k == key or (not key:find(" ") and k:match("^%S+") == key)
end

-- Whether full name name matches any entry of list.
function ns.Listed(list, name)
  for _, want in ipairs(list) do
    if ns.NameMatches(want, name) then return true end
  end
  return false
end

-- Unit of the group member whose full name is name, or nil.
function ns.UnitByName(name)
  local key = ns.Key(name)
  for _, unit in ipairs(ns.GroupUnits()) do
    local full = ns.FullName(unit)
    if full and ns.Key(full) == key then return unit end
  end
end

-- True when unit leads the group or is a raid assistant.
function ns.IsLead(unit)
  return UnitIsGroupLeader(unit) or (IsInRaid() and UnitIsGroupAssistant(unit))
end

-- The group's addon message channel, or nil when not in a group.
function ns.GroupChannel()
  return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
end

-- Units of every group member, the player included.
function ns.GroupUnits()
  local units = {}
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do units[i] = "raid" .. i end
  else
    units[1] = "player"
    for i = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. i end
  end
  return units
end

-- New button in the flat style: dark with a thin gray edge. The caller sizes
-- and places it.
local WHITE = "Interface\\Buttons\\WHITE8X8"
function ns.FlatButton(parent, text)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
  b:SetBackdropBorderColor(0.32, 0.32, 0.32, 1)
  b:SetHighlightTexture(WHITE)
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
  b:SetNormalFontObject("GameFontHighlight")
  b:SetText(text)
  return b
end

-- New movable window in the game's dialog style, or the flat style (flat:
-- true), size w x h with a title. With a name, Escape closes it
-- (UISpecialFrames holds frame names). Returns the frame, hidden.
function ns.Window(name, w, h, title, flat)
  local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  f:SetSize(w, h)
  f:SetPoint("CENTER")
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f.flat = flat
  f:SetBackdrop(flat and { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
    or { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", tile = true, tileSize = 32,
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32,
    insets = { left = 11, right = 11, top = 11, bottom = 11 } })
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:Hide()
  if name then tinsert(UISpecialFrames, name) end
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetText(title)
  if flat then
    f.title:SetPoint("TOPLEFT", 14, -10)
    f.close = ns.FlatButton(f, "x")
    f.close:SetSize(18, 18)
    f.close:SetPoint("TOPRIGHT", -7, -7)
    f.close:SetScript("OnClick", function() f:Hide() end)
    return f
  end
  f.title:SetPoint("TOPLEFT", 20, -18)
  f.title:SetPoint("RIGHT", -36, 0)
  f.title:SetJustifyH("LEFT")
  f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  f.close:SetPoint("TOPRIGHT", -4, -4)
  return f
end

-- Applies window f's opacity and lock settings (see ns.Adjustable).
local function Look(f, key)
  local alpha = db[key .. "Alpha"]
  if f.flat then
    f:SetBackdropColor(0.04, 0.04, 0.04, alpha)
    f:SetBackdropBorderColor(0.4, 0.4, 0.4, alpha)
  else
    f:SetBackdropColor(1, 1, 1, alpha)
    f:SetBackdropBorderColor(1, 1, 1, alpha)
  end
  f.grip:SetShown(not db[key .. "Locked"])
end

-- Lets the player arrange window f (from ns.Window): drag it to move it, drag
-- its corner to resize it (the caller sets the resize bounds), and a Menu
-- button at the top right, filled by Menu(owner, root), which adds the look
-- settings with ns.LookMenu (the button is f.menu; in a flat window the caller
-- sizes and places it). key is the start of the window's settings: key .. "Win"
-- (its place and size), "Alpha", "Locked" and "FontSize". f.SavePlace() saves
-- its place and size after the caller changes them; f.Restore() applies the
-- saved place, size, opacity and lock.
function ns.Adjustable(f, key, Menu)
  function f.Restore()
    local place = db[key .. "Win"]
    f:ClearAllPoints()
    f:SetPoint(place.point, UIParent, place.point, place.x, place.y)
    f:SetSize(place.w, place.h)
    Look(f, key)
  end
  function f.SavePlace()
    local point, _, _, x, y = f:GetPoint()
    db[key .. "Win"] = { point = point, x = x, y = y, w = f:GetWidth(), h = f:GetHeight() }
  end
  local function Stop()
    f:StopMovingOrSizing()
    f.SavePlace()
  end
  f:SetScript("OnDragStart", function()
    if not db[key .. "Locked"] then f:StartMoving() end
  end)
  f:SetScript("OnDragStop", Stop)
  f:SetResizable(true)

  local menu = f.flat and ns.FlatButton(f, "Menu") or CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  menu:SetScript("OnClick", function(self) MenuUtil.CreateContextMenu(self, Menu) end)
  f.menu = menu
  if not f.flat then
    menu:SetSize(56, 20)
    menu:SetPoint("TOPRIGHT", -32, -12)
    menu:SetText("Menu")
    f.title:SetPoint("RIGHT", menu, "LEFT", -6, 0)
  end

  -- Hidden while locked.
  local inset = f.flat and 3 or 8
  f.grip = CreateFrame("Button", nil, f)
  f.grip:SetSize(16, 16)
  f.grip:SetPoint("BOTTOMRIGHT", -inset, inset)
  f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  f.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  f.grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  f.grip:SetScript("OnMouseUp", Stop)
  f.Restore()
end

-- Lets the player scale window f, contents and all, by dragging a grip in its
-- bottom right corner; right-clicking the grip sets it back to normal. For
-- windows with a fixed layout, which can't be resized as ns.Adjustable's can.
-- The top left corner stays where it is. key: the setting that keeps the
-- scale, limited each time the window opens to what fits the screen.
function ns.Scalable(f, key)
  local function Apply(scale)
    local fits = math.min(UIParent:GetHeight() / f:GetHeight(), UIParent:GetWidth() / f:GetWidth())
    f:SetScale(math.max(0.6, math.min(scale, fits)))
  end
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -8, 8)
  grip:SetFrameLevel(f:GetFrameLevel() + 20) -- over the window's pages
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  -- Scales f, keeping its top left corner at left, top (screen pixels, as
  -- GetCursorPosition gives them).
  local function ScaleTo(scale, left, top)
    Apply(scale)
    local px = f:GetEffectiveScale()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / px, top / px)
    db[key] = f:GetScale()
  end
  local function Corner()
    local px = f:GetEffectiveScale()
    return f:GetLeft() * px, f:GetTop() * px
  end
  local function Stop() grip:SetScript("OnUpdate", nil) end
  grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" then return end
    local left, top = Corner()
    local start, width = f:GetScale(), GetCursorPosition() - left
    grip:SetScript("OnUpdate", function()
      ScaleTo(start * (GetCursorPosition() - left) / width, left, top)
    end)
  end)
  grip:SetScript("OnMouseUp", function(_, button)
    Stop()
    if button == "RightButton" then ScaleTo(1, Corner()) end
  end)
  grip:SetScript("OnHide", Stop)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Drag to make the window larger or smaller", 1, 1, 1)
    GameTooltip:AddLine("Right-click: normal size")
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", GameTooltip_Hide)
  f:HookScript("OnShow", function() Apply(db[key]) end)
end

-- Adds the look settings of window f (see ns.Adjustable) to its menu root:
-- opacity, text size (OnTextSize runs after a change) and lock.
function ns.LookMenu(root, f, key, OnTextSize)
  local alpha, font, locked = key .. "Alpha", key .. "FontSize", key .. "Locked"
  local opacity = root:CreateButton("Opacity")
  for pct = 100, 10, -10 do
    opacity:CreateRadio(pct .. "%", function() return math.floor(db[alpha] * 100 + 0.5) == pct end, function()
      db[alpha] = pct / 100
      Look(f, key)
    end)
  end
  local size = root:CreateButton("Text size")
  for px = 10, 24, 2 do
    size:CreateRadio(tostring(px), function() return db[font] == px end, function()
      db[font] = px
      OnTextSize()
    end)
  end
  root:CreateCheckbox("Lock window", function() return db[locked] end, function()
    db[locked] = not db[locked]
    Look(f, key)
  end)
end

-- New scrolling list on parent with its scroll bar to its right (leave 16 px);
-- the caller places it. Init(row, data) fills a row (a frame of type kind,
-- rowH px high) from one entry of the data provider the list is given.
function ns.List(parent, rowH, kind, Init)
  local list = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(rowH)
  view:SetElementInitializer(kind, Init)
  ScrollUtil.InitScrollBoxListWithScrollBar(list, bar, view)
  return list
end

-- Shows texts in parent, one font string in font per column
-- ({ header, width, right-aligned }, width in px), which are made as needed and
-- reused.
ns.CELL_GAP = 6 -- px between columns
function ns.SetCells(parent, font, columns, texts)
  parent.cells = parent.cells or {}
  local x = 4
  for i, col in ipairs(columns) do
    local fs = parent.cells[i]
    if not fs then
      fs = parent:CreateFontString(nil, "OVERLAY", font)
      fs:SetWordWrap(false)
      parent.cells[i] = fs
    end
    fs:SetPoint("LEFT", x, 0)
    fs:SetWidth(col[2])
    fs:SetJustifyH(col[3] and "RIGHT" or "LEFT")
    fs:SetText(texts[i] or "")
    fs:Show()
    x = x + col[2] + ns.CELL_GAP
  end
  for i = #columns + 1, #parent.cells do parent.cells[i]:Hide() end
end

-- Shows the tooltip of item link while the mouse is over row; nil: none.
-- Motion only, so clicks still reach what is under it for dragging.
function ns.ItemTip(row, link)
  if not row.hasTip then
    row.hasTip = true
    row:SetScript("OnEnter", function(self)
      if not self.link then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(self.link)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end
  row.link = link
  row:SetMouseMotionEnabled(link ~= nil)
end

-- Asks text in FAA's own dialog with buttons yesText and noText. onYes runs
-- on the first button; onNo (optional) when the question is dismissed any
-- other way: the second button, Escape, the close button, or a newer question
-- taking its place. FAA's questions don't use the game's StaticPopup
-- dialogs: they are shared with Blizzard's UI, and an addon showing one
-- taints them, which then blocks protected calls in Blizzard code (the guild
-- settings window failed with "FAA called GetGuildLinkStatus()").
local ask, dismissed -- the dialog; what to run when the open question is dismissed
function ns.Confirm(text, yesText, noText, onYes, onNo)
  if not ask then
    ask = ns.Window("FAAConfirm", 340, 100, "FAA")
    ask:SetFrameStrata("DIALOG")
    ask.text = ask:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ask.text:SetPoint("TOPLEFT", 20, -44)
    ask.text:SetPoint("RIGHT", -20, 0)
    ask.yes = CreateFrame("Button", nil, ask, "UIPanelButtonTemplate")
    ask.yes:SetSize(110, 22)
    ask.yes:SetPoint("BOTTOMRIGHT", ask, "BOTTOM", -4, 18)
    ask.no = CreateFrame("Button", nil, ask, "UIPanelButtonTemplate")
    ask.no:SetSize(110, 22)
    ask.no:SetPoint("BOTTOMLEFT", ask, "BOTTOM", 4, 18)
    ask.no:SetScript("OnClick", function() ask:Hide() end)
    ask:SetScript("OnHide", function()
      local fn = dismissed
      dismissed = nil
      if fn then fn() end
    end)
  end
  ask:Hide() -- dismisses a question still open
  dismissed = onNo
  ask.text:SetText(text)
  ask.yes:SetText(yesText)
  ask.no:SetText(noText)
  ask.yes:SetScript("OnClick", function()
    dismissed = nil
    ask:Hide()
    onYes()
  end)
  ask:SetHeight(ask.text:GetStringHeight() + 96)
  ask:Show()
end

--------------------------------------------------------------------------------
-- Addon messages
-- Messages of any length between FAA users, split into parts that fit the
-- game's 255-byte limit. Each part is "id<TAB>part<TAB>total<TAB>data"; the
-- whole message is "kind<TAB>payload". Parts are sent one every quarter
-- second, wait while the game locks chat messaging (boss encounters) and are
-- tried again when the game throttles them, so a long note never floods the
-- realm. Files add receivers with ns.comm[kind] = function(sender, payload,
-- channel, fullSender); sender is the full name ("First Last"), fullSender the
-- name exactly as the game sent it (to reply to).
-- Requests (ns.Ask, ns.OnAsk): one FAA user asks the group for something and
-- every FAA user answers to the whole group. Each player asks, and answers,
-- a kind at most once every ASK_GAP seconds, so one answer serves everyone
-- who asked and mashing a button never floods the realm.
-- Versions: messages that carry the sender's FAA version (DU, GE, CD) record it
-- with ns.SawVersion; ns.versions[name key] holds the version, or "old" for
-- FAA older than 1.0.2 (which doesn't send it). Versions.lua lists them.
-- While the game locks chat messaging (boss encounters) the queue doesn't
-- poll: it stops, and starts again a second after ENCOUNTER_END or
-- PLAYER_REGEN_ENABLED, or on the next send.
-- Events: CHAT_MSG_ADDON, ENCOUNTER_END, PLAYER_REGEN_ENABLED
--------------------------------------------------------------------------------
local PREFIX, PART = "FAA", 230 -- PART: data bytes per part, leaving room for the header
C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
ns.comm = {}

local queue, ticker, sendId = {}, nil, 0
-- Enum.SendAddonMessageResult values worth retrying: AddonMessageThrottle (3),
-- ChannelThrottle (8) and the encounter lockdown (11). Anything else is dropped.
local RETRY = { [3] = true, [8] = true, [11] = true }

-- Sends the first queued part; stops the ticker when the queue is empty or
-- chat is locked (Resume starts it again).
local function Pump()
  local locked = C_ChatInfo.InChatMessagingLockdown()
  local m = queue[1]
  if m and not locked then
    local result = C_ChatInfo.SendAddonMessage(PREFIX, m[1], m[2], m[3])
    if not RETRY[result] then table.remove(queue, 1) end
  end
  if locked or not queue[1] then
    ticker:Cancel()
    ticker = nil
  end
end

-- Starts sending the queue, if anything waits and it isn't already going.
local function Resume()
  if queue[1] and not ticker then ticker = C_Timer.NewTicker(0.25, Pump) end
end

-- Sends kind and payload (strings) on channel ("RAID", "PARTY" or "WHISPER"
-- with target).
function ns.Send(kind, payload, channel, target)
  local msg = kind .. "\t" .. payload
  sendId = sendId % 999 + 1
  local parts, i = {}, 1
  while i <= #msg do
    local j = math.min(#msg, i + PART - 1)
    -- Don't cut inside a UTF-8 character: back up while the next byte continues one.
    while j < #msg and j > i and msg:byte(j + 1) >= 0x80 and msg:byte(j + 1) < 0xC0 do j = j - 1 end
    parts[#parts + 1] = msg:sub(i, j)
    i = j + 1
  end
  for n, data in ipairs(parts) do
    queue[#queue + 1] = { sendId .. "\t" .. n .. "\t" .. #parts .. "\t" .. data, channel, target }
  end
  Resume()
end

ns.ASK_GAP = 10
local lastAsk, lastAnswer = {}, {} -- [kind] = GetTime() you last asked, answered

-- Sends request kind to the group unless you sent it in the last ASK_GAP
-- seconds. Returns whether it was sent.
function ns.Ask(kind)
  local channel = ns.GroupChannel()
  if not channel or GetTime() - (lastAsk[kind] or -ns.ASK_GAP) < ns.ASK_GAP then return false end
  lastAsk[kind] = GetTime()
  ns.Send(kind, "", channel)
  return true
end

-- Answers request kind from group members with answer(), at most once every
-- ASK_GAP seconds.
function ns.OnAsk(kind, answer)
  ns.comm[kind] = function(sender)
    if not ns.UnitByName(sender) or GetTime() - (lastAnswer[kind] or -ns.ASK_GAP) < ns.ASK_GAP then return end
    lastAnswer[kind] = GetTime()
    answer()
  end
end

ns.version = C_AddOns.GetAddOnMetadata(addonName, "Version")
ns.versions = {}

-- Records the FAA version sender reported (nil: FAA older than 1.0.2).
function ns.SawVersion(sender, version)
  local key, v = ns.Key(sender), version and version ~= "" and version or "old"
  if ns.versions[key] == v then return end
  ns.versions[key] = v
  ns.DrawVersions()
end

local partial = {} -- [sender .. id] = { total, received count, parts }

local function OnAddonMessage(prefix, msg, channel, fullSender)
  if prefix ~= PREFIX or issecretvalue(msg) or issecretvalue(fullSender) then return end
  local sender = Ambiguate(fullSender, "none")
  if ns.Key(sender) == ns.Key(ns.me) then return end
  local id, n, total, data = msg:match("^(%d+)\t(%d+)\t(%d+)\t(.*)$")
  if not id then return end
  n, total = tonumber(n), tonumber(total)
  local key = fullSender .. id
  local p = partial[key]
  if not p or p.total ~= total then
    p = { total = total, count = 0, parts = {} }
    partial[key] = p
  end
  if not p.parts[n] then
    p.parts[n] = data
    p.count = p.count + 1
  end
  if p.count < total then return end
  partial[key] = nil
  local kind, payload = table.concat(p.parts):match("^(%a+)\t(.*)$")
  if kind and ns.comm[kind] then ns.comm[kind](sender, payload, channel, fullSender) end
end

--------------------------------------------------------------------------------
-- Event dispatch
-- One event frame for the addon. Each feature file adds its handlers with
-- ns.On when it loads; they are registered on PLAYER_LOGIN, except busy
-- events a feature only needs now and then, which it turns on and off with
-- ns.Listen so the game doesn't call FAA for them the rest of the time.
-- Events: ADDON_LOADED (settings), PLAYER_LOGIN (build frames, register events)
--------------------------------------------------------------------------------
local handlers, manual = {}, {} -- manual: [event] = true for events turned on with ns.Listen

-- Adds fn as a handler for event. With manual, the event isn't registered on
-- login: the feature turns it on and off with ns.Listen.
function ns.On(event, fn, isManual)
  handlers[event] = handlers[event] or {}
  table.insert(handlers[event], fn)
  if isManual then manual[event] = true end
end

-- A second after a fight, chat may be unlocked: send what waited.
local function ResumeSoon() C_Timer.After(1, Resume) end
ns.On("CHAT_MSG_ADDON", OnAddonMessage)
ns.On("ENCOUNTER_END", ResumeSoon)
ns.On("PLAYER_REGEN_ENABLED", ResumeSoon)

local ev = CreateFrame("Frame")

local wanted = {} -- [event] = { [owner] = true } for manual events turned on

-- Turns delivery of a manual event (see ns.On) on or off for owner (a name,
-- for events two features share; nil otherwise). It stays on while any owner
-- wants it.
function ns.Listen(event, on, owner)
  local w = wanted[event] or {}
  wanted[event] = w
  w[owner or true] = on or nil
  if next(w) then ev:RegisterEvent(event) else ev:UnregisterEvent(event) end
end

ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, ...)
  if event == "ADDON_LOADED" and ... == addonName then
    self:UnregisterEvent(event)
    LoadDB(FAADB)
  elseif event == "PLAYER_LOGIN" then
    self:UnregisterEvent(event)
    ns.me = ns.FullName("player")
    ns.SawVersion(ns.me, ns.version)
    ns.BuildMasterLoot()
    ns.BuildAutoRoles()
    ns.BuildNotes()
    ns.BuildMarksBar()
    ns.BuildAutoMark()
    ns.BuildBuffCheck()
    ns.BuildInspect()
    ns.BuildCooldowns()
    ns.BuildLooter()
    ns.BuildTracker()
    ns.BuildEnemies()
    ns.BuildOptions()
    ns.BuildMinimap()
    for name in pairs(handlers) do
      if not manual[name] then self:RegisterEvent(name) end
    end
  elseif handlers[event] then
    for _, fn in ipairs(handlers[event]) do fn(...) end
  end
end)
