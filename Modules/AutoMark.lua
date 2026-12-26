local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Auto Mark
-- Adapted from "Auto Marker by Felix" (MIT, Copyright (c) 2026 Felix
-- Helleckes); its marker bar is left out, FAA's marks bar covers that.
-- Marking is protected in this client: only the game's secure "raidtarget"
-- button action may set a mark, one per click. So marking is a secure
-- button, driven by a restricted snippet so it also works in combat:
--   Modifier + left click (Alt by default, amModifier): marks the mob under
--     the mouse with the next mark of your order (Skull, Cross, Square,
--     Moon, Triangle, Diamond, Circle, Star; turn off the ones you don't use).
--   Fixed marks: a mob listed in the Fixed marks window (saved as lines
--     "Mob Name = skull") gets that mark every time. They are looked up out
--     of combat (mouseover), so set marks before the pull.
--   The order starts over when combat ends and after 15 seconds without
--     marking, if chosen.
-- Mobs that already carry a mark are skipped (checked out of combat only; in
-- combat the game keeps marks secret).
-- Events: PLAYER_REGEN_ENABLED, UPDATE_MOUSEOVER_UNIT, RAID_TARGET_UPDATE
-- SavedVariables: amMarks, amModifier, amEnemies, amResetCombat, amResetIdle,
--   amRules
--------------------------------------------------------------------------------
-- The mark order: Skull first, Star last (raid target numbers).
ns.MARK_ORDER = { 8, 7, 6, 5, 4, 3, 2, 1 }
-- Raid target names by number, as written in fixed-mark lines.
ns.MARK_NAMES = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" }

-- Modifier + left click: pick the mob under the mouse, then its fixed mark or
-- the next mark of the order. Only the click binding's "FAAClick" button
-- marks, so a key the player bound to this button in older versions does
-- nothing.
local MARK_PRE = [=[
  if down or button ~= "FAAClick" then return false end
  local unit = SecureCmdOptionParse(self:GetAttribute("faa-cond") or "")
  if not unit or unit == "" then return false end
  self:SetAttribute("unit", unit)
  self:SetAttribute("*unit*", unit)
  local fixed = self:GetAttribute("faa-rule-" .. unit)
  if fixed then
    self:SetAttribute("marker", fixed)
    self:SetAttribute("*marker*", fixed)
    return
  end
  if self:GetAttribute("faa-marked-" .. unit) then return false end
  local n = self:GetAttribute("faa-n") or 0
  if n < 1 then return false end
  local i = self:GetAttribute("faa-i") or 1
  if i > n or i < 1 then i = 1 end
  local m = self:GetAttribute("faa-seq" .. i)
  self:SetAttribute("marker", m)
  self:SetAttribute("*marker*", m)
  self:SetAttribute("faa-i", i + 1)
]=]

-- Combat starting or ending: forget what was looked up, and restart the
-- order (if chosen) when it ends.
local COMBAT_STATE = [=[
  local mark = self:GetFrameRef("mark")
  mark:SetAttribute("faa-rule-mouseover", nil)
  mark:SetAttribute("faa-marked-mouseover", nil)
  if tostring(newstate) ~= "1" and self:GetAttribute("faa-resetend") then
    mark:SetAttribute("faa-i", 1)
  end
]=]

local header, markBtn, lastMark

-- Sets a secure attribute and its "*name*" form, so any mouse button or
-- modifier (and the "FAAClick" button name) finds it.
local function SetBoth(b, name, value)
  b:SetAttribute(name, value)
  b:SetAttribute("*" .. name .. "*", value)
end

-- The fixed marks in amRules, in order: a list of { mob name, raid target
-- number }. Also used by the Fixed marks window (Options.lua).
function ns.FixedMarks()
  local list, byName = {}, {}
  for i, name in ipairs(ns.MARK_NAMES) do byName[name] = i end
  for line in db.amRules:gmatch("[^\r\n]+") do
    local mob, mark = line:match("^%s*(.-)%s*=%s*(%a+)%s*$")
    local m = mob and mob ~= "" and byName[mark:lower()]
    if m then list[#list + 1] = { mob, m } end
  end
  return list
end

local ruleText, ruleByName -- amRules as last parsed, and its marks by lower-case mob name

-- The fixed mark for mob name (any letter case), or nil. Parses amRules
-- again only when it changed, as this runs on every mouseover.
local function RuleFor(name)
  if ruleText ~= db.amRules then
    ruleText, ruleByName = db.amRules, {}
    for _, f in ipairs(ns.FixedMarks()) do ruleByName[f[1]:lower()] = f[2] end
  end
  return ruleByName[name:lower()]
end

-- Tells the mark button about the mob under the mouse (out of combat): its
-- fixed mark, and whether it already carries a mark. Names and marks are
-- secret in combat, so nothing is looked up then.
local function LookUp()
  if not markBtn or InCombatLockdown() then return end
  local rule, marked
  if UnitExists("mouseover") and not UnitIsPlayer("mouseover") then
    local name = UnitName("mouseover")
    if name and not issecretvalue(name) then rule = RuleFor(name) end
    local i = GetRaidTargetIndex("mouseover")
    marked = i ~= nil and not issecretvalue(i) or nil
  end
  markBtn:SetAttribute("faa-rule-mouseover", rule)
  markBtn:SetAttribute("faa-marked-mouseover", marked)
end

-- Pushes the settings into the secure button and the click binding; out of
-- combat only (waits for it to end).
function ns.ApplyAutoMark()
  if not header then return end
  if InCombatLockdown() then
    ns.autoMarkWaiting = true
    return
  end
  ns.autoMarkWaiting = nil
  markBtn:SetAttribute("faa-cond", ("[@mouseover,%s,nodead] mouseover"):format(db.amEnemies and "harm" or "exists"))
  local n = 0
  for _, m in ipairs(ns.MARK_ORDER) do
    if db.amMarks[m] then
      n = n + 1
      markBtn:SetAttribute("faa-seq" .. n, m)
    end
  end
  markBtn:SetAttribute("faa-n", n)
  if (markBtn:GetAttribute("faa-i") or 1) > n then markBtn:SetAttribute("faa-i", 1) end
  header:SetAttribute("faa-resetend", db.amResetCombat)
  ClearOverrideBindings(header)
  if db.amModifier ~= "OFF" then
    SetOverrideBindingClick(header, false, db.amModifier .. "-BUTTON1", "FAAAutoMark", "FAAClick")
  end
  LookUp()
end

function ns.BuildAutoMark()
  header = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
  -- Named: the click binding finds the button by name.
  markBtn = CreateFrame("Button", "FAAAutoMark", UIParent, "SecureActionButtonTemplate")
  markBtn:RegisterForClicks("AnyUp")
  markBtn:SetAttribute("useOnKeyDown", false)
  markBtn:SetAttribute("checkselfcast", false) -- Alt is the self-cast key: never switch to "player"
  markBtn:SetAttribute("checkfocuscast", false)
  SetBoth(markBtn, "type", "raidtarget")
  SetBoth(markBtn, "action", "set")
  SecureHandlerWrapScript(markBtn, "OnClick", header, MARK_PRE)

  SecureHandlerSetFrameRef(header, "mark", markBtn)
  header:SetAttribute("_onstate-combat", COMBAT_STATE)
  RegisterStateDriver(header, "combat", "[combat] 1; 0")

  -- After each mark: in a raid only leaders and assistants may mark (say so
  -- now and then), and the order restarts after 15 quiet seconds if chosen.
  local lastWarn = 0
  markBtn:HookScript("PostClick", function()
    local now = GetTime()
    lastMark = now
    if IsInRaid() and not ns.IsLead("player") and now - lastWarn > 10 then
      lastWarn = now
      ns.Print("In a raid you need to be leader or assistant to set marks.")
    end
    if db.amResetIdle then
      C_Timer.After(15, function()
        if lastMark == now and not InCombatLockdown() then markBtn:SetAttribute("faa-i", 1) end
      end)
    end
  end)

  ns.On("PLAYER_REGEN_ENABLED", function()
    if ns.autoMarkWaiting then ns.ApplyAutoMark() else LookUp() end
  end)
  ns.On("UPDATE_MOUSEOVER_UNIT", LookUp)
  ns.On("RAID_TARGET_UPDATE", LookUp)
  ns.ApplyAutoMark()
end
