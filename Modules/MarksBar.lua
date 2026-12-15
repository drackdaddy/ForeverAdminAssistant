local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Marks bar
-- One panel in FAA's look: the logo on the left (click it for the options
-- window tab picked on the Mark Bar tab), the group buttons in a row along
-- the top and two labelled rows under them.
--   TARGET row: the eight raid target icons on square tiles (left-click marks
--     your target, right-click removes its mark) and a x tile that removes
--     your target's mark, or every target mark when you have no target.
--   GROUND row: the eight world markers, each beside the target icon with the
--     same symbol and drawn standing on a glowing ring in the marker's color,
--     so they never look like target marks (left-click, then click the ground to place one; right-click
--     removes it), and a x tile that removes them all.
--   Group buttons: Ready (ready check), Buffs (Buff Inspection, see
--     BuffCheck.lua), Set Roles (asks everyone to choose their role) and Pull
--     (left-click starts the countdown, right-click cancels it).
-- Marking is protected in this client: only a secure button can do it, one
-- mark per click. Target tiles are secure buttons with the game's raidtarget
-- action (on your target; the /tm command is refused) and ground tiles
-- secure world marker buttons. The TARGET x tile picks its action as it is
-- clicked, in combat too: "clear" with a target, else "clear-all" (one call
-- that removes every target mark).
-- Secure buttons mean the bar is only moved, resized, shown
-- or hidden out of combat: changes made in combat wait for it to end. In a
-- group or raid only the leader and assistants see the bar. "Show in a
-- party" (barGroupOnly) and "Show in a raid" (barRaidOnly, on by default)
-- each add where the bar shows; with both off it always shows, solo too. The
-- game shows and hides it as you join and leave groups, in combat too. Drag the violet tab on its left (move arrows) to move it;
-- locking hides the tab.
-- Countdown sounds (pullSound): the raid warning sound when any countdown
-- starts, a tick at 5 and 4 seconds left, then the raid warning sound again
-- at 3, 2 and 1; a cancelled countdown stops them.
-- Events: PLAYER_REGEN_ENABLED, GROUP_ROSTER_UPDATE, START_PLAYER_COUNTDOWN,
--   CANCEL_PLAYER_COUNTDOWN
-- Vertical (barVertical): the same pieces stacked: logo, group buttons, then
-- TARGET and GROUND as two columns.
-- Compact (barCompact), wide or vertical: no logo and no row labels, just the
-- group buttons and the marks; stacked group buttons show only their icons.
-- Buttons at the bottom (barButtonsBottom): the group buttons go under the
-- marks instead of over them.
-- SavedVariables: barOn, barGroupOnly, barRaidOnly, barLocked, barScale, barPos, pullSec,
--   pullSound, barLogo, barVertical, barCompact, barButtonsBottom, barAlpha, barHide (group buttons hidden, by key)
--------------------------------------------------------------------------------
local PAD, TILE, GAP = 8, 28, 6 -- panel padding, tile size, space between tiles
local LOGO = 34 -- logo size
local LABELS_X = PAD + LOGO + 10 -- wide: row labels start after the logo and divider
local TILES_X = LABELS_X + 56 -- wide: first tile, after the labels
local ROWS = 9 * TILE + 8 * GAP -- length of a row (or column) of tiles
local ACTION_H = 20 -- group buttons' height
local V_COL = 52 -- vertical: column width (TILE + 4 when compact)
local tiles = { {}, {} } -- [row][i]: the tiles (row 1 TARGET, 2 GROUND)
local labels = {} -- [row]: the row labels
local actions = {} -- the group buttons in order: { key, button, text, narrow text }
-- The group buttons (key, name), in bar order; barHide holds hidden keys.
ns.BAR_BUTTONS = { { "ready", "Ready" }, { "buffs", "Buffs" }, { "roles", "Set Roles" }, { "pull", "Pull" } }
local EMOJI = "Interface\\AddOns\\" .. addonName .. "\\Assets\\Emoji\\"
local TARGETS = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" }
-- World markers 1 to 8: their symbol and color.
local WORLD = {
  { "square", 0.1, 0.55, 1 }, { "triangle", 0.13, 0.7, 0.13 }, { "diamond", 0.71, 0.13, 0.8 },
  { "cross", 0.82, 0.12, 0.09 }, { "star", 0.95, 0.82, 0.11 }, { "circle", 0.95, 0.47, 0.1 },
  { "moon", 0.62, 0.7, 0.78 }, { "skull", 0.96, 0.96, 0.92 },
}
-- The world marker beside each TARGETS icon (same symbol), in bar order.
local WORLD_ORDER = { 5, 6, 3, 2, 7, 1, 4, 8 }
local WHITE = "Interface\\Buttons\\WHITE8X8"
local LINE = { 0.35, 0.29, 0.16 } -- panel edge and dividers
local bar, grip, pull, pullEntry, rule, logo, logoLine, buttonsLine
local waiting -- a change waits for combat to end
local visibility -- the visibility state driver now set (see SetVisibility)

-- Adds a tooltip with title and line (optional) to button b.
local function Tip(b, title, line)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(title, 1, 1, 1)
    if line then GameTooltip:AddLine(line, nil, nil, nil, true) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
end

-- Round (or, when w and h differ, oval) texture w x h px on parent at draw
-- sublevel sub, colored r, g, b, a. Returns it unplaced.
local function Oval(parent, w, h, sub, r, g, b, a)
  local t = parent:CreateTexture(nil, "ARTWORK", nil, sub)
  t:SetSize(w, h)
  t:SetColorTexture(r, g, b, a)
  local mask = parent:CreateMaskTexture()
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(t)
  t:AddMaskTexture(mask)
  return t
end

-- Places region at x, y px from the bar's top left (its point), sized w x h
-- when given.
local function At(region, point, x, y, w, h)
  region:ClearAllPoints()
  region:SetPoint(point, bar, "TOPLEFT", x, -y)
  if w then region:SetSize(w, h) end
end

-- Places everything for the chosen look (out of combat only): wide or
-- vertical (barVertical), full or compact (barCompact: no logo and no row
-- labels; stacked group buttons show only their icons), group buttons over
-- or under the marks (barButtonsBottom), and only the shown group buttons
-- (the others' space is given back).
local function Layout()
  local vertical, compact = db.barVertical, db.barCompact
  local shown = {}
  for _, a in ipairs(actions) do
    local on = not db.barHide[a[1]]
    a[2]:SetShown(on)
    a[2]:SetText(vertical and compact and a[4] or a[3])
    if on then shown[#shown + 1] = a[2] end
  end
  logo:SetShown(not compact)
  logoLine:SetShown(not compact)
  buttonsLine:SetShown(shown[1] ~= nil)
  for _, l in ipairs(labels) do l:SetShown(not compact) end

  local w, h
  local bottom = db.barButtonsBottom
  if vertical then
    local col = compact and TILE + 4 or V_COL
    w = 2 * PAD + 2 * col + GAP
    -- Stacked buttons from y; returns where the next piece starts.
    local function Buttons(y)
      if not shown[1] then return y end
      if bottom then
        At(buttonsLine, "TOPLEFT", PAD, y + 2, w - 2 * PAD, 1)
        y = y + 8
      end
      for _, b in ipairs(shown) do
        At(b, "TOPLEFT", PAD, y, w - 2 * PAD, ACTION_H)
        y = y + ACTION_H + 5
      end
      if not bottom then
        At(buttonsLine, "TOPLEFT", PAD, y - 2, w - 2 * PAD, 1)
        y = y + 4
      end
      return y
    end
    -- The TARGET and GROUND columns from y; returns where they end.
    local function Columns(y)
      for row = 1, 2 do
        local x = PAD + (row - 1) * (col + GAP)
        At(labels[row], "TOP", x + col / 2, y)
        for i, b in ipairs(tiles[row]) do
          At(b, "TOPLEFT", x + (col - TILE) / 2, y + (compact and 0 or 16) + (i - 1) * (TILE + GAP))
        end
      end
      if not compact then y = y + 16 end
      At(rule, "TOPLEFT", PAD + col + GAP / 2, y, 1, ROWS)
      return y + ROWS
    end
    local y = PAD
    if not compact then
      At(logo, "TOPLEFT", (w - LOGO) / 2, y)
      At(logoLine, "TOPLEFT", PAD, y + LOGO + 14, w - 2 * PAD, 1)
      y = y + LOGO + 22
    end
    if bottom then
      y = Buttons(Columns(y)) - (shown[1] and 5 or 0)
    else
      y = Columns(Buttons(y))
    end
    h = y + PAD
    rule:SetGradient("VERTICAL", CreateColor(1, 0.82, 0, 0.05), CreateColor(1, 0.82, 0, 0.45))
  else
    -- The group buttons and the rule start after the labels (or at the edge).
    local left, tilesX = compact and PAD or LABELS_X, compact and PAD or TILES_X
    local right = tilesX + ROWS
    -- The row of buttons from y; returns where the next piece starts.
    local function Buttons(y)
      if not shown[1] then return y end
      if bottom then y = y + 2 end
      for i, b in ipairs(shown) do
        local bw = (right - left - (#shown - 1) * GAP) / #shown
        At(b, "TOPLEFT", left + (i - 1) * (bw + GAP), y, bw, ACTION_H)
      end
      At(buttonsLine, "TOPLEFT", left, bottom and y - 6 or y + ACTION_H + 4, right - left, 1)
      return y + ACTION_H + (bottom and 0 or 9)
    end
    -- The TARGET and GROUND rows from y; returns where they end.
    local function Rows(y)
      for row = 1, 2 do
        At(labels[row], "LEFT", LABELS_X, y + TILE / 2)
        for i, b in ipairs(tiles[row]) do At(b, "TOPLEFT", tilesX + (i - 1) * (TILE + GAP), y) end
        if row == 1 then At(rule, "TOPLEFT", left, y + TILE + 3, right - left, 1) end
        y = y + TILE + 7
      end
      return y - 7
    end
    local y
    if bottom then
      y = Rows(PAD)
      if shown[1] then y = Buttons(y + 7) end
    else
      y = Rows(Buttons(PAD))
    end
    w, h = right + PAD, y + PAD
    At(logo, "TOPLEFT", PAD, h / 2 - 23)
    At(logoLine, "TOPLEFT", LABELS_X - 10, PAD, 1, h - 2 * PAD)
    rule:SetGradient("HORIZONTAL", CreateColor(1, 0.82, 0, 0.45), CreateColor(1, 0.82, 0, 0.05))
  end
  bar:SetSize(w, h)
end

-- New solid rectangle on bar, colored (placed by Layout).
local function Rect(r, g, b, a)
  local t = bar:CreateTexture(nil, "BORDER")
  t:SetColorTexture(r, g, b, a)
  return t
end

-- Gold label for row (1 TARGET, 2 GROUND), placed by Layout.
local function Label(text, row)
  local fs = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetText(text)
  labels[row] = fs
end

-- Tile button (with template, if given) number i (1 to 9) of row (1 TARGET,
-- 2 GROUND), with a faint square behind it when square is set.
local function Tile(template, i, row, square)
  local b = CreateFrame("Button", nil, bar, template)
  b:SetSize(TILE, TILE)
  tiles[row][i] = b
  if square then
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.05)
  end
  b:SetHighlightTexture(WHITE)
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
  return b
end

-- Grey x tile ending row (1 TARGET, 2 GROUND).
local function ClearTile(template, row)
  local b = Tile(template, 9, row, true)
  local x = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  x:SetPoint("CENTER", 0, 1)
  x:SetText("x")
  x:SetTextColor(0.6, 0.6, 0.6)
  return b
end

-- Group button for key (see BAR_BUTTONS), added after the others, showing
-- text (or narrow, its icon alone, in the compact vertical bar): left to
-- right in the top row, or stacked (placed by Layout). Returns the button
-- and its entry in actions.
local function Action(key, text, narrow)
  local b = CreateFrame("Button", nil, bar, "BackdropTemplate")
  local entry = { key, b, text, narrow }
  actions[#actions + 1] = entry
  b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b:SetBackdropColor(0.12, 0.1, 0.06, 1)
  b:SetBackdropBorderColor(LINE[1], LINE[2], LINE[3], 1)
  b:SetHighlightTexture(WHITE)
  b:GetHighlightTexture():SetVertexColor(1, 0.82, 0, 0.12)
  b:SetNormalFontObject("GameFontNormalSmall")
  b:SetText(text)
  return b, entry
end

-- Makes secure button b use the game's raidtarget action on your target.
local function TargetMark(b)
  -- Up and down, like the ground tiles: secure buttons act on whichever the
  -- game's "cast on key down" setting picks.
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type", "raidtarget")
  b:SetAttribute("unit", "target")
end

-- Sets the bar's visibility state driver (out of combat only). In a group the
-- bar is hidden unless you lead or assist: raid marks, ready checks and role
-- polls are theirs to run. Macro conditionals can't test for leader or
-- assistant, so that part is checked here on roster changes; the driver then
-- follows the group and raid options, in combat too.
local function SetVisibility()
  local state
  if not db.barOn or (IsInGroup() and not ns.IsLead("player")) then
    state = "hide"
  elseif db.barRaidOnly and db.barGroupOnly then
    state = "[group] show; hide"
  elseif db.barRaidOnly then
    state = "[group:raid] show; hide"
  elseif db.barGroupOnly then
    state = "[group:raid] hide; [group] show; hide" -- [group] is true in a raid too
  else
    state = "show"
  end
  if state ~= visibility then
    visibility = state
    RegisterStateDriver(bar, "visibility", state)
  end
end

-- Applies every bar setting, or waits for combat to end. Also used by the
-- Mark Bar tab after a change.
function ns.RefreshMarksBar()
  local watch = "|TInterface\\Icons\\INV_Misc_PocketWatch_01:12:12:0:0:64:64:5:59:5:59|t "
  pullEntry[3], pullEntry[4] = watch .. "Pull " .. db.pullSec, watch .. db.pullSec
  pull:SetText(db.barVertical and db.barCompact and pullEntry[4] or pullEntry[3])
  if InCombatLockdown() then
    waiting = true
    return
  end
  waiting = false
  local p = db.barPos
  bar:ClearAllPoints()
  bar:SetPoint(p.point, UIParent, p.point, p.x, p.y)
  Layout()
  bar:SetScale(db.barScale / 100)
  bar:SetAlpha(db.barAlpha / 100)
  grip:SetShown(not db.barLocked)
  SetVisibility()
end

function ns.BuildMarksBar()
  bar = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate, BackdropTemplate")
  bar:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  bar:SetBackdropColor(0.04, 0.04, 0.04, 0.88)
  bar:SetBackdropBorderColor(LINE[1], LINE[2], LINE[3], 1)
  bar:SetMovable(true)
  bar:SetClampedToScreen(true)

  -- Grip: a violet tab just outside the bar's left edge (so locking doesn't
  -- move anything) with the game's move-arrows icon and grip dots. It
  -- brightens under the mouse.
  grip = CreateFrame("Frame", nil, bar, "BackdropTemplate")
  grip:SetPoint("TOPRIGHT", bar, "TOPLEFT", 1, 0)
  grip:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", 1, 0)
  grip:SetWidth(16)
  grip:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  grip:SetBackdropBorderColor(0.75, 0.7, 1, 1)
  local function Shade(bright) grip:SetBackdropColor(0.56, 0.48, 1, bright and 1 or 0.75) end
  Shade(false)
  local arrows = grip:CreateTexture(nil, "ARTWORK")
  arrows:SetSize(16, 16)
  arrows:SetPoint("CENTER")
  arrows:SetTexture("Interface\\Cursor\\UI-Cursor-Move")
  for _, y in ipairs({ 18, 24, -18, -24 }) do -- two rows of dots above and below the arrows
    for _, x in ipairs({ -3, 3 }) do
      local dot = grip:CreateTexture(nil, "ARTWORK")
      dot:SetSize(2, 2)
      dot:SetPoint("CENTER", x, y)
      dot:SetColorTexture(1, 1, 1, 0.85)
    end
  end
  grip:EnableMouse(true)
  grip:RegisterForDrag("LeftButton")
  grip:SetScript("OnDragStart", function()
    if not InCombatLockdown() then bar:StartMoving() end
  end)
  grip:SetScript("OnDragStop", function()
    bar:StopMovingOrSizing()
    local point, _, _, x, y = bar:GetPoint()
    db.barPos = { point = point, x = x, y = y }
  end)
  grip:SetScript("OnEnter", function(self)
    Shade(true)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Move the marks bar", 1, 1, 1)
    GameTooltip:AddLine("Drag this tab. Lock the bar on the Mark Bar tab (/faa) to hide it.", nil, nil, nil, true)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function()
    Shade(false)
    GameTooltip:Hide()
  end)

  -- Logo in a violet ring with "FAA" under it (a button to the options), then
  -- dividers and the rule.
  logo = CreateFrame("Button", nil, bar)
  logo:SetSize(LOGO, LOGO)
  local ring = Oval(logo, 28, 28, 1, 0.56, 0.48, 1, 1)
  ring:SetPoint("CENTER")
  local inner = Oval(logo, 25, 25, 2, 0.08, 0.08, 0.08, 1)
  inner:SetPoint("CENTER")
  local art = logo:CreateTexture(nil, "ARTWORK", nil, 3)
  art:SetSize(22, 22)
  art:SetPoint("CENTER")
  art:SetTexture("Interface\\AddOns\\" .. addonName .. "\\Assets\\icon")
  local name = logo:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  name:SetPoint("TOP", logo, "BOTTOM", 0, 0)
  name:SetText("FAA")
  logo:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  logo:GetHighlightTexture():ClearAllPoints()
  logo:GetHighlightTexture():SetPoint("CENTER")
  logo:GetHighlightTexture():SetSize(30, 30)
  logo:SetScript("OnClick", function() ns.ToggleOptions(db.barLogo) end)
  Tip(logo, "FAA options", "Click to open or close the options.")
  -- Divider after the logo; divider after the group buttons; the gold rule
  -- between TARGET and GROUND.
  logoLine = Rect(LINE[1], LINE[2], LINE[3], 1)
  buttonsLine = Rect(LINE[1], LINE[2], LINE[3], 1)
  rule = Rect(1, 1, 1, 1)

  -- TARGET row.
  Label("TARGET", 1)
  for i, icon in ipairs(TARGETS) do
    local b = Tile("SecureActionButtonTemplate", i, 1, true)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetPoint("TOPLEFT", 2, -2)
    t:SetPoint("BOTTOMRIGHT", -2, 2)
    t:SetTexture(EMOJI .. icon)
    -- "set" never toggles the mark off when the target already has it.
    TargetMark(b)
    b:SetAttribute("action1", "set")
    b:SetAttribute("action2", "clear")
    b:SetAttribute("marker", i)
    Tip(b, "Target mark", "Left-click marks your target. Right-click removes its mark.")
  end
  local clear = ClearTile("SecureActionButtonTemplate", 1)
  TargetMark(clear)
  -- Runs securely before each click: no addon code reads your target here.
  -- With no target the unit must be "none": the game skips a secure button's
  -- action when its unit doesn't exist.
  SecureHandlerWrapScript(clear, "OnClick", bar, [[
    if SecureCmdOptionParse("[@target,exists] 1") then
      self:SetAttribute("unit", "target")
      self:SetAttribute("action", "clear")
    else
      self:SetAttribute("unit", "none")
      self:SetAttribute("action", "clear-all")
    end
  ]])
  Tip(clear, "Clear marks", "Removes your target's mark. With no target, removes every target mark.")

  -- GROUND row: each marker's symbol standing on a glowing ring of its color.
  Label("GROUND", 2)
  for i, w in ipairs(WORLD_ORDER) do
    local m = WORLD[w]
    local b = Tile("SecureActionButtonTemplate", i, 2)
    local glow = Oval(b, 28, 13, 1, m[2], m[3], m[4], 0.3)
    glow:SetPoint("BOTTOM", 0, 0)
    local edge = Oval(b, 24, 10, 2, m[2], m[3], m[4], 1)
    edge:SetPoint("CENTER", glow)
    local hole = Oval(b, 18, 6, 3, 0.05, 0.05, 0.05, 1)
    hole:SetPoint("CENTER", glow)
    local t = b:CreateTexture(nil, "ARTWORK", nil, 4)
    t:SetSize(17, 17)
    t:SetPoint("BOTTOM", glow, "CENTER", 0, -1)
    t:SetTexture(EMOJI .. m[1])
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "worldmarker")
    b:SetAttribute("marker", tostring(w))
    b:SetAttribute("action1", "set")
    b:SetAttribute("action2", "clear")
    Tip(b, "World marker", "Left-click, then click the ground to place it. Right-click removes it.")
  end
  local none = ClearTile("SecureActionButtonTemplate", 2)
  -- The world marker action's "clear" with no marker removes every one.
  none:RegisterForClicks("AnyUp", "AnyDown")
  none:SetAttribute("type", "worldmarker")
  none:SetAttribute("action", "clear")
  Tip(none, "Remove all world markers")

  -- Group buttons: Ready, Buffs, Set Roles, Pull.
  local readyIcon = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t"
  local ready = Action("ready", readyIcon .. " Ready", readyIcon)
  ready:SetScript("OnClick", function()
    -- The game blocks ready checks while it locks chat messaging (boss encounters).
    if C_ChatInfo.InChatMessagingLockdown() then
      ns.Print("A ready check can't be started during a boss encounter.")
    else
      DoReadyCheck()
    end
  end)
  Tip(ready, "Ready check", "Group leader or raid assistant.")
  local buffsIcon = "|TInterface\\Icons\\Spell_Holy_WordFortitude:12:12:0:0:64:64:5:59:5:59|t"
  local buffs = Action("buffs", buffsIcon .. " Buffs", buffsIcon)
  buffs:SetScript("OnClick", function() ns.OpenBuffCheck() end)
  Tip(buffs, "Buff Inspection", "Everyone's ready answer and buffs.")
  local rolesIcon = "|T" .. EMOJI .. "tank:12|t"
  local roles = Action("roles", rolesIcon .. " Set Roles", rolesIcon)
  roles:SetScript("OnClick", function() InitiateRolePoll() end)
  Tip(roles, "Set Roles", "Asks everyone in the group to choose their role. Group leader or raid assistant.")
  pull, pullEntry = Action("pull", "", "")
  pull:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  pull:SetScript("OnClick", function(_, button)
    C_PartyInfo.DoCountdown(button == "RightButton" and 0 or db.pullSec)
  end)
  Tip(pull, "Pull timer", "Left-click starts the countdown. Right-click cancels it.")

  ns.On("PLAYER_REGEN_ENABLED", function()
    if waiting then ns.RefreshMarksBar() end
  end)
  -- Joining or leaving, or gaining or losing lead or assist.
  ns.On("GROUP_ROSTER_UPDATE", function()
    if InCombatLockdown() then waiting = true else SetVisibility() end
  end)
  -- Countdown sounds. "Master" so they play even with sound effects off.
  local ticks = {}
  local playing -- handle of the last countdown sound
  -- Plays sound, cutting off the one before: the raid warning sound lasts
  -- over a second, and the game skips a sound that is still playing.
  local function Play(sound)
    if playing then StopSound(playing) end
    playing = select(2, PlaySound(sound, "Master"))
  end
  local function StopTicks()
    for _, t in ipairs(ticks) do t:Cancel() end
    wipe(ticks)
  end
  ns.On("START_PLAYER_COUNTDOWN", function(_, timeRemaining)
    StopTicks()
    if not db.pullSound then return end
    Play(SOUNDKIT.RAID_WARNING)
    if issecretvalue(timeRemaining) then return end
    for left = 5, 1, -1 do
      if left < timeRemaining then
        local sound = left <= 3 and SOUNDKIT.RAID_WARNING or SOUNDKIT.UI_BATTLEGROUND_COUNTDOWN_TIMER
        ticks[#ticks + 1] = C_Timer.NewTimer(timeRemaining - left, function() Play(sound) end)
      end
    end
  end)
  ns.On("CANCEL_PLAYER_COUNTDOWN", StopTicks)
  ns.RefreshMarksBar()
end
