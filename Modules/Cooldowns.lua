local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Raid cooldowns
-- A small window listing, for each tracked cooldown (battle res,
-- Reincarnation, Soulstone and the other raid cooldowns in SPELLS, picked on
-- the Cooldowns tab or in the window's menu), who in the group has it and
-- when it is ready. Off by default (cdOn). It is a plain frame, so it can be
-- moved in combat unless locked (cdLocked).
-- Where the times come from:
--   FAA users: each FAA reads its own player's cooldowns (talents included),
--     reagents (seed, Ankh, soulstone, Symbol of Divinity; not the ones the
--     Legacy Tree's Reagent Economy makes free) and soulstone target, and
--     sends them to the group (addon message CD) when they change
--     and when someone asks (CR, see ns.Ask in Core.lua), and asks for
--     everyone's on joining a group. Every FAA user sends them, tracker on or
--     not, so the leader sees them. CD also carries the sender's FAA version.
--     To stay light in fights, FAA reads cooldowns and bags out of combat
--     only, and not at all when you know none of the tracked spells. A cast
--     of yours in combat is sent at once with the spell's base cooldown; the
--     exact time follows when combat ends.
--   Everyone else: a cast the game shows (UNIT_SPELLCAST_SUCCEEDED; skipped
--     when the game keeps it secret) starts the spell's base cooldown, marked
--     "~" because talents can shorten it. Who has a spell is guessed from
--     class, level and race; talent spells show once they are used.
--   The game gives addons no combat log on Forever, so nothing else is read.
-- Addon messages wait while the game locks chat messaging (boss encounters),
-- so an FAA user's report from a boss fight arrives when it ends; a cast the
-- game shows counts at once. Each CD carries the server time it was made at,
-- so a report that waited still shows the right time left.
-- Soulstones in place: under Soulstone, who in the group has a Soulstone on
-- them and its time left, read from their buffs while the window draws (only
-- when Soulstone is tracked). In combat, or out of sight, a buff the game
-- won't show keeps what was last read; it is only taken off out of combat.
-- A dead or offline player's cooldowns don't count as ready (Reincarnation
-- still does while dead). Click a spell's line to post who has it ready to
-- group chat; right-click the window for its menu. While it shows, it
-- redraws every second while a timer counts down, else every 5 seconds
-- (for deaths and logouts), and whenever something changes.
-- Compact view (cdCompact) shows one line per spell (ready count, or the soonest timer when none is
-- ready), with the holders in its tooltip. Names the game keeps
-- secret in combat are taken from the roster read before the fight.
-- Events: GROUP_ROSTER_UPDATE, PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED,
--   SPELLS_CHANGED, TRAIT_CONFIG_UPDATED, UNIT_SPELLCAST_SENT,
--   UNIT_SPELLCAST_SUCCEEDED, and SPELL_UPDATE_COOLDOWN and
--   BAG_UPDATE_DELAYED (out of combat, and only when you know a tracked spell)
-- SavedVariables: cdOn, cdGroupOnly, cdLocked, cdCompact, cdPos, cdTrack
--------------------------------------------------------------------------------
-- Tracked spells, in the window's order: key (saved in cdTrack and sent in
-- CD), label, class, base cooldown in seconds, the level it is learned at,
-- and its spell IDs (every rank; a cast of any starts the cooldown).
-- Optional: race (only that race learns it), talent (from talents, so never
-- guessed), selfRes (usable while dead), reagent (an item ID, or one per rank
-- keyed by spell ID) with missing (the word shown without it), and for
-- Soulstone: learn (the Create Soulstone ranks that mean you have it) and
-- items (the stones, whose shared cooldown and count are read).
local SPELLS = {
  { key = "rebirth", label = "Rebirth", class = "DRUID", cd = 1800, level = 20,
    ids = { 20484, 20739, 20742, 20747, 20748 },
    reagent = { [20484] = 17034, [20739] = 17035, [20742] = 17036, [20747] = 17037, [20748] = 17038 },
    missing = "No seed" },
  { key = "reincarnation", label = "Reincarnation", class = "SHAMAN", cd = 3600, level = 30, ids = { 20608 },
    reagent = 17030, missing = "No Ankh", selfRes = true },
  { key = "soulstone", label = "Soulstone", class = "WARLOCK", cd = 1800, level = 18,
    ids = { 20707, 20762, 20763, 20764, 20765 }, learn = { 693, 20752, 20755, 20756, 20757 },
    items = { 5232, 16892, 16893, 16895, 16896 }, missing = "No stone" },
  { key = "innervate", label = "Innervate", class = "DRUID", cd = 360, level = 40, ids = { 29166 } },
  { key = "tranquility", label = "Tranquility", class = "DRUID", cd = 300, level = 30, ids = { 740, 8918, 9862, 9863 } },
  { key = "manatide", label = "Mana Tide Totem", class = "SHAMAN", cd = 300, talent = true,
    ids = { 16190, 17354, 17359 } },
  { key = "intervention", label = "Divine Intervention", class = "PALADIN", cd = 3600, level = 30, ids = { 19752 },
    reagent = 17033, missing = "No Symbol" },
  { key = "layonhands", label = "Lay on Hands", class = "PALADIN", cd = 3600, level = 10, ids = { 633, 2800, 10310 } },
  { key = "protection", label = "Blessing of Protection", class = "PALADIN", cd = 300, level = 10,
    ids = { 1022, 5599, 10278 } },
  { key = "fearward", label = "Fear Ward", class = "PRIEST", cd = 30, level = 20, race = "Dwarf", ids = { 6346 } },
  { key = "infusion", label = "Power Infusion", class = "PRIEST", cd = 180, talent = true, ids = { 10060 } },
  { key = "evocation", label = "Evocation", class = "MAGE", cd = 480, level = 20, ids = { 12051 } },
  { key = "shieldwall", label = "Shield Wall", class = "WARRIOR", cd = 1800, level = 28, ids = { 871 } },
  { key = "laststand", label = "Last Stand", class = "WARRIOR", cd = 600, talent = true, ids = { 12975 } },
  { key = "chalshout", label = "Challenging Shout", class = "WARRIOR", cd = 600, level = 26, ids = { 1161 } },
  { key = "chalroar", label = "Challenging Roar", class = "DRUID", cd = 600, level = 28, ids = { 5209 } },
}
ns.CD_SPELLS = SPELLS
local BY_ID = {} -- [spell ID] = entry of SPELLS
for _, e in ipairs(SPELLS) do
  for _, id in ipairs(e.ids) do BY_ID[id] = e end
end

local REAGENT_ECONOMY = 1225503 -- the Legacy Tree passive's spell ID

local W, W_COMPACT, PAD, HEAD_H, LINE_H, INDENT = 230, 180, 8, 18, 14, 18
local mine = {} -- [key] = { ends, nr, target }: your known tracked spells (ends: GetTime(), 0 when ready)
local known = {} -- { e, id }: the tracked spells you know (id: the rank or Create Soulstone you know)
local reports = {} -- [name key] = { [key] = { ends, nr, target } }, as each FAA user sent them
local stones = {} -- [name key] = GetTime() the Soulstone on them wears off, as last read
local seen = {} -- [name key] = { [key] = GetTime() the cooldown ends }, from casts the game showed
local roster, byUnit = {}, {} -- group members as last read: { unit, name, key, class, level, race }
local win, lines, lastSig, pendingTarget, wasInGroup, scanSoon, myKey = nil, {}, nil, nil, nil, nil, nil
local ticker, tickRate -- the window's redraw ticker and its seconds between redraws

-- Reads the group into roster. Keeps the last one when the game keeps a name
-- or level secret (in combat), so the window doesn't empty mid-fight.
local function ReadRoster()
  local list, units = {}, {}
  for _, unit in ipairs(ns.GroupUnits()) do
    local name, level = ns.FullName(unit), UnitLevel(unit)
    if not name or issecretvalue(level) then return end
    local p = { unit = unit, name = name, key = ns.Key(name), class = select(2, UnitClass(unit)), level = level,
      race = select(2, UnitRace(unit)) }
    list[#list + 1], units[unit] = p, p
  end
  roster, byUnit = list, units
end

--------------------------------------------------------------------------------
-- Your own cooldowns, sent to the group
--------------------------------------------------------------------------------
-- Whether you learned Reagent Economy in the Legacy Tree: your spells need no
-- reagents that vendors sell. Points not applied yet don't count.
local function NeedsNoReagents()
  local tree = Constants.LegacyConsts.LEGACY_TREE_PROGRESSION_ID
  local config = C_Traits.GetConfigIDByTreeID(tree)
  for _, nodeID in ipairs(config and C_Traits.GetTreeNodes(tree) or {}) do
    local node = C_Traits.GetNodeInfo(config, nodeID)
    for _, entryID in ipairs(node and node.entryIDsWithCommittedRanks or {}) do
      local entry = C_Traits.GetEntryInfo(config, entryID)
      local info = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
      if info and info.spellID == REAGENT_ECONOMY then return true end
    end
  end
  return false
end

-- Whether you have what e needs: a soulstone, or the reagent of a rank you know
-- (any rank, as each takes its own seed) unless you need none.
local function HasReagent(e)
  if e.items then
    for _, item in ipairs(e.items) do
      if C_Item.GetItemCount(item) > 0 then return true end
    end
    return false
  end
  if not e.reagent then return true end
  if type(e.reagent) ~= "table" then return C_Item.GetItemCount(e.reagent) > 0 or NeedsNoReagents() end
  for id, item in pairs(e.reagent) do
    if IsPlayerSpell(id) and C_Item.GetItemCount(item) > 0 then return true end
  end
  return NeedsNoReagents()
end

-- The GetTime() your cooldown of e (known as spell id) ends, 0 when ready, or
-- nil when it can't be read: secret (in combat), or no soulstone in your bags.
local function CooldownEnds(e, id)
  local start, duration
  if e.items then
    for _, item in ipairs(e.items) do
      if C_Item.GetItemCount(item) > 0 then
        start, duration = C_Container.GetItemCooldown(item)
        break
      end
    end
  else
    local info = C_Spell.GetSpellCooldown(id)
    if info then start, duration = info.startTime, info.duration end
  end
  if start == nil or issecretvalue(start) or issecretvalue(duration) then return nil end
  -- Anything as short as the global cooldown means ready.
  return duration > 2 and start + duration or 0
end

-- Sends your tracked spells to the group (CD): "version;@:server
-- time:0:;key:seconds left:no reagent (1/0):soulstone target;...". The "@"
-- entry is shaped like a spell so FAA 2.0.0 and older skip it. Only when they
-- changed since the last send, unless force (an answer to CR). Players with
-- none send nothing.
local function Share(force)
  local channel = ns.GroupChannel()
  if not channel then return end
  local now, parts, sig = GetTime(), { "@:" .. GetServerTime() .. ":0:" }, {}
  for _, e in ipairs(SPELLS) do
    local m = mine[e.key]
    if m then
      local left = math.max(0, math.floor(m.ends - now))
      local target = left > 0 and m.target or ""
      parts[#parts + 1] = e.key .. ":" .. left .. ":" .. (m.nr and 1 or 0) .. ":" .. target
      sig[#sig + 1] = e.key .. (left > 0 and math.floor(m.ends) or 0) .. tostring(m.nr) .. target
    end
  end
  sig = table.concat(sig, ";")
  if not parts[2] or (sig == lastSig and not force) then return end
  lastSig = sig
  ns.Send("CD", ns.version .. ";" .. table.concat(parts, ";"), channel)
end

local Redraw

-- Watches your cooldowns and bags (inCombat: whether combat is starting)
-- only out of combat, and only when you know a tracked spell.
local function Watch(inCombat)
  local on = known[1] ~= nil and not inCombat
  ns.Listen("SPELL_UPDATE_COOLDOWN", on)
  ns.Listen("BAG_UPDATE_DELAYED", on)
end

-- Reads which tracked spells you know into known.
local function ReadKnown()
  wipe(known)
  for _, e in ipairs(SPELLS) do
    local id
    for _, i in ipairs(e.learn or e.ids) do
      if IsPlayerSpell(i) then id = i end
    end
    if id then known[#known + 1] = { e = e, id = id } end
  end
  Watch(InCombatLockdown())
end

-- Reads your known tracked spells into mine, then shares and redraws them.
local function Scan()
  local old = mine
  mine = {}
  for _, k in ipairs(known) do
    local m = old[k.e.key] or { ends = 0 }
    m.ends = CooldownEnds(k.e, k.id) or m.ends
    m.nr = not HasReagent(k.e)
    mine[k.e.key] = m
  end
  Share()
  Redraw()
end

-- Scans once, a second from now, however many events ask for it. Not in
-- combat: PLAYER_REGEN_ENABLED scans when it ends.
local function ScanSoon()
  if scanSoon or InCombatLockdown() then return end
  scanSoon = true
  C_Timer.After(1, function()
    scanSoon = nil
    Scan()
  end)
end

-- A group member's tracked spells (see Share). Kept even when the sender
-- isn't in roster yet (it isn't read in combat), so it shows once they are.
-- Seconds left count from when it was sent ("@"), not when it arrived.
ns.comm.CD = function(sender, payload)
  local version, rest = payload:match("^([^;]*);?(.*)$")
  ns.SawVersion(sender, version)
  local now, list, waited = GetTime(), {}, 0
  for spell, left, nr, target in rest:gmatch("([^:;]+):(%d+):(%d):([^;]*)") do
    left = tonumber(left)
    if spell == "@" then
      waited = math.max(0, GetServerTime() - left)
    else
      left = left - waited
      list[spell] = { ends = left > 0 and now + left or 0, nr = nr == "1", target = target ~= "" and target or nil }
    end
  end
  reports[ns.Key(sender)] = list
  Redraw()
end

-- A group member asked for everyone's cooldowns.
ns.OnAsk("CR", function() Share(true) end)

--------------------------------------------------------------------------------
-- Who has what
--------------------------------------------------------------------------------
-- Group member p's state of spell e: the GetTime() it ends (0 when ready),
-- whether that is a guess, whether they lack its reagent and the soulstone's
-- target. nil when p doesn't have e. An FAA user's report wins over guesses,
-- unless a cast seen since then ends later.
local function State(e, p)
  if p.key == myKey then
    local m = mine[e.key]
    if m then return m.ends, false, m.nr, m.target end
    return nil
  end
  local report, cast = reports[p.key], seen[p.key] and seen[p.key][e.key]
  if report then
    local s = report[e.key]
    if not s then return nil end
    if cast and cast > s.ends then return cast, true, s.nr, s.target end
    return s.ends, false, s.nr, s.target
  end
  if cast then return cast, true end
  if e.talent or p.class ~= e.class or p.level < e.level or (e.race and p.race ~= e.race) then return nil end
  return 0, true
end

-- Seconds as "12m" from 10 minutes up, "9:41" under.
local function Clock(sec)
  if sec >= 600 then return math.ceil(sec / 60) .. "m" end
  return ("%d:%02d"):format(math.floor(sec / 60), math.floor(sec % 60))
end

-- Name of the Soulstone buff (every rank's is the same).
local STONE = C_Spell.GetSpellName(20707)

-- Everyone in the group with a Soulstone on them, soonest to wear off first:
-- each { p, left (seconds) }. Reads their buffs into stones first: a buff
-- found sets it, and one found missing clears it, but only out of combat
-- (in combat the game may hide it rather than show it gone).
local function Stoned()
  local now, list, canClear = GetTime(), {}, not InCombatLockdown()
  for _, p in ipairs(roster) do
    local visible = UnitIsVisible(p.unit)
    if not issecretvalue(visible) and visible then
      local aura = C_UnitAuras.GetAuraDataBySpellName(p.unit, STONE, "HELPFUL")
      if aura and not issecretvalue(aura.expirationTime) then
        stones[p.key] = aura.expirationTime
      elseif not aura and canClear then
        stones[p.key] = nil
      end
    end
    local ends = stones[p.key]
    if ends and ends > now then list[#list + 1] = { p = p, left = ends - now } end
  end
  table.sort(list, function(a, b) return a.left < b.left end)
  return list
end

-- p's name in their class color.
local function ClassName(p)
  local color = p.class and C_ClassColor.GetClassColor(p.class)
  return color and color:WrapTextInColorCode(p.name) or p.name
end

-- Everyone in the group with spell e, ready first, then soonest ready: each
-- { p, left (seconds), target, status (colored text), word (for chat; nil when
-- ready), rank (sort order) }. Also returns how many are ready.
local function Holders(e)
  local now, list, ready = GetTime(), {}, 0
  for _, p in ipairs(roster) do
    local ends, guess, nr, target = State(e, p)
    if ends then
      local h = { p = p, left = math.max(0, ends - now) }
      h.target = h.left > 0 and target or nil
      local guessMark = guess and "~" or ""
      local online, dead = UnitIsConnected(p.unit), UnitIsDeadOrGhost(p.unit)
      if not issecretvalue(online) and not online then
        h.rank, h.word, h.status = 4, "offline", "|cff808080Offline|r"
      elseif not issecretvalue(dead) and dead and not e.selfRes then
        h.rank, h.word, h.status = 3, "dead", "|cff808080Dead|r"
      elseif h.left > 0 then
        h.rank, h.word = 1, guessMark .. Clock(h.left)
        h.status = "|cffffb040" .. h.word .. "|r"
      elseif nr then
        h.rank, h.word, h.status = 2, e.missing:lower(), "|cffff5050" .. e.missing .. "|r"
      else
        h.rank, h.status = 0, "|cff40ff40" .. guessMark .. "Ready|r"
        ready = ready + 1
      end
      list[#list + 1] = h
    end
  end
  table.sort(list, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.left ~= b.left then return a.left < b.left end
    return a.p.name < b.p.name
  end)
  return list, ready
end

-- Posts who has spell e ready, and why the others aren't (for Soulstone, also
-- who has one on them), to group chat (or prints it when not in a group or
-- while the game locks chat). Stops adding names before the game's
-- 255-character limit.
local function Announce(e)
  local list = Holders(e)
  local ready, other = {}, {}
  for _, h in ipairs(list) do
    if h.word then
      other[#other + 1] = h.p.name .. " (" .. h.word .. (h.target and ", on " .. h.target or "") .. ")"
    else
      ready[#ready + 1] = h.p.name
    end
  end
  local text = e.label .. ": " .. (ready[1] and "ready " or "none ready")
  for i, name in ipairs(ready) do
    local add = (i > 1 and ", " or "") .. name
    if #text + #add > 250 then break end
    text = text .. add
  end
  for i, entry in ipairs(other) do
    local add = (i == 1 and "; " or ", ") .. entry
    if #text + #add > 250 then break end
    text = text .. add
  end
  for i, st in ipairs(e.items and Stoned() or {}) do
    local add = (i == 1 and "; stone on " or ", ") .. st.p.name .. " (" .. Clock(st.left) .. ")"
    if #text + #add > 250 then break end
    text = text .. add
  end
  local channel = IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
  if channel and not C_ChatInfo.InChatMessagingLockdown() then
    C_ChatInfo.SendChatMessage(text, channel)
  else
    ns.Print(text)
  end
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
-- e's icon (a question mark if the game doesn't have the spell).
local function Icon(e)
  return C_Spell.GetSpellTexture(e.ids[1]) or 134400
end

-- e's icon and label for menus and options: "|T...|t Label" in its class color.
function ns.CooldownLabel(e)
  return "|T" .. Icon(e) .. ":14|t " .. C_ClassColor.GetClassColor(e.class):WrapTextInColorCode(e.label)
end

local function StartMove()
  if not db.cdLocked then win:StartMoving() end
end

local function StopMove()
  win:StopMovingOrSizing()
  local point, _, _, x, y = win:GetPoint()
  db.cdPos = { point = point, x = x, y = y }
end

-- The window's right-click menu: what to track, compact view, lock, options, hide.
local function Menu(_, root)
  root:CreateTitle("Raid Cooldowns")
  local track = root:CreateButton("Track")
  for _, e in ipairs(SPELLS) do
    track:CreateCheckbox(ns.CooldownLabel(e), function() return db.cdTrack[e.key] end, function()
      db.cdTrack[e.key] = not db.cdTrack[e.key] or nil
      Redraw()
    end)
  end
  root:CreateCheckbox("Compact view", function() return db.cdCompact end, function()
    db.cdCompact = not db.cdCompact
    Redraw()
  end)
  root:CreateCheckbox("Lock window", function() return db.cdLocked end, function() db.cdLocked = not db.cdLocked end)
  root:CreateButton("Options...", function() ns.OpenOptions("cooldowns") end)
  root:CreateButton("Hide", function()
    db.cdOn = false
    ns.RefreshCooldowns()
  end)
end

-- New line of the window: an optional icon, text on the left and on the
-- right. A spell's line (line.spell set) posts to chat on click and, in
-- compact view, lists its holders in the tooltip; every line opens the menu
-- on right-click and drags the window.
local function Line()
  local b = CreateFrame("Button", nil, win)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", StartMove)
  b:SetScript("OnDragStop", StopMove)
  b:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      MenuUtil.CreateContextMenu(win, Menu)
    elseif self.spell then
      Announce(self.spell)
    end
  end)
  b:SetScript("OnEnter", function(self)
    if not self.spell then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(self.spell.label, 1, 1, 1)
    if db.cdCompact then
      for _, h in ipairs((Holders(self.spell))) do GameTooltip:AddDoubleLine(ClassName(h.p), h.status) end
      for _, st in ipairs(self.spell.items and Stoned() or {}) do
        GameTooltip:AddDoubleLine("|cffb48affStone|r " .. ClassName(st.p), "|cffb48aff" .. Clock(st.left) .. "|r")
      end
    end
    GameTooltip:AddLine("Click to post who has it ready to group chat.")
    GameTooltip:AddLine("~ means a guess: that player doesn't run FAA.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(14, 14)
  b.icon:SetPoint("LEFT")
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.right = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.right:SetPoint("RIGHT")
  b.left = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.left:SetPoint("RIGHT", b.right, "LEFT", -6, 0)
  b.left:SetJustifyH("LEFT")
  b.left:SetWordWrap(false)
  return b
end

-- Draws every tracked spell someone in the group has, with a line per holder
-- and, under Soulstone, per player with one on them (in compact view, none:
-- the spell's line shows the soonest timer when no one is ready), and fits
-- the window's size to them. Then sets how often it
-- redraws: every second while a timer counts down, else every 5 seconds.
local function Draw()
  local y, n, counting = PAD + HEAD_H, 0, false
  -- Shows the next line at y: spell (for clicks), icon, left and right text.
  local function Put(spell, icon, left, right, h, indent)
    n = n + 1
    local b = lines[n] or Line()
    lines[n] = b
    b.spell = spell
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", PAD, -y)
    b:SetPoint("RIGHT", -PAD, 0)
    b:SetHeight(h)
    b.icon:SetShown(icon ~= nil)
    b.icon:SetTexture(icon)
    b.left:SetPoint("LEFT", indent, 0)
    b.left:SetText(left)
    b.right:SetText(right)
    b:GetHighlightTexture():SetAlpha(spell and 1 or 0)
    b:Show()
    y = y + h
  end
  local tracking
  for _, e in ipairs(SPELLS) do
    if db.cdTrack[e.key] then
      tracking = true
      local list, ready = Holders(e)
      local stoned = e.items and Stoned() or {}
      for _, h in ipairs(list) do
        if h.left > 0 then counting = true end
      end
      if stoned[1] then counting = true end
      if list[1] or stoned[1] then
        local count = (ready > 0 and "|cff40ff40" or "|cffff5050") .. ready .. "/" .. #list .. "|r"
        if db.cdCompact and ready == 0 and list[1] and list[1].rank == 1 then count = list[1].status .. " " .. count end
        Put(e, Icon(e), "|cffffd100" .. e.label .. "|r", count, HEAD_H, INDENT)
        for _, h in ipairs(db.cdCompact and {} or list) do
          local name = ClassName(h.p)
          if h.target then name = name .. " |cff9d9d9d> " .. h.target:match("^%S+") .. "|r" end
          Put(nil, nil, name, h.status, LINE_H, INDENT)
        end
        for _, st in ipairs(db.cdCompact and {} or stoned) do
          Put(nil, nil, "|cffb48affStone|r " .. ClassName(st.p), "|cffb48aff" .. Clock(st.left) .. "|r", LINE_H, INDENT)
        end
      end
    end
  end
  if n == 0 then
    Put(nil, nil, "|cff808080" .. (tracking and "No one in the group has them." or "Right-click to pick cooldowns.")
      .. "|r", "", LINE_H, 0)
  end
  for i = n + 1, #lines do lines[i]:Hide() end
  win:SetSize(db.cdCompact and W_COMPACT or W, y + PAD)
  local rate = counting and 1 or 5
  if rate ~= tickRate then
    if ticker then ticker:Cancel() end
    ticker, tickRate = C_Timer.NewTicker(rate, Draw), rate
  end
end

Redraw = function()
  if win:IsShown() then Draw() end
end

-- Shows or hides the window from the settings and the group; on showing, asks
-- FAA users for their cooldowns. Used by the Cooldowns tab.
function ns.RefreshCooldowns()
  local show = db.cdOn and (IsInGroup() or not db.cdGroupOnly)
  if show and not win:IsShown() then ns.Ask("CR") end
  win:SetShown(show)
  Redraw()
end

-- Turns the tracker on or off (/faa cd, the minimap icon).
function ns.ToggleCooldowns()
  db.cdOn = not db.cdOn
  ns.RefreshCooldowns()
  ns.Print("Cooldown tracker " .. (db.cdOn and "on." or "off."))
end

function ns.BuildCooldowns()
  myKey = ns.Key(ns.me)
  -- Unnamed, so Escape doesn't close it in the middle of a fight.
  win = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  win:Hide()
  win:SetSize(W, 60)
  win:SetPoint(db.cdPos.point, UIParent, db.cdPos.point, db.cdPos.x, db.cdPos.y)
  win:SetFrameStrata("MEDIUM")
  win:SetClampedToScreen(true)
  win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  win:SetBackdropColor(0, 0, 0, 0.7)
  win:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.9)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", StartMove)
  win:SetScript("OnDragStop", StopMove)
  win:SetScript("OnMouseUp", function(self, button)
    if button == "RightButton" then MenuUtil.CreateContextMenu(self, Menu) end
  end)
  -- Draw starts the redraw ticker; it stops while the window is hidden.
  win:SetScript("OnHide", function()
    if ticker then ticker:Cancel() end
    ticker, tickRate = nil, nil
  end)
  local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  title:SetPoint("TOPLEFT", PAD, -PAD - 2)
  title:SetText("Raid Cooldowns")

  ns.On("GROUP_ROSTER_UPDATE", function()
    ReadRoster()
    local inGroup = IsInGroup()
    if not inGroup then
      wipe(reports)
      wipe(seen)
      wipe(stones)
    elseif not wasInGroup then
      -- Just joined: tell the group, and ask for theirs if the window was
      -- already showing (RefreshCooldowns asks when it opens).
      lastSig = nil
      ScanSoon()
      if win:IsShown() then ns.Ask("CR") end
    end
    wasInGroup = inGroup
    ns.RefreshCooldowns()
  end)
  ns.On("PLAYER_REGEN_DISABLED", function() Watch(true) end)
  ns.On("PLAYER_REGEN_ENABLED", function()
    ReadRoster()
    Watch(false)
    ScanSoon()
  end)
  ns.On("SPELLS_CHANGED", function()
    ReadKnown()
    ScanSoon()
  end)
  ns.On("TRAIT_CONFIG_UPDATED", ScanSoon) -- Legacy Tree points applied
  ns.On("SPELL_UPDATE_COOLDOWN", ScanSoon, true)
  ns.On("BAG_UPDATE_DELAYED", ScanSoon, true)
  -- Who your soulstone goes on: the game names the target when the cast starts.
  ns.On("UNIT_SPELLCAST_SENT", function(unit, target, _, spellID)
    if unit ~= "player" or issecretvalue(target) or issecretvalue(spellID) then return end
    local e = BY_ID[spellID]
    if e and e.items then pendingTarget = target ~= "" and target or nil end
  end)
  ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if issecretvalue(spellID) then return end
    local e = BY_ID[spellID]
    if not e then return end
    if unit == "player" then
      -- Counts at once, even while your cooldowns are secret. Out of combat
      -- the scan a second from now reads and sends the exact time; in combat
      -- it can't, so this estimate goes to the group now.
      local m = mine[e.key]
      if m then
        m.ends = math.max(m.ends, GetTime() + e.cd)
        if e.items then m.target = pendingTarget end
      end
      Redraw()
      if InCombatLockdown() then Share() else ScanSoon() end
      return
    end
    local p = byUnit[unit]
    if not p or p.key == myKey then return end
    seen[p.key] = seen[p.key] or {}
    seen[p.key][e.key] = GetTime() + e.cd
    Redraw()
  end)
  ReadRoster()
  ReadKnown()
  ScanSoon()
  ns.RefreshCooldowns()
end
