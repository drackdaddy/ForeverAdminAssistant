local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Buff Inspection
-- The first tab of the inspection window (see Inspection.lua), opened when a
-- ready check starts: one row per group member
-- (name in class color, ready check answer and durability), in one of two
-- views, switched with the "Compact view" checkbox at its top right and
-- remembered:
--   Expanded: a grid with a column for Food, Flask, Elixirs and each class
--     buff kept on all raid long: Intellect, Fortitude, Spirit, Shadow
--     Protection, Mark of the Wild and five Blessings (not Salvation).
--     Columns are grouped under the giving class's icon, with a
--     class-colored underline and a faint band of that color behind them,
--     and each column is headed by its
--     buff's icon (hover it for the buff's name). Until someone in the group
--     has a buff, its header shows the game's usual icon for it; then it shows
--     the real one. A buff a member has shows its icon (with the time left
--     when under 5 minutes; hover for its tooltip); a missing one a dim red x.
--     The Flask and Elixirs cells show the first one with "+n" for more;
--     hovering lists every flask or elixir that member has.
--   What counts: Food, Flask, Elixirs and Weapon only while ticked as required
--     on the Inspection options tab, and a class's buffs only when someone of
--     that class is in the group (the other headers are greyed out, their
--     cells never a red x).
--     Blessings follow PallyPower's assignments when that addon is loaded and
--     a paladin in the group has one: each member should have exactly what's
--     assigned to them. Its saved tables are read again on every redraw and
--     never changed. Without assignments, only as many blessings count as
--     there are paladins, since each gives a player one (no more than the
--     blessings that do that player good), and Sanctuary never does.
--     With "Flask or Elixirs" ticked there, the two are one check: a
--     flask passes, and so do buffElixirs elixirs without one.
--     With "Use custom sets" ticked there, the Flask and Elixirs of a member
--     covered by one of your sets are checked against it instead (see
--     Consumables.lua): any one of its flasks, and every one of its elixirs. A
--     cell with only some of them shows a red "1/2"; hover it for the set and
--     what is missing.
--   Compact: a bar of how many of those buffs each member has and, in words,
--     only the missing ones, each in the giving class's color. A blessing
--     assigned in PallyPower is followed by its paladin's first name.
-- Buffs that do nothing for a member's class are ignored for them (never
-- "missing", not counted; the icon still shows when they have one):
-- Intellect, Wisdom and Spirit for Warriors and Rogues, Might for Mages,
-- Priests and Warlocks. A blessing assigned in PallyPower always counts.
-- A ring inside the window's edge, in both views: red while anyone is missing
-- a buff that counts, green when everyone has them all, none when no one is
-- known to miss any but someone can't be checked (offline, out of range or
-- hidden in combat).
-- Members out of range say so; buffs the game keeps secret (in combat) count
-- as unknown, never as missing. It updates while open, and Refresh reads
-- everything again. /faa buffs opens it.
-- Buffs are recognized by their English names (GROUPS, FLASKS, ELIXIRS below).
-- Durability and weapon enhancements (sharpening and weight stones, oils):
-- the game only tells an addon its own player's, so each FAA user sends
-- theirs (one short addon message, DU) when a ready check starts, and when
-- someone opens the window by hand or clicks Refresh (they ask with DR, see
-- ns.Ask in Core.lua). DU also carries the sender's FAA version and spec.
-- Members without FAA show "-" for durability and a blank Weapon cell.
-- Weapon counts only hands holding a weapon (a shield or off-hand item can't
-- take a stone or oil), so dual wielders need both done; one done of two shows
-- the icon with a red "1/2". No weapon at all: the cell stays blank.
-- Anyone can open it (and Gear Inspection) by hand. On a ready check it pops
-- up for the group leader and raid assistants, and for everyone else too
-- when the group leader has "Pop up for all Raiders" on: the leader's FAA
-- says so to the group when a ready check starts (addon message BP, see
-- Core.lua). "Open it on ready checks" turns the pop-up off for yourself.
-- Closing: once a ready check ends (everyone answered, or time ran out), the
-- window fades out and closes after buffClose seconds (0: stays open), if
-- Buff Inspection is still the tab showing. A new ready check cancels that.
-- Events: READY_CHECK, READY_CHECK_CONFIRM, READY_CHECK_FINISHED,
--   GROUP_ROSTER_UPDATE, UNIT_AURA (only while the tab shows: it fires
--   constantly in raids)
-- SavedVariables: buffWindow, buffOpen, buffCompact, buffClose, buffFood,
--   buffFlask, buffElixir, buffWeapon, buffEither, buffElixirs, buffCustom
-- Read from PallyPower: PallyPower_Assignments, PallyPower_NormalAssignments
--------------------------------------------------------------------------------
-- Flask buffs: any name with "Flask" in it, and these (named after their
-- effect). Elixir buffs: any name with "Elixir" in it, and these.
local FLASKS = { ["Supreme Power"] = true, ["Distilled Wisdom"] = true, ["Chromatic Resistance"] = true,
  ["Petrification"] = true }
local ELIXIRS = { ["Greater Agility"] = true, ["Greater Intellect"] = true, ["Greater Firepower"] = true,
  ["Greater Armor"] = true, ["Mana Regeneration"] = true }
-- Classes without mana, and pure casters: buffs that do them no good.
local NO_MANA = { WARRIOR = true, ROGUE = true }
local CASTERS = { MAGE = true, PRIEST = true, WARLOCK = true }
local I = "Interface\\Icons\\"
-- Column groups: the giving class (its token and icon in Assets\Emoji; none
-- for consumables) and its columns: short label (the compact view's word),
-- the buff names that fill it (or kind "flask"/"elixir"), the classes it is
-- ignored for and the header icon (the game's usual icon for the buff).
-- Consumables also have need, the setting that says the raid requires them.
-- Blessings also have pp, PallyPower's number for them; with assignedOnly, one
-- counts only when assigned there.
local GROUPS = {
  { cols = {
    { label = "Food", need = "buffFood", names = { "Well Fed" }, icon = I .. "Spell_Misc_Food" },
    { label = "Flask", need = "buffFlask", kind = "flask", icon = I .. "INV_Potion_62" },
    { label = "Elixirs", need = "buffElixir", kind = "elixir", icon = I .. "INV_Potion_32" },
    { label = "Weapon", need = "buffWeapon", kind = "weapon",
      icon = I .. "INV_Stone_SharpeningStone_05" } } },
  { class = "MAGE", icon = "mage", cols = {
    { label = "Int", names = { "Arcane Intellect", "Arcane Brilliance" }, skip = NO_MANA,
      icon = I .. "Spell_Holy_MagicalSentry" } } },
  { class = "PRIEST", icon = "priest", cols = {
    { label = "Fort", names = { "Power Word: Fortitude", "Prayer of Fortitude" }, icon = I .. "Spell_Holy_WordFortitude" },
    { label = "Spirit", names = { "Divine Spirit", "Prayer of Spirit" }, skip = NO_MANA,
      icon = I .. "Spell_Holy_DivineSpirit" },
    { label = "Shadow", names = { "Shadow Protection", "Prayer of Shadow Protection" },
      icon = I .. "Spell_Shadow_AntiShadow" } } },
  { class = "DRUID", icon = "druid", cols = {
    { label = "Mark", names = { "Mark of the Wild", "Gift of the Wild" }, icon = I .. "Spell_Nature_Regeneration" } } },
  -- Each paladin gives each player one blessing (perGiver).
  { class = "PALADIN", icon = "paladin", perGiver = true, cols = {
    { label = "Kings", pp = 3, names = { "Blessing of Kings", "Greater Blessing of Kings" },
      icon = I .. "Spell_Magic_MageArmor" },
    { label = "Might", pp = 2, names = { "Blessing of Might", "Greater Blessing of Might" }, skip = CASTERS,
      icon = I .. "Spell_Holy_FistOfJustice" },
    { label = "Wisdom", pp = 1, names = { "Blessing of Wisdom", "Greater Blessing of Wisdom" }, skip = NO_MANA,
      icon = I .. "Spell_Holy_SealOfWisdom" },
    { label = "Light", pp = 5, names = { "Blessing of Light", "Greater Blessing of Light" },
      icon = I .. "Spell_Holy_PrayerOfHealing02" },
    { label = "Sanc", pp = 6, names = { "Blessing of Sanctuary", "Greater Blessing of Sanctuary" }, assignedOnly = true,
      icon = I .. "Spell_Nature_LightningShield" } } },
}
local STATUS = {
  ready = "Interface\\RaidFrame\\ReadyCheck-Ready",
  notready = "Interface\\RaidFrame\\ReadyCheck-NotReady",
  waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting",
}
local EMOJI = "Interface\\AddOns\\" .. addonName .. "\\Assets\\Emoji\\"
local ICON, COL, GROUP_GAP, ROW_H, MAX_ROWS = 28, 34, 10, 38, 40 -- icons and rows as in Gear Inspection
local NAME_X, READY_X, GRID_X = 4, 160, 192 -- row positions, px from its left
local BAR_W = 120 -- compact view's buff bar
local columns = {} -- every column in order (GROUPS' entries), with its x and group
local ppColumn = {} -- [PallyPower's blessing number] = its column's index
-- The blessing columns PallyPower assigns to anyone ([column index] = true), as
-- of the last redraw; nil while blessings go by the number of paladins.
local assigned
local headIcons = {} -- the header icon of each column
local GRID_W, ROW_W
local page, body, toggle, ring -- page: the Buff Inspection tab (see Inspection.lua)
local rows, expandedOnly, compactOnly = {}, {}, {}
local durability = {} -- [name key] = percent, as each FAA user reported it
-- [name key] = { main hand, off hand }: the GetTime() each weapon enhancement
-- ends (0 for none), as each FAA user reported it.
local weapons = {}
local drawSoon
local checks = 0 -- ready checks started, so a closing timer knows if a newer one began

do -- lay out the columns once
  local x = 0
  for _, g in ipairs(GROUPS) do
    g.x = x
    for _, col in ipairs(g.cols) do
      col.skip, col.group, col.x = col.skip or {}, g, x
      columns[#columns + 1] = col
      if col.pp then ppColumn[col.pp] = #columns end
      x = x + COL
    end
    g.w = x - g.x
    x = x + GROUP_GAP
  end
  GRID_W = x - GROUP_GAP
  ROW_W = GRID_X + GRID_W + 60
end

-- Class color of group g (grey for consumables), as a ColorMixin.
local function GroupColor(g)
  return g.class and C_ClassColor.GetClassColor(g.class) or CreateColor(0.75, 0.75, 0.75)
end

-- Your durability: the percent left over everything you wear, or nil when
-- nothing worn has durability. Also used by Tracker.lua.
function ns.MyDurability()
  local cur, max = 0, 0
  for slot = 1, 19 do
    local c, m = GetInventoryItemDurability(slot)
    if c and m then
      cur, max = cur + c, max + m
    end
  end
  return max > 0 and math.floor(cur / max * 100 + 0.5) or nil
end

-- Whether you hold a weapon in inventory slot (16 main hand, 17 off hand).
local function HoldsWeapon(slot)
  local id = GetInventoryItemID("player", slot)
  return id ~= nil and select(6, C_Item.GetItemInfoInstant(id)) == Enum.ItemClass.Weapon
end

-- Seconds left on your weapon enhancements: main hand, off hand (0 for none,
-- -1 when that hand holds no weapon); nil when the game keeps them secret.
local function MyWeapons()
  local hasMain, mainMs, _, _, hasOff, offMs = GetWeaponEnchantInfo()
  if issecretvalue(mainMs) or issecretvalue(offMs) then return end
  local main = not HoldsWeapon(16) and -1 or hasMain and math.floor(mainMs / 1000) or 0
  local off = not HoldsWeapon(17) and -1 or hasOff and math.floor(offMs / 1000) or 0
  return main, off
end

-- Sends your durability, weapon enhancements, FAA version and spec to the
-- group (DU).
local function SendMine()
  local channel = ns.GroupChannel()
  if not channel then return end
  local main, off = MyWeapons()
  ns.Send("DU", (ns.MyDurability() or "") .. "," .. (main or "") .. "," .. (off or "") .. "," .. ns.version
    .. "," .. (ns.ReadSpec() or ""), channel)
end

-- Saves the weapon enhancements of the player with name key key, given as
-- seconds left on main and off hand (as MyWeapons gives them).
local function SaveWeapons(key, main, off)
  if not main or not off then return end
  local now = GetTime()
  local function Ends(sec) return sec >= 0 and (sec > 0 and now + sec or 0) or false end
  weapons[key] = { Ends(main), Ends(off) }
end

-- For w (an entry of weapons: per hand, the GetTime() its enhancement ends, 0
-- for none, false for no weapon): how many hands hold a weapon, how many of
-- those are enhanced, and the Weapon cell's stand-in aura (the column icon,
-- and when the soonest enhancement ends) or nil when none is.
local function WeaponState(w, icon)
  local now, need, done, ends = GetTime(), 0, 0, nil
  for _, t in ipairs(w) do
    if t then
      need = need + 1
      if t > now then
        done = done + 1
        if not ends or t < ends then ends = t end
      end
    end
  end
  return need, done, ends and { icon = icon, expirationTime = ends }
end

-- Time left on aura as short text ("45s", "4m") when under 5 minutes.
local function Left(aura)
  if issecretvalue(aura.expirationTime) or not aura.expirationTime or aura.expirationTime == 0 then return "" end
  local left = aura.expirationTime - GetTime()
  if left >= 300 or left <= 0 then return "" end
  return left < 60 and math.floor(left) .. "s" or math.floor(left / 60) .. "m"
end

-- Which consumable kind ("flask" or "elixir") a buff is, or nil.
local function Kind(name)
  if FLASKS[name] or name:find("Flask") then return "flask" end
  if ELIXIRS[name] or name:find("Elixir") then return "elixir" end
end

-- unit's buffs: the aura filling each column (by column index), whether they
-- could all be read (in range and none secret), their flasks and elixirs
-- (lists of auras, by kind), and every aura by its spell ID.
-- Each index is checked before it is read: the game raises an error when an
-- addon reads an aura that is secret (in combat), so a secret one stops the
-- read and leaves the rest unknown.
local function ReadBuffs(unit)
  local byName, byID, kinds = {}, {}, { flask = {}, elixir = {} }
  local known = UnitIsConnected(unit) and UnitIsVisible(unit)
  if known then
    for index = 1, 40 do
      if C_Secrets.ShouldUnitAuraIndexBeSecret(unit, index, "HELPFUL") then
        known = false
        break
      end
      local aura = C_UnitAuras.GetAuraDataByIndex(unit, index, "HELPFUL")
      if not aura then break end
      byName[aura.name], byID[aura.spellId] = aura, aura
      local kind = Kind(aura.name)
      if kind then table.insert(kinds[kind], aura) end
    end
  end
  local found = {}
  for i, col in ipairs(columns) do
    if col.kind then
      found[i] = kinds[col.kind] and kinds[col.kind][1]
    else
      for _, name in ipairs(col.names) do found[i] = found[i] or byName[name] end
    end
  end
  return found, known, kinds, byID
end

-- How many of the consumables in list (one kind of a custom set, see
-- ns.CustomSet) are among byID (ReadBuffs' auras by spell ID), how many are
-- needed, and the first one's aura.
local function CheckSet(kind, list, byID)
  local have, first = 0, nil
  for _, c in ipairs(list) do
    local aura = byID[c[2]]
    if aura then have, first = have + 1, first or aura end
  end
  if kind == "flask" then return math.min(have, 1), 1, first end
  return have, #list, first
end

-- Shows aura in grid cell b (unit for its tooltip); with no aura, a dim red x
-- when known missing, or blank.
-- list: every flask or elixir they have, for the Flask and Elixirs cells.
local function Fill(b, unit, aura, known, list)
  b.unit, b.auraID, b.list, b.set = unit, aura and aura.auraInstanceID, list, nil
  b.icon:SetTexture(aura and aura.icon)
  b.time:SetText(aura and Left(aura) or "")
  b.more:SetText(list and #list > 1 and "+" .. (#list - 1) or "")
  b.x:SetShown(not aura and known)
end

-- Reads PallyPower's assignments. Sets want on every entry of list (the group's
-- members, as Draw lists them): [column index] = the first name of the paladin
-- who should give it ("A/B" when several are) for each blessing they should
-- have. What a paladin is assigned for one player replaces what they are
-- assigned for that player's class. Only paladins in the group count:
-- PallyPower keeps old assignments of guild paladins. Blessings with no column
-- (Salvation, and Sacrifice, a short one) are nothing to wait for.
-- Returns the columns assigned to anyone, or nil when PallyPower isn't loaded,
-- is turned off in its options, or has nothing assigned to these paladins.
local function ReadAssignments(list)
  if not (PallyPower and PallyPower.opt and PallyPower.opt.enabled) then return end
  local used, configured = {}, false
  for _, e in ipairs(list) do e.want = {} end
  for _, pally in ipairs(list) do
    if pally.class == "PALADIN" then
      local byClass = PallyPower_Assignments[pally.name] or {}
      local byPlayer = PallyPower_NormalAssignments[pally.name] or {}
      -- Assigned to a class no one here plays still means PallyPower is in use.
      for _, blessing in pairs(byClass) do configured = configured or blessing > 0 end
      local first = pally.name:match("^%S+")
      for _, e in ipairs(list) do
        local class = PallyPower.ClassToID[e.class]
        local c = ppColumn[byPlayer[class] and byPlayer[class][e.name] or byClass[class]]
        if c then
          e.want[c] = e.want[c] and e.want[c] .. "/" .. first or first
          used[c], configured = true, true
        end
      end
    end
  end
  return configured and used or nil
end

local function Draw()
  local compact = db.buffCompact
  for _, r in ipairs(expandedOnly) do r:SetShown(not compact) end
  for _, r in ipairs(compactOnly) do r:SetShown(compact) end
  toggle:SetChecked(compact)

  local list, units = {}, ns.GroupUnits()
  for _, unit in ipairs(units) do
    local name = ns.FullName(unit)
    if name then
      local class = select(2, UnitClass(unit))
      list[#list + 1] = { unit = unit, name = name, class = class, set = ns.CustomSet(class, (ns.SpecOf(name))) }
    end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  durability[ns.Key(ns.me)] = ns.MyDurability()
  SaveWeapons(ns.Key(ns.me), MyWeapons())

  -- Consumables only count while required, class buffs when someone of that
  -- class is in the group; the headers of the others are greyed out.
  local givers = {} -- [class] = how many are in the group
  for _, e in ipairs(list) do
    if e.class then givers[e.class] = (givers[e.class] or 0) + 1 end
  end
  assigned = ReadAssignments(list)
  local function Possible(c, col)
    if col.need then return db[col.need] end
    if col.pp and assigned then return assigned[c] == true end
    return not col.group.class or givers[col.group.class] ~= nil and not col.assignedOnly
  end
  local inSet = {} -- [kind] = someone's custom set has some
  for _, e in ipairs(list) do
    for kind in pairs(ns.CONSUMABLES) do inSet[kind] = inSet[kind] or e.set and e.set[kind][1] ~= nil end
  end
  for c, col in ipairs(columns) do
    local on = Possible(c, col) or inSet[col.kind]
    headIcons[c]:SetDesaturated(not on)
    headIcons[c]:SetAlpha(on and 1 or 0.35)
  end

  -- For the ring: whether anyone misses a buff, and whether anyone can't be
  -- checked (the game keeps some names secret in combat, which leaves them out
  -- of list).
  local lacking, unsure = false, #list < #units
  for i, row in ipairs(rows) do
    local e = list[i]
    row:SetShown(e ~= nil)
    if e then
      local color = e.class and C_ClassColor.GetClassColor(e.class)
      row.name:SetText(color and color:WrapTextInColorCode(e.name) or e.name)
      row.status:SetTexture(STATUS[GetReadyCheckStatus(e.unit) or ""])
      local inRange = UnitIsConnected(e.unit) and UnitIsVisible(e.unit)
      local found, known, kinds, byID = ReadBuffs(e.unit)
      -- Weapon enhancements come from the member's FAA, not their buffs.
      local w = weapons[ns.Key(e.name)]
      row.note:SetText(inRange and "" or "out of range")

      -- Whether a flask or enough elixirs is one check instead of two.
      local either = db.buffEither and db.buffFlask and db.buffElixir and not e.set
      local passes = either and (kinds.flask[1] ~= nil or #kinds.elixir >= db.buffElixirs)
      -- Whether this member should have column c's buff.
      local function Counts(c, col)
        if col.pp and assigned then return e.want[c] ~= nil end
        if e.set and e.set[col.kind] then return e.set[col.kind][1] ~= nil end
        return Possible(c, col) and not col.skip[e.class]
      end

      -- Without assignments, the blessings this member can get: one per paladin
      -- in the group, at most one per blessing that does them good; and how many
      -- they have.
      local blessings, blessed = {}, {}
      for c, col in ipairs(columns) do
        local g = col.group
        if g.perGiver and not assigned and Counts(c, col) then
          blessings[g] = (blessings[g] or 0) + 1
          if found[c] then blessed[g] = (blessed[g] or 0) + 1 end
        end
      end
      for g, n in pairs(blessings) do blessings[g] = math.min(n, givers[g.class]) end

      -- Expanded: one cell per column.
      row.grid:SetShown(not compact and inRange)
      -- Buffs this member shouldn't have show only when they have them, never as
      -- missing. So do blessings past as many as the paladins can give.
      for c, col in ipairs(columns) do
        local g = col.group
        local enough = g.perGiver and not assigned and (blessed[g] or 0) >= (blessings[g] or 0)
        if passes and (col.kind == "flask" or col.kind == "elixir") then enough = true end
        local counts = Counts(c, col) and not enough
        if col.kind == "weapon" then
          local need, done, aura = 0, 0, nil
          if w then need, done, aura = WeaponState(w, col.icon) end
          Fill(row.cells[c], e.unit, aura, counts and need > 0)
          row.cells[c].weapon = need > 0 and w or nil
          if counts and done > 0 and done < need then
            row.cells[c].more:SetText("|cffff4040" .. done .. "/" .. need .. "|r")
          end
        elseif counts and e.set and e.set[col.kind] then
          local have, need, aura = CheckSet(col.kind, e.set[col.kind], byID)
          local cell = row.cells[c]
          Fill(cell, e.unit, aura, known, kinds[col.kind])
          cell.set, cell.byID = known and e.set, byID
          if have < need then
            cell.more:SetText(have > 0 and "|cffff4040" .. have .. "/" .. need .. "|r" or "")
          end
        else
          Fill(row.cells[c], e.unit, found[c], counts and known, col.kind and kinds[col.kind])
          -- Once someone has a buff, its header shows the real icon.
          if counts and found[c] and not col.kind then headIcons[c]:SetTexture(found[c].icon) end
        end
      end

      -- Compact: bar of the buffs that count for this member's class, and the
      -- missing ones in words.
      local had, count, missing = 0, 0, {}
      for c, col in ipairs(columns) do
        local has, label, counts = found[c], col.label, true
        if col.kind == "weapon" then
          -- Without FAA (no answer) or a weapon, Weapon isn't counted.
          local need, done = 0, 0
          if w then need, done = WeaponState(w, col.icon) end
          counts, has = need > 0, need > 0 and done == need
          if done > 0 and not has then label = label .. (" (%d of %d)"):format(done, need) end
        elseif e.set and e.set[col.kind] then
          local have, need = CheckSet(col.kind, e.set[col.kind], byID)
          has = have >= need
          if col.kind == "elixir" then label = label .. (" (%d of %d)"):format(have, need) end
        elseif either and col.kind == "flask" then
          has, label = passes, ("Flask or Elixirs (%d of %d)"):format(#kinds.elixir, db.buffElixirs)
        elseif either and col.kind == "elixir" then
          counts = false -- checked with the flask
        end
        if counts and Counts(c, col) and (assigned or not col.group.perGiver) then
          count = count + 1
          if has then
            had = had + 1
          elseif known then
            if col.pp then label = label .. " (" .. e.want[c] .. ")" end
            missing[#missing + 1] = GroupColor(col.group):WrapTextInColorCode(label)
          end
        end
      end
      -- Without assignments, blessings count as many as the paladins can give.
      for g, n in pairs(blessings) do
        local got = math.min(blessed[g] or 0, n)
        count, had = count + n, had + got
        if got < n and known then
          missing[#missing + 1] = GroupColor(g):WrapTextInColorCode(("Blessings (%d of %d)"):format(got, n))
        end
      end
      if not known then
        unsure = true
      elseif missing[1] then
        lacking = true
      end
      row.summary:SetShown(compact and inRange)
      row.fill:SetShown(had > 0)
      row.fill:SetWidth(math.max(1, BAR_W * had / math.max(1, count)))
      row.count:SetText(had .. " / " .. count .. " buffs")
      if not inRange then
        row.missing:SetText("")
      elseif not known then
        row.missing:SetText("|cffaaaaaaSome buffs are hidden in combat.|r")
      elseif missing[1] then
        row.missing:SetText("|cffff6b6bMissing:|r " .. table.concat(missing, ", "))
      else
        row.missing:SetText("|cff6fd46fAll buffs|r")
      end

      local pct = durability[ns.Key(e.name)]
      if pct then
        row.repair:SetText(pct .. "%")
        row.repair:SetTextColor(pct < 50 and 1 or (100 - pct) / 50, pct >= 50 and 1 or pct / 50, 0.2)
      else
        row.repair:SetText("-")
        row.repair:SetTextColor(0.6, 0.6, 0.6)
      end
    end
  end
  body:SetHeight(math.max(1, math.min(#list, MAX_ROWS) * ROW_H))
  ring:SetShown(lacking or not unsure)
  ring:SetBackdropBorderColor(lacking and 1 or 0.1, lacking and 0.1 or 1, 0.1)
end

-- Redraws the window if it is showing, after a change to what it shows.
function ns.RefreshBuffCheck()
  if page:IsVisible() then Draw() end
end

local function Open()
  ns.ShowInspection("buffs")
  ns.InspectSpecs()
  Draw()
end

-- Opens the window by hand (/faa buffs, the Inspection tab, the marks bar).
function ns.OpenBuffCheck()
  Open()
  ns.Ask("DR")
end

-- The group leader pops the window up for raiders on this ready check.
ns.comm.BP = function(sender, payload)
  local unit = ns.UnitByName(sender)
  if payload ~= "1" or not unit or not UnitIsGroupLeader(unit) then return end
  if db.buffWindow and not ns.IsLead("player") then Open() end
end

-- A group member's durability, weapon enhancements, FAA version and spec:
-- "percent,main,off,version,spec" (percent empty when nothing they wear has
-- durability; main and off the seconds left on each hand's enhancement, 0 for
-- none, -1 for no weapon; no version from FAA older than 1.0.2; spec
-- their talent tree's number, empty when no points are spent, none from FAA
-- older than 2.5.0).
ns.comm.DU = function(sender, payload)
  if not ns.UnitByName(sender) then return end
  local pct, main, off, version, spec = strsplit(",", payload)
  ns.SawVersion(sender, version)
  ns.SawSpec(sender, tonumber(spec), true)
  local key = ns.Key(sender)
  durability[key] = tonumber(pct)
  SaveWeapons(key, tonumber(main), tonumber(off))
  ns.RefreshBuffCheck()
end

-- A group member asked for everyone's durability and weapons.
ns.OnAsk("DR", SendMine)

-- New grid cell on parent at x px from its left, with a tooltip for its buff
-- (or, for col Flask or Elixirs, a list of every one they have, after their
-- custom set if one is checked).
local function Cell(parent, x, col)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(ICON, ICON)
  b:SetPoint("LEFT", x + (COL - ICON) / 2, 0)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.time = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.time:SetPoint("BOTTOM", 0, 1)
  b.more = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.more:SetPoint("TOPRIGHT", 1, -1)
  b.x = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  b.x:SetPoint("CENTER", 0, 1)
  b.x:SetText("x")
  b.x:SetTextColor(0.8, 0.15, 0.15, 0.75)
  b:SetScript("OnEnter", function(self)
    if not self.auraID and not self.weapon and not self.set then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.weapon then
      GameTooltip:SetText("Weapon enhancements", 1, 1, 1)
      for i, hand in ipairs({ "Main hand", "Off hand" }) do
        local t = self.weapon[i]
        local left = t and t - GetTime() or 0
        GameTooltip:AddLine(hand .. ": " .. (not t and "|cffaaaaaano weapon|r"
          or left > 0 and SecondsToTime(left) or "|cffff4040none|r"))
      end
    elseif self.list then
      GameTooltip:SetText(col.label, 1, 1, 1)
      if self.set then
        GameTooltip:AddLine("Custom set: " .. self.set.label, 0.6, 0.6, 0.6)
        GameTooltip:AddLine(col.kind == "flask" and "Any one of:" or "All of:")
        for _, c in ipairs(self.set[col.kind]) do
          local on = self.byID[c[2]] ~= nil
          GameTooltip:AddLine(ns.ConsumableText(c, 14), on and 0.44 or 1, on and 0.83 or 0.42, on and 0.44 or 0.42)
        end
        if self.list[1] then GameTooltip:AddLine("Has:") end
      end
      for _, aura in ipairs(self.list) do
        local left = Left(aura)
        GameTooltip:AddLine("|T" .. aura.icon .. ":14|t " .. aura.name .. (left ~= "" and "  (" .. left .. ")" or ""))
      end
    else
      GameTooltip:SetUnitBuffByAuraInstanceID(self.unit, self.auraID, "HELPFUL")
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
  return b
end

function ns.BuildBuffCheck()
  page = ns.InspectionPage("buffs", "Buff Inspection", ROW_W + 54, 560, ns.OpenBuffCheck)
  -- The red or green ring just inside the window's border, under its X.
  ring = CreateFrame("Frame", nil, page, "BackdropTemplate")
  ring:SetPoint("TOPLEFT", 11, -11)
  ring:SetPoint("BOTTOMRIGHT", -11, 11)
  ring:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 3 })
  local close = page:GetParent().close
  close:SetFrameLevel(ring:GetFrameLevel() + 1)
  -- "Compact view" checkbox at the top right: ticked shows the compact view.
  local toggleLabel = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  toggleLabel:SetPoint("TOPRIGHT", -34, -18)
  toggleLabel:SetText("Compact view")
  toggle = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
  toggle:SetSize(24, 24)
  toggle:SetPoint("RIGHT", toggleLabel, "LEFT", -2, 0)
  toggle:SetScript("OnClick", function(self)
    db.buffCompact = self:GetChecked()
    Draw()
  end)

  -- Header heights, px from the window's top: class icons, their underline,
  -- the column icons, the text labels, the rows.
  local LEFT, ICON_Y, LINE_Y, HEAD_Y, FLAT_Y, TOP = 18, -44, -62, -68, -76, -104
  -- Text label on the window, x px from the rows' left edge, at y.
  local function Label(text, x, y, w, color, template)
    local fs = page:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", LEFT + x, y)
    if w then
      fs:SetWidth(w)
      fs:SetJustifyH("CENTER")
      fs:SetWordWrap(false)
    end
    fs:SetText(text)
    if color then fs:SetTextColor(color:GetRGB()) end
    return fs
  end
  Label("Name", NAME_X, FLAT_Y)
  Label("Ready", READY_X - 6, FLAT_Y)
  -- Repair header; hover it for where the numbers come from.
  local repairHead = Label("Repair", GRID_X + GRID_W + 12, FLAT_Y)
  local repairTip = CreateFrame("Frame", nil, page)
  repairTip:SetAllPoints(repairHead)
  repairTip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Durability", 1, 1, 1)
    GameTooltip:AddLine("Only shown for players with FAA: the game doesn't let addons read anyone else's. "
      .. "\"-\" means no answer from that player's FAA.", nil, nil, nil, true)
    GameTooltip:Show()
  end)
  repairTip:SetScript("OnLeave", GameTooltip_Hide)

  -- Expanded header: class icon (or "Consumables") over each group with a
  -- colored underline, the column icons under it.
  for _, g in ipairs(GROUPS) do
    local color = GroupColor(g)
    local x = GRID_X + g.x
    local top
    if g.icon then
      top = page:CreateTexture(nil, "ARTWORK")
      top:SetSize(16, 16)
      top:SetPoint("TOPLEFT", LEFT + x + (g.w - 16) / 2, ICON_Y)
      top:SetTexture(EMOJI .. g.icon)
    else
      top = Label("Consumables", x, ICON_Y - 2, g.w, color, "GameFontHighlightSmall")
    end
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", LEFT + x, LINE_Y)
    line:SetSize(g.w, 2)
    line:SetColorTexture(color.r, color.g, color.b, 0.55)
    expandedOnly[#expandedOnly + 1] = top
    expandedOnly[#expandedOnly + 1] = line
  end
  -- Column icons; hover one for the buff it checks and who it doesn't count for.
  for c, col in ipairs(columns) do
    local b = CreateFrame("Button", nil, page)
    b:SetSize(ICON, ICON)
    b:SetPoint("TOPLEFT", LEFT + GRID_X + col.x + (COL - ICON) / 2, HEAD_Y)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(col.icon)
    headIcons[c] = icon
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      if col.kind == "weapon" then
        GameTooltip:SetText("Weapon enhancement", 1, 1, 1)
        GameTooltip:AddLine("Sharpening stones, weight stones and oils. Only shown for players with FAA.",
          nil, nil, nil, true)
      elseif col.kind then
        GameTooltip:SetText(col.label, 1, 1, 1)
        GameTooltip:AddLine("Hover a player's cell to list theirs.", nil, nil, nil, true)
      else
        GameTooltip:SetText(col.names[1], GroupColor(col.group):GetRGB())
        for i = 2, #col.names do GameTooltip:AddLine("or " .. col.names[i]) end
      end
      if db.buffCustom and ns.CONSUMABLES[col.kind] then
        GameTooltip:AddLine("Checked against your custom sets (Inspection tab in /faa), for players one covers.",
          0.6, 0.6, 0.6, true)
      end
      if col.need and not db[col.need] then
        GameTooltip:AddLine("Not required (Inspection tab in /faa).", 0.6, 0.6, 0.6, true)
      end
      local skipped = {}
      if col.pp and assigned then
        GameTooltip:AddLine("Counted for players assigned it in PallyPower.", 0.6, 0.6, 0.6, true)
      else
        for class in pairs(col.skip) do skipped[#skipped + 1] = LOCALIZED_CLASS_NAMES_MALE[class] end
      end
      if skipped[1] then
        table.sort(skipped)
        GameTooltip:AddLine("Not counted for " .. table.concat(skipped, ", ") .. ".", 0.6, 0.6, 0.6, true)
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    expandedOnly[#expandedOnly + 1] = b
  end
  -- Compact header.
  compactOnly[#compactOnly + 1] = Label("Buffs", GRID_X, FLAT_Y)
  compactOnly[#compactOnly + 1] = Label("Missing", GRID_X + BAR_W + 16, FLAT_Y)

  local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", LEFT, TOP)
  scroll:SetPoint("BOTTOMRIGHT", -36, 48)
  -- Refresh: reads everyone's buffs again and asks FAA users for their
  -- durability, weapons and spec.
  local refresh = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  refresh:SetSize(90, 22)
  refresh:SetPoint("BOTTOMRIGHT", -20, 18)
  refresh:SetText("Refresh")
  refresh:SetScript("OnClick", function()
    ns.InspectSpecs(true)
    Draw()
    ns.Ask("DR")
  end)
  body = CreateFrame("Frame", nil, scroll)
  body:SetSize(ROW_W, 1)
  scroll:SetScrollChild(body)

  -- Expanded: a faint band of the class color behind each group's columns.
  for _, g in ipairs(GROUPS) do
    local color = GroupColor(g)
    local band = body:CreateTexture(nil, "BACKGROUND")
    band:SetPoint("TOPLEFT", GRID_X + g.x, 0)
    band:SetPoint("BOTTOMLEFT", GRID_X + g.x, 0)
    band:SetWidth(g.w)
    band:SetColorTexture(color.r, color.g, color.b, 0.06)
    expandedOnly[#expandedOnly + 1] = band
  end

  for i = 1, MAX_ROWS do
    local row = CreateFrame("Frame", nil, body)
    row:SetSize(ROW_W, ROW_H)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    local rule = row:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT")
    rule:SetPoint("TOPRIGHT")
    rule:SetHeight(1)
    rule:SetColorTexture(1, 1, 1, 0.05)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", NAME_X, 0)
    row.name:SetWidth(READY_X - NAME_X - 6)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.status = row:CreateTexture(nil, "ARTWORK")
    row.status:SetSize(16, 16)
    row.status:SetPoint("LEFT", READY_X, 0)
    row.note = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.note:SetPoint("LEFT", GRID_X, 0)

    row.grid = CreateFrame("Frame", nil, row)
    row.grid:SetAllPoints()
    row.cells = {}
    for c, col in ipairs(columns) do row.cells[c] = Cell(row.grid, GRID_X + col.x, col) end

    row.summary = CreateFrame("Frame", nil, row)
    row.summary:SetAllPoints()
    local track = row.summary:CreateTexture(nil, "ARTWORK")
    track:SetPoint("LEFT", GRID_X, 4)
    track:SetSize(BAR_W, 7)
    track:SetColorTexture(0.17, 0.17, 0.17, 1)
    row.fill = row.summary:CreateTexture(nil, "ARTWORK", nil, 1)
    row.fill:SetPoint("LEFT", track)
    row.fill:SetHeight(7)
    row.fill:SetColorTexture(0.36, 0.78, 0.36, 1)
    row.count = row.summary:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.count:SetPoint("TOPLEFT", track, "BOTTOMLEFT", 0, -1)
    row.missing = row.summary:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.missing:SetPoint("LEFT", GRID_X + BAR_W + 16, 0)
    row.missing:SetPoint("RIGHT", row, "LEFT", GRID_X + GRID_W + 4, 0)
    row.missing:SetHeight(ROW_H - 2) -- long lists wrap inside the row
    row.missing:SetJustifyH("LEFT")

    row.repair = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.repair:SetPoint("LEFT", GRID_X + GRID_W + 12, 0)
    rows[i] = row
  end

  local function DrawSoon()
    if not page:IsVisible() or drawSoon then return end
    drawSoon = true
    C_Timer.After(0.3, function()
      drawSoon = nil
      Draw()
    end)
  end
  ns.On("READY_CHECK", function()
    checks = checks + 1
    SendMine()
    if UnitIsGroupLeader("player") and db.buffOpen then ns.Send("BP", "1", ns.GroupChannel()) end
    if db.buffWindow and ns.IsLead("player") then Open() end
  end)
  ns.On("READY_CHECK_CONFIRM", DrawSoon)
  ns.On("READY_CHECK_FINISHED", function()
    if db.buffClose == 0 then return end
    local check = checks
    C_Timer.After(db.buffClose, function()
      if check == checks and page:IsVisible() then ns.FadeInspection() end
    end)
  end)
  ns.On("UNIT_AURA", DrawSoon, true)
  page:HookScript("OnShow", function() ns.Listen("UNIT_AURA", true) end)
  page:HookScript("OnHide", function() ns.Listen("UNIT_AURA", false) end)
  ns.On("GROUP_ROSTER_UPDATE", function()
    if not IsInGroup() then
      wipe(durability)
      wipe(weapons)
    end
    DrawSoon()
  end)
end
