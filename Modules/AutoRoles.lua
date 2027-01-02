local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Raid assistants and main tanks
-- While you lead a raid, FAA makes raid assistant everyone in the guild ranks
-- you picked (members of your own guild) or on your assistant list. It only
-- adds: it never takes assistant away. "Set raid assistants now" on the Auto
-- Set tab does the same at any time, and says in chat what came of it.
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
  -- By GUID, from the guild roster: GetGuildInfo only knows players nearby.
  local guid = UnitGUID(unit)
  return guid ~= nil and not issecretvalue(guid) and IsGuildMember(guid)
    and db.asstRanks[C_GuildInfo.GetGuildRankOrder(guid)] == true
end

-- Full names of the raid members who should be an assistant and aren't.
local function MissingAssists()
  local names = {}
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.FullName(unit)
    if name and not ns.IsLead(unit) and WantsAssist(unit, name) then names[#names + 1] = name end
  end
  return names
end

-- Makes them raid assistants and returns their names.
local function PromoteAssists()
  local names = MissingAssists()
  for _, name in ipairs(names) do C_PartyInfo.PromoteToAssistant(name, true) end -- true: this exact name
  return names
end

-- Sets the raid assistants now, for the Auto Set tab's button.
function ns.SetAssistants()
  if not (IsInRaid() and UnitIsGroupLeader("player")) then
    ns.Print("You need to lead a raid to set raid assistants.")
  elseif not next(db.asstRanks) and not db.asstList[1] then
    ns.Print("Pick guild ranks or add names first.")
  else
    local names = PromoteAssists()
    if not names[1] then
      ns.Print("No one to add: everyone here in your picked ranks or on your list is already a raid assistant.")
      return
    end
    -- The game gives no answer, so look again once the roster has changed.
    C_Timer.After(2, function()
      local set, failed = {}, {}
      for _, name in ipairs(names) do
        local unit = ns.UnitByName(name)
        local list = unit and ns.IsLead(unit) and set or failed
        list[#list + 1] = name
      end
      if set[1] then ns.Print("Raid assistants set: " .. table.concat(set, ", ") .. ".") end
      if failed[1] then ns.Print("The game didn't make these raid assistant: " .. table.concat(failed, ", ") .. ".") end
    end)
  end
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
      row.set = ns.Button(row, "SecureActionButtonTemplate")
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
    local scroll = ns.Scroll(picker)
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
  if db.asstOn then PromoteAssists() end
  if picker and picker:IsShown() then
    DrawPicker()
  elseif db.tankOn and not offered and not HasMainTank() then
    offered = true
    ns.OpenMainTanks()
  end
end

function ns.BuildAutoRoles()
  if IsInGuild() then C_GuildInfo.GuildRoster() end -- asks for the roster the ranks are read from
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
