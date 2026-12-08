local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Master loot
-- When your party becomes a raid and you lead it, "Auto Enable Master Loot"
-- sets loot to Master Looter with you as master looter. With "Auto Set Master
-- Looter" on as well, it goes instead to the first name on your priority list
-- who is in the raid and online (then the second, and so on). List entries
-- are full names ("First Last"); an entry with only a first name matches the
-- first raider (alphabetically) with that first name. If no one on the list
-- is there, a small window asks you to pick the master looter from the raid.
-- "Set master looter now" on the Auto Set tab (or /faa ml) does the same at
-- any time. Each time, a raid warning tells the raid who the master looter is
-- (held back while the game locks chat in a boss encounter).
-- Events: GROUP_ROSTER_UPDATE
-- SavedVariables: mlConvert, mlAuto, mlList
--------------------------------------------------------------------------------
local MASTER_LOOT = 2 -- Enum.LootMethod.Masterlooter
local wasRaid, picker

-- Online raid members' full names, sorted.
local function RaidNames()
  local names = {}
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = UnitIsConnected(unit) and ns.FullName(unit)
    if name then names[#names + 1] = name end
  end
  table.sort(names)
  return names
end

local function SetMasterLooter(name)
  C_PartyInfo.SetLootMethod(MASTER_LOOT, name)
  ns.Print("Master looter set to " .. name .. ".")
  if not C_ChatInfo.InChatMessagingLockdown() then
    C_ChatInfo.SendChatMessage("Master Looter: " .. name, "RAID_WARNING")
  end
end

-- Window to pick the master looter from the raid's online members.
local function ShowPicker()
  if not picker then
    picker = ns.Window("FAAMasterLootPicker", 320, 150, "Master Looter")
    local text = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 20, -42)
    text:SetPoint("RIGHT", -20, 0)
    text:SetJustifyH("LEFT")
    text:SetText("No one on your master looter list is in the raid. Pick one:")
    local choice
    local dd = CreateFrame("DropdownButton", nil, picker, "WowStyle1DropdownTemplate")
    dd:SetWidth(170)
    dd:SetPoint("BOTTOMLEFT", 20, 22)
    dd:SetupMenu(function(_, root)
      for _, name in ipairs(RaidNames()) do
        root:CreateRadio(name, function() return choice == name end, function() choice = name end)
      end
    end)
    local set = CreateFrame("Button", nil, picker, "UIPanelButtonTemplate")
    set:SetSize(90, 22)
    set:SetPoint("LEFT", dd, "RIGHT", 12, 0)
    set:SetText("Set")
    set:SetScript("OnClick", function()
      if choice and UnitIsGroupLeader("player") then SetMasterLooter(choice) end
      picker:Hide()
    end)
    picker:SetScript("OnShow", function()
      choice = ns.me
      dd:GenerateMenu()
    end)
  end
  picker:Show()
end

-- Gives master loot to the first listed name in the raid, or asks.
function ns.AssignMasterLooter()
  if not (IsInRaid() and UnitIsGroupLeader("player")) then
    ns.Print("You need to lead a raid to set the master looter.")
    return
  end
  local names = RaidNames()
  for _, want in ipairs(db.mlList) do
    for _, name in ipairs(names) do
      if ns.NameMatches(want, name) then
        SetMasterLooter(name)
        return
      end
    end
  end
  ShowPicker()
end

function ns.BuildMasterLoot()
  wasRaid = IsInRaid()
  ns.On("GROUP_ROSTER_UPDATE", function()
    local raid = IsInRaid()
    if raid and not wasRaid and db.mlConvert and UnitIsGroupLeader("player") then
      -- The new raid's roster settles first.
      C_Timer.After(1, db.mlAuto and ns.AssignMasterLooter or function() SetMasterLooter(ns.me) end)
    end
    wasRaid = raid
  end)
end
