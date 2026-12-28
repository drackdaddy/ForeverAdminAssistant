local _, ns = ...

--------------------------------------------------------------------------------
-- Version Check
-- The scrolling list on the options window's Version Check page: everyone in
-- the group with the versions they run of FAA, DBM Core and DBM's Forever and
-- Vanilla raids, compared with yours, and of PallyPower. Out-of-date players
-- come first, then those missing one, then the rest.
-- FAA: showing the list asks the group's FAA users for their version. It uses
-- Buff Inspection's request (DR, see BuffCheck.lua), because every FAA
-- version answers that one, so old versions show up too. Versions also come
-- in with other FAA messages (see ns.SawVersion in Core.lua).
-- DBM: every DBM tells the group its versions when someone joins, and yours
-- keeps them; FAA reads them from it (DBM:GetRaidRoster) and sends nothing.
-- So players without FAA show too, but you need DBM yourself. DBM shares one
-- number for its Forever and Vanilla raids, which come in one download.
-- PallyPower: it doesn't tell anyone its version, so FAA sends yours along in
-- its answer to DR (DU), and players without FAA 2.6.0 or newer show "-".
-- Paladins are compared with the newest one in the group, not with yours,
-- since you may not have it. Other classes don't need it, so theirs shows
-- but never counts as out of date or missing.
-- The list redraws as versions come in.
-- Events: GROUP_ROSTER_UPDATE, and DBM's own DBM_RosterUpdated
-- SavedVariables: none
--------------------------------------------------------------------------------
local ROW_H = 20
local GREEN, ORANGE, GREY = { 0.44, 0.83, 0.44 }, { 1, 0.6, 0 }, { 0.6, 0.6, 0.6 }
local box, list, summary, drawSoon

-- Compares versions a and b by the numbers in them ("1.0.2", "v5.0.11"):
-- below 0 when a is older, 0 when they are the same, above 0 when a is newer.
local function Compare(a, b)
  local nextA, nextB = a:gmatch("%d+"), b:gmatch("%d+")
  local x, y = nextA(), nextB()
  while x or y do
    local d = (tonumber(x) or 0) - (tonumber(y) or 0)
    if d ~= 0 then return d end
    x, y = x and nextA(), y and nextB()
  end
  return 0
end

local pally = {} -- [name key] = the PallyPower version they sent, "" for none

-- Your PallyPower version: "" when it isn't loaded, "dev" for a copy that
-- wasn't packaged for release, which has no number.
function ns.PallyVersion()
  local v = PallyPower and C_AddOns.GetAddOnMetadata("PallyPower", "Version") or ""
  return (v == "" or v:find("%d")) and v or "dev"
end

-- Records the PallyPower version sender reported (nil: FAA older than 2.6.0,
-- which doesn't send it).
function ns.SawPally(sender, version)
  local key = ns.Key(sender)
  if pally[key] == version then return end
  pally[key] = version
  ns.DrawVersions()
end

-- The newest PallyPower version in the group, nil when no one's is known.
local function NewestPally()
  local newest
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.FullName(unit)
    local v = name and pally[ns.Key(name)]
    if v and v:find("%d") and (not newest or Compare(v, newest) > 0) then newest = v end
  end
  return newest
end

-- The group's DBM entries, [name key] = DBM's table for that player: version
-- (Core's release date as a number), displayVersion (Core's version) and
-- classicSubVers (the raids' revision, or a text when they aren't installed).
-- Empty without DBM.
local function DBMRoster()
  local roster = {}
  if not DBM then return roster end
  for _, p in pairs(DBM:GetRaidRoster()) do
    if p.displayVersion and not issecretvalue(p.name) then roster[ns.Key(p.name)] = p end
  end
  roster[ns.Key(ns.me)] = { version = DBM.ReleaseRevision, displayVersion = DBM.DisplayVersion,
    classicSubVers = DBM.classicSubVersion }
  return roster
end

-- Whether you have DBM's Forever and Vanilla raids.
local function HaveRaids() return DBM and DBM.classicSubVersion > 0 end

-- The list entry for unit named name, with dbm, their entry in DBMRoster (nil
-- for none), and newest, the group's newest PallyPower (nil for none):
-- { name (class-colored), sort (its name), cells (FAA, DBM Core, DBM raids and
-- PallyPower, each { text, color }), status, color, order (its place in the
-- list) }.
local function Entry(unit, name, dbm, newest)
  local class = select(2, UnitClass(unit))
  local color = class and C_ClassColor.GetClassColor(class)
  local e = { name = color and color:WrapTextInColorCode(name) or name, sort = name, cells = {} }
  local missing, old, newer = {}, false, false
  -- Adds a cell: text (nil when they don't have it), diff (below 0 when older
  -- than yours, above 0 when newer, nil when you have none to compare with)
  -- or it doesn't matter) and what is missing without it.
  local function Cell(text, diff, what)
    if not text then
      if diff then missing[#missing + 1] = what end
    elseif diff and diff < 0 then
      old = true
    elseif diff and diff > 0 then
      newer = true
    end
    e.cells[#e.cells + 1] = { text or "-", text and (diff and diff < 0 and ORANGE or GREEN) or GREY }
  end

  local v = ns.versions[ns.Key(name)]
  Cell(v == "old" and "< 1.0.2" or v, v and v ~= "old" and Compare(v, ns.version) or -1, "FAA")
  Cell(dbm and dbm.displayVersion, DBM and (dbm and dbm.version or 0) - DBM.ReleaseRevision, "DBM")
  local raids = dbm and tonumber(dbm.classicSubVers) or 0
  -- Without DBM Core, only that is listed as missing.
  Cell(raids > 0 and "r" .. raids or nil, dbm and HaveRaids() and raids - DBM.classicSubVersion, "DBM raids")
  local pp = pally[ns.Key(name)]
  local has = pp ~= "" and pp or nil
  if class == "PALADIN" then
    -- Not compared: a dev copy, and a paladin whose FAA hasn't said.
    Cell(has, newest and pp and pp ~= "dev" and Compare(pp, newest), "PallyPower")
  else
    e.cells[#e.cells + 1] = { has or "-", GREY }
  end

  if old then
    e.status, e.color, e.order = "Out of date", ORANGE, 1
  elseif #missing > 0 then
    e.status = UnitIsConnected(unit) and "No " .. table.concat(missing, " or ") .. " seen" or "Offline"
    e.color, e.order = GREY, 2
  else
    e.status, e.color, e.order = newer and "Newer than yours" or "Up to date", GREEN, 3
  end
  return e
end

local function Draw()
  ns.SawPally(ns.me, ns.PallyVersion())
  local entries, count, roster, newest = {}, { 0, 0, 0 }, DBMRoster(), NewestPally()
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.FullName(unit)
    if name then
      local e = Entry(unit, name, roster[ns.Key(name)], newest)
      entries[#entries + 1] = e
      count[e.order] = count[e.order] + 1
    end
  end
  table.sort(entries, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.sort < b.sort
  end)
  local yours = "FAA " .. ns.version .. (DBM and ", DBM Core " .. DBM.DisplayVersion or "")
    .. (HaveRaids() and ", DBM Forever and Vanilla r" .. DBM.classicSubVersion or "")
  summary:SetText(("Yours: %s.%s%s\n%d up to date, %d out of date, %d missing something or offline."):format(yours,
    DBM and "" or " Install DBM to check the group's DBM.",
    newest and " Newest PallyPower here: " .. newest .. "." or "", count[3], count[1], count[2]))
  list:SetDataProvider(CreateDataProvider(entries), ScrollBoxConstants.RetainScrollPosition)
end

-- Redraws the list shortly, once for a burst of answers, if it is showing.
function ns.DrawVersions()
  if drawSoon or not (box and box:IsVisible()) then return end
  drawSoon = true
  C_Timer.After(0.3, function()
    drawSoon = nil
    if box:IsVisible() then Draw() end
  end)
end

-- The columns: title, where it starts and its width (px).
local COLUMNS = { { "Name", 6, 140 }, { "FAA", 150, 50 }, { "DBM Core", 204, 80 }, { "DBM Forever", 288, 84 },
  { "PallyPower", 376, 74 }, { "Status", 454, 160 } }

-- A new text for column c on parent.
local function ColumnText(parent, c, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font)
  fs:SetWidth(c[3])
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

-- Fills a row from its entry; makes its texts the first time.
local function InitRow(row, e)
  if not row.texts then
    row.texts = {}
    for i, c in ipairs(COLUMNS) do
      row.texts[i] = ColumnText(row, c, "GameFontHighlight")
      row.texts[i]:SetPoint("LEFT", c[2], 0)
    end
  end
  local function Put(i, text, color)
    row.texts[i]:SetText(text)
    row.texts[i]:SetTextColor(unpack(color))
  end
  row.texts[1]:SetText(e.name)
  for i, cell in ipairs(e.cells) do Put(i + 1, cell[1], cell[2]) end
  Put(#COLUMNS, e.status, e.color)
end

-- Makes the list on parent, in a frame with backdrop, and returns the frame
-- for the options window to place. text: the font string that gets the counts.
function ns.BuildVersions(parent, backdrop, text)
  summary = text
  box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  box:SetBackdrop(backdrop)
  box:SetBackdropColor(0, 0, 0, 0.5)
  box:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
  for _, c in ipairs(COLUMNS) do
    local title = ColumnText(box, c, "GameFontNormal")
    title:SetPoint("TOPLEFT", 8 + c[2], -10)
    title:SetText(c[1])
  end
  list = ns.List(box, ROW_H, "Frame", InitRow)
  list:SetPoint("TOPLEFT", 8, -28)
  list:SetPoint("BOTTOMRIGHT", -24, 8)
  box:SetScript("OnShow", function()
    Draw()
    ns.Ask("DR")
  end)
  ns.On("GROUP_ROSTER_UPDATE", ns.DrawVersions)
  if DBM then DBM:RegisterCallback("DBM_RosterUpdated", ns.DrawVersions) end
  return box
end
