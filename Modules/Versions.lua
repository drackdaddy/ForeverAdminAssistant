local _, ns = ...

--------------------------------------------------------------------------------
-- Version Check
-- The scrolling list on the options window's Version Check page: everyone in
-- the group with the FAA version they run and how it compares with yours.
-- Out-of-date players come first, then those without FAA, then the rest.
-- Showing the list asks the group's FAA users for their version. It uses
-- Buff Inspection's request (DR, see BuffCheck.lua), because every FAA
-- version answers that one, so old versions show up too. Versions also come
-- in with other FAA messages (see ns.SawVersion in Core.lua); the list
-- redraws as they do.
-- Events: GROUP_ROSTER_UPDATE
-- SavedVariables: none
--------------------------------------------------------------------------------
local ROW_H = 20
local GREEN, ORANGE, GREY = { 0.44, 0.83, 0.44 }, { 1, 0.6, 0 }, { 0.6, 0.6, 0.6 }
local box, list, summary, drawSoon

-- Compares versions a and b ("1.0.2"): below 0 when a is older, 0 when they
-- are the same, above 0 when a is newer.
local function Compare(a, b)
  local x, y = { strsplit(".", a) }, { strsplit(".", b) }
  for i = 1, math.max(#x, #y) do
    local d = (tonumber(x[i]) or 0) - (tonumber(y[i]) or 0)
    if d ~= 0 then return d end
  end
  return 0
end

-- The list entry for unit named name: { name (class-colored), version, status,
-- color, order (its place in the list), sort (its name) }.
local function Entry(unit, name)
  local class = select(2, UnitClass(unit))
  local color = class and C_ClassColor.GetClassColor(class)
  local e = { name = color and color:WrapTextInColorCode(name) or name, sort = name }
  local v = ns.versions[ns.Key(name)]
  local diff = v and (v == "old" and -1 or Compare(v, ns.version))
  e.version = v == "old" and "< 1.0.2" or v or "-"
  if not v then
    e.status, e.color, e.order = UnitIsConnected(unit) and "No FAA seen" or "Offline", GREY, 2
  elseif diff < 0 then
    e.status, e.color, e.order = "Out of date", ORANGE, 1
  else
    e.status, e.color, e.order = diff > 0 and "Newer than yours" or "Same as yours", GREEN, 3
  end
  return e
end

local function Draw()
  local entries, have, old = {}, 0, 0
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.FullName(unit)
    if name then
      local e = Entry(unit, name)
      entries[#entries + 1] = e
      if e.order ~= 2 then have = have + 1 end
      if e.order == 1 then old = old + 1 end
    end
  end
  table.sort(entries, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.sort < b.sort
  end)
  summary:SetText(("%d of %d have FAA, %d out of date."):format(have, #entries, old))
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

-- Fills a row from its entry; makes its texts the first time.
local function InitRow(row, e)
  if not row.name then
    local function Cell(x, w)
      local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      fs:SetPoint("LEFT", x, 0)
      fs:SetWidth(w)
      fs:SetJustifyH("LEFT")
      fs:SetWordWrap(false)
      return fs
    end
    row.name, row.version, row.status = Cell(6, 220), Cell(236, 80), Cell(326, 200)
  end
  row.name:SetText(e.name)
  row.version:SetText(e.version)
  row.version:SetTextColor(unpack(e.color))
  row.status:SetText(e.status)
  row.status:SetTextColor(unpack(e.color))
end

-- Makes the list on parent, in a frame with backdrop, and returns the frame
-- for the options window to place. text: the font string that gets the counts.
function ns.BuildVersions(parent, backdrop, text)
  summary = text
  box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  box:SetBackdrop(backdrop)
  box:SetBackdropColor(0, 0, 0, 0.5)
  box:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
  list = ns.List(box, ROW_H, "Frame", InitRow)
  list:SetPoint("TOPLEFT", 8, -8)
  list:SetPoint("BOTTOMRIGHT", -24, 8)
  box:SetScript("OnShow", function()
    Draw()
    ns.Ask("DR")
  end)
  ns.On("GROUP_ROSTER_UPDATE", ns.DrawVersions)
  return box
end
