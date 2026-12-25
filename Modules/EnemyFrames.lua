local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Enemy Frames
-- A window with a health bar, or a square like the raid frames', for each enemy
-- your group is fighting. It does
-- what Magic Targets by NeoTron (GPLv3) does; the code is FAA's own. Off by
-- default (efOn).
-- Which enemies: those with a nameplate on your screen (addons can't see
-- others) that are in combat, plus your target and focus. No players, pets,
-- trivial mobs or, with efElite, mobs that aren't elite. A bar goes away when
-- its mob dies or its nameplate does.
-- Focus on top (efFocusTop): your focus is first, on a line of its own above
-- the squares. It uses the "focus" unit, so it needs no nameplate, and any
-- living focus you can attack shows. Where the
-- game keeps secret which nameplate is your focus, it also stays in its usual
-- spot.
-- Colors: idle (not in combat, or nothing below can be told), cc (in combat
-- without a target; the game doesn't tell addons what holds a mob), tank (a
-- tank or a pet has it; everything while you are solo) and loose (anyone else
-- has it). Tanks are group members with the tank role or set as main tank.
-- Squares (efStyle) fill a grid, efPer in a row. Each has a cast bar under it and
-- up to MAX_DEBUFFS debuffs: the game sorts yours first, then those you can
-- apply, then the rest. The tooltip lists them all, for either style.
-- Secret values: in combat the game keeps names, health, marks, casts and debuffs
-- secret. FAA never reads or compares them; it hands them to the game's own
-- text, bar and icon widgets, which may show them. Debuffs are
-- drawn by the game's aura container for addons, which doesn't say how many
-- there are. Values that decide
-- something (threat, roles) are only used when they aren't secret.
-- Clicking: only the focus's square on top targets it, through a secure button
-- laid over it (see PlaceClick). The game refuses to target nameplate units for
-- addons, so nothing else can be clicked.
-- Window: a plain frame, so it can grow and hide in combat, and move unless the
-- focus can be clicked, as its button can't follow. It redraws four times a second in combat, else once a
-- second, and does nothing at all while off.
-- Events: PLAYER_TARGET_CHANGED, PLAYER_FOCUS_CHANGED, PLAYER_ROLES_ASSIGNED,
--   NAME_PLATE_UNIT_ADDED (these only while it runs), GROUP_ROSTER_UPDATE,
--   PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED
-- SavedVariables: efOn, efSolo, efElite, efTarget, efFocus, efFocusTop, efCC, efTip,
--   efTipClass, efLocked, efHideTitle, efUp, efMax, efStyle, efWidth, efHeight,
--   efSqWidth, efSqHeight, efPer, efGap,
--   efPad, efScale, efFont, efFontSize, efTexture, efColors, efLeft, efBarLeft,
--   efBarRight, efRight, efSqLeft, efSqRight, efLeftW, efRightW, efPos
--------------------------------------------------------------------------------
local EVENTS = { "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "PLAYER_ROLES_ASSIGNED", "NAME_PLATE_UNIT_ADDED" }
local GAP = 4 -- px between the parts of a bar's line
local CC_TIME_W = 26 -- room for the time left beside the crowd control icon
local MAX_DEBUFFS = 5 -- on a square; the tooltip has them all
local TEST_FOCUS = 2 -- the test enemy that is the focus
local ICON = 16 -- a debuff icon's size before scaling (px)
local NOT_ELITE = { normal = true, trivial = true, minus = true }
local STATUS = { idle = "Idle", cc = "Crowd controlled", tank = "Tanked", loose = "Untanked" }
local SMOOTH, AT_ONCE = Enum.StatusBarInterpolation.ExponentialEaseOut, Enum.StatusBarInterpolation.Immediate

-- The nameplate units; [unit] = the unit it targets.
local UNITS, TARGET = {}, { focus = "focustarget" }
for i = 1, 40 do
  UNITS[i] = "nameplate" .. i
  TARGET[UNITS[i]] = UNITS[i] .. "target"
end

local win, tip, ticker
local rows, shown = {}, 0 -- the bars or squares; how many show
local focusFirst = false -- the first one is your focus, on top
local labels = {} -- [a row's font string] = { format, tokens } (see Compile), those the style uses
local tanks = {} -- the group's tanks (units)
local click, clickLater -- the button over the focus's square; PlaceClick waits for combat to end
local test -- the test enemies while they show, else nil

--------------------------------------------------------------------------------
-- Labels
--------------------------------------------------------------------------------
-- What each label token shows: its value for unit (may be secret, or nil for
-- none), and its format when it isn't plain text.
local TOKENS = {
  name = function(unit) return (UnitName(unit)) end,
  level = function(unit)
    local level = UnitLevel(unit)
    return level > 0 and level or "??"
  end,
  health = function(unit) return UnitHealth(unit) end,
  maxhealth = function(unit) return UnitHealthMax(unit) end,
  percent = function(unit) return UnitHealthPercent(unit, false, CurveConstants.ScaleTo100) end,
  target = function(unit) return (UnitName(TARGET[unit])) end,
  type = function(unit) return (UnitCreatureType(unit)) end,
  threat = function(unit) return (select(3, UnitDetailedThreatSituation("player", unit))) end,
}
local FORMATS = { percent = "%.0f", threat = "%.0f" }
local EMPTY = { percent = 0, threat = 0 } -- shown for no value; "" for the others

-- Turns label text such as "[name] [%]%" into a format string and the tokens
-- that fill it, so secret values can go straight to SetFormattedText. Unknown
-- tokens are left out.
local function Compile(text)
  local tokens = {}
  text = text:gsub("%[%%%]", "[percent]"):gsub("%%", "%%%%"):gsub("%[(%a+)%]", function(token)
    token = token:lower()
    if not TOKENS[token] then return "" end
    tokens[#tokens + 1] = token
    return FORMATS[token] or "%s"
  end)
  return { text, tokens }
end

-- token's value for unit, or from sample (a test enemy) when given.
local function Value(token, unit, sample)
  local value
  if sample then value = sample[token] else value = TOKENS[token](unit) end
  if issecretvalue(value) or value ~= nil then return value end
  return EMPTY[token] or ""
end

local values = {} -- reused for every label
local function SetLabel(fs, label, unit, sample)
  local tokens = label[2]
  for i, token in ipairs(tokens) do values[i] = Value(token, unit, sample) end
  fs:SetFormattedText(label[1], unpack(values, 1, #tokens))
end

--------------------------------------------------------------------------------
-- Enemies
--------------------------------------------------------------------------------
-- Finds the group's tanks. A role the game keeps secret doesn't count.
local function ReadTanks()
  wipe(tanks)
  if not IsInGroup() then return end
  for _, unit in ipairs(ns.GroupUnits()) do
    local role, main = UnitGroupRolesAssigned(unit), GetPartyAssignment("MAINTANK", unit)
    if not issecretvalue(role) and role == "TANK" or not issecretvalue(main) and main then
      tanks[#tanks + 1] = unit
    end
  end
end

-- Whether unit is known to be who (your target or focus).
local function Is(unit, who)
  local same = UnitIsUnit(unit, who)
  return not issecretvalue(same) and same
end

-- Whether unit gets a bar.
local function Wanted(unit)
  if not (UnitExists(unit) and UnitCanAttack("player", unit)) or UnitIsDead(unit) then return false end
  if unit == "focus" then return true end -- the same test as PlaceClick's
  return not UnitPlayerControlled(unit) and not UnitIsTrivial(unit)
    and not (db.efElite and NOT_ELITE[UnitClassification(unit)])
    and (UnitAffectingCombat(unit) or Is(unit, "target") or Is(unit, "focus"))
end

-- unit's status: a key of STATUS and efColors.
local function Status(unit)
  if not UnitAffectingCombat(unit) then return "idle" end
  local victim = TARGET[unit]
  if not UnitExists(victim) then return "cc" end
  if not IsInGroup() or UnitPlayerControlled(victim) and not UnitIsPlayer(victim) then return "tank" end
  local known = false
  for _, tank in ipairs(tanks) do
    local threat = UnitThreatSituation(tank, unit)
    if not issecretvalue(threat) then
      known = true
      if threat and threat >= 2 then return "tank" end -- 2 and 3: it is on them
    end
  end
  return known and "loose" or "idle"
end

--------------------------------------------------------------------------------
-- Bars
--------------------------------------------------------------------------------
-- Shows pointer (an arrow or a border) when unit is who. The answer may be
-- secret, so it only sets how see-through the pointer is.
local function SetPointer(pointer, unit, who)
  local same = UnitIsUnit(unit, who)
  if issecretvalue(same) then pointer:SetAlphaFromBoolean(same) else pointer:SetAlpha(same and 1 or 0) end
end

-- Fills the tooltip for the row under the mouse.
local function DrawTip(row)
  local unit, sample = row.unit, row.sample
  tip:ClearLines()
  tip:AddLine(Value("name", unit, sample), 1, 0.82, 0)
  tip:AddDoubleLine("Level", Value("level", unit, sample), nil, nil, nil, 1, 1, 1)
  tip:AddDoubleLine("Type", Value("type", unit, sample), nil, nil, nil, 1, 1, 1)
  tip:AddDoubleLine("Health", ("%.0f%%"):format(Value("percent", unit, sample)), nil, nil, nil, 1, 1, 1)
  local r, g, b = 1, 1, 1
  if db.efTipClass and unit and UnitIsPlayer(TARGET[unit]) then
    local class = UnitClassBase(TARGET[unit])
    local color = not issecretvalue(class) and class and C_ClassColor.GetClassColor(class)
    if color then r, g, b = color:GetRGB() end
  end
  tip:AddDoubleLine("Target", Value("target", unit, sample), nil, nil, nil, r, g, b)
  local c = db.efColors[row.status]
  tip:AddDoubleLine("Status", STATUS[row.status], nil, nil, nil, c[1], c[2], c[3])
  tip:Show()
  tip.debuffs:SetUnit(unit or "none")
end

-- Shows row's tooltip.
local function ShowTip(row)
  tip:SetOwner(row, "ANCHOR_CURSOR")
  DrawTip(row)
end

-- The crowd control icon and its time left for row, placed on row.ccSpot. The
-- game picks the debuff that lasts longest and draws it; FAA can't read it,
-- and can only set the button up here, as it is made.
local function AddCC(row)
  row.cc = CreateFrame("AuraContainer", nil, row, "CustomAuraContainerTemplate")
  row.cc:SetAllPoints(row.ccSpot)
  row.cc:AddAuraSlot("cc", "HARMFUL|CROWD_CONTROL", {
    sortMethod = AuraContainerSortMethod.ExpirationOnly,
    sortDirection = AuraContainerSortDirection.Reverse,
    initializeFrame = function(button)
      button:SetAllPoints(row.ccSpot)
      button:EnableMouse(false)
      local icon = button:CreateTexture(nil, "ARTWORK")
      icon:SetAllPoints()
      button:SetIcon(icon)
      local time = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      time:SetPoint("LEFT", button, "RIGHT", 3, 0)
      button:SetDurationText(time, {})
    end,
  })
end

-- A list of a unit's debuffs on parent, drawn by the game: its default order is
-- yours first, then those you can apply. max: how many. Setup(button) lays out
-- each one, given its icon; the button can't be changed later.
local function DebuffList(parent, max, Setup)
  local list = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
  list:AddAuraGroup("debuffs", "HARMFUL", {
    maxFrameCount = max,
    sortMethod = AuraContainerSortMethod.Default,
    layout = { elementSpacing = 1, lineSpacing = 1 },
    initializeFrame = function(button)
      button:EnableMouse(false)
      local icon = button:CreateTexture(nil, "ARTWORK")
      icon:SetSize(ICON, ICON)
      icon:SetPoint("LEFT")
      button:SetIcon(icon)
      Setup(button, icon)
    end,
  })
  return list
end

-- The debuffs on row's square, from the right: an icon with a swipe for the
-- time left and the number of stacks. row.debuffSpot sizes them by its scale.
local function AddDebuffs(row)
  row.debuffSpot = CreateFrame("Frame", nil, row)
  row.debuffSpot:SetSize(1, 1)
  row.debuffSpot:SetFrameLevel(row:GetFrameLevel() + 5)
  row.debuffs = DebuffList(row.debuffSpot, MAX_DEBUFFS, function(button, icon)
    button:SetSize(ICON, ICON)
    local swipe = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    swipe:SetAllPoints(icon)
    swipe:SetReverse(true)
    swipe:SetHideCountdownNumbers(true)
    button:SetDurationCooldown(swipe)
    local above = CreateFrame("Frame", nil, button)
    above:SetAllPoints()
    above:SetFrameLevel(swipe:GetFrameLevel() + 1)
    local stacks = above:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    stacks:SetPoint("BOTTOMRIGHT", 1, 0)
    button:SetApplicationCount(stacks, {})
  end)
  row.debuffs:SetPoint("BOTTOMRIGHT")
  row.debuffs:SetFlowLayoutAnchorPoint("BOTTOMRIGHT")
  row.debuffs:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Up)
  -- Stand-ins while test enemies show.
  row.testDebuffs = CreateFrame("Frame", nil, row.debuffSpot)
  for i = 1, MAX_DEBUFFS do
    local icon = row.testDebuffs:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetPoint("BOTTOMRIGHT", row.debuffSpot, (1 - i) * (ICON + 1), 0)
    icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
  end
end

-- The tooltip's list of every debuff, under it: icon, name and time left.
local function AddTipDebuffs()
  tip.debuffs = DebuffList(tip, 40, function(button, icon)
    button:SetSize(200, ICON)
    local back = button:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.8)
    local time = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    time:SetPoint("RIGHT", -4, 0)
    button:SetDurationText(time, {})
    local name = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    name:SetWidth(140)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    button:SetSpellName(name)
  end)
  tip.debuffs:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 4, -2)
  tip.debuffs:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Vertical)
end

local function NewRow()
  local row = CreateFrame("Frame", nil, win)
  row:SetScript("OnEnter", ShowTip)
  row:SetScript("OnLeave", function() tip:Hide() end)
  -- A status bar with a dark back.
  local function Bar()
    local bar = CreateFrame("StatusBar", nil, row)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.5)
    return bar
  end
  row.bar, row.cast = Bar(), Bar()
  row.cast:SetStatusBarColor(1, 0.7, 0)
  -- Holds what is drawn over the bars.
  row.top = CreateFrame("Frame", nil, row)
  row.top:SetAllPoints()
  row.top:SetFrameLevel(row:GetFrameLevel() + 10)
  row.mark = row.top:CreateTexture(nil, "OVERLAY")
  row.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  -- What marks your target (green) and focus (blue): an arrow pointing at the
  -- bar, or a border inset px inside the square.
  local function Pointers(r, g, b, inset)
    local arrow = row.top:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetTexCoord(1, 0, 0, 1)
    arrow:SetDesaturated(true)
    arrow:SetVertexColor(r, g, b)
    local border = CreateFrame("Frame", nil, row.top, "BackdropTemplate")
    border:SetPoint("TOPLEFT", inset, -inset)
    border:SetPoint("BOTTOMRIGHT", -inset, inset)
    border:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
    border:SetBackdropBorderColor(r, g, b)
    return { bars = arrow, squares = border }
  end
  row.targets, row.focuses = Pointers(0.3, 1, 0.5, 0), Pointers(0.2, 0.7, 1, 2)
  local function Label(parent, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetJustifyH(justify)
    fs:SetWordWrap(false)
    return fs
  end
  row.efLeft, row.efRight = Label(row.top, "LEFT"), Label(row.top, "RIGHT")
  row.efBarLeft, row.efBarRight = Label(row.bar, "LEFT"), Label(row.bar, "RIGHT")
  row.castName = Label(row.cast, "LEFT")
  row.castName:SetPoint("LEFT", 3, 0)
  row.castName:SetPoint("RIGHT", -3, 0)
  row.ccSpot = CreateFrame("Frame", nil, row)
  row.ccSpot:SetFrameLevel(row:GetFrameLevel() + 5)
  AddCC(row)
  return row
end

-- The font or texture file picked in setting key (see ns.LISTS), or nil.
local function File(key)
  for _, o in ipairs(ns.LISTS[key]) do
    if o[1] == db[key] then return o[3] end
  end
end

-- Lays out row as a bar: left label, mark, bar, arrows, right label, crowd
-- control. Returns its width and height.
local function PlaceBar(row)
  local h, x = db.efHeight, 0
  -- Puts region at x, w px wide, and moves x past it.
  local function Put(region, w)
    region:ClearAllPoints()
    region:SetPoint("LEFT", x, 0)
    region:SetSize(w, h)
    x = x + w + GAP
  end
  if db.efLeft ~= "" then Put(row.efLeft, db.efLeftW) end
  Put(row.mark, h)
  Put(row.bar, db.efWidth)
  for _, fs in ipairs({ row.efBarLeft, row.efBarRight }) do
    fs:ClearAllPoints()
    fs:SetPoint("CENTER")
    fs:SetSize(db.efWidth - 6, h)
  end
  if db.efTarget then Put(row.target, h) end
  if db.efFocus then Put(row.focus, h) end
  if db.efRight ~= "" then Put(row.efRight, db.efRightW) end
  if db.efCC then
    Put(row.ccSpot, h)
    x = x + CC_TIME_W
  end
  return x - GAP, h
end

-- Lays out row as a square: mark and left label on its first line, crowd
-- control and right label on the second, debuffs at the bottom right and the cast
-- bar under it all. Returns its width and height.
local function PlaceSquare(row)
  local w, h, line = db.efSqWidth, db.efSqHeight, db.efFontSize + 2
  -- Puts region's point at x, y from the same point of the square.
  local function Put(region, point, x, y, regionW, regionH)
    region:ClearAllPoints()
    region:SetPoint(point, x, y)
    region:SetSize(regionW, regionH)
  end
  Put(row.bar, "TOPLEFT", 0, 0, w, h - line - 1)
  Put(row.cast, "BOTTOMLEFT", 0, 0, w, line)
  Put(row.mark, "TOPLEFT", 3, -3, line, line)
  Put(row.efBarLeft, "TOPLEFT", line + 5, -3, w - line - 8, line)
  Put(row.efBarRight, "TOPRIGHT", -4, -line - 4, w - 8, line)
  Put(row.ccSpot, "TOPLEFT", 3, -line - 4, line, line)
  if not row.debuffs then AddDebuffs(row) end
  -- As big as fits: all of them side by side, under the two lines of text.
  local size = math.max(8, math.min((w - 6) / MAX_DEBUFFS - 1, h - 3 * line - 8))
  local scale = size / ICON
  row.debuffSpot:SetScale(scale)
  row.debuffSpot:SetPoint("BOTTOMRIGHT", -3 / scale, (line + 3) / scale)
  return w, h
end

-- Lays out row from the settings (see Position for where it goes).
local function PlaceRow(row)
  local style = db.efStyle
  local square = style == "squares"
  for name in pairs(row.targets) do
    row.targets[name]:SetShown(name == style and db.efTarget)
    row.focuses[name]:SetShown(name == style and db.efFocus)
  end
  row.target, row.focus = row.targets[style], row.focuses[style]
  row.efLeft:SetShown(not square and db.efLeft ~= "")
  row.efRight:SetShown(not square and db.efRight ~= "")
  row.cast:SetShown(square)
  row.cc:SetShown(db.efCC)
  local w, h = (square and PlaceSquare or PlaceBar)(row)
  if row.debuffSpot then row.debuffSpot:SetShown(square) end

  local font = File("efFont") or GameFontHighlight:GetFont()
  for key in pairs(labels) do row[key]:SetFont(font, db.efFontSize, "") end
  row.castName:SetFont(font, db.efFontSize - 1, "")
  row.bar:SetStatusBarTexture(File("efTexture"))
  row.cast:SetStatusBarTexture(File("efTexture"))
  row:SetMouseMotionEnabled(db.efTip)
  row:SetSize(w, h)
  win.rowW, win.rowH, win.per = w + db.efGap, h + db.efGap, square and db.efPer or 1
  row.unit, row.status, row.casting = nil, nil, nil
end

-- Shows what unit (or sample, a test enemy) is casting on row's cast bar. The
-- game runs the bar from the cast's times, which are secret.
local function DrawCast(row, unit, sample)
  local cast = row.cast
  if sample then
    cast:SetMinMaxValues(0, 1)
    cast:SetValue(sample.cast)
    row.castName:SetText(sample.cast > 0 and "Test cast" or "")
    return
  end
  local name = UnitCastingInfo(unit)
  local duration, direction
  if name then
    duration, direction = UnitCastingDuration(unit), Enum.StatusBarTimerDirection.ElapsedTime
  else
    name = UnitChannelInfo(unit)
    if name then duration, direction = UnitChannelDuration(unit), Enum.StatusBarTimerDirection.RemainingTime end
  end
  if duration then
    cast:SetTimerDuration(duration, AT_ONCE, direction)
    row.castName:SetText(name)
    row.casting = true
  elseif row.casting ~= false then
    cast:SetMinMaxValues(0, 1)
    cast:SetValue(0)
    row.castName:SetText("")
    row.casting = false
  end
end

-- Fills row i with unit, or with sample (a test enemy).
local function Fill(i, unit, sample)
  local row = rows[i]
  local new = row.unit ~= unit
  row.unit, row.sample = unit, sample
  local status = sample and sample.status or Status(unit)
  if status ~= row.status then
    row.status = status
    row.bar:SetStatusBarColor(unpack(db.efColors[status]))
  end
  row.bar:SetMinMaxValues(0, Value("maxhealth", unit, sample))
  row.bar:SetValue(Value("health", unit, sample), new and AT_ONCE or SMOOTH)
  for key, label in pairs(labels) do SetLabel(row[key], label, unit, sample) end
  local mark
  if sample then mark = sample.mark else mark = GetRaidTargetIndex(unit) end
  if mark then
    SetRaidTargetIconTexture(row.mark, mark)
    row.mark:Show()
  else
    row.mark:Hide()
  end
  if sample then
    row.target:SetAlpha(sample == test[1] and 1 or 0)
    row.focus:SetAlpha(sample == test[TEST_FOCUS] and 1 or 0)
  else
    SetPointer(row.target, unit, "target")
    SetPointer(row.focus, unit, "focus")
  end
  row.cc:SetUnit(unit or "none")
  if db.efStyle == "squares" then
    DrawCast(row, unit, sample)
    row.debuffs:SetUnit(unit or "none")
    row.testDebuffs:SetShown(sample ~= nil)
  end
  row:Show()
  if tip:IsOwned(row) then DrawTip(row) end
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
-- Puts the n rows that show in their places and fits the window to them. The
-- focus, when it is first, has the top line to itself.
local function Position(n)
  local top = focusFirst and 1 or 0
  local lines = math.ceil((n - top) / win.per) + top
  local x0, y0 = db.efPad, db.efPad + win.titleH
  for i = 1, n do
    local spot = i - 1 - top -- among those below the focus
    local column, line = spot % win.per, math.floor(spot / win.per)
    if spot < 0 then
      column, line = 0, db.efUp and lines - 1 or 0
    elseif not db.efUp then
      line = line + top
    end
    local x, y = x0 + column * win.rowW, y0 + line * win.rowH
    rows[i]:ClearAllPoints()
    if db.efUp then rows[i]:SetPoint("BOTTOMLEFT", x, y) else rows[i]:SetPoint("TOPLEFT", x, -y) end
  end
  win:SetWidth(db.efPad * 2 + math.max(1, math.min(n - top, win.per)) * win.rowW - db.efGap)
  win:SetHeight(math.max(1, db.efPad * 2 + win.titleH + lines * win.rowH - (n > 0 and db.efGap or 0)))
end

-- Draws a bar or square for each enemy.
local function Draw()
  local n = 0
  local function Add(enemy)
    n = n + 1
    if test then Fill(n, nil, enemy) else Fill(n, enemy) end
  end
  local focus = test and test[TEST_FOCUS] or "focus"
  local first = db.efFocusTop and (test ~= nil or Wanted("focus"))
  if first then Add(focus) end
  for _, enemy in ipairs(test or UNITS) do
    if n == db.efMax then break end
    if test then
      if not (first and enemy == focus) then Add(enemy) end
    elseif Wanted(enemy) and not (first and Is(enemy, "focus")) then
      Add(enemy)
    end
  end
  for i = n + 1, shown do rows[i]:Hide() end
  if n ~= shown or first ~= focusFirst then
    shown, focusFirst = n, first
    Position(n)
  end
  win:SetShown(n > 0 or win.titleH > 0)
end

-- Saves where the window is: its left edge and the edge it doesn't grow from,
-- in UIParent's units.
local function SavePlace()
  local scale = win:GetScale()
  db.efPos = { x = win:GetLeft() * scale, y = (db.efUp and win:GetBottom() or win:GetTop()) * scale }
end

-- Applies every setting of the window's look.
local function Arrange()
  -- A square only has the labels on the bar, with their own text.
  local square = db.efStyle == "squares"
  labels.efBarLeft = Compile(square and db.efSqLeft or db.efBarLeft)
  labels.efBarRight = Compile(square and db.efSqRight or db.efBarRight)
  labels.efLeft = not square and Compile(db.efLeft) or nil
  labels.efRight = not square and Compile(db.efRight) or nil
  local titled = not (db.efLocked and db.efHideTitle)
  local file = GameFontNormal:GetFont()
  win.title:SetFont(file, db.efFontSize, "")
  win.title:SetShown(titled)
  win.titleH = titled and db.efFontSize + 6 or 0
  win.title:ClearAllPoints()
  if db.efUp then win.title:SetPoint("BOTTOM", 0, db.efPad + 2) else win.title:SetPoint("TOP", 0, -db.efPad - 2) end
  -- All made now, so nothing is left to make in a fight.
  for i = #rows + 1, db.efMax do rows[i] = NewRow() end
  for _, row in ipairs(rows) do
    PlaceRow(row)
    row:Hide()
  end
  local scale = db.efScale / 100
  win:SetScale(scale)
  win:ClearAllPoints()
  win:SetPoint(db.efUp and "BOTTOMLEFT" or "TOPLEFT", UIParent, "BOTTOMLEFT", db.efPos.x / scale, db.efPos.y / scale)
  win:SetBackdropColor(unpack(db.efColors.back))
  win:SetBackdropBorderColor(unpack(db.efColors.border))
  win:EnableMouse(not db.efLocked)
  shown = -1 -- so Draw puts everything in place
end

-- Whether it should run now.
local function Active()
  return test ~= nil or db.efOn and (db.efSolo or IsInGroup())
end

-- Whether the focus's square can be clicked. Growing upwards, it moves as
-- enemies come and go, which its button can't do in combat.
local function Clickable()
  return Active() and not test and db.efStyle == "squares" and db.efFocusTop and not db.efUp
end

-- Puts the button that targets your focus over its square, or takes it away.
-- The game shows and hides it with the focus. In combat this waits for the end.
local function PlaceClick()
  clickLater = InCombatLockdown()
  if clickLater then return end
  if not Clickable() then
    if click then
      UnregisterStateDriver(click, "visibility")
      click:Hide()
    end
    return
  end
  if not click then
    click = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    click:SetFrameLevel(100) -- over the squares
    click:RegisterForClicks("AnyUp", "AnyDown")
    click:SetAttribute("type1", "target")
    click:SetAttribute("unit", "focus")
    click:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    click:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
    -- It covers the square, so it shows its tooltip.
    click:SetScript("OnEnter", function()
      if db.efTip and focusFirst then ShowTip(rows[1]) end
    end)
    click:SetScript("OnLeave", function() tip:Hide() end)
  end
  local scale = win:GetScale()
  click:SetScale(scale)
  click:SetSize(db.efSqWidth, db.efSqHeight)
  click:ClearAllPoints()
  click:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.efPos.x / scale + db.efPad,
    db.efPos.y / scale - db.efPad - win.titleH)
  RegisterStateDriver(click, "visibility", "[@focus,harm,nodead] show; hide")
end

-- Starts or stops drawing to match the settings, the group and combat.
local function Run()
  local on = Active()
  if ticker then ticker:Cancel() end
  ticker = on and C_Timer.NewTicker(InCombatLockdown() and 0.25 or 1, Draw) or nil
  for _, event in ipairs(EVENTS) do ns.Listen(event, on, "enemies") end
  if on then
    ReadTanks()
    Draw()
  elseif win then
    win:Hide()
  end
end

local function BuildWindow()
  -- Unnamed, so Escape doesn't close it in the middle of a fight.
  win = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  win:Hide()
  win:SetFrameStrata("MEDIUM")
  win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", function()
    if not (Clickable() and InCombatLockdown()) then win:StartMoving() end
  end)
  win:SetScript("OnDragStop", function()
    win:StopMovingOrSizing()
    SavePlace()
    Arrange()
    Draw()
    PlaceClick()
  end)
  win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  win.title:SetText("Enemy Frames")
  -- Its own tooltip, so secret values never end up in the game's shared one.
  -- The template needs a name.
  tip = CreateFrame("GameTooltip", addonName .. "EnemyTooltip", UIParent, "GameTooltipTemplate")
  AddTipDebuffs()
end

-- Applies changed settings (used by the Enemy Frames tabs).
function ns.RefreshEnemies()
  if Active() then
    if not win then BuildWindow() end
    Arrange()
    -- Kept on the screen, which can move it, only when no button must match it.
    win:SetClampedToScreen(not Clickable())
  end
  Run()
  PlaceClick()
end

-- Turns the window on or off (/faa enemies, the minimap icon).
function ns.ToggleEnemies()
  db.efOn = not db.efOn
  ns.RefreshEnemies()
  ns.Print("Enemy Frames " .. (db.efOn and "on." or "off."))
end

-- Makes the bars grow up (or down), keeping the window where it is.
function ns.SetEnemiesUp(up)
  db.efUp = up
  if win then SavePlace() end
  ns.RefreshEnemies()
end

-- Whether test enemies show; shows or hides them.
function ns.EnemyTestShown() return test ~= nil end
function ns.ShowEnemyTest(on)
  test = nil
  if on then
    test = {}
    local status = { "tank", "loose", "cc", "idle" }
    for i = 1, 40 do
      local max, percent = 1000 + i * 90, 100 - i * 13 % 90
      test[i] = { name = "Test enemy " .. i, level = 50 + i % 10, type = "Humanoid", target = "Target " .. i,
        maxhealth = max, health = max * percent / 100, percent = percent, threat = i * 17 % 100,
        status = status[(i - 1) % 4 + 1], mark = i <= 8 and 9 - i or nil, cast = i % 3 * 0.35 }
    end
  end
  ns.RefreshEnemies()
end

function ns.BuildEnemies()
  ns.On("PLAYER_TARGET_CHANGED", Draw, true)
  ns.On("PLAYER_ROLES_ASSIGNED", ReadTanks, true)
  -- unit is another mob now: the game reads its debuffs again.
  local function NewMob(unit)
    for _, row in ipairs(rows) do
      if row.unit == unit then
        row.cc:UpdateAllAuras()
        if row.debuffs then row.debuffs:UpdateAllAuras() end
        if tip:IsOwned(row) then tip.debuffs:UpdateAllAuras() end
      end
    end
  end
  ns.On("NAME_PLATE_UNIT_ADDED", NewMob, true)
  ns.On("PLAYER_FOCUS_CHANGED", function()
    NewMob("focus")
    Draw()
  end, true)
  ns.On("GROUP_ROSTER_UPDATE", function()
    if Active() ~= (ticker ~= nil) then ns.RefreshEnemies() elseif ticker then ReadTanks() end
  end)
  -- Out of combat it draws less often.
  local function Pace()
    -- The event comes just before InCombatLockdown changes.
    if ticker then C_Timer.After(0, Run) end
  end
  ns.On("PLAYER_REGEN_DISABLED", Pace)
  ns.On("PLAYER_REGEN_ENABLED", function()
    Pace()
    if clickLater then PlaceClick() end
  end)
  ns.RefreshEnemies()
end
