local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Instance Tracker
-- A log of your dungeon, raid and battleground runs on every character, how
-- many runs of each dungeon you have left this hour, your characters, and
-- your trades. Off by default (itOn): while off it listens to nothing and
-- records nothing. The window (/faa runs) has three tabs: Runs, Characters
-- and Trades. It is only built when first opened.
-- Visits and runs: each time you walk into an instance a visit is saved.
--   Visits to the same copy of the instance are added up into one run when
--   they are shown (see Runs). The game hides from addons which copy you are
--   in, so a visit counts as the same run when you were last in that instance
--   under 30 minutes ago and since then it wasn't reset and you didn't leave
--   your group, or when you are saved to that raid. Right-click a run to
--   correct it.
-- Hourly limit: the game lets you reset and enter each dungeon itLimit times
--   an hour (5 since November 20, 2026). Runs are counted from when they
--   started, on all your characters together. The game doesn't say whether
--   the limit is per character; counting all of them never promises too much.
-- What is counted inside: kills that gave XP or that the game credits to your
--   party (whichever count is higher), XP, looted money, reputation and honor,
--   all from the game's own messages. The combat log isn't available.
-- Resets: when you lead a group and reset instances, FAA tells the group in
--   chat (itReset) and tells other FAA users (addon message IR: the instance
--   names, one per line), so their next visit counts as a new run.
-- Trades: who, the money and the items each way, saved when a trade completes.
-- Characters: level, XP, money, bags, durability, professions, class reagents
--   and saved raids, read when you log in, change zone or log out.
-- Events (only while on): PLAYER_ENTERING_WORLD, PLAYER_LEAVING_WORLD,
--   PLAYER_LOGOUT, GROUP_LEFT, GROUP_ROSTER_UPDATE, UPDATE_INSTANCE_INFO,
--   CHAT_MSG_SYSTEM, TRADE_SHOW, TRADE_ACCEPT_UPDATE, UI_INFO_MESSAGE; and
--   only inside an instance: PARTY_KILL, PVP_MATCH_COMPLETE, CHAT_MSG_MONEY,
--   CHAT_MSG_COMBAT_XP_GAIN, CHAT_MSG_COMBAT_FACTION_CHANGE,
--   CHAT_MSG_COMBAT_HONOR_GAIN
-- SavedVariables: itOn, itMsg, itLimit, itStats, itStatHide, itReset,
--   itTradeMsg, itMine, and
--   itRuns: visits, oldest first: { me (character), name, map (instance ID),
--     kind ("party", "raid", "pvp"), t (entered), left (last left), secs
--     (inside), l1, l2 (your level in, out), xpKills, partyKills, xp, gold
--     (copper), honor, rep = { [faction] = amount }, people (group size),
--     group = { [name] = { class, level } } (dungeons), same (continues the
--     run before), over (can't be gone back to), result (battlegrounds) }
--   itTrades: trades, oldest first: { me, t, who, gave, got (copper),
--     itemsOut, itemsIn (lists of item text) }
--   itChars: [character] = its record (see ReadCharacter)
--------------------------------------------------------------------------------
local HOUR, EMPTY = 3600, 1800 -- EMPTY: seconds the game keeps an empty instance
local MAX_VISITS, MAX_TRADES, TRADE_SLOTS = 400, 300, 6
local KINDS = { party = true, raid = true, pvp = true }
local EVENTS = { "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT", "GROUP_LEFT", "UPDATE_INSTANCE_INFO", "CHAT_MSG_SYSTEM",
  "TRADE_SHOW", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE" }
local INSIDE_EVENTS = { "PARTY_KILL", "PVP_MATCH_COMPLETE", "CHAT_MSG_MONEY", "CHAT_MSG_COMBAT_XP_GAIN",
  "CHAT_MSG_COMBAT_FACTION_CHANGE", "CHAT_MSG_COMBAT_HONOR_GAIN" }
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
-- A Lua pattern for the start of one of the game's texts, such as "%s dies,
-- you gain %d experience.", capturing each %s and %d. Grammar codes ("|4hour:
-- hours;") match anything.
local function Pattern(text)
  text = text:gsub("|%d.-;", "\1"):gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0")
  text = text:gsub("%%%%%d?%%?%$?([sd])", function(kind) return kind == "d" and "(%d+)" or "(.+)" end)
  return "^" .. text:gsub("\1", ".-")
end

local XP_KILL, XP_OTHER = Pattern(COMBATLOG_XPGAIN_FIRSTPERSON), Pattern(COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED)
local LOOT, LOOT_SHARE = Pattern(YOU_LOOT_MONEY), Pattern(LOOT_MONEY_SPLIT)
local REP_UP, REP_DOWN = Pattern(FACTION_STANDING_INCREASED), Pattern(FACTION_STANDING_DECREASED)
local RESET = Pattern(INSTANCE_RESET_SUCCESS)
local HONOR = { Pattern(COMBATLOG_HONORGAIN), Pattern(COMBATLOG_HONORGAIN_NO_RANK), Pattern(COMBATLOG_HONORAWARD) }
-- Coin name patterns (not only at the start of the text) and their copper value.
local COINS = { [Pattern(GOLD_AMOUNT):sub(2)] = 10000, [Pattern(SILVER_AMOUNT):sub(2)] = 100,
  [Pattern(COPPER_AMOUNT):sub(2)] = 1 }

-- The copper in a text like "1 Gold, 20 Silver".
local function Copper(text)
  local sum = 0
  for pattern, value in pairs(COINS) do sum = sum + (tonumber(text:match(pattern)) or 0) * value end
  return sum
end

--------------------------------------------------------------------------------
-- Formatting
--------------------------------------------------------------------------------
-- Seconds as "45s", "23m" or "1h 05m".
local function Duration(sec)
  if sec < 60 then return sec .. "s" end
  local m = math.floor(sec / 60)
  return m < 60 and m .. "m" or ("%dh %02dm"):format(math.floor(m / 60), m % 60)
end

-- Seconds left on a raid save as "2d 5h", or Duration's form under a day.
local function TimeLeft(sec)
  if sec < 86400 then return Duration(sec) end
  return ("%dd %dh"):format(math.floor(sec / 86400), math.floor(sec % 86400 / HOUR))
end

-- Copper as text with coin icons for the window, or "-" when there is none.
local function Coins(copper)
  return copper > 0 and C_CurrencyInfo.GetCoinTextureString(copper, 11) or "-"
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

-- Adds the time since the last call to the visit you are in.
local function AddTime()
  if not since then return end
  local now = GetServerTime()
  cur.secs = cur.secs + now - since
  since = now
end

-- Every run, oldest first, added up from its visits: { visits, first, last
-- (visit), before (the character's run of that instance before it), kills,
-- rep, and the SUMS }.
local function Runs()
  AddTime()
  local runs, latest = {}, {}
  for _, v in ipairs(db.itRuns) do
    local key = v.me .. v.map
    local r = latest[key]
    if not (r and v.same) then
      r = { first = v, before = r, visits = {}, rep = {}, kills = 0 }
      for _, k in ipairs(SUMS) do r[k] = 0 end
      runs[#runs + 1], latest[key] = r, r
    end
    r.last = v
    r.visits[#r.visits + 1] = v
    r.kills = r.kills + math.max(v.xpKills, v.partyKills)
    for _, k in ipairs(SUMS) do r[k] = r[k] + v[k] end
    for faction, n in pairs(v.rep) do r.rep[faction] = (r.rep[faction] or 0) + n end
  end
  return runs
end

-- Seconds until run r stops counting toward the hourly limit; 0 when it
-- doesn't count (raids and battlegrounds never do).
local function HourLeft(r)
  return r.first.kind == "party" and math.max(0, r.first.t + HOUR - GetServerTime()) or 0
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

-- Run r's reputation as a list of "+25 Faction", in order of name.
local function RepList(r)
  local list = {}
  for faction in pairs(r.rep) do list[#list + 1] = faction end
  table.sort(list)
  for i, faction in ipairs(list) do list[i] = ("%+d %s"):format(r.rep[faction], faction) end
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
  for _, rep in ipairs(RepList(r)) do Add("rep", rep) end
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

-- Saves the raids this character is saved to.
local function ReadRaids()
  local c = db.itChars[ns.me]
  if not c then return end
  c.raids = {}
  for i = 1, GetNumSavedInstances() do
    local name, _, reset, _, locked, _, _, _, _, _, total, done, _, map = GetSavedInstanceInfo(i)
    if locked then
      c.raids[#c.raids + 1] = { name = name, map = map, ends = GetServerTime() + reset, done = done, total = total }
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
    if raid.map == map and v.left > raid.ends - 7 * 86400 then return true end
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
    local before
    for i = #db.itRuns, 1, -1 do
      local v = db.itRuns[i]
      if v.me == ns.me and v.map == map then before = v break end
    end
    if again and Recent(before) then
      cur = before
    else
      local same = kind ~= "pvp" and (Recent(before) and not before.over or SavedSince(before, map))
      local now, level = GetServerTime(), UnitLevel("player")
      cur = { me = ns.me, name = name, map = map, kind = kind, t = now, left = now, secs = 0, l1 = level, l2 = level,
        xpKills = 0, partyKills = 0, xp = 0, gold = 0, honor = 0, rep = {}, people = 1, group = {}, same = same }
      db.itRuns[#db.itRuns + 1] = cur
      if #db.itRuns > MAX_VISITS then table.remove(db.itRuns, 1) end
      if db.itMsg and kind == "party" then SayHour() end
    end
    since = GetServerTime()
    Watch(true)
  end
  Redraw()
end

-- Turns the tracker on or off from itOn. Used at login and by the options.
function ns.RefreshTracker()
  for _, event in ipairs(EVENTS) do ns.Listen(event, db.itOn) end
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
-- ({ cells, tip = function that fills the tooltip, menu = function(root) })
-- and the text under the list.
--------------------------------------------------------------------------------
local ROW_H, MAX_COLS, GAP = 20, 8, 10
local tab -- the open tab, one of TABS
local GREY = "|cff9d9d9d"

-- Removes value from list.
local function Remove(list, value)
  for i, v in ipairs(list) do
    if v == value then
      table.remove(list, i)
      return
    end
  end
end

local function RunTip(r)
  local function Line(label, text) GameTooltip:AddDoubleLine(label, text, nil, nil, nil, 1, 1, 1) end
  GameTooltip:SetText(r.first.name, 1, 1, 1)
  Line("Character", Character(r.first.me))
  Line("Entered", Stamp(r.first.t))
  if r.last ~= cur then Line("Left", Stamp(r.last.left)) end
  if #r.visits > 1 then Line("Times entered", #r.visits) end
  Line("Time inside", Duration(r.secs))
  Line("Level", r.first.l1 == r.last.l2 and r.last.l2 or r.first.l1 .. " to " .. r.last.l2)
  if r.last.result then Line("Result", r.last.result) end
  if r.kills > 0 then Line("Kills", r.kills) end
  if r.xp > 0 then
    Line("XP", BreakUpLargeNumbers(r.xp))
    if r.secs > 0 then Line("XP per hour", BreakUpLargeNumbers(math.floor(r.xp / r.secs * HOUR))) end
  end
  if r.gold > 0 then Line("Looted", Coins(r.gold)) end
  if r.honor > 0 then Line("Honor", r.honor) end
  for _, rep in ipairs(RepList(r)) do Line("Reputation", rep) end
  if HourLeft(r) > 0 then Line("Counts toward the hourly limit for", Duration(HourLeft(r))) end
  local group, people = {}, 1
  for _, v in ipairs(r.visits) do
    people = math.max(people, v.people)
    for name, p in pairs(v.group) do group[name] = p end
  end
  if next(group) then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Group")
    for name, p in pairs(group) do GameTooltip:AddDoubleLine(ClassName(name, p[1]), "Level " .. p[2]) end
  elseif people > 1 then
    Line("Group size", people)
  end
  GameTooltip:AddLine(GREY .. "Right-click to correct or delete it.|r")
end

local function RunMenu(r, root)
  root:CreateTitle(r.first.name)
  if r.before then
    root:CreateButton("Same run as the one before", function()
      r.first.same = true
      Redraw()
    end)
  end
  if r.visits[2] then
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
        Stamp(v.t), v.name .. (r.last == cur and " |cff40ff40(inside)|r" or result and " (" .. result .. ")" or ""),
        Character(v.me), Duration(r.secs), Number(r.kills), Number(r.xp), Coins(r.gold),
        left > 0 and Duration(left) or "",
        tip = function() RunTip(r) end, menu = function(root) RunMenu(r, root) end,
      }
    end
  end
  return rows, "This hour: " .. (hour[1] and table.concat(hour, ", ") or "no dungeons") .. ".  Last 24 hours: " .. day
    .. (day == 1 and " run." or " runs.")
end

local function CharacterTip(name, c)
  local function Line(label, text) GameTooltip:AddDoubleLine(label, text, nil, nil, nil, 1, 1, 1) end
  GameTooltip:SetText(ClassName(name, c.class))
  for _, p in ipairs(c.profs) do Line(p[1], p[2] .. " / " .. p[3]) end
  for id, count in pairs(c.items) do
    local icon, item = C_Item.GetItemIconByID(id) or 134400, C_Item.GetItemNameByID(id) or "Item " .. id
    Line(("|T%s:14|t %s"):format(icon, item), count)
  end
  for _, raid in ipairs(SavedRaids(c)) do
    Line(raid.name, ("%d of %d, resets in %s"):format(raid.done, raid.total, TimeLeft(raid.ends - GetServerTime())))
  end
  GameTooltip:AddLine(GREY .. "As of " .. Stamp(c.seen) .. ". Right-click to remove.|r")
end

local function CharacterRows()
  local rows, money = {}, 0
  for name, c in pairs(db.itChars) do
    money = money + c.money
    local leveling = c.xpMax > 0 and c.level < GetMaxPlayerLevel()
    rows[#rows + 1] = {
      ClassName(name, c.class), c.level, leveling and math.floor(c.xp / c.xpMax * 100) .. "%" or "-",
      leveling and math.floor(c.rested / c.xpMax * 100) .. "%" or "-", Coins(c.money), c.free,
      c.dur and c.dur .. "%" or "-", #SavedRaids(c),
      level = c.level, name = name,
      tip = function() CharacterTip(name, c) end,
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

local function TradeTip(t)
  GameTooltip:SetText("Trade with " .. t.who, 1, 1, 1)
  local function Side(label, copper, items)
    if copper == 0 and not items[1] then return end
    GameTooltip:AddLine(label)
    if copper > 0 then GameTooltip:AddLine(Coins(copper), 1, 1, 1) end
    for _, item in ipairs(items) do GameTooltip:AddLine(item, 1, 1, 1) end
  end
  Side("You gave", t.gave, t.itemsOut)
  Side("You got", t.got, t.itemsIn)
  GameTooltip:AddLine(GREY .. "Right-click to delete.|r")
end

local function TradeRows()
  local rows, gave, got = {}, 0, 0
  for i = #db.itTrades, 1, -1 do
    local t = db.itTrades[i]
    if not db.itMine or t.me == ns.me then
      gave, got = gave + t.gave, got + t.got
      rows[#rows + 1] = {
        Stamp(t.t), t.who, Character(t.me), Coins(t.gave), Number(#t.itemsOut), Coins(t.got), Number(#t.itemsIn),
        tip = function() TradeTip(t) end,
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
  { label = "Runs", Rows = RunRows, columns = { { "Entered", 95 }, { "Instance", 170 }, { "Character", 130 },
    { "Time", 60, true }, { "Kills", 50, true }, { "XP", 70, true }, { "Looted", 105, true },
    { "Slot free in", 75, true } } },
  { label = "Characters", Rows = CharacterRows, columns = { { "Character", 170 }, { "Level", 50, true },
    { "XP", 50, true }, { "Rested", 60, true }, { "Money", 150, true }, { "Free bag slots", 100, true },
    { "Durability", 80, true }, { "Saved raids", 90, true } } },
  { label = "Trades", Rows = TradeRows, columns = { { "When", 95 }, { "With", 150 }, { "Character", 150 },
    { "Gave", 130, true }, { "Items", 50, true }, { "Got", 130, true }, { "Items", 50, true } } },
}

-- Gives parent a font string per column, in font, made once; places and
-- fills them from texts.
local function SetCells(parent, font, texts)
  if not parent.cells then
    parent.cells = {}
    for i = 1, MAX_COLS do
      local fs = parent:CreateFontString(nil, "OVERLAY", font)
      fs:SetWordWrap(false)
      parent.cells[i] = fs
    end
  end
  local x = 4
  for i, fs in ipairs(parent.cells) do
    local col = tab.columns[i]
    fs:SetShown(col ~= nil)
    if col then
      fs:SetPoint("LEFT", x, 0)
      fs:SetWidth(col[2])
      fs:SetJustifyH(col[3] and "RIGHT" or "LEFT")
      fs:SetText(texts[i])
      x = x + col[2] + GAP
    end
  end
end

-- Fills a list row from its data (see TABS); sets it up the first time.
local function InitRow(row, data)
  row.data = data
  if not row.cells then
    row:RegisterForClicks("RightButtonUp")
    row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
      self.data.tip()
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self)
      MenuUtil.CreateContextMenu(self, function(_, root) self.data.menu(root) end)
    end)
  end
  SetCells(row, "GameFontHighlightSmall", data)
end

local function Draw()
  local headers = {}
  for i, col in ipairs(tab.columns) do headers[i] = col[1] end
  SetCells(win.header, "GameFontNormalSmall", headers)
  for _, t in ipairs(TABS) do t.button:SetEnabled(t ~= tab) end
  local rows, footer = tab.Rows()
  win.list:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
  win.empty:SetShown(rows[1] == nil)
  win.footer:SetText(footer)
  win.mine:SetShown(tab.Rows ~= CharacterRows)
end

Redraw = function()
  if win and win:IsShown() then Draw() end
end

local function BuildWindow()
  win = ns.Window("FAATrackerFrame", 890, 480, "Instance Tracker")
  -- Tabs: the open one is disabled, which shows it in gold.
  local x = 18
  for _, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, win)
    b:SetNormalFontObject("GameFontDisable")
    b:SetHighlightFontObject("GameFontHighlight")
    b:SetDisabledFontObject("GameFontNormal")
    b:SetText(t.label)
    b:SetSize(b:GetTextWidth() + 8, 22)
    b:SetPoint("TOPLEFT", x, -38)
    b:SetScript("OnClick", function()
      tab = t
      Draw()
    end)
    x = x + b:GetWidth() + 14
    t.button = b
  end
  tab = TABS[1]

  win.header = CreateFrame("Frame", nil, win)
  win.header:SetPoint("TOPLEFT", 18, -64)
  win.header:SetPoint("RIGHT", -38, 0)
  win.header:SetHeight(18)
  local rule = win:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("TOPLEFT", win.header, "BOTTOMLEFT")
  rule:SetPoint("TOPRIGHT", win.header, "BOTTOMRIGHT")
  rule:SetHeight(1)
  rule:SetColorTexture(1, 0.82, 0, 0.35)

  win.list = CreateFrame("Frame", nil, win, "WowScrollBoxList")
  win.list:SetPoint("TOPLEFT", 18, -86)
  win.list:SetPoint("BOTTOMRIGHT", -38, 46)
  local bar = CreateFrame("EventFrame", nil, win, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", win.list, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", win.list, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_H)
  view:SetElementInitializer("Button", InitRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(win.list, bar, view)
  win.empty = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  win.empty:SetPoint("CENTER", win.list)
  win.empty:SetText("Nothing here yet.")

  win.mine = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
  win.mine:SetSize(24, 24)
  win.mine:SetPoint("BOTTOMRIGHT", -150, 15)
  win.mine:SetChecked(db.itMine)
  win.mine:SetScript("OnClick", function(self)
    db.itMine = self:GetChecked()
    Draw()
  end)
  local label = win.mine:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("LEFT", win.mine, "RIGHT", 2, 0)
  label:SetText("This character only")
  win.footer = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  win.footer:SetPoint("BOTTOMLEFT", 22, 22)
  win.footer:SetPoint("RIGHT", win.mine, "LEFT", -10, 0)
  win.footer:SetJustifyH("LEFT")
  win.footer:SetWordWrap(false)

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
  -- What went to the guild bank, or came as a bonus, is in parentheses.
  OnText("CHAT_MSG_MONEY", function(text)
    text = text:gsub("%b()", "")
    local money = text:match(LOOT) or text:match(LOOT_SHARE)
    if money then cur.gold = cur.gold + Copper(money) end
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
