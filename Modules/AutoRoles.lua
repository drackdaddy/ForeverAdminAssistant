local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Raid assistants and main tanks
-- While you lead a raid, FAA makes raid assistant everyone in the guild ranks
-- you picked (members of your own guild) or on your assistant list. It only
-- adds: it never takes assistant away.
-- Main tanks: setting one is protected (only the game's secure buttons may
-- do it, from a click), so FAA can't do it alone. With "Prompt to Set Main
-- Tanks" on, a window opens when you lead a raid that has no main tank yet
-- (once per raid): every raid member (tanks by role first), each with a Set
-- button, a secure button with the game's "maintank" action for that player;
-- main tanks already set say so. It stays up to date while open. The Auto Set
-- tab's button and /faa tanks open it at any time. Secure buttons can't change
-- in combat, so it closes when combat starts and comes back after it.
-- It checks a second after the raid roster changes, and waits for combat to
-- end.
-- Events: GROUP_ROSTER_UPDATE, PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED
-- SavedVariables: asstOn, asstRanks (guild rank numbers, 1 = Guild Master),
--   asstList, tankOn
--------------------------------------------------------------------------------
local ROW_H, ROWS_SHOWN = 26, 12
local waiting, queued, picker, list
local rows = {}
local offered -- the window already opened by itself in this raid
local reopen -- it was open when combat started

-- Whether unit (full name name) should be an assistant.
local function WantsAssist(unit, name)
  if ns.Listed(db.asstList, name) then return true end
  local guild, _, rankIndex = GetGuildInfo(unit)
  return guild ~= nil and guild == GetGuildInfo("player") and db.asstRanks[rankIndex + 1] == true
end

-- Fills the main tank window with the raid (out of combat only).
local function DrawPicker()
  local members = {}
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.FullName(unit)
    if name then
      members[#members + 1] = { unit = unit, name = name, tank = UnitGroupRolesAssigned(unit) == "TANK",
        class = select(2, UnitClass(unit)), set = GetPartyAssignment("MAINTANK", unit) }
    end
  end
  table.sort(members, function(a, b)
    if a.tank ~= b.tank then return a.tank end
    return a.name < b.name
  end)
  for i, m in ipairs(members) do
    local row = rows[i]
    if not row then
      row = CreateFrame("Frame", nil, list)
      row:SetSize(250, ROW_H)
      row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
      row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      row.name:SetPoint("LEFT")
      row.done = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      row.done:SetPoint("RIGHT", -4, 0)
      row.done:SetText("Main tank")
      row.set = CreateFrame("Button", nil, row, "SecureActionButtonTemplate, UIPanelButtonTemplate")
      row.set:SetSize(60, 22)
      row.set:SetPoint("RIGHT")
      row.set:SetText("Set")
      row.set:RegisterForClicks("AnyUp", "AnyDown")
      row.set:SetAttribute("type", "maintank")
      row.set:SetAttribute("action", "set")
      rows[i] = row
    end
    local color = m.class and C_ClassColor.GetClassColor(m.class)
    local role = m.tank and "|T" .. "Interface\\AddOns\\FAA\\Assets\\Emoji\\tank:14|t " or ""
    row.name:SetText(role .. (color and color:WrapTextInColorCode(m.name) or m.name))
    -- One click makes this player (by unit, set out of combat) main tank.
    row.set:SetAttribute("unit", m.unit)
    row.set:SetShown(not m.set)
    row.done:SetShown(m.set)
    row:Show()
  end
  for i = #members + 1, #rows do rows[i]:Hide() end
  list:SetHeight(math.max(1, #members * ROW_H))
end

-- Opens the main tank window (leading a raid, out of combat).
function ns.OpenMainTanks()
  if not (IsInRaid() and ns.IsLead("player")) then
    ns.Print("You need to lead a raid, or be an assistant, to set main tanks.")
    return
  elseif InCombatLockdown() then
    ns.Print("Main tanks can't be set in combat.")
    return
  end
  if not picker then
    picker = ns.Window("FAAMainTankPicker", 310, 92 + ROWS_SHOWN * ROW_H, "Set Main Tanks")
    local text = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", 20, -40)
    text:SetPoint("RIGHT", -20, 0)
    text:SetJustifyH("LEFT")
    text:SetText("Click Set next to each main tank (one per click, the game's rule).")
    local scroll = CreateFrame("ScrollFrame", nil, picker, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, -60)
    scroll:SetPoint("BOTTOMRIGHT", -36, 20)
    list = CreateFrame("Frame", nil, scroll)
    list:SetSize(250, 1)
    scroll:SetScrollChild(list)
  end
  DrawPicker()
  picker:Show()
end

-- Whether anyone in the raid is main tank.
local function HasMainTank()
  for _, unit in ipairs(ns.GroupUnits()) do
    if GetPartyAssignment("MAINTANK", unit) then return true end
  end
  return false
end

-- Gives assistant to whoever should have it and doesn't; opens the main
-- tank window (once per raid) while no one is main tank, and keeps it up to
-- date while open.
function ns.ApplyAutoRoles()
  queued = nil
  if not IsInRaid() then offered = nil end
  if not (IsInRaid() and UnitIsGroupLeader("player")) then
    -- The window holds secure buttons, so the game only lets it hide out of
    -- combat. In combat it's already closed; just don't bring it back.
    reopen = nil
    if picker and picker:IsShown() and not InCombatLockdown() then picker:Hide() end
    return
  end
  if InCombatLockdown() then
    waiting = true
    return
  end
  waiting = nil
  if db.asstOn then
    for _, unit in ipairs(ns.GroupUnits()) do
      local name = ns.FullName(unit)
      if name and not UnitIsGroupLeader(unit) and not UnitIsGroupAssistant(unit) and WantsAssist(unit, name) then
        PromoteToAssistant(unit)
      end
    end
  end
  if picker and picker:IsShown() then
    DrawPicker()
  elseif db.tankOn and not offered and not HasMainTank() then
    offered = true
    ns.OpenMainTanks()
  end
end

function ns.BuildAutoRoles()
  ns.On("GROUP_ROSTER_UPDATE", function()
    -- Many roster updates come at once (and each change made here sends
    -- another); one check a second later covers them.
    if queued then return end
    queued = true
    C_Timer.After(1, ns.ApplyAutoRoles)
  end)
  ns.On("PLAYER_REGEN_DISABLED", function()
    -- Last moment before combat locks the secure buttons: close the window,
    -- and bring it back once combat ends.
    reopen = picker and picker:IsShown()
    if reopen then picker:Hide() end
  end)
  ns.On("PLAYER_REGEN_ENABLED", function()
    if waiting then ns.ApplyAutoRoles() end
    if reopen then
      reopen = nil
      ns.OpenMainTanks()
    end
  end)
end
