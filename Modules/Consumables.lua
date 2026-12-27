local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Custom consumables
-- Your own flasks and elixirs to check for, by raid, class and spec, instead
-- of any flask and any elixir. Buff Inspection uses them while "Use custom
-- sets" is on (see BuffCheck.lua); the Inspection options tab opens the window
-- that edits them (see Options.lua).
-- A set lists consumables a player needs, all of them: at most one flask, and
-- elixirs that stack. Two elixirs that raise the same stat don't (only the
-- higher counts), so ns.Blocker keeps them out of one set. A shared 2% crit is
-- allowed: only the second crit is lost, not the elixir's stat. A set is for
-- one raid or all of them, and one spec or the whole class. The closest one
-- that exists is used: this raid and spec, this raid and class, all raids and
-- spec, all raids and class. With none, the required consumables on the
-- options tab apply, as with custom sets off.
-- Consumables are recognized by the spell ID of their buff, not its name: in
-- the client, Flask of Natural Swiftness gives a buff named "Flask of Natural
-- Accuracy".
-- Specs: Forever's spec functions only know the class, so a player's spec is
-- the talent tree they have the most points in. FAA users send theirs (with
-- DU, see BuffCheck.lua); everyone else's is read by inspecting them (see
-- Inspect.lua). While it isn't known, only sets for their whole class apply.
-- Sharing: all your sets go to one player (anyone can send them), or to the
-- group when you lead it or are a raid assistant. Whoever gets them is asked
-- first: accepting replaces all of their sets and turns custom sets on.
-- Events: GROUP_ROSTER_UPDATE (addon message CS, see Core.lua)
-- SavedVariables: buffCustom, buffSets ([raid][class][spec][buff's spell ID] =
--   true; raid is an instance ID or 0 for all, spec a tree's number or 0 for
--   all)
--------------------------------------------------------------------------------
-- The consumables to pick from: item ID (false for none), the spell ID of its
-- buff, name and, for elixirs, the stats it raises (crit left out).
ns.CONSUMABLES = {
  flask = {
    { 13510, 17626, "Flask of the Titans" }, { 13512, 17628, "Flask of Supreme Power" },
    { 13511, 17627, "Flask of Distilled Wisdom" }, { 13513, 17629, "Flask of Chromatic Resistance" },
    { 274273, 1293740, "Flask of Natural Accuracy" }, { 274274, 1293741, "Flask of Natural Aggression" },
    { 274275, 1293742, "Flask of Natural Precision" }, { 274276, 1293743, "Flask of Natural Swiftness" },
  },
  elixir = {
    -- Strength, agility and attack power
    { 250351, 1250986, "Elixir of the Grizzly", "str" },
    { 9206, 11405, "Elixir of Greater Strength", "str" },
    { 13453, 17537, "Elixir of Brute Force", "sta str" },
    { 250350, 1250985, "Elixir of Ferocity", "agi str" },
    { 13452, 17538, "Elixir of the Mongoose", "agi" },
    { 9187, 11334, "Elixir of Greater Agility", "agi" },
    { 250328, 1250918, "Elixir of Cunning", "agi int" },
    { 246948, 17038, "Distilled or Winterfall Firewater", "power" }, -- both give the same buff
    -- Health and armor
    { 250329, 1250920, "Elixir of the Phalanx", "armor health" },
    { 250335, 1250931, "Elixir of Greater Fortitude", "health" },
    { 250334, 1250928, "Elixir of Fortitude", "health" },
    { 13445, 11348, "Elixir of Greater Defense", "armor" },
    { 20004, 24361, "Major Troll's Blood Elixir", "regen" },
    -- Spell damage and healing
    { 13454, 17539, "Greater Arcane Elixir", "spell" },
    { 9155, 11390, "Arcane Elixir", "spell" },
    { 6373, 7844, "Elixir of Fire Power", "fire" },
    { false, 26276, "Elixir of Greater Firepower", "fire" }, -- the buff exists, but 1.60.1 has no item that gives it
    { 17708, 21920, "Elixir of Frost Power", "frost" },
    { 21546, 1310077, "Elixir of Holy Power", "holy" },
    { 250343, 1250972, "Elixir of Nature Power", "nature" },
    { 9264, 11474, "Elixir of Shadow Power", "shadow" },
    { 250333, 1250926, "Greater Cleric's Elixir", "healing" },
    { 250332, 1250925, "Cleric's Elixir", "healing" },
    -- Intellect, spirit and mana
    { 250337, 1250940, "Elixir of the Owl", "int" },
    { 9179, 11396, "Elixir of Greater Intellect", "int" },
    { 250338, 1250941, "Elixir of Sages", "spi" },
    { 13447, 17535, "Elixir of the Sages", "int spi" },
    { 250348, 1250981, "Elixir of the Whale", "spi" },
    { 250347, 1250979, "Elixir of Greater Spirit", "spi" },
    { 250341, 1250948, "Greater Mageblood Elixir", "mp5" },
    { 20007, 24363, "Mageblood Elixir", "mp5" },
    { 250336, 1250932, "Elixir of Wicked Regeneration", "mp5 regen" },
  },
}
-- The raids sets can be for: instance ID (0 for all) and name.
ns.SET_RAIDS = { { 0, "All raids" }, { 3052, "Barrow Deeps" }, { 2981, "Hyjal Summit" }, { 249, "Onyxia's Lair" } }
-- Each class's talent trees, in the order of the talent window.
ns.SPECS = {
  WARRIOR = { "Arms", "Fury", "Protection" }, PALADIN = { "Holy", "Protection", "Retribution" },
  HUNTER = { "Beast Mastery", "Marksmanship", "Survival" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
  PRIEST = { "Discipline", "Holy", "Shadow" }, SHAMAN = { "Elemental", "Enhancement", "Restoration" },
  MAGE = { "Arcane", "Fire", "Frost" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
  DRUID = { "Balance", "Feral", "Restoration" },
}
local specs = {} -- [name key] = { their talent tree's number, whether their FAA sent it }
local cache = {} -- what ns.CustomSet made of each saved set: [set] = its result

-- The icon and name of consumable c (an entry of ns.CONSUMABLES) as text, the
-- icon size px high (its buff's when it has no item); a question mark when the
-- client doesn't know it.
function ns.ConsumableText(c, size)
  local icon = c[1] and C_Item.GetItemIconByID(c[1]) or C_Spell.GetSpellTexture(c[2]) or 134400
  return "|T" .. icon .. ":" .. size .. "|t " .. c[3]
end

-- The saved set for raid, class and spec, or nil.
function ns.SavedSet(raid, class, spec)
  local byClass = db.buffSets[raid]
  return byClass and byClass[class] and byClass[class][spec]
end

-- The consumable of saved (a set, see ns.SavedSet) that keeps c, one of kind,
-- out of it: another flask, or an elixir that raises the same stat. Nil when
-- c can be added.
function ns.Blocker(saved, kind, c)
  for _, other in ipairs(ns.CONSUMABLES[kind]) do
    if other ~= c and saved[other[2]] then
      if kind == "flask" then return other end
      for stat in c[4]:gmatch("%a+") do
        if (" " .. other[4] .. " "):find(" " .. stat .. " ", 1, true) then return other end
      end
    end
  end
end

-- Adds the consumable whose buff is spellID to the set for raid, class and
-- spec in sets (laid out as db.buffSets), or removes it. Sets and tables left
-- empty are dropped, so an empty set never hides a broader one.
local function Put(sets, raid, class, spec, spellID, on)
  sets[raid] = sets[raid] or {}
  sets[raid][class] = sets[raid][class] or {}
  sets[raid][class][spec] = sets[raid][class][spec] or {}
  sets[raid][class][spec][spellID] = on or nil
  if not next(sets[raid][class][spec]) then sets[raid][class][spec] = nil end
  if not next(sets[raid][class]) then sets[raid][class] = nil end
  if not next(sets[raid]) then sets[raid] = nil end
end

-- Adds a consumable to one of your sets, or removes it (see Put).
function ns.SetConsumable(raid, class, spec, spellID, on)
  Put(db.buffSets, raid, class, spec, spellID, on)
  wipe(cache)
end

-- Empties your set for raid, class and spec.
function ns.ClearSet(raid, class, spec)
  for spellID in pairs(ns.SavedSet(raid, class, spec) or {}) do
    ns.SetConsumable(raid, class, spec, spellID, false)
  end
end

-- Replaces all your sets with sets (an empty table clears them).
function ns.ReplaceSets(sets)
  db.buffSets = sets
  wipe(cache)
end

-- How many sets are in sets (yours when nil).
function ns.CountSets(sets)
  local n = 0
  for _, byClass in pairs(sets or db.buffSets) do
    for _, bySpec in pairs(byClass) do
      for _ in pairs(bySpec) do n = n + 1 end
    end
  end
  return n
end

-- The set to check a player of class and spec (nil when not known) against
-- where you are now: { flask = list, elixir = list } of ns.CONSUMABLES
-- entries, and label, who and where it is for. Nil with custom sets off, or
-- when no set covers them.
function ns.CustomSet(class, spec)
  if not db.buffCustom or not class then return end
  local here = select(8, GetInstanceInfo())
  for _, raid in ipairs({ here, 0 }) do
    for _, s in ipairs({ spec or 0, 0 }) do
      local saved = ns.SavedSet(raid, class, s)
      if saved then
        if not cache[saved] then
          local set = { flask = {}, elixir = {} }
          for kind, list in pairs(ns.CONSUMABLES) do
            for _, c in ipairs(list) do
              if saved[c[2]] then table.insert(set[kind], c) end
            end
          end
          local where
          for _, r in ipairs(ns.SET_RAIDS) do
            if r[1] == raid then where = r[2] end
          end
          set.label = (s == 0 and "All specs" or ns.SPECS[class][s]) .. " " .. LOCALIZED_CLASS_NAMES_MALE[class]
            .. ", " .. where
          cache[saved] = set
        end
        return cache[saved]
      end
    end
  end
end

-- The number of the talent tree with the most points: yours, or with
-- inspected, that of the player whose INSPECT_READY just came. Nil with no
-- points spent.
function ns.ReadSpec(inspected)
  local config
  if inspected then
    config = C_Traits.HasValidInspectData() and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
  else
    config = C_ClassTalents.GetActiveConfigID()
  end
  local info = config and C_Traits.GetConfigInfo(config)
  if not info or not info.treeIDs[1] then return end
  -- The talent window's trees are groups of one trait tree.
  local trees = C_Traits.GetGroupDisplayInfoByTreeID(info.treeIDs[1])
  table.sort(trees, function(a, b) return a.orderIndex < b.orderIndex end)
  local ids, number = {}, {}
  for i, tree in ipairs(trees) do ids[i], number[tree.groupID] = tree.groupID, i end
  local spec, most = nil, 0
  for _, group in ipairs(C_Traits.GetGroupCurrencyInfo(config, ids)) do
    local points = group.currencyInfos[1]
    if points and points.spent > most then spec, most = number[group.traitNodeGroupID], points.spent end
  end
  return spec
end

-- Saves the spec of the player called name (nil: not known, keeps the last
-- one). sent: their FAA sent it.
function ns.SawSpec(name, spec, sent)
  if name and spec then specs[ns.Key(name)] = { spec, sent } end
end

-- The spec of the player called name, and whether their FAA sent it.
function ns.SpecOf(name)
  local s = specs[ns.Key(name)]
  if s then return s[1], s[2] end
end

-- Sends your sets to target (a full name, "First Last"), or to the group when
-- target is nil: "raid:class:spec:spell ID,spell ID;" for each set.
function ns.SendSets(target)
  local channel = ns.GroupChannel()
  if ns.CountSets() == 0 then
    ns.Print("You have no custom sets to share yet.")
    return
  elseif not target and not (channel and ns.IsLead("player")) then
    ns.Print("Only the group leader or a raid assistant can share custom sets with the raid.")
    return
  end
  local parts = {}
  for raid, byClass in pairs(db.buffSets) do
    for class, bySpec in pairs(byClass) do
      for spec, saved in pairs(bySpec) do
        local ids = {}
        for spellID in pairs(saved) do ids[#ids + 1] = spellID end
        parts[#parts + 1] = raid .. ":" .. class .. ":" .. spec .. ":" .. table.concat(ids, ",") .. ";"
      end
    end
  end
  ns.Send("CS", table.concat(parts), target and "WHISPER" or channel, target)
  ns.Print(("Sending your custom sets to %s. They need FAA 2.5.0 or newer, and are asked before using them.")
    :format(target or "the raid"))
end

-- The sets in payload (from ns.SendSets), leaving out anything this FAA doesn't
-- know or that can't be in one set.
local function ReadSets(payload)
  local sets, raids = {}, {}
  for _, r in ipairs(ns.SET_RAIDS) do raids[r[1]] = true end
  for raid, class, spec, ids in payload:gmatch("(%d+):(%u+):(%d):([%d,]+);") do
    raid, spec = tonumber(raid), tonumber(spec)
    if raids[raid] and ns.SPECS[class] and spec <= #ns.SPECS[class] then
      local wanted, saved = {}, {}
      for id in ids:gmatch("%d+") do wanted[tonumber(id)] = true end
      for kind, list in pairs(ns.CONSUMABLES) do
        for _, c in ipairs(list) do
          if wanted[c[2]] and not ns.Blocker(saved, kind, c) then
            saved[c[2]] = true
            Put(sets, raid, class, spec, c[2], true)
          end
        end
      end
    end
  end
  return sets
end

-- Someone shared their sets: to you alone, or to the group as its leader or an
-- assistant.
ns.comm.CS = function(sender, payload, channel)
  local unit = ns.UnitByName(sender)
  if channel ~= "WHISPER" and not (unit and ns.IsLead(unit)) then return end
  local sets = ReadSets(payload)
  local n, mine = ns.CountSets(sets), ns.CountSets()
  if n == 0 then return end
  ns.Confirm(("%s shared custom flask and elixir sets with you (%d). Use them for Buff Inspection?%s"):format(sender, n,
    mine > 0 and (" This replaces your own sets (%d)."):format(mine) or ""), ACCEPT, DECLINE, function()
    ns.ReplaceSets(sets)
    db.buffCustom = true
    ns.RefreshSets()
  end)
end

ns.On("GROUP_ROSTER_UPDATE", function()
  if not IsInGroup() then wipe(specs) end
end)
