local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Auto Mark
-- Adapted from "Auto Marker by Felix" (MIT, Copyright (c) 2026 Felix
-- Helleckes); its marker bar is left out, FAA's marks bar covers that.
-- Marking is protected in this client: only the game's secure "raidtarget"
-- button action may set a mark, one per key press or click. So everything
-- here is a secure button, driven by restricted snippets so it also works in
-- combat:
--   Mark key: each press marks the mob under the mouse (or your target) with
--     the next mark of your order (Skull, Cross, Square, Moon, Triangle,
--     Diamond, Circle, Star; untick the ones you don't use).
--   Marking mode key: while on, every left click on a mob marks it the same
--     way (a banner says so). It can end when combat starts.
--   Modifier + left click (Alt by default): marks a mob at any time.
--   Fixed marks: a mob listed in the Fixed marks window (saved as lines
--     "Mob Name = skull") gets that mark every time. They are looked up out
--     of combat (mouseover or target), so set marks before the pull.
--   Reset key: start the order over; also when combat ends and after 15
--     seconds without marking, if chosen. Clear key: removes the mark of the
--     mob under the mouse (or your target).
-- Mobs that already carry a mark are skipped by the Mark key (checked out of
-- combat only; in combat the game keeps marks secret).
-- The keys are set in the game's Key Bindings, under AddOns > FAA (see
-- Bindings.xml).
-- Events: PLAYER_REGEN_ENABLED, UPDATE_MOUSEOVER_UNIT, PLAYER_TARGET_CHANGED,
--   RAID_TARGET_UPDATE
-- SavedVariables: amMarks, amModifier, amEnemies, amTarget, amResetCombat,
--   amResetIdle, amModeOff, amRules
--------------------------------------------------------------------------------
-- The mark order: Skull first, Star last (raid target numbers).
ns.MARK_ORDER = { 8, 7, 6, 5, 4, 3, 2, 1 }
-- Raid target names by number, as written in fixed-mark lines.
ns.MARK_NAMES = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" }

-- Mark key and marking-mode clicks: pick the unit, then a fixed mark or the
-- next mark of the order.
local MARK_PRE = [=[
  if down then return end
  local unit = SecureCmdOptionParse(self:GetAttribute(button == "FAAClick" and "faa-clickcond" or "faa-cond") or "")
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

-- Clear key: pick the unit only.
local UNIT_PRE = [=[
  if down then return end
  local unit = SecureCmdOptionParse(self:GetAttribute("faa-cond") or "")
  if not unit or unit == "" then return false end
  self:SetAttribute("unit", unit)
  self:SetAttribute("*unit*", unit)
]=]

-- Marking mode key: left click marks while on.
local MODE_CLICK = [=[
  local on = not self:GetAttribute("faa-on")
  self:SetAttribute("faa-on", on)
  self:ClearBindings()
  if on then self:SetBindingClick(true, "BUTTON1", "FAAAutoMark", "FAAClick") end
]=]

local RESET_CLICK = [=[
  self:GetFrameRef("mark"):SetAttribute("faa-i", 1)
]=]

-- Combat starting or ending: forget what was looked up, end marking mode
-- (if chosen) when it starts, restart the order (if chosen) when it ends.
local COMBAT_STATE = [=[
  local mark = self:GetFrameRef("mark")
  mark:SetAttribute("faa-rule-mouseover", nil)
  mark:SetAttribute("faa-rule-target", nil)
  mark:SetAttribute("faa-marked-mouseover", nil)
  mark:SetAttribute("faa-marked-target", nil)
  if tostring(newstate) == "1" then
    local mode = self:GetFrameRef("mode")
    if self:GetAttribute("faa-modeoff") and mode:GetAttribute("faa-on") then
      mode:SetAttribute("faa-on", false)
      mode:ClearBindings()
    end
  elseif self:GetAttribute("faa-resetend") then
    mark:SetAttribute("faa-i", 1)
  end
]=]

local header, markBtn, modeBtn, clearBtn, banner, lastMark

-- Sets a secure attribute and its "*name*" form, so any mouse button or
-- modifier (and the "FAAClick" button name) finds it.
local function SetBoth(b, name, value)
  b:SetAttribute(name, value)
  b:SetAttribute("*" .. name .. "*", value)
end

-- New named secure button with the game's raidtarget action (name: for its
-- key binding).
local function MarkButton(name, action)
  local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyUp")
  b:SetAttribute("useOnKeyDown", false)
  b:SetAttribute("checkselfcast", false) -- Alt is the self-cast key: never switch to "player"
  b:SetAttribute("checkfocuscast", false)
  SetBoth(b, "type", "raidtarget")
  SetBoth(b, "action", action)
  return b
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

-- Fixed marks by name: [lower-case mob name] = raid target number.
local function Rules()
  local rules = {}
  for _, f in ipairs(ns.FixedMarks()) do rules[f[1]:lower()] = f[2] end
  return rules
end

-- The fixed mark for unit, if any (out of combat; names are secret in it).
local function RuleFor(unit, rules)
  if not UnitExists(unit) or UnitIsPlayer(unit) then return nil end
  local name = UnitName(unit)
  if not name or issecretvalue(name) then return nil end
  return rules[name:lower()]
end

-- Whether unit carries a mark (out of combat; nil when unknown).
local function Marked(unit)
  if not UnitExists(unit) then return nil end
  local i = GetRaidTargetIndex(unit)
  if i == nil or issecretvalue(i) then return nil end
  return true
end

-- Tells the Mark button about the mouseover and target (out of combat).
local function LookUp()
  if not markBtn or InCombatLockdown() then return end
  local rules = Rules()
  for _, unit in ipairs({ "mouseover", "target" }) do
    markBtn:SetAttribute("faa-marked-" .. unit, Marked(unit))
    markBtn:SetAttribute("faa-rule-" .. unit, RuleFor(unit, rules))
  end
end

-- Pushes the settings into the secure buttons; out of combat only (waits
-- for it to end).
function ns.ApplyAutoMark()
  if not header then return end
  if InCombatLockdown() then
    ns.autoMarkWaiting = true
    return
  end
  ns.autoMarkWaiting = nil
  local test = db.amEnemies and "harm" or "exists"
  local mouse = ("[@mouseover,%s,nodead] mouseover"):format(test)
  local cond = db.amTarget and mouse .. ("; [@target,%s,nodead] target"):format(test) or mouse
  markBtn:SetAttribute("faa-cond", cond)
  markBtn:SetAttribute("faa-clickcond", mouse)
  clearBtn:SetAttribute("faa-cond", "[@mouseover,exists] mouseover; [@target,exists] target")
  local n = 0
  for _, m in ipairs(ns.MARK_ORDER) do
    if db.amMarks[m] then
      n = n + 1
      markBtn:SetAttribute("faa-seq" .. n, m)
    end
  end
  markBtn:SetAttribute("faa-n", n)
  if (markBtn:GetAttribute("faa-i") or 1) > n then markBtn:SetAttribute("faa-i", 1) end
  header:SetAttribute("faa-modeoff", db.amModeOff)
  header:SetAttribute("faa-resetend", db.amResetCombat)
  ClearOverrideBindings(header)
  if db.amModifier ~= "OFF" then
    SetOverrideBindingClick(header, false, db.amModifier .. "-BUTTON1", "FAAAutoMark", "FAAClick")
  end
  LookUp()
end

-- Shows or hides the marking mode banner.
local function Banner(on)
  if not banner then
    banner = CreateFrame("Frame", nil, UIParent)
    banner:SetSize(420, 30)
    banner:SetPoint("TOP", 0, -120)
    banner:SetFrameStrata("HIGH")
    local bg = banner:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.55)
    local text = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    text:SetPoint("CENTER", 12, 0)
    text:SetText("MARKING MODE: left-click mobs to mark them")
    local icon = banner:CreateTexture(nil, "OVERLAY")
    icon:SetSize(22, 22)
    icon:SetPoint("RIGHT", text, "LEFT", -6, 0)
    icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
  end
  banner:SetShown(on)
end

function ns.BuildAutoMark()
  BINDING_HEADER_FAA = "FAA - Forever Admin Assistant"
  _G["BINDING_NAME_CLICK FAAAutoMark:LeftButton"] = "Mark the mob under the mouse"
  _G["BINDING_NAME_CLICK FAAAutoMarkMode:LeftButton"] = "Marking mode on or off"
  _G["BINDING_NAME_CLICK FAAAutoMarkReset:LeftButton"] = "Restart the mark order"
  _G["BINDING_NAME_CLICK FAAAutoMarkClear:LeftButton"] = "Remove the mark under the mouse"

  header = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
  markBtn = MarkButton("FAAAutoMark", "set")
  SecureHandlerWrapScript(markBtn, "OnClick", header, MARK_PRE)
  clearBtn = MarkButton("FAAAutoMarkClear", "clear")
  SecureHandlerWrapScript(clearBtn, "OnClick", header, UNIT_PRE)

  modeBtn = CreateFrame("Button", "FAAAutoMarkMode", UIParent, "SecureHandlerClickTemplate")
  modeBtn:RegisterForClicks("AnyUp")
  modeBtn:SetAttribute("_onclick", MODE_CLICK)
  modeBtn:HookScript("OnAttributeChanged", function(_, name, value)
    if name == "faa-on" then Banner(value) end
  end)

  local resetBtn = CreateFrame("Button", "FAAAutoMarkReset", UIParent, "SecureHandlerClickTemplate")
  resetBtn:RegisterForClicks("AnyUp")
  SecureHandlerSetFrameRef(resetBtn, "mark", markBtn)
  resetBtn:SetAttribute("_onclick", RESET_CLICK)

  SecureHandlerSetFrameRef(header, "mark", markBtn)
  SecureHandlerSetFrameRef(header, "mode", modeBtn)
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
  ns.On("PLAYER_TARGET_CHANGED", LookUp)
  ns.On("RAID_TARGET_UPDATE", LookUp)
  ns.ApplyAutoMark()
end
