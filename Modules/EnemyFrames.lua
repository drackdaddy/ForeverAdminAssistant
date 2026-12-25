local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Enemy Frames
-- A window with a health bar for each enemy your group is fighting. It does
-- what Magic Targets by NeoTron (GPLv3) does; the code is FAA's own. Off by
-- default (efOn).
-- Which enemies: those with a nameplate on your screen (addons can't see
-- others) that are in combat, plus your target and focus. No players, pets,
-- trivial mobs or, with efElite, mobs that aren't elite. A bar goes away when
-- its mob dies or its nameplate does.
-- Colors: idle (not in combat, or nothing below can be told), cc (in combat
-- without a target; the game doesn't tell addons what holds a mob), tank (a
-- tank or a pet has it; everything while you are solo) and loose (anyone else
-- has it). Tanks are group members with the tank role or set as main tank.
-- Secret values: in combat the game keeps names, health, marks and debuffs
-- secret. FAA never reads or compares them; it hands them to the game's own
-- text, bar and icon widgets, which may show them. Crowd control icons and
-- timers are drawn by the game's aura container for addons. Values that decide
-- something (threat, roles) are only used when they aren't secret.
-- Window: a plain frame, so it can move, grow and hide in combat. Its bars
-- can't be clicked. It redraws four times a second in combat, else once a
-- second, and does nothing at all while off.
-- Events: PLAYER_TARGET_CHANGED, PLAYER_FOCUS_CHANGED, PLAYER_ROLES_ASSIGNED,
--   NAME_PLATE_UNIT_ADDED (these only while it runs), GROUP_ROSTER_UPDATE,
--   PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED
-- SavedVariables: efOn, efSolo, efElite, efTarget, efFocus, efCC, efTip,
--   efTipClass, efLocked, efHideTitle, efUp, efMax, efWidth, efHeight, efGap,
--   efPad, efScale, efFont, efFontSize, efTexture, efColors, efLeft, efBarLeft,
--   efBarRight, efRight, efLeftW, efRightW, efPos
--------------------------------------------------------------------------------
local EVENTS = { "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "PLAYER_ROLES_ASSIGNED", "NAME_PLATE_UNIT_ADDED" }
local GAP = 4 -- px between the parts of a bar's line
local CC_TIME_W = 26 -- room for the time left beside the crowd control icon
local NOT_ELITE = { normal = true, trivial = true, minus = true }
local STATUS = { idle = "Idle", cc = "Crowd controlled", tank = "Tanked", loose = "Untanked" }
local SMOOTH, AT_ONCE = Enum.StatusBarInterpolation.ExponentialEaseOut, Enum.StatusBarInterpolation.Immediate

local UNITS, TARGET = {}, {} -- the nameplate units; [unit] = the unit it targets
for i = 1, 40 do
  UNITS[i] = "nameplate" .. i
  TARGET[UNITS[i]] = UNITS[i] .. "target"
end

local win, tip, ticker
local rows, shown = {}, 0 -- the bars; how many show
local labels = {} -- [label setting] = { format, tokens } (see Compile)
local tanks = {} -- the group's tanks (units)
local test -- the test enemies while test bars show, else nil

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
  return UnitExists(unit) and UnitCanAttack("player", unit) and not UnitIsDead(unit)
    and not UnitPlayerControlled(unit) and not UnitIsTrivial(unit)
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
-- Shows arrow when unit is who. The answer may be secret, so it only sets how
-- see-through the arrow is.
local function SetArrow(arrow, unit, who)
  local same = UnitIsUnit(unit, who)
  if issecretvalue(same) then arrow:SetAlphaFromBoolean(same) else arrow:SetAlpha(same and 1 or 0) end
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

local function NewRow()
  local row = CreateFrame("Frame", nil, win)
  row:SetScript("OnEnter", function(self)
    tip:SetOwner(self, "ANCHOR_CURSOR")
    DrawTip(self)
  end)
  row:SetScript("OnLeave", function() tip:Hide() end)
  row.bar = CreateFrame("StatusBar", nil, row)
  row.back = row.bar:CreateTexture(nil, "BACKGROUND")
  row.back:SetAllPoints()
  row.back:SetColorTexture(0, 0, 0, 0.5)
  row.mark = row:CreateTexture(nil, "OVERLAY")
  row.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  -- Arrows pointing at the bar: green for your target, blue for your focus.
  local function Arrow(r, g, b)
    local arrow = row:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetTexCoord(1, 0, 0, 1)
    arrow:SetDesaturated(true)
    arrow:SetVertexColor(r, g, b)
    return arrow
  end
  row.target, row.focus = Arrow(0.3, 1, 0.5), Arrow(0.2, 0.7, 1)
  local function Label(parent, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetJustifyH(justify)
    fs:SetWordWrap(false)
    return fs
  end
  row.efLeft, row.efRight = Label(row, "LEFT"), Label(row, "RIGHT")
  row.efBarLeft, row.efBarRight = Label(row.bar, "LEFT"), Label(row.bar, "RIGHT")
  row.efBarLeft:SetPoint("LEFT", 3, 0)
  row.efBarLeft:SetPoint("RIGHT", -3, 0)
  row.efBarRight:SetPoint("LEFT", 3, 0)
  row.efBarRight:SetPoint("RIGHT", -3, 0)
  row.ccSpot = CreateFrame("Frame", nil, row)
  AddCC(row)
  return row
end

-- The font or texture file picked in setting key (see ns.LISTS), or nil.
local function File(key)
  for _, o in ipairs(ns.LISTS[key]) do
    if o[1] == db[key] then return o[3] end
  end
end

-- Lays out row i from the settings: left label, mark, bar, arrows, right
-- label, crowd control. Returns its width.
local function PlaceRow(row, i)
  local h, x = db.efHeight, 0
  -- Puts region at x, w px wide, and moves x past it.
  local function Put(region, w)
    region:ClearAllPoints()
    region:SetPoint("LEFT", x, 0)
    region:SetSize(w, h)
    x = x + w + GAP
  end
  row.efLeft:SetShown(db.efLeft ~= "")
  if db.efLeft ~= "" then Put(row.efLeft, db.efLeftW) end
  Put(row.mark, h)
  Put(row.bar, db.efWidth)
  row.target:SetShown(db.efTarget)
  if db.efTarget then Put(row.target, h) end
  row.focus:SetShown(db.efFocus)
  if db.efFocus then Put(row.focus, h) end
  row.efRight:SetShown(db.efRight ~= "")
  if db.efRight ~= "" then Put(row.efRight, db.efRightW) end
  row.cc:SetShown(db.efCC)
  if db.efCC then
    Put(row.ccSpot, h)
    x = x + CC_TIME_W
  end

  local font = File("efFont") or GameFontHighlight:GetFont()
  for key in pairs(labels) do row[key]:SetFont(font, db.efFontSize, "") end
  row.bar:SetStatusBarTexture(File("efTexture"))
  row:SetMouseMotionEnabled(db.efTip)
  row:SetSize(x - GAP, h)
  row:ClearAllPoints()
  local y = db.efPad + win.titleH + (i - 1) * (h + db.efGap)
  if db.efUp then row:SetPoint("BOTTOMLEFT", db.efPad, y) else row:SetPoint("TOPLEFT", db.efPad, -y) end
  row.unit, row.status = nil, nil
  return x - GAP
end

-- Fills row i with unit, or with sample (a test enemy).
local function Fill(i, unit, sample)
  local row = rows[i]
  if not row then
    row = NewRow()
    rows[i] = row
    PlaceRow(row, i)
  end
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
    row.target:SetAlpha(i == 1 and 1 or 0)
    row.focus:SetAlpha(i == 2 and 1 or 0)
  else
    SetArrow(row.target, unit, "target")
    SetArrow(row.focus, unit, "focus")
  end
  row.cc:SetUnit(unit or "none")
  row:Show()
  if tip:IsOwned(row) then DrawTip(row) end
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
-- Draws a bar for each enemy and fits the window to them.
local function Draw()
  local n = 0
  if test then
    for _, sample in ipairs(test) do
      if n == db.efMax then break end
      n = n + 1
      Fill(n, nil, sample)
    end
  else
    for _, unit in ipairs(UNITS) do
      if n == db.efMax then break end
      if Wanted(unit) then
        n = n + 1
        Fill(n, unit)
      end
    end
  end
  for i = n + 1, shown do rows[i]:Hide() end
  if n ~= shown then
    shown = n
    win:SetHeight(math.max(1, db.efPad * 2 + win.titleH + n * (db.efHeight + db.efGap) - (n > 0 and db.efGap or 0)))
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
  for _, key in ipairs({ "efLeft", "efBarLeft", "efBarRight", "efRight" }) do labels[key] = Compile(db[key]) end
  local titled = not (db.efLocked and db.efHideTitle)
  local file = GameFontNormal:GetFont()
  win.title:SetFont(file, db.efFontSize, "")
  win.title:SetShown(titled)
  win.titleH = titled and db.efFontSize + 6 or 0
  win.title:ClearAllPoints()
  if db.efUp then win.title:SetPoint("BOTTOM", 0, db.efPad + 2) else win.title:SetPoint("TOP", 0, -db.efPad - 2) end
  if not rows[1] then rows[1] = NewRow() end
  local width
  for i, row in ipairs(rows) do
    width = PlaceRow(row, i)
    row:Hide()
  end
  local scale = db.efScale / 100
  win:SetScale(scale)
  win:SetWidth(width + db.efPad * 2)
  win:ClearAllPoints()
  win:SetPoint(db.efUp and "BOTTOMLEFT" or "TOPLEFT", UIParent, "BOTTOMLEFT", db.efPos.x / scale, db.efPos.y / scale)
  win:SetBackdropColor(unpack(db.efColors.back))
  win:SetBackdropBorderColor(unpack(db.efColors.border))
  win:EnableMouse(not db.efLocked)
  shown = -1 -- so Draw sets the height
end

-- Whether it should run now.
local function Active()
  return test ~= nil or db.efOn and (db.efSolo or IsInGroup())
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
  win:SetClampedToScreen(true)
  win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function()
    win:StopMovingOrSizing()
    SavePlace()
    Arrange()
    Draw()
  end)
  win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  win.title:SetText("Enemy Frames")
  -- Its own tooltip, so secret values never end up in the game's shared one.
  -- The template needs a name.
  tip = CreateFrame("GameTooltip", addonName .. "EnemyTooltip", UIParent, "GameTooltipTemplate")
end

-- Applies changed settings (used by the Enemy Frames tabs).
function ns.RefreshEnemies()
  if Active() then
    if not win then BuildWindow() end
    Arrange()
  end
  Run()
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

-- Whether test bars show; shows or hides them.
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
        status = status[(i - 1) % 4 + 1], mark = i <= 8 and 9 - i or nil }
    end
  end
  ns.RefreshEnemies()
end

function ns.BuildEnemies()
  ns.On("PLAYER_TARGET_CHANGED", Draw, true)
  ns.On("PLAYER_FOCUS_CHANGED", Draw, true)
  ns.On("PLAYER_ROLES_ASSIGNED", ReadTanks, true)
  -- A nameplate unit can come back as another mob: read its debuffs again.
  ns.On("NAME_PLATE_UNIT_ADDED", function(unit)
    for _, row in ipairs(rows) do
      if row.unit == unit then row.cc:UpdateAllAuras() end
    end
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
  ns.On("PLAYER_REGEN_ENABLED", Pace)
  ns.RefreshEnemies()
end
