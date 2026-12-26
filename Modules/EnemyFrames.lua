local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Enemy Frames
-- A window with a square, like the raid frames', for each enemy your group is
-- fighting. Off by default (efOn).
-- Which enemies: those with a nameplate on your screen (addons can't see
-- others) that are in combat, plus your target and focus. No players, pets,
-- mobs that are gray to you unless efTrivial is on or, with efElite, mobs that
-- aren't elite. A square goes away when its mob dies or its nameplate does.
-- Squares: health in the color of the mob's status, two labels, the raid mark,
-- crowd control, a cast bar, and debuffs and buffs: each has a corner, a size
-- and how many show at most, if they fit. The game sorts them: yours first, then
-- those you can apply, then the rest. The tooltip lists them all. Squares fill a
-- grid, efPer in a row.
-- On top (efFocusTop, efTankTop, efBossTop): your focus, what up to TOP_TANKS
-- of the group's other tanks are targeting and up to 5 bosses come first, on
-- lines of their own above the others. They have units of their own, so they need
-- no nameplate, and show while alive and attackable. A mob shows twice where the
-- game doesn't let addons tell that two units are the same.
-- Colors: idle (not in combat, or nothing below can be told), cc (in combat
-- without a target; the game doesn't tell addons what holds a mob), tank (a
-- tank or a pet has it; everything while you are solo) and loose (anyone else
-- has it, so all of them in a group without a tank). Tanks are group members
-- with the tank role or set as main tank.
-- Secret values: in combat the game keeps names, health, marks, casts, debuffs
-- and buffs secret. FAA never reads or compares them; it hands them to the
-- game's own text, bar and icon widgets, which may show them. Debuffs and buffs
-- are drawn by the game's aura container for addons, which doesn't say how many
-- there are. Values that decide something (threat, roles) are only used when
-- they aren't secret.
-- Window: a plain frame, so it can grow, move and hide in combat. It redraws
-- four times a second in combat, else once a second, and does nothing at all
-- while off.
-- Events: PLAYER_TARGET_CHANGED, PLAYER_FOCUS_CHANGED, PLAYER_ROLES_ASSIGNED,
--   NAME_PLATE_UNIT_ADDED, INSTANCE_ENCOUNTER_ENGAGE_UNIT (these only while it
--   runs), GROUP_ROSTER_UPDATE, PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED,
--   PLAYER_ENTERING_WORLD
-- SavedVariables: efOn, efSolo, efElite, efTrivial, efFocusTop, efTankTop,
--   efBossTop, efCC, efTip, efTipClass, efLocked, efHideTitle, efMax, efSqWidth,
--   efSqHeight, efDebuffMax, efDebuffSize, efDebuffPos, efBuffMax, efBuffSize,
--   efBuffPos, efPer, efGap, efPad, efScale, efFont, efFontSize, efTexture, efColors,
--   efSqLeft, efSqRight, efPos
--------------------------------------------------------------------------------
local EVENTS = { "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "PLAYER_ROLES_ASSIGNED", "NAME_PLATE_UNIT_ADDED",
  "INSTANCE_ENCOUNTER_ENGAGE_UNIT" }
local LABELS = { "efSqLeft", "efSqRight" } -- the label settings, and each row's texts for them
local MAX_AURAS = 5 -- the most debuffs, and buffs, a square can be set to show
local BOSSES = 5 -- how many boss units the game has frames for
local TOP_TANKS = 4 -- how many tanks' targets show on top
local ICON = 16 -- a debuff's or buff's icon size before scaling (px)
-- The icons on a square: which auras, the settings for how many, their size and
-- their corner, the color of their names in the tooltip, and the stand-in for
-- test enemies.
local AURAS = {
  { key = "debuffs", filter = "HARMFUL", max = "efDebuffMax", size = "efDebuffSize", corner = "efDebuffPos",
    color = { 1, 1, 1 }, test = "Interface\\Icons\\INV_Misc_QuestionMark" },
  { key = "buffs", filter = "HELPFUL", max = "efBuffMax", size = "efBuffSize", corner = "efBuffPos",
    color = { 0.3, 1, 0.3 }, test = "Interface\\Icons\\Spell_Holy_WordFortitude" },
}
local NOT_ELITE = { normal = true, trivial = true, minus = true }
local STATUS = { idle = "Idle", cc = "Crowd controlled", tank = "Tanked", loose = "Untanked" }
local SMOOTH, AT_ONCE = Enum.StatusBarInterpolation.ExponentialEaseOut, Enum.StatusBarInterpolation.Immediate

-- The nameplate units; [unit] = the unit it targets.
local UNITS, TARGET = {}, { focus = "focustarget" }
for i = 1, 40 do
  UNITS[i] = "nameplate" .. i
  TARGET[UNITS[i]] = UNITS[i] .. "target"
end
for i = 1, BOSSES do TARGET["boss" .. i] = "boss" .. i .. "target" end

local win, tip, ticker
local topUnits = {} -- the units that show on top, in order (see TopUnits)
local CHAINED = {} -- [unit] = true for a tank's target: the game sends no events for those
local rows = {} -- the squares
local onTop, shown = 0, 0 -- how many show on top; how many show in all
local labels = {} -- [label setting] = { format, tokens } (see Compile)
local tanks, noTank = {}, false -- the group's tanks (units); it surely has none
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
local COMMAS = { health = true, maxhealth = true } -- shown as 12,000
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
  for i, token in ipairs(tokens) do
    local value = Value(token, unit, sample)
    -- The game's function takes secret numbers too.
    if COMMAS[token] then value = BreakUpLargeNumbers(value) end
    values[i] = value
  end
  fs:SetFormattedText(label[1], unpack(values, 1, #tokens))
end

--------------------------------------------------------------------------------
-- Enemies
--------------------------------------------------------------------------------
-- Finds the group's tanks. With a role the game keeps secret, there may be one
-- FAA doesn't know of.
local function ReadTanks()
  wipe(tanks)
  noTank = IsInGroup()
  if not noTank then return end
  for _, unit in ipairs(ns.GroupUnits()) do
    local role, main = UnitGroupRolesAssigned(unit), GetPartyAssignment("MAINTANK", unit)
    if not issecretvalue(role) and role == "TANK" or not issecretvalue(main) and main then
      tanks[#tanks + 1] = unit
      noTank = false
    elseif issecretvalue(role) or issecretvalue(main) then
      noTank = false
    end
  end
end

-- Whether unit is known to be who.
local function Is(unit, who)
  local same = UnitIsUnit(unit, who)
  return not issecretvalue(same) and same
end

-- Whether unit is alive and can be attacked.
local function Attackable(unit)
  return UnitExists(unit) and UnitCanAttack("player", unit) and not UnitIsDead(unit)
end

-- Whether a nameplate's unit gets a square.
local function Wanted(unit)
  return Attackable(unit) and not UnitPlayerControlled(unit) and (db.efTrivial or not UnitIsTrivial(unit))
    and not (db.efElite and NOT_ELITE[UnitClassification(unit)])
    and (UnitAffectingCombat(unit) or Is(unit, "target") or Is(unit, "focus"))
end

-- The units that show on top, in order. Reads tanks.
local function TopUnits()
  local list = {}
  if db.efFocusTop then list[1] = "focus" end
  local _, place = IsInInstance()
  -- The game blocks a group member's target for addons in PvP matches.
  if db.efTankTop and place ~= "pvp" and place ~= "arena" then
    local first = #list
    for _, tank in ipairs(tanks) do
      if not Is(tank, "player") and #list - first < TOP_TANKS then
        local unit = tank .. "target"
        list[#list + 1] = unit
        TARGET[unit], CHAINED[unit] = unit .. "target", true
      end
    end
  end
  if db.efBossTop then
    for i = 1, BOSSES do list[#list + 1] = "boss" .. i end
  end
  return list
end

-- Reads what depends on the group and the place.
local function ReadGroup()
  ReadTanks()
  topUnits = TopUnits()
end

-- unit's status: a key of STATUS and efColors.
local function Status(unit)
  if not UnitAffectingCombat(unit) then return "idle" end
  local victim = TARGET[unit]
  if not UnitExists(victim) then return "cc" end
  if not IsInGroup() or UnitPlayerControlled(victim) and not UnitIsPlayer(victim) then return "tank" end
  local known = noTank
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
-- Squares
--------------------------------------------------------------------------------
-- Shows unit's auras (nil for none) in list, an aura container.
local function SetAuras(list, unit)
  list:SetUnit(unit or "none")
  if CHAINED[unit] then list:UpdateAllAuras() end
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
  SetAuras(tip.auras, unit)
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

-- Adds kind (see AURAS) to list, an aura container, at most max of them. The
-- game draws them, in its default order: yours first, then those you can apply.
-- Setup(button, icon) lays out each one; the button can't be changed later.
local function AddAuras(list, kind, max, Setup)
  list:AddAuraGroup(kind.key, kind.filter, {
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
end

-- The icons of kind on row's square, each with a swipe for the time left and the
-- number of stacks. row[kind.key] sizes them by its scale (see PlaceAuras).
local function AddIcons(row, kind)
  local spot = CreateFrame("Frame", nil, row)
  row[kind.key] = spot
  spot:SetSize(1, 1)
  spot:SetFrameLevel(row:GetFrameLevel() + 5)
  spot.list = CreateFrame("AuraContainer", nil, spot, "CustomAuraContainerTemplate")
  AddAuras(spot.list, kind, MAX_AURAS, function(button, icon)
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
  -- Stand-ins while test enemies show.
  spot.test = CreateFrame("Frame", nil, spot)
  spot.test:SetAllPoints()
  for i = 1, MAX_AURAS do
    local icon = spot.test:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetTexture(kind.test)
    spot.test[i] = icon
  end
end

-- The tooltip's list of every debuff and buff, under it: icon, name, time left.
local function AddTipAuras()
  tip.auras = CreateFrame("AuraContainer", nil, tip, "CustomAuraContainerTemplate")
  for _, kind in ipairs(AURAS) do
    AddAuras(tip.auras, kind, 40, function(button, icon)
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
      name:SetTextColor(unpack(kind.color))
      button:SetSpellName(name)
    end)
  end
  tip.auras:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 4, -2)
  tip.auras:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Vertical)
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
  local function Label(parent, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetJustifyH(justify)
    fs:SetWordWrap(false)
    return fs
  end
  row.efSqLeft, row.efSqRight = Label(row.top, "LEFT"), Label(row.top, "RIGHT")
  row.castName = Label(row.cast, "LEFT")
  row.castName:SetPoint("LEFT", 3, 0)
  row.castName:SetPoint("RIGHT", -3, 0)
  row.ccSpot = CreateFrame("Frame", nil, row)
  row.ccSpot:SetFrameLevel(row:GetFrameLevel() + 5)
  AddCC(row)
  for _, kind in ipairs(AURAS) do AddIcons(row, kind) end
  return row
end

-- The font or texture file picked in setting key (see ns.LISTS), or nil.
local function File(key)
  for _, o in ipairs(ns.LISTS[key]) do
    if o[1] == db[key] then return o[3] end
  end
end

-- Puts row's debuffs and buffs in their corners, from the corner inwards. They
-- stay between the square's top and its cast bar, bar px high: the bigger the
-- icons, the fewer fit. In the same corner, buffs go past the debuffs.
local function PlaceAuras(row, bar)
  local w, h, Flow = db.efSqWidth, db.efSqHeight, AnchorUtil.FlowDirection
  local past = 0
  for _, kind in ipairs(AURAS) do
    local spot, corner = row[kind.key], db[kind.corner]
    local right, bottom = corner:find("RIGHT") ~= nil, corner:find("BOTTOM") ~= nil
    local size = math.max(8, math.min(db[kind.size], w - 6, h - bar - 6))
    local scale = size / ICON
    local x, y = right and -3 or 3, bottom and bar + 3 + past or -3 - past
    spot:SetScale(scale)
    spot:ClearAllPoints()
    spot:SetPoint(corner, x / scale, y / scale)
    local fit = math.min(db[kind.max], math.floor((w - 4 + scale) / (size + scale))) -- scale: the gap between them
    spot.list:ClearAllPoints()
    spot.list:SetPoint(corner)
    spot.list:SetFlowLayoutAnchorPoint(corner)
    spot.list:SetFlowLayoutGrowthDirection(right and Flow.Left or Flow.Right, bottom and Flow.Up or Flow.Down)
    spot.list:SetAuraGroupMaxFrameCount(kind.key, fit)
    for i, icon in ipairs(spot.test) do
      icon:ClearAllPoints()
      icon:SetPoint(corner, spot, (right and 1 - i or i - 1) * (ICON + 1), 0)
      icon:SetShown(i <= fit)
    end
    past = fit > 0 and db.efDebuffPos == db.efBuffPos and size + 1 or 0
  end
end

-- Lays out row's square from the settings (see Position for where it goes):
-- mark and left label on its first line, crowd control and right label on the
-- second, the cast bar under it all, and debuffs and buffs over it.
local function PlaceRow(row)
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
  Put(row.efSqLeft, "TOPLEFT", line + 5, -3, w - line - 8, line)
  Put(row.efSqRight, "TOPRIGHT", -4, -line - 4, w - 8, line)
  Put(row.ccSpot, "TOPLEFT", 3, -line - 4, line, line)
  PlaceAuras(row, line)

  row.cc:SetShown(db.efCC)
  local font = File("efFont") or GameFontHighlight:GetFont()
  for _, key in ipairs(LABELS) do row[key]:SetFont(font, db.efFontSize, "") end
  row.castName:SetFont(font, db.efFontSize - 1, "")
  row.bar:SetStatusBarTexture(File("efTexture"))
  row.cast:SetStatusBarTexture(File("efTexture"))
  row:SetMouseMotionEnabled(db.efTip)
  row:SetSize(w, h)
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
  SetAuras(row.cc, unit)
  for _, kind in ipairs(AURAS) do
    SetAuras(row[kind.key].list, unit)
    row[kind.key].test:SetShown(sample ~= nil)
  end
  DrawCast(row, unit, sample)
  row:Show()
  if tip:IsOwned(row) then DrawTip(row) end
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
-- Puts the squares that show in a grid, those on top on lines of their own, and
-- fits the window to them.
local function Position()
  local per, left, top = db.efPer, db.efPad, db.efPad + win.titleH
  local stepX, stepY = db.efSqWidth + db.efGap, db.efSqHeight + db.efGap
  local topLines, others = math.ceil(onTop / per), shown - onTop
  for i = 1, shown do
    local spot = i <= onTop and i - 1 or i - 1 - onTop + topLines * per
    rows[i]:ClearAllPoints()
    rows[i]:SetPoint("TOPLEFT", left + spot % per * stepX, -top - math.floor(spot / per) * stepY)
  end
  local columns = math.max(1, math.min(math.max(onTop, others), per))
  local lines = topLines + math.ceil(others / per)
  win:SetWidth(left * 2 + columns * stepX - db.efGap)
  win:SetHeight(math.max(1, left + top + lines * stepY - (lines > 0 and db.efGap or 0)))
end

-- Draws a square for each enemy.
local function Draw()
  local n, top = 0, {} -- top: the units (or test enemies) that show on top
  local function IsOnTop(enemy)
    for _, other in ipairs(top) do
      if enemy == other or not test and Is(enemy, other) then return true end
    end
  end
  local function Show(enemy)
    n = n + 1
    if test then Fill(n, nil, enemy) else Fill(n, enemy) end
  end
  for i, unit in ipairs(topUnits) do
    if n < db.efMax and (test or Attackable(unit)) and not IsOnTop(unit) then
      local enemy = test and test[i] or unit
      Show(enemy)
      top[n] = enemy
    end
  end
  for _, enemy in ipairs(test or UNITS) do
    if n >= db.efMax then break end
    if (test or Wanted(enemy)) and not IsOnTop(enemy) then Show(enemy) end
  end
  for i = n + 1, shown do rows[i]:Hide() end
  if n ~= shown or #top ~= onTop then
    shown, onTop = n, #top
    Position()
  end
  win:SetShown(n > 0 or win.titleH > 0)
end

-- Applies every setting of the window's look.
local function Arrange()
  for _, key in ipairs(LABELS) do labels[key] = Compile(db[key]) end
  local titled = not (db.efLocked and db.efHideTitle)
  local file = GameFontNormal:GetFont()
  win.title:SetFont(file, db.efFontSize, "")
  win.title:SetShown(titled)
  win.titleH = titled and db.efFontSize + 6 or 0
  win.title:SetPoint("TOP", 0, -db.efPad - 2)
  -- All made now, so nothing is left to make in a fight.
  for i = #rows + 1, db.efMax do rows[i] = NewRow() end
  for _, row in ipairs(rows) do
    PlaceRow(row)
    row:Hide()
  end
  local scale = db.efScale / 100
  win:SetScale(scale)
  win:ClearAllPoints()
  win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.efPos.x / scale, db.efPos.y / scale)
  win:SetBackdropColor(unpack(db.efColors.back))
  win:SetBackdropBorderColor(unpack(db.efColors.border))
  win:EnableMouse(not db.efLocked)
  shown = -1 -- so Draw puts everything in place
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
    ReadGroup()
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
  win:SetClampedToScreen(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function()
    win:StopMovingOrSizing()
    local scale = win:GetScale()
    db.efPos = { x = win:GetLeft() * scale, y = win:GetTop() * scale } -- in UIParent's units
    Arrange()
    Draw()
  end)
  win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  win.title:SetText("Enemy Frames")
  -- Its own tooltip, so secret values never end up in the game's shared one.
  -- The template needs a name.
  tip = CreateFrame("GameTooltip", addonName .. "EnemyTooltip", UIParent, "GameTooltipTemplate")
  AddTipAuras()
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
        maxhealth = max, health = math.floor(max * percent / 100), percent = percent, threat = i * 17 % 100,
        status = status[(i - 1) % 4 + 1], mark = i <= 8 and 9 - i or nil, cast = i % 3 * 0.35 }
    end
  end
  ns.RefreshEnemies()
end

function ns.BuildEnemies()
  ns.On("PLAYER_TARGET_CHANGED", Draw, true)
  ns.On("PLAYER_ROLES_ASSIGNED", ReadGroup, true)
  local function GroupChanged()
    if Active() ~= (ticker ~= nil) then ns.RefreshEnemies() elseif ticker then ReadGroup() end
  end
  ns.On("GROUP_ROSTER_UPDATE", GroupChanged)
  ns.On("PLAYER_ENTERING_WORLD", GroupChanged)
  -- unit is another mob now: the game reads its auras again.
  local function NewMob(unit)
    for _, row in ipairs(rows) do
      if row.unit == unit then
        row.cc:UpdateAllAuras()
        for _, kind in ipairs(AURAS) do row[kind.key].list:UpdateAllAuras() end
        if tip:IsOwned(row) then tip.auras:UpdateAllAuras() end
      end
    end
  end
  ns.On("NAME_PLATE_UNIT_ADDED", NewMob, true)
  ns.On("PLAYER_FOCUS_CHANGED", function()
    NewMob("focus")
    Draw()
  end, true)
  ns.On("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function()
    for i = 1, BOSSES do NewMob("boss" .. i) end
    Draw()
  end, true)
  -- Out of combat it draws less often.
  local function Pace()
    -- The event comes just before InCombatLockdown changes.
    if ticker then C_Timer.After(0, Run) end
  end
  ns.On("PLAYER_REGEN_DISABLED", Pace)
  ns.On("PLAYER_REGEN_ENABLED", Pace)
  ns.RefreshEnemies()
end
