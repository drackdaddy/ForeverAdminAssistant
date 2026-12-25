local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Instance Tracker
-- A log of your dungeon, raid and battleground runs on every character, how
-- many runs of each dungeon you have left this hour, your characters, and
-- your trades. Off by default (itOn): while off it listens to nothing and
-- records nothing. The window (/faa runs, or the minimap icon) has three tabs:
-- Runs, Characters and Trades. Clicking a row opens its details beside the
-- list. It is only built when first opened.
-- Visits and runs: each time you walk into an instance a visit is saved.
--   Visits to the same copy of the instance are added up into one run when
--   they are shown (see Runs). The game hides from addons which copy you are
--   in, so a visit counts as the same run when you were last in that instance
--   under 30 minutes ago and since then it wasn't reset and you didn't leave
--   your group, or when you are saved to that raid. Right-click a run to
--   correct it.
-- Instance ID: the game gives one only for raids you are saved to (its raid
--   info list). It is put on your latest visit there, shown in the run's
--   details, and a character's visits with the same ID are always one run.
-- Hourly limit: the game lets you reset and enter each dungeon itLimit times
--   an hour (5 since November 20, 2026). Runs are counted from when they
--   started, on all your characters together. The game doesn't say whether
--   the limit is per character; counting all of them never promises too much.
-- What is counted inside: kills that gave XP or that the game credits to your
--   party (whichever count is higher), XP, looted money, reputation and honor,
--   all from the game's own messages. The combat log isn't available.
-- Loot: rare and better items that dropped and who got each one, from the
--   loot messages; also ones everyone passed on, from the game's roll history.
--   When Gargul is loaded, who it awards each item to is saved beside that and
--   shown instead, so the winner shows even when the master looter looted the
--   item and traded it on. Gargul is only listened to (its GL.ITEM_AWARDED,
--   GL.ITEM_AWARD_EDITED and GL.ITEM_UNAWARDED events), never changed. An
--   award made under 30 minutes after leaving goes on that run. Hovering an
--   item in the details shows its tooltip.
-- Looter: with "Start and end with each instance" (lootAuto), each new visit
--   starts a fresh Looter session and leaving ends it (see Looter.lua). Its
--   totals are copied to the visit as they change, and the run's details
--   show them added up.
-- Kept: the last itKeep runs of all your characters. Older ones are deleted
--   when you go into an instance, except any that still count this hour.
-- Resets: when you lead a group and reset instances, FAA tells the group in
--   chat (itReset) and tells other FAA users (addon message IR: the instance
--   names, one per line), so their next visit counts as a new run.
-- Trades: who, the money and the items each way, saved when a trade completes.
--   Each is also handed to the Looter, which turns the trade events on while
--   it is counting, even with the tracker off.
-- Characters: level, XP, money, bags, durability, professions, class reagents
--   and saved raids, read when you log in, change zone or log out.
-- Events (only while on): PLAYER_ENTERING_WORLD, PLAYER_LEAVING_WORLD,
--   PLAYER_LOGOUT, GROUP_LEFT, GROUP_ROSTER_UPDATE, UPDATE_INSTANCE_INFO,
--   CHAT_MSG_SYSTEM, TRADE_SHOW, TRADE_ACCEPT_UPDATE, UI_INFO_MESSAGE; and
--   only inside an instance: PARTY_KILL, PVP_MATCH_COMPLETE, CHAT_MSG_MONEY,
--   CHAT_MSG_COMBAT_XP_GAIN, CHAT_MSG_COMBAT_FACTION_CHANGE,
--   CHAT_MSG_COMBAT_HONOR_GAIN, CHAT_MSG_LOOT, LOOT_HISTORY_UPDATE_DROP
-- SavedVariables: itOn, itMsg, itLimit, itKeep, itStats, itStatHide, itReset,
--   itTradeMsg, itMine, lootAuto (read only), and
--   itRuns: visits, oldest first: { me (character), name, map (instance ID),
--     kind ("party", "raid", "pvp"), t (entered), left (last left), secs
--     (inside), id (instance ID, nil when unknown), l1, l2 (your level in,
--     out), xpKills, partyKills, xp, gold (copper), honor, rep = { [faction] = amount }, people (group size),
--     group = { [name] = { class, level } } (dungeons), same (continues the
--     run before), over (can't be gone back to), result (battlegrounds), loot
--     (nil for none) = list of { item (link), who (nil: everyone passed),
--     class, drop (its key in the roll history, if it came from there),
--     award, awardClass (who Gargul awarded it to), gl (that award's Gargul
--     checksum) }, looter (nil for none) = { money, value, vendor, trades,
--     vendorTrades } (the Looter's totals, in copper; see Looter.lua) }
--   itTrades: trades, oldest first: { me, t, who, gave, got (copper),
--     itemsOut, itemsIn (lists of item text) }
--   itChars: [character] = its record (see ReadCharacter)
--------------------------------------------------------------------------------
local HOUR, WEEK, EMPTY = 3600, 7 * 86400, 1800 -- EMPTY: seconds the game keeps an empty instance
local MAX_TRADES, TRADE_SLOTS = 300, 6
local KINDS = { party = true, raid = true, pvp = true }
local EVENTS = { "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT", "GROUP_LEFT", "UPDATE_INSTANCE_INFO", "CHAT_MSG_SYSTEM",
  "TRADE_SHOW", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE" }
local INSIDE_EVENTS = { "PARTY_KILL", "PVP_MATCH_COMPLETE", "CHAT_MSG_MONEY", "CHAT_MSG_COMBAT_XP_GAIN",
  "CHAT_MSG_COMBAT_FACTION_CHANGE", "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_LOOT", "LOOT_HISTORY_UPDATE_DROP" }
-- Class reagents counted per character (item IDs), with a hunter's ammo
-- counted from its slot.
local REAGENTS = {
  DRUID = { 17021, 17026 }, MAGE = { 17020, 17031, 17032 }, PALADIN = { 17033, 21177 }, PRIEST = { 17028, 17029 },
  ROGUE = { 5140 }, SHAMAN = { 17030 }, WARLOCK = { 6265 },
}

-- The parts of the run summary (key, name), each can be left out (itStatHide).
ns.IT_STATS = {
  { "time", "Time inside" }, { "kills", "Kills" }, { "xp", "XP" }, { "xph", "XP per hour" },
  { "next", "Runs to next level" }, { "gold", "Looted money" }, { "rep", "Reputation" }, { "honor", "Honor" },
}

local cur, since -- the visit you are in, and when its time was last added up (server time)
local resets -- names of the instances just reset, until they are announced
local trade -- the open trade, as it will be saved
local win, Redraw

--------------------------------------------------------------------------------
-- Reading the game's messages
--------------------------------------------------------------------------------
local Pattern = ns.Pattern
local XP_KILL, XP_OTHER = Pattern(COMBATLOG_XPGAIN_FIRSTPERSON), Pattern(COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED)
local REP_UP, REP_DOWN = Pattern(FACTION_STANDING_INCREASED), Pattern(FACTION_STANDING_DECREASED)
local RESET = Pattern(INSTANCE_RESET_SUCCESS)
local HONOR = { Pattern(COMBATLOG_HONORGAIN), Pattern(COMBATLOG_HONORGAIN_NO_RANK), Pattern(COMBATLOG_HONORAWARD) }
-- Getting an item: from a corpse or a roll, or put straight into the bags.
local GOT_SELF = { Pattern(LOOT_ITEM_SELF), Pattern(LOOT_ITEM_PUSHED_SELF) }
local GOT = { Pattern(LOOT_ITEM), Pattern(LOOT_ITEM_MULTIPLE), Pattern(LOOT_ITEM_PUSHED) }

--------------------------------------------------------------------------------
-- Formatting
--------------------------------------------------------------------------------
local Duration, Coins = ns.Duration, ns.Coins

-- Seconds left on a raid save as "2d 5h", or Duration's form under a day.
local function TimeLeft(sec)
  if sec < 86400 then return Duration(sec) end
  return ("%dd %dh"):format(math.floor(sec / 86400), math.floor(sec % 86400 / HOUR))
end

local function Number(n) return n > 0 and BreakUpLargeNumbers(n) or "-" end

local function Stamp(t) return date("%b %d, %H:%M", t) end

-- name in its class color.
local function ClassName(name, class)
  local color = class and C_ClassColor.GetClassColor(class)
  return color and color:WrapTextInColorCode(name) or name
end

-- A character's name in its class color, if the tracker has seen it.
local function Character(name)
  return ClassName(name, db.itChars[name] and db.itChars[name].class)
end

--------------------------------------------------------------------------------
-- Runs
--------------------------------------------------------------------------------
local SUMS = { "secs", "xp", "gold", "honor" }
local LOOTER_SUMS = { "money", "value", "vendor", "trades", "vendorTrades" } -- older runs lack the last ones

-- Adds the time since the last call to the visit you are in, and copies the
-- Looter session's totals to it when the session started with it.
local function AddTime()
  if not since then return end
  local now = GetServerTime()
  cur.secs = cur.secs + now - since
  since = now
  if db.lootAuto then cur.looter = ns.LooterRun() or cur.looter end
end

-- Every run, oldest first, added up from its visits: { visits, first, last
-- (visit), before (the character's run of that instance before it), id
-- (instance ID, nil when unknown), kills, rep, looter = its LOOTER_SUMS (nil
-- without Looter totals), and the SUMS }.
local function Runs()
  AddTime()
  local runs, latest, byID = {}, {}, {}
  for _, v in ipairs(db.itRuns) do
    local key = v.me .. v.map
    local r = latest[key]
    local known = v.id and byID[key .. ":" .. v.id]
    if known then
      r = known
    elseif not (r and v.same) or v.id and r.id and v.id ~= r.id then
      r = { first = v, before = r, visits = {}, rep = {}, kills = 0 }
      for _, k in ipairs(SUMS) do r[k] = 0 end
      runs[#runs + 1] = r
    end
    latest[key], r.last = r, v
    if v.id then r.id, byID[key .. ":" .. v.id] = v.id, r end
    r.visits[#r.visits + 1] = v
    r.kills = r.kills + math.max(v.xpKills, v.partyKills)
    for _, k in ipairs(SUMS) do r[k] = r[k] + v[k] end
    for faction, n in pairs(v.rep) do r.rep[faction] = (r.rep[faction] or 0) + n end
    if v.looter then
      r.looter = r.looter or {}
      for _, k in ipairs(LOOTER_SUMS) do r.looter[k] = (r.looter[k] or 0) + (v.looter[k] or 0) end
    end
  end
  return runs
end

-- Removes value from list.
local function Remove(list, value)
  for i, v in ipairs(list) do
    if v == value then
      table.remove(list, i)
      return
    end
  end
end

-- This character's latest visit to instance map, or nil.
local function LastVisit(map)
  for i = #db.itRuns, 1, -1 do
    local v = db.itRuns[i]
    if v.me == ns.me and v.map == map then return v end
  end
end

-- Seconds until run r stops counting toward the hourly limit; 0 when it
-- doesn't count (raids and battlegrounds never do).
local function HourLeft(r)
  return r.first.kind == "party" and math.max(0, r.first.t + HOUR - GetServerTime()) or 0
end

-- Deletes the oldest runs past itKeep, but not the one you are in or any that
-- still count toward the hourly limit.
local function Trim()
  local runs = Runs()
  local extra = #runs - db.itKeep
  for _, r in ipairs(runs) do
    if extra <= 0 then return end
    if r.last ~= cur and HourLeft(r) == 0 then
      for _, v in ipairs(r.visits) do Remove(db.itRuns, v) end
      extra = extra - 1
    end
  end
end

-- How many of runs (oldest first) are of dungeon map (an instance ID) and
-- started in the last hour. At the limit, also the seconds until enough of
-- them stop counting for another run.
local function ThisHour(runs, map)
  local lefts = {}
  for _, r in ipairs(runs) do
    if r.first.map == map and HourLeft(r) > 0 then lefts[#lefts + 1] = HourLeft(r) end
  end
  return #lefts, lefts[#lefts - db.itLimit + 1]
end

-- The factions run r changed your reputation with, in order of name.
local function Factions(r)
  local list = {}
  for faction in pairs(r.rep) do list[#list + 1] = faction end
  table.sort(list)
  return list
end

-- Run r in one line for chat, with the parts chosen in the options. Stops
-- adding parts before the game's 255-character limit.
local function Summary(r)
  local parts = {}
  local function Add(key, text)
    if not db.itStatHide[key] then parts[#parts + 1] = text end
  end
  Add("time", Duration(r.secs))
  if r.kills > 0 then Add("kills", r.kills .. " kills") end
  if r.xp > 0 then
    Add("xp", BreakUpLargeNumbers(r.xp) .. " XP")
    if r.secs > 0 then Add("xph", BreakUpLargeNumbers(math.floor(r.xp / r.secs * HOUR)) .. " XP/hour") end
    Add("next", math.ceil((UnitXPMax("player") - UnitXP("player")) / r.xp) .. " more to level")
  end
  if r.gold > 0 then Add("gold", C_CurrencyInfo.GetCoinText(r.gold, " ")) end
  if r.honor > 0 then Add("honor", r.honor .. " honor") end
  for _, faction in ipairs(Factions(r)) do Add("rep", ("%+d %s"):format(r.rep[faction], faction)) end
  local text = r.first.name .. (r.last.result and " (" .. r.last.result .. ")" or "")
  for i, part in ipairs(parts) do
    local add = (i == 1 and ": " or ", ") .. part
    if #text + #add > 250 then break end
    text = text .. add
  end
  return text
end

--------------------------------------------------------------------------------
-- Characters
--------------------------------------------------------------------------------
-- Saves this character's record: class, level, xp, xpMax, rested, money, free
-- (bag slots), dur (percent), profs = { { name, rank, max } }, items =
-- { [item ID] = count }, raids = { { name, map, ends, done, total } }, seen.
local function ReadCharacter()
  local c = db.itChars[ns.me] or { raids = {} }
  db.itChars[ns.me] = c
  c.class, c.level, c.seen = select(2, UnitClass("player")), UnitLevel("player"), GetServerTime()
  c.xp, c.xpMax, c.rested = UnitXP("player"), UnitXPMax("player"), GetXPExhaustion() or 0
  c.money, c.dur, c.free = GetMoney(), ns.MyDurability(), 0
  for bag = 0, NUM_BAG_SLOTS do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if family == 0 then c.free = c.free + free end -- quivers and soul bags don't count
  end
  c.profs, c.items = {}, {}
  for _, i in pairs({ GetProfessions() }) do
    local name, _, rank, max = GetProfessionInfo(i)
    c.profs[#c.profs + 1] = { name, rank, max }
  end
  for _, id in ipairs(REAGENTS[c.class] or {}) do c.items[id] = C_Item.GetItemCount(id) end
  local ammo = UnitUsesAmmo("player") and GetInventoryItemID("player", INVSLOT_AMMO)
  if ammo then c.items[ammo] = C_Item.GetItemCount(ammo) end
end

-- Saves the raids this character is saved to, and their instance IDs on its
-- latest visit to each (being saved, it can only have been in that copy).
local function ReadRaids()
  local c = db.itChars[ns.me]
  if not c then return end
  c.raids = {}
  for i = 1, GetNumSavedInstances() do
    local name, id, reset, _, locked, _, _, _, _, _, total, done, _, map = GetSavedInstanceInfo(i)
    if locked then
      local ends = GetServerTime() + reset
      c.raids[#c.raids + 1] = { name = name, map = map, ends = ends, done = done, total = total }
      local v = LastVisit(map)
      if v and (v == cur or v.left > ends - WEEK) then v.id = id end
    end
  end
  Redraw()
end

-- The raids of character record c whose save hasn't ended.
local function SavedRaids(c)
  local list, now = {}, GetServerTime()
  for _, raid in ipairs(c.raids) do
    if raid.ends > now then list[#list + 1] = raid end
  end
  return list
end

--------------------------------------------------------------------------------
-- Going in and out
--------------------------------------------------------------------------------
-- Whether visit v of yours, if any, ended so recently that the game still
-- keeps its copy of the instance.
local function Recent(v)
  return v ~= nil and GetServerTime() - v.left < EMPTY
end

-- Whether going into raid map continues visit v because you are saved to it:
-- v was since that save's week began.
local function SavedSince(v, map)
  for _, raid in ipairs(v and db.itChars[ns.me] and SavedRaids(db.itChars[ns.me]) or {}) do
    if raid.map == map and v.left > raid.ends - WEEK then return true end
  end
  return false
end

-- Your visits of the last EMPTY seconds that match (nil: all) can't be gone
-- back to: the next one is a new run. match is an instance name.
local function MarkOver(match)
  for i = #db.itRuns, 1, -1 do
    local v = db.itRuns[i]
    if not Recent(v) and v ~= cur then break end
    if v.me == ns.me and (not match or v.name == match) then v.over = true end
  end
end

-- Saves who is in your group (names only in dungeons, to keep the log small).
local function ReadGroup()
  if not cur then return end
  cur.people = math.max(cur.people, GetNumGroupMembers())
  if cur.kind ~= "party" or IsInRaid() then return end
  for _, unit in ipairs(ns.GroupUnits()) do
    local name, level = ns.FullName(unit), UnitLevel(unit)
    if unit ~= "player" and name and name ~= UNKNOWNOBJECT and level > 0 then
      cur.group[name] = { select(2, UnitClass(unit)), level }
    end
  end
end

-- Saves the time inside so far, and now as when you left. Used before a
-- loading screen, on leaving and logging out, and when the tracker is
-- turned off.
local function Pause()
  if not cur then return end
  AddTime()
  since = nil
  cur.left, cur.l2 = GetServerTime(), UnitLevel("player")
end

-- Turns the counting events on or off.
local function Watch(on)
  for _, event in ipairs(INSIDE_EVENTS) do ns.Listen(event, on) end
end

-- Says how many runs of the dungeon you just entered you have had this hour.
local function SayHour()
  local n, left = ThisHour(Runs(), cur.map)
  local text = cur.same and ("%s: back in the same run (%d of %d this hour)."):format(cur.name, n, db.itLimit)
    or ("%s: run %d of %d this hour."):format(cur.name, n, db.itLimit)
  if n >= db.itLimit then text = text .. " You can start another in " .. Duration(left) .. "." end
  ns.Print(text)
end

-- Called after every loading screen: starts, continues or ends a visit.
-- again: it was a login or /reload, so being inside isn't walking in.
local function Arrive(again)
  local name, kind, _, _, _, _, _, map = GetInstanceInfo()
  local inside = KINDS[kind]
  if inside and cur and cur.map == map then -- a loading screen inside the instance
    since = GetServerTime()
    return
  end
  if cur then
    local v = cur
    Pause()
    cur = nil
    Watch(false)
    if db.lootAuto then ns.EndLooterRun() end
    if v.kind == "raid" then RequestRaidInfo() end
    local runs = Runs()
    local r
    for i = #runs, 1, -1 do
      if runs[i].last == v then r = runs[i] break end
    end
    -- A ghost is on its way back in, so its run isn't over.
    if db.itStats ~= "off" and not UnitIsDeadOrGhost("player") and r.kills + r.xp + r.gold + r.honor > 0 then
      if db.itStats == "group" and v.kind == "party" and IsInGroup() and not IsInRaid()
        and not C_ChatInfo.InChatMessagingLockdown() then
        C_ChatInfo.SendChatMessage(Summary(r), "PARTY")
      else
        ns.Print(Summary(r))
      end
    end
  end
  if inside then
    local before = LastVisit(map)
    if again and Recent(before) then
      cur = before
    else
      local same = kind ~= "pvp" and (Recent(before) and not before.over or SavedSince(before, map))
      local now, level = GetServerTime(), UnitLevel("player")
      cur = { me = ns.me, name = name, map = map, kind = kind, t = now, left = now, secs = 0, l1 = level, l2 = level,
        xpKills = 0, partyKills = 0, xp = 0, gold = 0, honor = 0, rep = {}, people = 1, group = {}, same = same }
      db.itRuns[#db.itRuns + 1] = cur
      Trim()
      if db.lootAuto then ns.StartLooter(true) end
      if db.itMsg and kind == "party" then SayHour() end
    end
    since = GetServerTime()
    Watch(true)
    if kind == "raid" then RequestRaidInfo() end -- for the instance ID
  end
  Redraw()
end

--------------------------------------------------------------------------------
-- Gargul awards (see the header)
--------------------------------------------------------------------------------
local GARGUL_IDS = { "FAA.Award", "FAA.AwardEdited", "FAA.Unaward" } -- our names for Gargul's listeners

-- The item ID in an item link.
local function ItemID(link) return tonumber(link:match("item:(%d+)")) end

-- The loot entry holding Gargul award checksum, and the list it is in.
local function FindAward(checksum)
  for i = #db.itRuns, 1, -1 do
    for _, e in ipairs(db.itRuns[i].loot or {}) do
      if e.gl == checksum then return e, db.itRuns[i].loot end
    end
  end
end

-- The visit a new award goes in: the one you are in, or your last one if you
-- left it so recently that loot from it may still be handed out.
local function AwardVisit()
  if cur then return cur end
  for i = #db.itRuns, 1, -1 do
    local v = db.itRuns[i]
    if v.me == ns.me then return Recent(v) and v or nil end
  end
end

-- Saves Gargul's award record a (read only) on loot entry e. Gargul's class
-- numbers are the game's class IDs.
local function SetAward(e, a)
  local unit = ns.UnitByName(a.awardedTo)
  local classID = tonumber(a.winnerClass)
  e.gl = a.checksum
  e.award = a.awardedTo == (Gargul.Exporter and Gargul.Exporter.disenchantedItemIdentifier) and "Disenchanted"
    or unit and ns.FullName(unit) or a.awardedTo
  e.awardClass = unit and select(2, UnitClass(unit)) or classID and select(2, GetClassInfo(classID))
  Redraw()
end

-- Gargul awarded an item, or changed who gets it (a: its award record). The
-- award goes on the oldest entry the loot messages made for that item that
-- Gargul hasn't awarded yet, or else on a new entry.
local function OnAward(_, a)
  if type(a) ~= "table" or not a.checksum or not a.awardedTo then return end
  local e = FindAward(a.checksum)
  if e then return SetAward(e, a) end
  local v = AwardVisit()
  local id = tonumber(a.itemID) or a.itemLink and ItemID(a.itemLink)
  if not (v and id) then return end
  for _, l in ipairs(v.loot or {}) do
    if not l.gl and ItemID(l.item) == id then return SetAward(l, a) end
  end
  -- Awards other raiders' Gargul passes on come with only the item ID, and
  -- the item may not be loaded yet: its link and quality wait for it.
  local item = a.itemLink and Item:CreateFromItemLink(a.itemLink) or Item:CreateFromItemID(id)
  item:ContinueOnItemLoad(function()
    if item:GetItemQuality() < Enum.ItemQuality.Rare or FindAward(a.checksum) then return end
    v.loot = v.loot or {}
    e = { item = item:GetItemLink() }
    v.loot[#v.loot + 1] = e
    SetAward(e, a)
  end)
end

-- Gargul took back award a: its entry shows the loot messages' winner again,
-- or is deleted when only the award made it.
local function OnUnaward(_, a)
  if type(a) ~= "table" or not a.checksum then return end -- clearing all of Gargul's history passes nothing
  local e, list = FindAward(a.checksum)
  if not e then return end
  if e.who or e.drop then
    e.gl, e.award, e.awardClass = nil, nil, nil
  else
    Remove(list, e)
  end
  Redraw()
end

-- Listens to Gargul's awards, or stops, when Gargul is loaded.
local function WatchGargul(on)
  local events = Gargul and Gargul.Events
  if not events then return end
  if on then
    events:register(GARGUL_IDS[1], "GL.ITEM_AWARDED", OnAward)
    events:register(GARGUL_IDS[2], "GL.ITEM_AWARD_EDITED", OnAward)
    events:register(GARGUL_IDS[3], "GL.ITEM_UNAWARDED", OnUnaward)
  else
    events:unregister(GARGUL_IDS)
  end
end

-- Turns the tracker on or off from itOn. Used at login and by the options.
function ns.RefreshTracker()
  for _, event in ipairs(EVENTS) do ns.Listen(event, db.itOn) end
  WatchGargul(db.itOn)
  if db.itOn then
    ReadCharacter()
    RequestRaidInfo()
    Arrive(true)
  else
    Pause()
    cur, trade = nil, nil
    Watch(false)
    if win then win:Hide() end
  end
end

-- Empties the log of runs and trades. Used by the options.
function ns.ClearTracker()
  wipe(db.itRuns)
  wipe(db.itTrades)
  cur, since = nil, nil
  Watch(false)
  if db.itOn then Arrive(true) end
  Redraw()
end

--------------------------------------------------------------------------------
-- Window
-- One scrolling list, filled by the open tab. Each tab: label, its columns
-- ({ header, width, right-aligned }) and Rows(), which returns the rows
-- ({ cells, id = the saved table it shows, title, detail = function(Add) that
-- lists its details, menu = function(root) }) and the text under the list.
-- Clicking a row opens its details in a second window beside the list;
-- right-clicking it opens its menu.
--------------------------------------------------------------------------------
local ROW_H, GAP = 16, 6
local SIDE_W = 280
local SIDE_COLUMNS = { { nil, 108 }, { nil, 110, true } }
local GREY, GOLD, GREEN = "|cff9d9d9d", "|cffffd100", "|cff40ff40"
local tab -- the open tab, one of TABS
local side -- the details window
local selected -- the id of the row whose details are open

-- name's first name in its class color, for the list.
local function FirstName(name)
  return ClassName(name:match("^%S+"), db.itChars[name] and db.itChars[name].class)
end

local function RunDetail(r, Add)
  Add("Character", Character(r.first.me))
  Add("Entered", Stamp(r.first.t))
  Add("Left", r.last == cur and GREEN .. "Still inside|r" or Stamp(r.last.left))
  if r.id or r.first.kind == "raid" then Add("Instance ID", r.id or GREY .. "Unknown|r") end
  if r.visits[2] then Add("Times entered", #r.visits) end
  Add("Time inside", Duration(r.secs))
  if HourLeft(r) > 0 then Add("Hourly slot frees in", Duration(HourLeft(r))) end
  Add("Level", r.first.l1 == r.last.l2 and r.last.l2 or r.first.l1 .. " to " .. r.last.l2)
  if r.last.result then Add("Result", r.last.result) end
  Add("Kills", Number(r.kills))
  Add("XP", Number(r.xp))
  if r.xp > 0 and r.secs > 0 then Add("XP per hour", Number(math.floor(r.xp / r.secs * HOUR))) end
  Add("Looted", Coins(r.gold))
  if r.honor > 0 then Add("Honor", r.honor) end
  local loot
  for _, v in ipairs(r.visits) do
    for _, drop in ipairs(v.loot or {}) do
      if not loot then Add(GOLD .. "Loot (rare and better)|r") end
      loot = true
      Add(drop.item)
      if drop.award then
        Add("   Awarded to", ClassName(drop.award, drop.awardClass))
      elseif drop.who then
        Add("   Won by", ClassName(drop.who, drop.class))
      else
        Add(GREY .. "   Everyone passed|r")
      end
    end
  end
  if r.looter then
    local l = r.looter
    local vendorTotal, auctionTotal = l.money + l.vendor + l.vendorTrades, l.money + l.value + l.trades
    Add(GOLD .. "Looter|r")
    Add("Looted gold", Coins(l.money))
    Add("Vendor price", Coins(l.vendor))
    if l.value ~= l.vendor then Add("Auctionator price", Coins(l.value)) end
    if l.trades ~= 0 then Add("Trades", Coins(l.trades)) end
    Add("Vendor total", Coins(vendorTotal))
    if auctionTotal ~= vendorTotal then Add("Auctionator total", Coins(auctionTotal)) end
    if r.secs >= 60 then Add("Per hour", Coins(math.floor(auctionTotal / r.secs * HOUR))) end
  end
  if next(r.rep) then
    Add(GOLD .. "Reputation|r")
    for _, faction in ipairs(Factions(r)) do Add(faction, ("%+d"):format(r.rep[faction])) end
  end
  local group, names, people = {}, {}, 1
  for _, v in ipairs(r.visits) do
    people = math.max(people, v.people)
    for name, p in pairs(v.group) do group[name] = p end
  end
  for name in pairs(group) do names[#names + 1] = name end
  table.sort(names)
  if names[1] then
    Add(GOLD .. "Group|r")
    for _, name in ipairs(names) do Add(ClassName(name, group[name][1]), "Level " .. group[name][2]) end
  elseif people > 1 then
    Add("Group size", people)
  end
end

local function RunMenu(r, root)
  root:CreateTitle(r.first.name)
  if r.before and not (r.id and r.before.id and r.id ~= r.before.id) then
    root:CreateButton("Same run as the one before", function()
      r.first.same = true
      if selected == r.first then selected = r.before.first end
      Redraw()
    end)
  end
  if r.visits[2] and not r.id then
    root:CreateButton(("Split into %d runs (one per entry)"):format(#r.visits), function()
      for _, v in ipairs(r.visits) do v.same = false end
      Redraw()
    end)
  end
  if r.last ~= cur then
    root:CreateButton(DELETE, function()
      for _, v in ipairs(r.visits) do Remove(db.itRuns, v) end
      Redraw()
    end)
  end
end

local function RunRows()
  local runs, rows = Runs(), {}
  local hour, day = {}, 0
  for i = #runs, 1, -1 do
    local r = runs[i]
    local v, left, result = r.first, HourLeft(r), r.last.result
    if GetServerTime() - v.t < 86400 then day = day + 1 end
    if left > 0 and not hour[v.map] then
      hour[v.map] = true
      hour[#hour + 1] = ("%s %d of %d"):format(v.name, (ThisHour(runs, v.map)), db.itLimit)
    end
    if not db.itMine or v.me == ns.me then
      rows[#rows + 1] = {
        Stamp(v.t), r.last == cur and GREEN .. v.name .. "|r" or v.name .. (result and " (" .. result .. ")" or ""),
        FirstName(v.me), Duration(r.secs), Number(r.kills), Number(r.xp), left > 0 and Duration(left) or "",
        id = v, title = v.name,
        detail = function(Add) RunDetail(r, Add) end, menu = function(root) RunMenu(r, root) end,
      }
    end
  end
  return rows, "This hour: " .. (hour[1] and table.concat(hour, ", ") or "no dungeons") .. ".  Last 24 hours: " .. day
    .. (day == 1 and " run." or " runs.")
end

local function CharacterDetail(c, Add)
  Add("As of", Stamp(c.seen))
  Add("Level", c.level)
  Add("Money", Coins(c.money))
  Add("Free bag slots", c.free)
  if c.dur then Add("Durability", c.dur .. "%") end
  if c.profs[1] then Add(GOLD .. "Professions|r") end
  for _, p in ipairs(c.profs) do Add(p[1], p[2] .. " / " .. p[3]) end
  if next(c.items) then Add(GOLD .. "Reagents|r") end
  for id, count in pairs(c.items) do
    local icon, item = C_Item.GetItemIconByID(id) or 134400, C_Item.GetItemNameByID(id) or "Item " .. id
    Add(("|T%s:12|t %s"):format(icon, item), count)
  end
  local raids = SavedRaids(c)
  if raids[1] then Add(GOLD .. "Saved raids|r") end
  for _, raid in ipairs(raids) do
    Add(raid.name, ("%d of %d, %s"):format(raid.done, raid.total, TimeLeft(raid.ends - GetServerTime())))
  end
end

local function CharacterRows()
  local rows, money = {}, 0
  for name, c in pairs(db.itChars) do
    money = money + c.money
    local leveling = c.xpMax > 0 and c.level < GetMaxPlayerLevel()
    rows[#rows + 1] = {
      ClassName(name, c.class), c.level, leveling and math.floor(c.xp / c.xpMax * 100) .. "%" or "-",
      leveling and math.floor(c.rested / c.xpMax * 100) .. "%" or "-", Coins(c.money), Number(#SavedRaids(c)),
      id = c, title = ClassName(name, c.class), level = c.level, name = name,
      detail = function(Add) CharacterDetail(c, Add) end,
      menu = function(root)
        root:CreateTitle(name)
        root:CreateButton("Remove from this list", function()
          db.itChars[name] = nil
          Redraw()
        end)
      end,
    }
  end
  table.sort(rows, function(a, b)
    if a.level ~= b.level then return a.level > b.level end
    return a.name < b.name
  end)
  return rows, "Money on all characters: " .. Coins(money)
end

-- One side of a trade for the list: the money, and how many items.
local function Offer(copper, items)
  local n = #items
  if n == 0 then return Coins(copper) end
  return copper > 0 and Coins(copper) .. " +" .. n or n .. (n == 1 and " item" or " items")
end

local function TradeDetail(t, Add)
  Add("When", Stamp(t.t))
  Add("Character", Character(t.me))
  local function Side(label, copper, items)
    Add(GOLD .. label .. "|r")
    if copper > 0 or not items[1] then Add(copper > 0 and Coins(copper) or "Nothing") end
    for _, item in ipairs(items) do Add(item) end
  end
  Side("You gave", t.gave, t.itemsOut)
  Side("You got", t.got, t.itemsIn)
end

local function TradeRows()
  local rows, gave, got = {}, 0, 0
  for i = #db.itTrades, 1, -1 do
    local t = db.itTrades[i]
    if not db.itMine or t.me == ns.me then
      gave, got = gave + t.gave, got + t.got
      rows[#rows + 1] = {
        Stamp(t.t), t.who, FirstName(t.me), Offer(t.gave, t.itemsOut), Offer(t.got, t.itemsIn),
        id = t, title = "Trade with " .. t.who,
        detail = function(Add) TradeDetail(t, Add) end,
        menu = function(root)
          root:CreateTitle("Trade with " .. t.who)
          root:CreateButton(DELETE, function()
            Remove(db.itTrades, t)
            Redraw()
          end)
        end,
      }
    end
  end
  return rows, "Gave " .. Coins(gave) .. "   Got " .. Coins(got)
end

local TABS = {
  { label = "Runs", Rows = RunRows, columns = { { "Entered", 78 }, { "Instance", 125 }, { "Character", 65 },
    { "Time", 46, true }, { "Kills", 32, true }, { "XP", 46, true }, { "Slot", 36, true } } },
  { label = "Characters", Rows = CharacterRows, columns = { { "Character", 140 }, { "Level", 36, true },
    { "XP", 36, true }, { "Rested", 44, true }, { "Money", 120, true }, { "Raids", 36, true } } },
  { label = "Trades", Rows = TradeRows, columns = { { "When", 78 }, { "With", 100 }, { "Character", 65 },
    { "Gave", 95, true }, { "Got", 95, true } } },
}

-- Shows texts in parent, one font string in font per column (see TABS),
-- which are made as needed and reused.
local function SetCells(parent, font, columns, texts)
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
    x = x + col[2] + GAP
  end
  for i = #columns + 1, #parent.cells do parent.cells[i]:Hide() end
end

-- Fills the details window from row data (see TABS) and shows it, on the
-- side of the list that has room.
local function ShowSide(data)
  local rows = {}
  data.detail(function(label, value)
    rows[#rows + 1] = { value and GREY .. label .. "|r" or label, value }
  end)
  side.title:SetText(data.title)
  side.list:SetDataProvider(CreateDataProvider(rows), side.id == data.id) -- a new subject starts at the top
  side.id = data.id
  side:ClearAllPoints()
  if win:GetRight() + SIDE_W > UIParent:GetRight() then
    side:SetPoint("TOPRIGHT", win, "TOPLEFT", 8, 0)
  else
    side:SetPoint("TOPLEFT", win, "TOPRIGHT", -8, 0)
  end
  side:Show()
end

local function Draw()
  local headers = {}
  for i, col in ipairs(tab.columns) do headers[i] = col[1] end
  SetCells(win.header, "GameFontNormalSmall", tab.columns, headers)
  for _, t in ipairs(TABS) do t.button:SetEnabled(t ~= tab) end
  local rows, footer = tab.Rows()
  win.list:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
  win.empty:SetShown(rows[1] == nil)
  win.footer:SetText(footer)
  win.mine:SetShown(tab.Rows ~= CharacterRows)
  for _, data in ipairs(rows) do
    if data.id == selected then
      ShowSide(data)
      return
    end
  end
  selected = nil
  side:Hide()
end

Redraw = function()
  if win and win:IsShown() then Draw() end
end

-- Fills a list row from its data (see TABS); sets it up the first time.
local function InitRow(row, data)
  row.data = data
  if not row.mark then
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    row.mark = row:CreateTexture(nil, "BACKGROUND") -- marks the row whose details are open
    row.mark:SetAllPoints()
    row.mark:SetColorTexture(1, 0.82, 0, 0.18)
    row:SetScript("OnClick", function(self, mouse)
      if mouse == "RightButton" then
        MenuUtil.CreateContextMenu(self, function(_, root) self.data.menu(root) end)
        return
      end
      selected = selected ~= self.data.id and self.data.id or nil
      Draw()
    end)
  end
  row.mark:SetShown(data.id == selected)
  SetCells(row, "GameFontHighlightSmall", tab.columns, data)
end

-- Fills a details row: a label and its value, or a label over both columns.
-- A row whose label holds an item link shows the item's tooltip on hover.
local function InitSideRow(row, data)
  SetCells(row, "GameFontHighlightSmall", SIDE_COLUMNS, data)
  if not data[2] then row.cells[1]:SetWidth(SIDE_COLUMNS[1][2] + GAP + SIDE_COLUMNS[2][2]) end
  if not row.tip then
    row.tip = true
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(self.link)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end
  -- Motion only, so clicks still reach the window for dragging.
  row.link = data[1]:match("|H(item:[^|]+)|h")
  row:SetMouseMotionEnabled(row.link ~= nil)
end

local function BuildWindow()
  win = ns.Window("FAATrackerFrame", 520, 368, "Instance Tracker")
  -- Tabs: the open one is disabled, which shows it in gold.
  local x = 18
  for _, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, win)
    b:SetNormalFontObject("GameFontDisable")
    b:SetHighlightFontObject("GameFontHighlight")
    b:SetDisabledFontObject("GameFontNormal")
    b:SetText(t.label)
    b:SetSize(b:GetTextWidth() + 8, 18)
    b:SetPoint("TOPLEFT", x, -36)
    b:SetScript("OnClick", function()
      tab = t
      Draw()
    end)
    x = x + b:GetWidth() + 10
    t.button = b
  end
  tab = TABS[1]

  win.header = CreateFrame("Frame", nil, win)
  win.header:SetPoint("TOPLEFT", 18, -57)
  win.header:SetPoint("RIGHT", -34, 0)
  win.header:SetHeight(16)
  local rule = win:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("TOPLEFT", win.header, "BOTTOMLEFT")
  rule:SetPoint("TOPRIGHT", win.header, "BOTTOMRIGHT")
  rule:SetHeight(1)
  rule:SetColorTexture(1, 0.82, 0, 0.35)

  win.list = ns.List(win, ROW_H, "Button", InitRow)
  win.list:SetPoint("TOPLEFT", 18, -76)
  win.list:SetPoint("BOTTOMRIGHT", -34, 36)
  win.empty = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  win.empty:SetPoint("CENTER", win.list)
  win.empty:SetText("Nothing here yet.")
  win.footer = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  win.footer:SetPoint("BOTTOMLEFT", 22, 18)
  win.footer:SetPoint("RIGHT", -22, 0)
  win.footer:SetJustifyH("LEFT")
  win.footer:SetWordWrap(false)

  win.mine = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
  win.mine:SetSize(20, 20)
  win.mine:SetChecked(db.itMine)
  win.mine:SetScript("OnClick", function(self)
    db.itMine = self:GetChecked()
    Draw()
  end)
  local label = win.mine:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("TOPRIGHT", win, "TOPRIGHT", -36, -40)
  label:SetText("This character only")
  win.mine:SetPoint("RIGHT", label, "LEFT", -2, 0)

  -- The details window is part of the list's: it moves and closes with it.
  side = ns.Window(nil, SIDE_W, 368, "")
  side:SetParent(win)
  side:SetScript("OnDragStart", function() win:StartMoving() end)
  side:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
  side.close:SetScript("OnClick", function()
    selected = nil
    Draw()
  end)
  side.list = ns.List(side, ROW_H, "Frame", InitSideRow)
  side.list:SetPoint("TOPLEFT", 18, -40)
  side.list:SetPoint("BOTTOMRIGHT", -34, 18)

  -- The times left count down while it is open.
  local ticker
  win:SetScript("OnShow", function()
    ReadCharacter()
    Draw()
    ticker = C_Timer.NewTicker(30, Draw)
  end)
  win:SetScript("OnHide", function() ticker:Cancel() end)
end

-- Opens or closes the window; with the tracker off, opens its options instead.
function ns.ToggleTracker()
  if not db.itOn then
    ns.Print("Instance Tracker is off. Turn it on here.")
    ns.OpenOptions("tracker")
    return
  end
  if not win then BuildWindow() end
  win:SetShown(not win:IsShown())
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
-- Tells the group, and its FAA users, which instances you just reset.
local function AnnounceResets()
  local names = resets
  resets = nil
  local channel = ns.GroupChannel()
  if not channel or not UnitIsGroupLeader("player") then return end
  ns.Send("IR", table.concat(names, "\n"), channel)
  if db.itReset and not C_ChatInfo.InChatMessagingLockdown() then
    C_ChatInfo.SendChatMessage(("Reset: " .. table.concat(names, ", ")):sub(1, 250), channel)
  end
end

-- The group's leader reset instances (names, one per line).
ns.comm.IR = function(sender, payload)
  local unit = db.itOn and ns.UnitByName(sender)
  if not unit or not UnitIsGroupLeader(unit) then return end
  for name in payload:gmatch("[^\n]+") do MarkOver(name) end
end

-- The items on one side of the open trade, as "link x2" texts. Info and Link
-- are the game's functions for that side.
local function TradeItems(Info, Link)
  local items = {}
  for i = 1, TRADE_SLOTS do
    local name, _, count = Info(i)
    if name then items[#items + 1] = (Link(i) or name) .. (count > 1 and " x" .. count or "") end
  end
  return items
end

-- Saves that item (a link) dropped, if it is rare or better: won by who (of
-- class), or passed on by everyone when who is nil (drop: its roll history
-- key). Someone can still take an item everyone passed on, or loot one Gargul
-- already awarded; then who is added to its entry instead.
local function AddLoot(item, who, class, drop)
  if (C_Item.GetItemQualityByID(item) or 0) < Enum.ItemQuality.Rare then return end
  cur.loot = cur.loot or {}
  for _, e in ipairs(cur.loot) do
    if drop and e.drop == drop then return end
    if who and not e.who and e.item:match("item:%d+") == item:match("item:%d+") then
      e.who, e.class = who, class
      Redraw()
      return
    end
  end
  cur.loot[#cur.loot + 1] = { item = item, who = who, class = class, drop = drop }
  Redraw()
end

-- Runs handler only while its event's text isn't secret.
local function OnText(event, handler)
  ns.On(event, function(text)
    if not issecretvalue(text) then handler(text) end
  end, true)
end

function ns.BuildTracker()
  ns.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
    if not db.itOn then return end
    Arrive(isLogin or isReload)
    -- The group and your bags can take a moment to load.
    C_Timer.After(3, function()
      if not db.itOn then return end
      ReadGroup()
      ReadCharacter()
    end)
  end)
  ns.On("GROUP_ROSTER_UPDATE", ReadGroup)
  ns.On("PLAYER_LEAVING_WORLD", Pause, true)
  ns.On("PLAYER_LOGOUT", function()
    Pause()
    ReadCharacter()
  end, true)
  ns.On("GROUP_LEFT", function(category)
    if category == LE_PARTY_CATEGORY_HOME then MarkOver() end
  end, true)
  ns.On("UPDATE_INSTANCE_INFO", ReadRaids, true)

  -- Resets come one message per instance; they are announced together.
  OnText("CHAT_MSG_SYSTEM", function(text)
    local name = text:match(RESET)
    if not name then return end
    MarkOver(name)
    if not resets then
      resets = {}
      C_Timer.After(0.5, AnnounceResets)
    end
    resets[#resets + 1] = name
  end)

  -- Only whether a kill happened is used: who died is secret in instances.
  ns.On("PARTY_KILL", function() cur.partyKills = cur.partyKills + 1 end, true)
  ns.On("PVP_MATCH_COMPLETE", function(winner)
    local mine = GetBattlefieldArenaFaction()
    cur.result = winner == mine and "won" or winner == (mine + 1) % 2 and "lost" or "draw"
  end, true)
  OnText("CHAT_MSG_COMBAT_XP_GAIN", function(text)
    local _, xp = text:match(XP_KILL)
    if xp then cur.xpKills = cur.xpKills + 1 end
    cur.xp = cur.xp + (tonumber(xp or text:match(XP_OTHER)) or 0)
  end)
  -- The Looter also turns this and CHAT_MSG_LOOT on, outside instances too.
  OnText("CHAT_MSG_MONEY", function(text)
    if cur then cur.gold = cur.gold + ns.LootedMoney(text) end
  end)
  OnText("CHAT_MSG_COMBAT_FACTION_CHANGE", function(text)
    local faction, n = text:match(REP_UP)
    local sign = 1
    if not faction then
      faction, n = text:match(REP_DOWN)
      sign = -1
    end
    if faction then cur.rep[faction] = (cur.rep[faction] or 0) + sign * tonumber(n) end
  end)
  OnText("CHAT_MSG_COMBAT_HONOR_GAIN", function(text)
    for _, pattern in ipairs(HONOR) do
      local found = { text:match(pattern) }
      if found[1] then
        cur.honor = cur.honor + tonumber(found[#found])
        return
      end
    end
  end)

  OnText("CHAT_MSG_LOOT", function(text)
    local item = cur and text:match("|c[^|]*|Hitem:.-|h.-|h|r")
    if not item then return end
    for _, pattern in ipairs(GOT_SELF) do
      if text:match(pattern) then
        AddLoot(item, ns.me, select(2, UnitClass("player")))
        return
      end
    end
    for _, pattern in ipairs(GOT) do
      local who = text:match(pattern)
      if who then
        local unit = ns.UnitByName(who)
        AddLoot(item, unit and ns.FullName(unit) or who, unit and select(2, UnitClass(unit)))
        return
      end
    end
  end)
  ns.On("LOOT_HISTORY_UPDATE_DROP", function(encounterID, key)
    local info = C_LootHistory.GetSortedInfoForDrop(encounterID, key)
    if info and info.allPassed then AddLoot(info.itemHyperlink, nil, nil, encounterID .. ":" .. key) end
  end, true)

  -- The offer is read each time someone accepts (changing it undoes that), as
  -- the trade may already be empty when the game says it is complete.
  ns.On("TRADE_SHOW", function()
    trade = { me = ns.me, who = ns.FullName("NPC") or UNKNOWNOBJECT, gave = 0, got = 0, itemsOut = {}, itemsIn = {} }
  end, true)
  ns.On("TRADE_ACCEPT_UPDATE", function(mine, theirs)
    if not trade or (mine ~= 1 and theirs ~= 1) then return end
    trade.gave, trade.got = tonumber(GetPlayerTradeMoney()) or 0, tonumber(GetTargetTradeMoney()) or 0
    trade.itemsOut = TradeItems(GetTradePlayerItemInfo, GetTradePlayerItemLink)
    trade.itemsIn = TradeItems(GetTradeTargetItemInfo, GetTradeTargetItemLink)
  end, true)
  ns.On("UI_INFO_MESSAGE", function(_, text)
    if not trade or text ~= ERR_TRADE_COMPLETE then return end
    local t = trade
    trade = nil
    if t.gave + t.got == 0 and not t.itemsOut[1] and not t.itemsIn[1] then return end
    ns.LooterTrade(t)
    if not db.itOn then return end
    t.t = GetServerTime()
    db.itTrades[#db.itTrades + 1] = t
    if #db.itTrades > MAX_TRADES then table.remove(db.itTrades, 1) end
    if db.itTradeMsg then
      if t.gave > 0 then ns.Print("Gave " .. C_CurrencyInfo.GetCoinText(t.gave, " ") .. " to " .. t.who .. ".") end
      if t.got > 0 then ns.Print("Got " .. C_CurrencyInfo.GetCoinText(t.got, " ") .. " from " .. t.who .. ".") end
    end
    Redraw()
  end, true)

  if db.itOn then ns.RefreshTracker() end
end
