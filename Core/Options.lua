local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Options window
-- Laid out like WU - Warrior Utilities' options page in its Standard look: the
-- game's dialog frame, a header band with the logo, name, version and the
-- Version Check, Change Log and About buttons, a sidebar on the left that
-- picks the tab, and pages that read like a short readme (gold headings with a
-- rule, then text and settings). Tabs, by group (groups fold up): General
-- (slash commands, the minimap icon and its clicks); under Raid Tools, Notes
-- (the note editor, with a Help panel for Markdown), Visual Maps (the boss
-- room planner, see Maps.lua), Invites, Auto Set (master
-- loot, raid assistants, main tanks), Inspection (Buff and Gear Inspection,
-- with a panel for custom consumables), Cooldowns (the raid cooldown tracker
-- and what it tracks), Logging, Import/Export (copy notes and maps out as text, paste
-- them in, delete many at once); then Mark Bar (marks bar, pull timer), Auto
-- Mark (modifier-click marking and its settings), under Enemy Frames, General
-- and Config (the enemies you fight); then Instance Tracker and Looter
-- (session gold tracker, see Looter.lua). The header's About button opens what
-- FAA does and the Discord link, and Version Check the list of the group's FAA
-- and DBM versions (see Versions.lua). It is its own window, opened and closed
-- with /faa or the minimap icon, so it opens in combat too. Settings that
-- change secure frames wait for combat to end where they are applied (see
-- MarksBar.lua). The header reads the version from the TOC. Drag its bottom
-- right corner to scale it (see ns.Scalable).
-- SavedVariables: optScale, minimapOff, minimapLeft, minimapRight, minimapShiftLeft,
--   minimapShiftRight, navFolded, inviteOn, inviteWords, inviteExact, inviteFrom,
--   inviteRaid, acceptFrom, mlConvert, mlAuto, mlList, asstOn, asstRanks, asstList,
--   tankOn, notes, barOn, barGroupOnly, barRaidOnly,
--   barLocked, barScale, barLogo, barVertical, barCompact, barButtonsBottom, barHide, barAlpha,
--   pullSec, pullSound, buffWindow, buffOpen, buffClose, buffFood, buffFlask, buffElixir,
--   buffWeapon, buffEither, buffElixirs, buffCustom, buffSets, amMarks, amModifier, amEnemies, amResetCombat, amResetIdle, amRules,
--   cdOn, cdGroupOnly, cdLocked, cdCompact, cdTrack,
--   itOn, itMsg, itLimit, itKeep, itStats, itStatHide, itReset, itTradeMsg, lootModern, lootAH, lootAuto, lootKeep, logOn,
--   logDungeons, and Enemy Frames' (see EnemyFrames.lua)
--------------------------------------------------------------------------------
local WIDTH, HEIGHT, NAV_W, HEAD_H = 840, 640, 150, 40
local WHITE = "Interface\\Buttons\\WHITE8X8"
-- Window colors as RRGGBB: header and sidebar backgrounds, rule lines, the
-- selected sidebar row, muted text, the accent (headings, bullets) and the
-- logo's violet (the ring around the logo).
local COLORS = { header = "141414", nav = "0a0a0a", border = "5a4a2a", active = "3a3118",
  muted = "a0a0a0", accent = "ffd100", logo = ns.ACCENT }
-- Note icons by group (see Markdown.lua), for the help and the editor's
-- Icons menu.
local ICON_GROUPS = {
  { "Raid icons", { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" } },
  { "Roles", { "tank", "healer", "melee", "ranged" } },
  { "Classes", { "warrior", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid" } },
}
local EMOJI = "Interface\\AddOns\\" .. addonName .. "\\Assets\\Emoji\\"

-- Border and background of the text boxes and lists.
local BOX = { bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
  insets = { left = 3, right = 3, top = 3, bottom = 3 } }
-- The game's dark dialog frame, for the window and its side panels.
local DIALOG = { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", tile = true, tileSize = 32,
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32,
  insets = { left = 11, right = 11, top = 11, bottom = 11 } }
local opt, Select

-- r, g, b (0 to 1) and alpha a (1 when nil) for one of COLORS.
local function RGB(name, a)
  local hex = COLORS[name]
  return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a or 1
end

-- Opens the options window (on tab, a key of TABS, when given), or closes it
-- if open. Used by /faa, the minimap icon and the marks bar's logo.
function ns.ToggleOptions(tab)
  if opt:IsShown() then
    opt:Hide()
  else
    opt:Show()
    if tab then Select(tab) end
  end
end

-- Opens the options window on tab (a key of TABS).
function ns.OpenOptions(tab)
  opt:Show()
  Select(tab)
end

function ns.BuildOptions()
  -- Named so Escape can close it (UISpecialFrames holds frame names).
  opt = CreateFrame("Frame", "FAAOptionsFrame", UIParent, "BackdropTemplate")
  opt:SetSize(WIDTH, HEIGHT)
  opt:SetPoint("CENTER")
  opt:SetFrameStrata("HIGH")
  opt:SetToplevel(true)
  opt:SetClampedToScreen(true)
  opt:SetBackdrop(DIALOG)
  opt:EnableMouse(true)
  opt:SetMovable(true)
  opt:RegisterForDrag("LeftButton")
  opt:SetScript("OnDragStart", opt.StartMoving)
  opt:SetScript("OnDragStop", opt.StopMovingOrSizing)
  opt:Hide()
  tinsert(UISpecialFrames, "FAAOptionsFrame")
  ns.Scalable(opt, "optScale")
  local close = CreateFrame("Button", nil, opt, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -4)
  local INSET = 11

  -- Header: a band across the top with the logo in a circle ringed in violet,
  -- the name and the version (read from the TOC so it is only set in one place).
  local head = opt:CreateTexture(nil, "BACKGROUND", nil, 1)
  head:SetPoint("TOPLEFT", INSET, -INSET)
  head:SetPoint("TOPRIGHT", -INSET, -INSET)
  head:SetHeight(HEAD_H - INSET)
  head:SetColorTexture(RGB("header"))
  local headLine = opt:CreateTexture(nil, "BORDER")
  headLine:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
  headLine:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT")
  headLine:SetHeight(1)
  headLine:SetColorTexture(RGB("border"))
  -- Returns a texture size px across on opt, cut to a circle by a mask.
  local function Circle(size, layer)
    local tex = opt:CreateTexture(nil, layer)
    tex:SetSize(size, size)
    local mask = opt:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(tex)
    tex:AddMaskTexture(mask)
    return tex
  end
  local ring = Circle(30, "ARTWORK")
  ring:SetPoint("LEFT", head, "LEFT", 12, 0)
  ring:SetColorTexture(RGB("logo"))
  local inner = Circle(27, "ARTWORK")
  inner:SetPoint("CENTER", ring)
  inner:SetColorTexture(RGB("header"))
  local logo = opt:CreateTexture(nil, "OVERLAY")
  logo:SetSize(24, 24)
  logo:SetPoint("CENTER", ring)
  logo:SetTexture("Interface\\AddOns\\" .. addonName .. "\\Assets\\icon")
  local title = opt:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("LEFT", ring, "RIGHT", 8, 0)
  title:SetTextColor(1, 1, 1)
  title:SetText("FAA")
  local subtitle = opt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  subtitle:SetPoint("LEFT", title, "RIGHT", 8, 0)
  subtitle:SetText("Forever Admin Assistant")
  subtitle:SetTextColor(RGB("muted"))
  local version = opt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  version:SetPoint("LEFT", subtitle, "RIGHT", 10, 0)
  version:SetText("v" .. C_AddOns.GetAddOnMetadata(addonName, "Version"))
  version:SetTextColor(RGB("muted"))

  ------------------------------------------------------------------------------
  -- Pages: one per tab, picked by the sidebar (built at the end). Version
  -- Check, the change log and About are pages too, opened by the header's buttons.
  ------------------------------------------------------------------------------
  local TABS = ns.TABS
  local pages = {}
  local function NewPage(key)
    local p = CreateFrame("Frame", nil, opt)
    p:SetPoint("TOPLEFT", NAV_W + 18, -HEAD_H - 14)
    p:SetPoint("BOTTOMRIGHT", -18, 16)
    pages[key] = p
    return p
  end
  for _, info in ipairs(TABS) do NewPage(info[1]) end

  -- Header button that opens page key, its right edge x px from the header's.
  local function HeadButton(text, key, x)
    local b = CreateFrame("Button", nil, opt, "UIPanelButtonTemplate")
    b:SetSize(110, 22)
    b:SetText(text)
    b:SetPoint("RIGHT", head, "RIGHT", x, 0)
    b:SetScript("OnClick", function() Select(key) end)
  end
  HeadButton("About", "about", -40)
  HeadButton("Change Log", "changelog", -156)
  HeadButton("Version Check", "versions", -272)

  ------------------------------------------------------------------------------
  -- Page builders
  -- Begin(page) starts a page or a column; each piece is then anchored under
  -- the last one placed.
  ------------------------------------------------------------------------------
  local page, prev

  local function Begin(p) page, prev = p, nil end

  -- Splits p into two side-by-side columns 16 px apart; returns left, right.
  local function Columns(p)
    local left = CreateFrame("Frame", nil, p)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -8, 0)
    local right = CreateFrame("Frame", nil, p)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMLEFT", p, "BOTTOM", 8, 0)
    return left, right
  end

  -- Anchors region under the previous one (gap pixels down, x pixels in). A
  -- stretched region also reaches the page's right edge, so text wraps there.
  local function Place(region, gap, x, stretch)
    if prev then
      region:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", x or 0, -gap)
    else
      region:SetPoint("TOPLEFT", 4, -4)
    end
    if stretch then region:SetPoint("RIGHT", page, "RIGHT", -4, 0) end
    prev = region
  end

  -- White text for names the player looks for on screen (keys, settings).
  local function Key(text) return "|cffffffff" .. text .. "|r" end

  local function Heading(text)
    local fs = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    fs:SetTextColor(RGB("accent"))
    Place(fs, 18, 0, true)
    local rule = page:CreateTexture(nil, "ARTWORK")
    rule:SetHeight(1)
    rule:SetColorTexture(RGB("accent", 0.35))
    Place(rule, 4, 0, true)
  end

  -- Body text wrapped to the page width; returns the font string.
  local function Text(text, gap, x)
    local fs = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetJustifyH("LEFT")
    fs:SetSpacing(4)
    fs:SetText(text)
    Place(fs, gap or 8, x, true)
    return fs
  end

  -- A bulleted list: each line its own paragraph, indented, with an
  -- accent-colored bullet hanging to its left so wrapped lines line up.
  local function Bullets(lines)
    for i, line in ipairs(lines) do
      local fs = Text(line, i == 1 and 8 or 5, i == 1 and 14 or 0)
      local dot = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      dot:SetPoint("TOPRIGHT", fs, "TOPLEFT", -5, 0)
      dot:SetText("|cff" .. COLORS.accent .. "\226\128\162|r")
    end
    -- An empty line back at the left edge, for whatever comes next.
    local back = page:CreateTexture(nil, "ARTWORK")
    back:SetHeight(1)
    Place(back, 0, -14, true)
  end

  -- Smaller grey text for side notes.
  local function Note(text)
    Text(text, 6):SetTextColor(RGB("muted"))
  end

  -- One slash command in the accent color (w px wide, 110 when nil), then its
  -- description on one line that ends at the page's right edge.
  local function Command(cmd, desc, w)
    local c = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c:SetWidth(w or 110)
    c:SetJustifyH("LEFT")
    c:SetText(cmd)
    c:SetTextColor(RGB("accent"))
    local d = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    d:SetPoint("LEFT", c, "RIGHT", 8, 0)
    d:SetPoint("RIGHT", page, "RIGHT", -4, 0)
    d:SetJustifyH("LEFT")
    d:SetWordWrap(false)
    d:SetText(desc)
    Place(c, 6)
  end

  -- Setting controls. Each has a label and a Draw method that draws it from
  -- db. All are redrawn when their page shows and after any of them changes,
  -- so a control whose disabled() returns true is greyed out as soon as the
  -- setting it depends on changes.
  local controls = {}
  local function RefreshControls()
    for _, c in ipairs(controls) do
      local off = c.disabled and c.disabled()
      c:SetEnabled(not off)
      c.label:SetFontObject(off and "GameFontDisable" or "GameFontHighlight")
      c:Draw()
    end
  end

  -- For settings that are read when they are used, so a change needs nothing
  -- else applied.
  local function Nothing() end

  -- Every control's label starts this far right of the page's left edge.
  local LABEL_X = 26

  -- Places control under the previous piece with its left edge indent pixels
  -- from the page's left edge, gives it a label at LABEL_X and adds it to
  -- controls.
  local function AddControl(control, label, indent, disabled)
    control.disabled, control.indent = disabled, indent
    control.label = control:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    control.label:SetPoint("LEFT", control, "LEFT", LABEL_X - indent, 0)
    control.label:SetText(label)
    control:SetScript("OnShow", RefreshControls)
    Place(control, 6, indent - (prev and prev.indent or 0))
    controls[#controls + 1] = control
  end

  -- Checkbox drawn from get(); set(checked) runs after a click.
  local function Check(label, get, set, disabled)
    local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    function cb:Draw() self:SetChecked(get()) end
    cb:SetScript("OnClick", function(self)
      set(self:GetChecked())
      RefreshControls()
    end)
    -- The checkbox art has a few transparent pixels around the box, so -4
    -- lines the box up with the text above.
    AddControl(cb, label, -4, disabled)
  end

  -- Checkbox for db[key] (true when checked); apply runs after a click.
  local function Toggle(label, key, apply, disabled)
    Check(label, function() return db[key] end, function(on)
      db[key] = on
      apply()
    end, disabled)
  end

  -- Number setting db[key], from low to high in steps of step: the label, then
  -- - and + buttons with the value between them, starting x px from the
  -- control's left (as Choice's x, so they line up with dropdowns). apply runs
  -- after a change.
  local function Stepper(label, key, low, high, step, apply, disabled, x)
    local st = CreateFrame("Frame", nil, page)
    st:SetSize(26, 26)
    local value = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetWidth(30)
    local function StepButton(text, dir)
      local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
      b:SetSize(24, 22)
      b:SetText(text)
      b:SetScript("OnClick", function()
        db[key] = math.min(high, math.max(low, db[key] + dir * step))
        apply()
        RefreshControls()
      end)
      return b
    end
    local minus, plus = StepButton("-", -1), StepButton("+", 1)
    function st:Draw() value:SetText(db[key]) end
    function st:SetEnabled(on)
      minus:SetEnabled(on)
      plus:SetEnabled(on)
      value:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
    end
    AddControl(st, label, -4, disabled)
    minus:SetPoint("LEFT", st, "LEFT", x, 0)
    value:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    plus:SetPoint("LEFT", value, "RIGHT", 2, 0)
  end

  -- Dropdown for db[key], one of the ns.LISTS[key] choices (see Core.lua).
  -- apply runs after a pick.
  -- x and w: where the dropdown starts (px from the control's left, 214 when
  -- nil) and its width (170 when nil), for narrow columns.
  local function Choice(label, key, apply, disabled, x, w)
    local ch = CreateFrame("Frame", nil, page)
    ch:SetSize(26, 26)
    local dd = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
    dd:SetWidth(w or 170)
    dd:SetupMenu(function(_, root)
      for _, o in ipairs(ns.LISTS[key]) do
        root:CreateRadio(o[2], function() return db[key] == o[1] end, function()
          db[key] = o[1]
          apply()
          RefreshControls()
        end)
      end
    end)
    -- Regenerating the menu updates the shown choice.
    function ch:Draw() dd:GenerateMenu() end
    function ch:SetEnabled(on) dd:SetEnabled(on) end
    AddControl(ch, label, -4, disabled)
    dd:SetPoint("LEFT", ch, "LEFT", x or 214, 0)
  end

  -- One-line text box drawn from get(); set(text) runs when it loses focus
  -- (Enter or a click elsewhere). Escape puts the saved text back. x and w:
  -- where the box starts (220 when nil) and its width (240 when nil).
  local function Input(label, get, set, disabled, x, w)
    local c = CreateFrame("Frame", nil, page)
    c:SetSize(26, 26)
    local eb = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    eb:SetSize(w or 240, 20)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEnterPressed", eb.ClearFocus)
    eb:SetScript("OnEscapePressed", function(self)
      self:SetText(get())
      self:ClearFocus()
    end)
    eb:SetScript("OnEditFocusLost", function(self)
      set(self:GetText())
      RefreshControls()
    end)
    function c:Draw()
      if not eb:HasFocus() then eb:SetText(get()) end
    end
    function c:SetEnabled(on) eb:SetEnabled(on) end
    AddControl(c, label, -4, disabled)
    eb:SetPoint("LEFT", c, "LEFT", x or 220, 0)
  end

  -- Button placed under the previous piece, lined up with the labels.
  local function Action(text, onClick, w)
    local b = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    b:SetSize(w or 200, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    b.indent = 0
    Place(b, 10, prev and prev.indent and -prev.indent or 0)
    return b
  end

  -- Who to send to: the name typed in box, or your target when it is empty.
  -- With neither, says so in chat (what: the thing being sent) and returns nil.
  local function Recipient(box, what)
    local name = strtrim(box:GetText())
    if name == "" then name = UnitIsPlayer("target") and ns.FullName("target") or nil end
    if not name then ns.Print("Type a first and last name, or target a player, to send " .. what .. ".") end
    return name
  end

  -- New panel beside the options window with a title and a close button, so it
  -- can stay open while you use page p; it closes with that page. Returns it,
  -- hidden.
  local function SidePanel(p, text)
    local panel = CreateFrame("Frame", nil, p, "BackdropTemplate")
    panel:SetSize(360, HEIGHT)
    panel:SetPoint("TOPLEFT", opt, "TOPRIGHT", -4, 0)
    panel:SetBackdrop(DIALOG)
    panel:EnableMouse(true)
    panel:Hide()
    p:HookScript("OnHide", function() panel:Hide() end)
    CreateFrame("Button", nil, panel, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -2, -4)
    local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:SetPoint("TOPLEFT", 22, -20)
    fs:SetText(text)
    panel.title = fs
    return panel
  end

  -- Multi-line text box with a border and a scroll bar on parent. onChange
  -- (text) runs on every change the player types. Returns the border frame
  -- (to place and size) and the edit box.
  local function MultiEdit(parent, onChange)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetBackdrop(BOX)
    box:SetBackdropColor(0, 0, 0, 0.5)
    box:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
    local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", -28, 8)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(0)
    eb:SetFontObject(ChatFontNormal)
    eb:SetSize(100, 20)
    sf:SetScrollChild(eb)
    sf:SetScript("OnSizeChanged", function(_, w) eb:SetWidth(w) end)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    eb:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged)
    eb:SetScript("OnUpdate", function(self, elapsed) ScrollingEdit_OnUpdate(self, elapsed, sf) end)
    eb:SetScript("OnTextChanged", function(self, user)
      ScrollingEdit_OnTextChanged(self, sf)
      if user then onChange(self:GetText()) end
    end)
    -- A click on the empty area under the text puts the cursor in the box.
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() eb:SetFocus() end)
    return box, eb
  end

  ------------------------------------------------------------------------------
  -- About: what FAA does and the Discord link.
  ------------------------------------------------------------------------------
  Begin(NewPage("about"))
  Heading("About")
  Text("Raid admin tools for WoW: Forever. Pick a tab on the left:")
  Bullets({
    Key("Notes") .. ": write raid notes in Markdown (" .. Key("Help") .. " there shows how), share them with the"
      .. " raid or a player.",
    Key("Visual Maps") .. ": plan each raid boss on a map of its room, and share the plan with the raid.",
    Key("Invites") .. ": invite players who whisper a keyword, and accept invites from guild or friends.",
    Key("Auto Set") .. ": master looter, raid assistants and main tanks set for you when you lead a raid.",
    Key("Inspection") .. ": Buff Inspection and Gear Inspection.",
    Key("Cooldowns") .. ": a window showing who has battle res, Reincarnation, Soulstone and other raid"
      .. " cooldowns ready.",
    Key("Logging") .. ": combat logging turned on in raids.",
    Key("Import/Export") .. ": copy notes and maps out as text, paste them in, and delete many at once.",
    Key("Mark Bar") .. ": marks bar and pull timer.",
    Key("Auto Mark") .. ": mark mobs by clicking them with a key held.",
    Key("Enemy Frames") .. ": a list of the enemies you're fighting, colored by who has each one.",
    Key("Instance Tracker") .. ": a log of your runs, characters and trades, and your runs left this hour.",
    Key("Looter") .. ": how much gold you make in a session, from coins, quest gold and looted items.",
    Key("Version Check") .. " (top right): who in your group has FAA, DBM and PallyPower, and whose is"
      .. " out of date.",
  })
  Heading("Bugs, features and questions")
  Text("Join the FAA Discord:")
  -- Addons can't open links, so the link sits in a box to copy from. Typing
  -- puts it back, and clicking selects it all for Ctrl+C. The template's art
  -- reaches 6 px left of the box, hence the offsets.
  local DISCORD = "https://discord.gg/Xja4mR87Bk"
  local link = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
  link:SetSize(240, 20)
  link:SetAutoFocus(false)
  link:SetText(DISCORD)
  link:SetCursorPosition(0)
  link:SetScript("OnTextChanged", function(self, user)
    if user then
      self:SetText(DISCORD)
      self:HighlightText()
    end
  end)
  link:SetScript("OnEditFocusGained", link.HighlightText)
  link:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
  link:SetScript("OnEnterPressed", link.ClearFocus)
  link:SetScript("OnEscapePressed", link.ClearFocus)
  Place(link, 6, 6)
  Text("Click the link, then press Ctrl+C to copy.", 6, -6)

  ------------------------------------------------------------------------------
  -- General: slash commands (left) and the minimap icon (right).
  ------------------------------------------------------------------------------
  do
    local left, right = Columns(pages.general)
    Begin(left)
    Heading("Slash commands")
    Command("/faa", "Open or close this window", 90)
    Command("/faa notes", "Open or close the notes", 90)
    Command("/faa maps", "Open or close the maps", 90)
    Command("/faa inspect", "Gear Inspection", 90)
    Command("/faa buffs", "Buff Inspection", 90)
    Command("/faa ml", "Set the master looter now", 90)
    Command("/faa tanks", "Choose main tanks", 90)
    Command("/faa cd", "Turn cooldowns on or off", 90)
    Command("/faa runs", "Open or close Instance Tracker", 90)
    Command("/faa enemies", "Turn Enemy Frames on or off", 90)
    Command("/faa pull 10", "Pull timer (0 cancels)", 90)
    Begin(right)
    Heading("Minimap icon")
    Check("Show minimap icon", function() return not db.minimapOff end, function(on)
      db.minimapOff = not on
      ns.RefreshMinimap()
    end)
    for _, click in ipairs(ns.MINIMAP_CLICKS) do
      Choice(click[2], click[1], Nothing, function() return db.minimapOff end, 150, 150)
    end
  end

  ------------------------------------------------------------------------------
  -- Invites
  ------------------------------------------------------------------------------
  Begin(pages.invites)
  Heading("Auto-invite")
  Text("Players who whisper you a keyword are invited, if they are allowed below and you can invite"
    .. " (you aren't in a group, or you lead it, or you assist in a raid).")
  local function InviteOff() return not db.inviteOn end
  Toggle("Invite players who whisper a keyword", "inviteOn", Nothing)
  Input("Keywords (comma separated)", function() return table.concat(db.inviteWords, ", ") end, function(text)
    local words = {}
    for word in text:gmatch("[^,]+") do
      word = strtrim(word):lower()
      if word ~= "" then words[#words + 1] = word end
    end
    db.inviteWords = words
  end, InviteOff)
  Toggle("Whole whisper must match a keyword", "inviteExact", Nothing, InviteOff)
  Choice("Who can use them", "inviteFrom", Nothing, InviteOff)
  Toggle("Make a raid when the party is full (when you lead it)", "inviteRaid", Nothing, InviteOff)
  Text(Key("Whole whisper must match") .. " off invites anyone whose whisper contains a keyword anywhere."
    .. " Friends are your character and Battle.net friends.")
  Heading("Auto-accept")
  Choice("Accept group invites from", "acceptFrom", Nothing)
  Text("Invites from anyone else still show the game's usual popup.")

  ------------------------------------------------------------------------------
  -- Auto Set: master loot (left); raid assistants and main tanks (right).
  ------------------------------------------------------------------------------
  -- Box for the list of names db[key], one per line, h px tall.
  local function NameList(key, h)
    local box, edit = MultiEdit(page, function(text)
      local names = {}
      for name in text:gmatch("[^\r\n]+") do
        name = strtrim(name)
        if name ~= "" then names[#names + 1] = name end
      end
      db[key] = names
    end)
    box:SetHeight(h)
    Place(box, 8, 0, true)
    box:SetScript("OnShow", function()
      if not edit:HasFocus() then edit:SetText(table.concat(db[key], "\n")) end
    end)
  end

  local left, right = Columns(pages.loot)
  Begin(left)
  Heading("Master loot")
  Toggle("Auto Enable Master Loot", "mlConvert", Nothing)
  Toggle("Auto Set Master Looter", "mlAuto", Nothing, function() return not db.mlConvert end)
  Bullets({
    Key("Auto Enable Master Loot") .. ": when your party becomes a raid you lead, loot switches to Master"
      .. " Looter, with you as looter.",
    Key("Auto Set Master Looter") .. ": gives it to the first person below who is in the raid and online. If"
      .. " no one is, FAA asks you to pick.",
  })
  Note("Priority list, one name per line:")
  NameList("mlList", 130)
  Action("Set master looter now", ns.AssignMasterLooter)
  Heading("Names in these lists")
  Note("Write First Last. A first name alone matches the first raider with that first name. FAA only sets"
    .. " roles while you lead a raid.")

  Begin(right)
  Heading("Raid assistants")
  Toggle("Auto Set Raid Assistants", "asstOn", ns.ApplyAutoRoles)
  Note("Everyone in the guild ranks you pick, and everyone on the list below.")
  -- Guild ranks: a button with a menu of your guild's ranks to tick, and the
  -- picked ones written beside it.
  local rankButton
  local rankText = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local function DrawRanks()
    local names = {}
    for i = 1, IsInGuild() and GuildControlGetNumRanks() or 0 do
      if db.asstRanks[i] then names[#names + 1] = GuildControlGetRankName(i) end
    end
    rankText:SetText(names[1] and table.concat(names, ", ") or "|cff" .. COLORS.muted .. "None picked|r")
  end
  rankButton = Action("Guild ranks", function(self)
    MenuUtil.CreateContextMenu(self, function(_, root)
      if not IsInGuild() then
        root:CreateTitle("You aren't in a guild.")
        return
      end
      for i = 1, GuildControlGetNumRanks() do
        root:CreateCheckbox(GuildControlGetRankName(i), function() return db.asstRanks[i] end, function()
          db.asstRanks[i] = not db.asstRanks[i] or nil
          DrawRanks()
          ns.ApplyAutoRoles()
        end)
      end
    end)
  end, 120)
  rankText:SetPoint("LEFT", rankButton, "RIGHT", 10, 0)
  rankText:SetPoint("RIGHT", page, "RIGHT", -4, 0)
  rankText:SetJustifyH("LEFT")
  rankText:SetWordWrap(false)
  rankButton:SetScript("OnShow", DrawRanks)
  Note("Names, one per line:")
  NameList("asstList", 90)

  Heading("Main tanks")
  Toggle("Prompt to Set Main Tanks", "tankOn", ns.ApplyAutoRoles)
  Note("Opens a window listing the raid when you lead one with no main tank yet: click Set next to each"
    .. " main tank (the game only allows it by clicking).")
  Action("Choose main tanks", ns.OpenMainTanks, 150)

  ------------------------------------------------------------------------------
  -- Notes: the list of notes on the left (filtered by raid), the editor on the
  -- right. Every change is saved as you type.
  ------------------------------------------------------------------------------
  local P = pages.notes
  local LIST_W, X = 190, 206 -- list width; where the editor starts
  local selected, filter -- the note being edited; the raid shown in the list (nil = all)
  local DrawList, LoadNote, DrawPreview

  local filterDD = CreateFrame("DropdownButton", nil, P, "WowStyle1DropdownTemplate")
  filterDD:SetWidth(LIST_W)
  filterDD:SetPoint("TOPLEFT", 0, -2)
  filterDD:SetupMenu(function(_, root)
    root:CreateRadio("All raids", function() return filter == nil end, function()
      filter = nil
      DrawList()
    end)
    for _, raid in ipairs(ns.RaidList()) do
      root:CreateRadio(raid, function() return filter == raid end, function()
        filter = raid
        DrawList()
      end)
    end
  end)

  local listBox = CreateFrame("Frame", nil, P, "BackdropTemplate")
  listBox:SetBackdrop(BOX)
  listBox:SetBackdropColor(0, 0, 0, 0.5)
  listBox:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
  listBox:SetPoint("TOPLEFT", 0, -34)
  listBox:SetPoint("BOTTOMLEFT", 0, 34)
  listBox:SetWidth(LIST_W)
  local listScroll = CreateFrame("ScrollFrame", nil, listBox, "UIPanelScrollFrameTemplate")
  listScroll:SetPoint("TOPLEFT", 6, -6)
  listScroll:SetPoint("BOTTOMRIGHT", -26, 6)
  local listBody = CreateFrame("Frame", nil, listScroll)
  listBody:SetSize(LIST_W - 32, 1)
  listScroll:SetScrollChild(listBody)
  local listRows = {}

  local newNote = CreateFrame("Button", nil, P, "UIPanelButtonTemplate")
  newNote:SetSize(LIST_W, 22)
  newNote:SetPoint("BOTTOMLEFT", 0, 4)
  newNote:SetText("New note")

  -- Editor: title, raid, Markdown text (or its preview) and the share buttons.
  -- Top rows: title; raid (and who shared the note); its Visual Map; a toolbar with the
  -- insert menus on the left and Preview and Help on the right.
  local function Label(text, y)
    local fs = P:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", X, y)
    fs:SetText(text)
  end
  Label("Title", -6)
  local titleBox = CreateFrame("EditBox", nil, P, "InputBoxTemplate")
  titleBox:SetHeight(20)
  titleBox:SetPoint("TOPLEFT", X + 50, -2)
  titleBox:SetPoint("RIGHT", P, "RIGHT", -4, 0)
  titleBox:SetAutoFocus(false)
  titleBox:SetScript("OnEnterPressed", titleBox.ClearFocus)
  titleBox:SetScript("OnEscapePressed", titleBox.ClearFocus)
  Label("Raid", -42)
  local raidBox = CreateFrame("EditBox", nil, P, "InputBoxTemplate")
  raidBox:SetSize(170, 20)
  raidBox:SetPoint("TOPLEFT", X + 50, -38)
  raidBox:SetAutoFocus(false)
  raidBox:SetScript("OnEnterPressed", raidBox.ClearFocus)
  raidBox:SetScript("OnEscapePressed", raidBox.ClearFocus)
  local raidMenu = CreateFrame("Button", nil, P, "UIPanelButtonTemplate")
  raidMenu:SetSize(70, 22)
  raidMenu:SetPoint("LEFT", raidBox, "RIGHT", 8, 0)
  raidMenu:SetText("Raids")
  local from = P:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  from:SetPoint("LEFT", raidMenu, "RIGHT", 14, 0)
  from:SetPoint("RIGHT", P, "RIGHT", -4, 0)
  from:SetJustifyH("LEFT")
  from:SetWordWrap(false)
  from:SetTextColor(RGB("muted"))
  -- The one map that opens with the note. A flat list: the box then shows the
  -- picked boss by itself.
  Label("Map", -78)
  local mapDD = CreateFrame("DropdownButton", nil, P, "WowStyle1DropdownTemplate")
  mapDD:SetWidth(220)
  mapDD:SetPoint("TOPLEFT", X + 45, -72)
  mapDD:SetupMenu(function(_, root)
    root:SetScrollMode(400)
    -- One choice: the boss with encounter ID id, or none.
    local function Add(text, id)
      root:CreateRadio(text, function()
        local boss = ns.NoteBoss(db.notes[selected])
        return (boss and boss.id) == id
      end, function() ns.LinkMap(selected, id) end)
    end
    Add("No map")
    for _, raid in ipairs(ns.MAP_RAIDS) do
      root:CreateTitle(raid.name)
      for _, boss in ipairs(raid.bosses) do Add(boss.name, boss.id) end
    end
  end)
  local mapHint = P:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  mapHint:SetPoint("LEFT", mapDD, "RIGHT", 12, 0)
  mapHint:SetPoint("RIGHT", P, "RIGHT", -4, 0)
  mapHint:SetJustifyH("LEFT")
  mapHint:SetText("Opens with the note, and is sent with it")
  mapHint:SetTextColor(RGB("muted"))
  local TOOLBAR_Y = -108
  local helpButton = CreateFrame("Button", nil, P, "UIPanelButtonTemplate")
  helpButton:SetSize(70, 22)
  helpButton:SetPoint("TOPRIGHT", P, "TOPRIGHT", 0, TOOLBAR_Y)
  helpButton:SetText("Help")
  local previewLabel = P:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  previewLabel:SetPoint("RIGHT", helpButton, "LEFT", -16, 0)
  previewLabel:SetText("Preview")
  local preview = CreateFrame("CheckButton", nil, P, "UICheckButtonTemplate")
  preview:SetSize(26, 26)
  preview:SetPoint("RIGHT", previewLabel, "LEFT", -2, 0)

  -- Markdown help: a panel beside the options window, so it can stay open
  -- while you write. Help opens and closes it; it closes with the Notes tab.
  -- Each section is a table: what you type (on a faint chip) and what you get.
  local help = SidePanel(P, "Writing notes")
  local helpBody = CreateFrame("Frame", nil, help)
  helpBody:SetPoint("TOPLEFT", 18, -40)
  helpBody:SetPoint("BOTTOMRIGHT", -18, 16)
  helpButton:SetScript("OnClick", function() help:SetShown(not help:IsShown()) end)

  -- One table row: code (what you type) on a chip, then result.
  -- Each row is its own frame so every row starts at the same left edge.
  local function Row(code, result)
    local row = CreateFrame("Frame", nil, page)
    row:SetHeight(14)
    Place(row, 5, 0, true)
    local c = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c:SetPoint("LEFT", 4, 0)
    c:SetWidth(84)
    c:SetJustifyH("LEFT")
    c:SetText(code)
    local chip = row:CreateTexture(nil, "BACKGROUND")
    chip:SetPoint("TOPLEFT", c, "TOPLEFT", -4, 3)
    chip:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 4, -3)
    chip:SetColorTexture(1, 1, 1, 0.07)
    local r = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r:SetPoint("LEFT", c, "RIGHT", 16, 0)
    r:SetPoint("RIGHT", -4, 0)
    r:SetJustifyH("LEFT")
    r:SetWordWrap(false)
    r:SetText(result)
  end

  -- A small gold label (and muted note after it), then names' icons with
  -- their {codes} in a grid four across.
  local function IconGrid(label, names, note)
    local l = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    l:SetJustifyH("LEFT")
    l:SetText(label .. (note and "   |cff" .. COLORS.muted .. note .. "|r" or ""))
    Place(l, 9, 0, true)
    for i = 1, #names, 4 do
      local row = CreateFrame("Frame", nil, page)
      row:SetHeight(18)
      Place(row, 3, 0, true)
      for j = i, math.min(i + 3, #names) do
        local x = (j - i) * 80 + 4
        local tex = row:CreateTexture(nil, "ARTWORK")
        tex:SetSize(16, 16)
        tex:SetPoint("LEFT", x, 0)
        tex:SetTexture(EMOJI .. names[j])
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", tex, "RIGHT", 4, 0)
        fs:SetText("{" .. names[j] .. "}")
      end
    end
  end

  local function Muted(text) return "|cff" .. COLORS.muted .. text .. "|r" end
  Begin(helpBody)
  Heading("Text")
  Row("# Title", "Large heading")
  Row("## Section", "Heading")
  Row("### Part", "Small heading")
  Row("**bold**", "|cffffd100Gold text|r")
  Row("*italic*", "|cff8fc7ffBlue text|r")
  Row("`code`", "|cffa6e3a1Green text|r")
  Heading("Start a line with")
  Row("- item", "Bullet " .. Muted("(2 spaces in to nest)"))
  Row("1. item", "Numbered line")
  Row("> text", "Quote")
  Row("---", "Divider")
  Row("```", "Code block start / end")
  Heading("Icons")
  IconGrid("Raid marks", ICON_GROUPS[1][2], "{rt1}-{rt8} and {x} work too")
  IconGrid("Roles", ICON_GROUPS[2][2])
  IconGrid("Classes", ICON_GROUPS[3][2])
  Heading("Names")
  Text("Group members' names turn their class color. Type " .. Key("First Last")
    .. ", or the first name if it's unique.")

  local editBox, editor = MultiEdit(P, function(text)
    local n = db.notes[selected]
    n.text, n.time = text, time()
    if db.noteShown == selected then ns.DrawNotes() end
  end)
  editBox:SetPoint("TOPLEFT", X, TOOLBAR_Y - 32)
  editBox:SetPoint("BOTTOMRIGHT", 0, 66)

  -- Icons and Raid members menus: each pick is typed into the note at the
  -- cursor (an icon's {code}, or a group member's full name) and saved.
  local function Insert(text)
    if preview:GetChecked() then
      preview:SetChecked(false)
      DrawPreview()
    end
    editor:Insert(text)
    editor:SetFocus()
    local n = db.notes[selected]
    n.text, n.time = editor:GetText(), time()
    if db.noteShown == selected then ns.DrawNotes() end
  end
  local membersButton = CreateFrame("Button", nil, P, "UIPanelButtonTemplate")
  membersButton:SetSize(110, 22)
  membersButton:SetPoint("TOPLEFT", X + 88, TOOLBAR_Y)
  membersButton:SetText("Raid members")
  membersButton:SetScript("OnClick", function(self)
    MenuUtil.CreateContextMenu(self, function(_, root)
      local names = {}
      for _, unit in ipairs(ns.GroupUnits()) do
        local name = ns.FullName(unit)
        local _, class = UnitClass(unit)
        if name and class then names[#names + 1] = { name, C_ClassColor.GetClassColor(class) } end
      end
      table.sort(names, function(a, b) return a[1] < b[1] end)
      root:CreateTitle(IsInGroup() and "Insert a name" or "Not in a group")
      for _, e in ipairs(names) do
        root:CreateButton(e[2]:WrapTextInColorCode(e[1]), function() Insert(e[1]) end)
      end
    end)
  end)
  local iconsButton = CreateFrame("Button", nil, P, "UIPanelButtonTemplate")
  iconsButton:SetSize(80, 22)
  iconsButton:SetPoint("TOPLEFT", X, TOOLBAR_Y)
  iconsButton:SetText("Icons")
  iconsButton:SetScript("OnClick", function(self)
    MenuUtil.CreateContextMenu(self, function(_, root)
      for _, group in ipairs(ICON_GROUPS) do
        local sub = root:CreateButton(group[1])
        for _, name in ipairs(group[2]) do
          local code = "{" .. name .. "}"
          sub:CreateButton("|T" .. EMOJI .. name .. ":16|t  " .. code, function() Insert(code) end)
        end
      end
    end)
  end)

  local previewBox = CreateFrame("Frame", nil, P, "BackdropTemplate")
  previewBox:SetBackdrop(BOX)
  previewBox:SetBackdropColor(0, 0, 0, 0.5)
  previewBox:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
  previewBox:SetAllPoints(editBox)
  previewBox:Hide()
  local previewScroll = CreateFrame("ScrollFrame", nil, previewBox, "UIPanelScrollFrameTemplate")
  previewScroll:SetPoint("TOPLEFT", 8, -8)
  previewScroll:SetPoint("BOTTOMRIGHT", -28, 8)
  local previewBody = CreateFrame("Frame", nil, previewScroll)
  previewBody:SetSize(1, 1)
  previewScroll:SetScrollChild(previewBody)

  -- Bottom rows: show, share and delete; send to one player.
  local function Button(text, w, point, x, y)
    local b = CreateFrame("Button", nil, P, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetPoint(point, P, "BOTTOMLEFT", x, y)
    b:SetText(text)
    return b
  end
  local showButton = Button("Show in window", 130, "BOTTOMLEFT", X, 36)
  local shareButton = Button("Push to Raid", 140, "BOTTOMLEFT", X + 136, 36)
  local deleteButton = Button("Delete", 80, "BOTTOMLEFT", X + 282, 36)
  local sendLabel = P:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  sendLabel:SetPoint("BOTTOMLEFT", X, 10)
  sendLabel:SetText("Send to")
  local nameBox = CreateFrame("EditBox", nil, P, "InputBoxTemplate")
  nameBox:SetSize(150, 20)
  nameBox:SetPoint("LEFT", sendLabel, "RIGHT", 12, 0)
  nameBox:SetAutoFocus(false)
  nameBox:SetScript("OnEnterPressed", nameBox.ClearFocus)
  nameBox:SetScript("OnEscapePressed", nameBox.ClearFocus)
  local sendButton = CreateFrame("Button", nil, P, "UIPanelButtonTemplate")
  sendButton:SetSize(70, 22)
  sendButton:SetPoint("LEFT", nameBox, "RIGHT", 6, 0)
  sendButton:SetText("Send")
  local sendHint = P:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sendHint:SetPoint("LEFT", sendButton, "RIGHT", 8, 0)
  sendHint:SetPoint("RIGHT", P, "RIGHT", -4, 0)
  sendHint:SetJustifyH("LEFT")
  sendHint:SetText("First Last; empty = target")
  sendHint:SetTextColor(RGB("muted"))
  -- Shown in place of the editor while there is no note to edit.
  local noNote = P:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
  noNote:SetPoint("CENTER", editBox)
  noNote:SetText("No notes yet.\nClick New note to write one.")
  noNote:SetSpacing(6)
  local needsNote = { titleBox, raidBox, raidMenu, preview, editor, iconsButton, membersButton, mapDD,
    showButton, shareButton, deleteButton, nameBox, sendButton }

  DrawList = function()
    local ids = ns.SortedNotes(filter)
    for i, id in ipairs(ids) do
      local r = listRows[i]
      if not r then
        r = CreateFrame("Button", nil, listBody)
        r:SetSize(LIST_W - 32, 20)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetColorTexture(RGB("active"))
        r:SetHighlightTexture(WHITE)
        r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
        r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.text:SetPoint("LEFT", 4, 0)
        r.text:SetPoint("RIGHT", -4, 0)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        r:SetScript("OnClick", function(self)
          selected = self.id
          LoadNote()
          DrawList()
        end)
        listRows[i] = r
      end
      local n = db.notes[id]
      r.id = id
      r.text:SetText(n.title .. (filter and "" or "  |cff808080" .. n.raid .. "|r"))
      r.bg:SetShown(id == selected)
      r:Show()
    end
    for i = #ids + 1, #listRows do listRows[i]:Hide() end
    listBody:SetHeight(math.max(1, #ids * 20))
    filterDD:GenerateMenu()
  end

  DrawPreview = function()
    local n = db.notes[selected]
    local on = n ~= nil and preview:GetChecked()
    previewBox:SetShown(on)
    editBox:SetShown(not on)
    if on then
      local w = previewScroll:GetWidth()
      previewBody:SetWidth(w)
      previewBody:SetHeight(math.max(1, ns.RenderMarkdown(previewBody, n.text, w - 4)))
    end
  end

  -- Fills the editor from the selected note. With none selected, selects the
  -- first note in the list; with no notes at all, empties and disables the
  -- editor and says to click New note.
  LoadNote = function()
    if not db.notes[selected] then selected = ns.SortedNotes(filter)[1] end
    local n = db.notes[selected]
    for _, w in ipairs(needsNote) do w:SetEnabled(n ~= nil) end
    noNote:SetShown(n == nil)
    titleBox:SetText(n and n.title or "")
    raidBox:SetText(n and n.raid or "")
    editor:SetText(n and n.text or "")
    from:SetText(n and n.from and ("Shared by " .. n.from) or "")
    mapDD:GenerateMenu()
    DrawPreview()
  end

  -- Redraws the tab after a note arrives or is deleted. Leaves the editor
  -- alone while you are typing in it.
  function ns.RefreshEditor()
    if not P:IsShown() then return end
    if not (titleBox:HasFocus() or raidBox:HasFocus() or editor:HasFocus()) then LoadNote() end
    DrawList()
  end

  titleBox:SetScript("OnTextChanged", function(self, user)
    if not user then return end
    local text = strtrim(self:GetText())
    db.notes[selected].title = text ~= "" and text or "Untitled"
    DrawList()
    if db.noteShown == selected then ns.DrawNotes() end
  end)
  raidBox:SetScript("OnTextChanged", function(self, user)
    if not user then return end
    local text = strtrim(self:GetText())
    db.notes[selected].raid = text ~= "" and text or ns.RAIDS[1]
    DrawList()
  end)
  raidMenu:SetScript("OnClick", function(self)
    MenuUtil.CreateContextMenu(self, function(_, root)
      for _, raid in ipairs(ns.RaidList()) do
        root:CreateButton(raid, function()
          db.notes[selected].raid = raid
          raidBox:SetText(raid)
          DrawList()
        end)
      end
    end)
  end)
  preview:SetScript("OnClick", DrawPreview)
  previewScroll:SetScript("OnSizeChanged", DrawPreview)
  newNote:SetScript("OnClick", function()
    selected = ns.NewNote(filter)
    LoadNote()
    DrawList()
    titleBox:SetFocus()
    titleBox:HighlightText()
  end)
  showButton:SetScript("OnClick", function() ns.ShowNote(selected) end)
  shareButton:SetScript("OnClick", function() ns.SendNote(selected) end)
  deleteButton:SetScript("OnClick", function()
    local id = selected
    ns.Confirm(('Delete the note "%s"?'):format(db.notes[id].title), DELETE, CANCEL, function()
      ns.DeleteNote(id)
      ns.RefreshEditor()
    end)
  end)
  sendButton:SetScript("OnClick", function()
    local target = Recipient(nameBox, "a note")
    if target then ns.SendNote(selected, target) end
  end)
  P:SetScript("OnShow", function()
    LoadNote()
    DrawList()
  end)

  ------------------------------------------------------------------------------
  -- Visual Maps: made the first time it is opened (see Maps.lua).
  ------------------------------------------------------------------------------
  pages.maps:SetScript("OnShow", function(self)
    self:SetScript("OnShow", nil)
    ns.BuildMapsPage(self, BOX, SidePanel, Recipient)
  end)

  ------------------------------------------------------------------------------
  -- Import/Export: every note and every Visual Maps plan with a checkbox on the
  -- left (all, only notes or only maps), to export or delete the ticked ones; a text box on the right that
  -- Export fills (to copy) and Import reads (see ns.ExportNotes and
  -- ns.ImportNotes in Notes.lua, ns.ExportMap and ns.ImportMaps in Maps.lua).
  ------------------------------------------------------------------------------
  do
    local IO = pages.noteio
    local IO_W, ROW = 250, 22 -- the list's width; its rows' height
    local picked = {} -- [id] = true for each ticked note or map (a note's id is text, a map's a number)
    local pickRows = {}
    local show -- "notes" or "maps": list only those; nil: both
    local DrawPicks

    local hint = IO:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", 4, -4)
    hint:SetPoint("RIGHT", -4, 0)
    hint:SetJustifyH("LEFT")
    hint:SetSpacing(4)
    hint:SetText("Tick notes and maps to export or delete them. " .. Key("Export") .. " puts them in the box on the"
      .. " right: press Ctrl+C to copy them. To import, paste them into the box and click " .. Key("Import")
      .. ". An imported note replaces yours with the same title; an imported map replaces yours for that boss.")

    local listBox = CreateFrame("Frame", nil, IO, "BackdropTemplate")
    listBox:SetBackdrop(BOX)
    listBox:SetBackdropColor(0, 0, 0, 0.5)
    listBox:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
    listBox:SetPoint("TOPLEFT", 0, -102)
    listBox:SetPoint("BOTTOMLEFT", 0, 62)
    listBox:SetWidth(IO_W)
    local listScroll = CreateFrame("ScrollFrame", nil, listBox, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", 6, -6)
    listScroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local listBody = CreateFrame("Frame", nil, listScroll)
    listBody:SetSize(IO_W - 32, 1)
    listScroll:SetScrollChild(listBody)

    local showDD = CreateFrame("DropdownButton", nil, IO, "WowStyle1DropdownTemplate")
    showDD:SetWidth(IO_W)
    showDD:SetPoint("TOPLEFT", 0, -70)
    showDD:SetupMenu(function(_, root)
      for _, e in ipairs({ { "Notes and Visual Maps" }, { "Notes only", "notes" }, { "Visual Maps only", "maps" } }) do
        root:CreateRadio(e[1], function() return show == e[2] end, function()
          show = e[2]
          DrawPicks()
        end)
      end
    end)

    local textBox, text = MultiEdit(IO, Nothing)
    textBox:SetPoint("TOPLEFT", IO_W + 16, -70)
    textBox:SetPoint("BOTTOMRIGHT", 0, 34)

    -- The notes, then the maps, as show says: { id, name, what is written after
    -- it in gray }.
    local function Items()
      local items = {}
      if show ~= "maps" then
        for i, id in ipairs(ns.SortedNotes()) do items[i] = { id, db.notes[id].title, db.notes[id].raid } end
      end
      if show ~= "notes" then
        for _, m in ipairs(ns.SavedMaps()) do items[#items + 1] = { m[1], m[2], "Map, " .. m[3] } end
      end
      return items
    end

    -- Lists the items, ticked as picked says. Unticks what isn't listed (deleted
    -- or filtered out), so the buttons only ever act on what you can see.
    DrawPicks = function()
      local items, still = Items(), {}
      for i, item in ipairs(items) do
        local id = item[1]
        local r = pickRows[i]
        if not r then
          r = CreateFrame("CheckButton", nil, listBody, "UICheckButtonTemplate")
          r:SetSize(ROW, ROW)
          r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
          r:SetHitRectInsets(0, -(IO_W - 32 - ROW), 0, 0) -- its name is clickable too
          r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
          r.label:SetPoint("LEFT", r, "RIGHT", 2, 0)
          r.label:SetWidth(IO_W - 32 - ROW - 4)
          r.label:SetJustifyH("LEFT")
          r.label:SetWordWrap(false)
          r:SetScript("OnClick", function(self) picked[self.id] = self:GetChecked() or nil end)
          pickRows[i] = r
        end
        r.id = id
        r.label:SetText(item[2] .. "  |cff808080" .. item[3] .. "|r")
        r:SetChecked(picked[id] == true)
        still[id] = picked[id]
        r:Show()
      end
      for i = #items + 1, #pickRows do pickRows[i]:Hide() end
      listBody:SetHeight(math.max(1, #items * ROW))
      picked = still
    end

    -- The ticked notes' ids and the ticked maps' ids, each in list order.
    local function Picked()
      local notes, maps = {}, {}
      for _, item in ipairs(Items()) do
        local id = item[1]
        if picked[id] then table.insert(type(id) == "number" and maps or notes, id) end
      end
      return notes, maps
    end

    -- "1 note", "3 maps" or "3 notes and 1 map".
    local function Count(notes, maps)
      local parts = {}
      if notes > 0 then parts[1] = notes .. (notes == 1 and " note" or " notes") end
      if maps > 0 then parts[#parts + 1] = maps .. (maps == 1 and " map" or " maps") end
      return table.concat(parts, " and ")
    end

    local function IOButton(label, point, x, y, onClick)
      local b = CreateFrame("Button", nil, IO, "UIPanelButtonTemplate")
      b:SetSize(122, 22)
      b:SetPoint(point, x, y)
      b:SetText(label)
      b:SetScript("OnClick", onClick)
    end
    local function PickAll(on)
      for _, item in ipairs(Items()) do picked[item[1]] = on or nil end
      DrawPicks()
    end
    IOButton("Select all", "BOTTOMLEFT", 0, 34, function() PickAll(true) end)
    IOButton("Select none", "BOTTOMLEFT", 128, 34, function() PickAll(false) end)
    IOButton("Export", "BOTTOMLEFT", 0, 4, function()
      local notes, maps = Picked()
      if not (notes[1] or maps[1]) then return ns.Print("Tick the notes or maps to export first.") end
      local parts = {}
      if notes[1] then parts[1] = ns.ExportNotes(notes) end
      for _, id in ipairs(maps) do parts[#parts + 1] = ns.ExportMap(id) end
      text:SetText(table.concat(parts, "\n"))
      text:SetFocus()
      text:HighlightText()
      ns.Print(("Exported %s. Press Ctrl+C to copy."):format(Count(#notes, #maps)))
    end)
    IOButton("Delete", "BOTTOMLEFT", 128, 4, function()
      local notes, maps = Picked()
      if not (notes[1] or maps[1]) then return ns.Print("Tick the notes or maps to delete first.") end
      ns.Confirm(("Delete %s? This can't be undone."):format(Count(#notes, #maps)), DELETE, CANCEL, function()
        for _, id in ipairs(notes) do ns.DeleteNote(id) end
        for _, id in ipairs(maps) do ns.DeleteMap(id) end
        DrawPicks()
      end)
    end)
    IOButton("Import", "BOTTOMRIGHT", -8, 4, function()
      local added, replaced = ns.ImportNotes(text:GetText())
      local newMaps, oldMaps, bad = ns.ImportMaps(text:GetText())
      local notes, maps = added + replaced, newMaps + oldMaps
      if bad > 0 then ns.Print(("%s couldn't be read. Copy the whole line again."):format(Count(0, bad))) end
      if notes + maps == 0 then
        if bad == 0 then ns.Print("Nothing found. Paste notes or maps exported from FAA's Import/Export tab.") end
        return
      end
      ns.Print(("Imported %s: %d new, %d replaced."):format(Count(notes, maps), added + newMaps, replaced + oldMaps))
      DrawPicks()
    end)
    IO:SetScript("OnShow", DrawPicks)
  end

  ------------------------------------------------------------------------------
  -- Mark Bar
  ------------------------------------------------------------------------------
  local left, right = Columns(pages.tools)
  Begin(left)
  Heading("Marks bar")
  local function BarOff() return not db.barOn end
  Toggle("Enable Mark Bar", "barOn", ns.RefreshMarksBar)
  Toggle("Show in a party", "barGroupOnly", ns.RefreshMarksBar, BarOff)
  Toggle("Show in a raid", "barRaidOnly", ns.RefreshMarksBar, BarOff)
  Note("With both off, the bar always shows, even solo. In a group or raid, only the leader and assistants see"
    .. " the bar.")
  Heading("Layout")
  Toggle("Lock its position", "barLocked", ns.RefreshMarksBar, BarOff)
  Toggle("Vertical layout", "barVertical", ns.RefreshMarksBar, BarOff)
  Toggle("Compact (no logo or labels)", "barCompact", ns.RefreshMarksBar, BarOff)
  Toggle("Buttons at the bottom", "barButtonsBottom", ns.RefreshMarksBar, BarOff)
  -- Buttons: a menu of the group buttons to tick, and the shown ones beside it.
  local buttonsText = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local function DrawButtons()
    local names = {}
    for _, b in ipairs(ns.BAR_BUTTONS) do
      if not db.barHide[b[1]] then names[#names + 1] = b[2] end
    end
    buttonsText:SetText(names[1] and table.concat(names, ", ") or "|cff" .. COLORS.muted .. "All hidden|r")
  end
  local buttonsButton = Action("Buttons", function(self)
    MenuUtil.CreateContextMenu(self, function(_, root)
      root:CreateTitle("Show on the bar")
      for _, b in ipairs(ns.BAR_BUTTONS) do
        root:CreateCheckbox(b[2], function() return not db.barHide[b[1]] end, function()
          db.barHide[b[1]] = not db.barHide[b[1]] or nil
          DrawButtons()
          ns.RefreshMarksBar()
        end)
      end
    end)
  end, 100)
  buttonsText:SetPoint("LEFT", buttonsButton, "RIGHT", 10, 0)
  buttonsText:SetPoint("RIGHT", page, "RIGHT", -4, 0)
  buttonsText:SetJustifyH("LEFT")
  buttonsText:SetWordWrap(false)
  buttonsButton:SetScript("OnShow", DrawButtons)
  Stepper("Scale (%)", "barScale", 50, 200, 10, ns.RefreshMarksBar, BarOff, 150)
  Stepper("Opacity (%)", "barAlpha", 20, 100, 5, ns.RefreshMarksBar, BarOff, 150)
  Choice("FAA logo opens", "barLogo", Nothing, BarOff, 150, 140)
  Note("Changes made in combat apply when combat ends.")

  Begin(right)
  Heading("Pull timer")
  Stepper("Countdown (seconds)", "pullSec", 3, 60, 1, ns.RefreshMarksBar, nil, 190)
  Toggle("Countdown sounds", "pullSound", Nothing)
  Note("At the start, a tick at 5 and 4, then 3, 2 and 1. Plays even with sound effects off.")
  Heading("Using the bar")
  Bullets({
    Key("Move") .. ": drag the violet tab on its left.",
    Key("TARGET") .. ": click marks your target; right-click clears.",
    Key("GROUND") .. ": click, then the ground; right-click clears.",
    Key("x") .. ": clears all target marks, or all ground marks.",
    Key("Pull") .. ": click starts, right-click cancels.",
    Key("FAA logo") .. ": opens the tab picked on the left.",
  })

  ------------------------------------------------------------------------------
  -- Inspection: the inspection window's settings and buttons (left); custom
  -- consumables and what each of the window's tabs shows (right). In a block so its locals don't add to this
  -- long function's.
  ------------------------------------------------------------------------------
  do
    left, right = Columns(pages.inspection)
    Begin(left)
    Heading("Inspection window")
    Toggle("Open it on ready checks", "buffWindow", Nothing)
    Toggle("Pop up for all Raiders", "buffOpen", Nothing)
    Note("When you lead a ready check, it pops up for everyone, not just leaders and assistants.")
    Stepper("Close after (seconds)", "buffClose", 0, 60, 5, Nothing, nil, 190)
    Note("It fades out this long after a ready check ends. 0 keeps it open.")
    -- Buttons opening each tab, side by side.
    local buffButton = Action("Buff Inspection", ns.OpenBuffCheck, 145)
    local gearButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    gearButton:SetSize(145, 22)
    gearButton:SetPoint("LEFT", buffButton, "RIGHT", 8, 0)
    gearButton:SetText("Gear Inspection")
    gearButton:SetScript("OnClick", ns.OpenInspect)
    Heading("Required consumables")
    Toggle("Food", "buffFood", ns.RefreshBuffCheck)
    Toggle("Flask", "buffFlask", ns.RefreshBuffCheck)
    Toggle("Elixirs", "buffElixir", ns.RefreshBuffCheck)
    Toggle("Flask or Elixirs", "buffEither", ns.RefreshBuffCheck, function()
      return not (db.buffFlask and db.buffElixir)
    end)
    Stepper("Elixirs needed", "buffElixirs", 1, 5, 1, ns.RefreshBuffCheck, function()
      return not (db.buffEither and db.buffFlask and db.buffElixir)
    end, 190)
    Toggle("Weapon enhancement", "buffWeapon", ns.RefreshBuffCheck)
    Note("Untick what your raid doesn't need: Buff Inspection then never counts it as missing.")

    Begin(right)
    Heading("Custom flasks and elixirs")
    local function ApplySets()
      ns.InspectSpecs()
      ns.RefreshBuffCheck()
    end
    Toggle("Use custom sets by class, spec and raid", "buffCustom", ApplySets)
    -- The button opens the Custom consumables panel (below); the count beside it.
    local setPanel = SidePanel(pages.inspection, "Custom consumables")
    local setButton = Action("Edit custom sets", function() setPanel:SetShown(not setPanel:IsShown()) end, 160)
    local setCount = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    setCount:SetPoint("LEFT", setButton, "RIGHT", 10, 0)
    local function DrawSetCount()
      local n = ns.CountSets()
      setCount:SetText(n == 0 and Muted("None yet") or n == 1 and "1 set" or n .. " sets")
    end
    setButton:SetScript("OnShow", DrawSetCount)
    -- Sharing your sets, as on the Notes tab: with one player (the name typed,
    -- or your target), or with the raid.
    local sendRow = CreateFrame("Frame", nil, page)
    sendRow:SetSize(300, 22)
    Place(sendRow, 10)
    local sendTo = sendRow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sendTo:SetPoint("LEFT")
    sendTo:SetText("Send to")
    local sendName = CreateFrame("EditBox", nil, sendRow, "InputBoxTemplate")
    sendName:SetSize(150, 20)
    sendName:SetPoint("LEFT", sendTo, "RIGHT", 12, 0)
    sendName:SetAutoFocus(false)
    sendName:SetScript("OnEnterPressed", sendName.ClearFocus)
    sendName:SetScript("OnEscapePressed", sendName.ClearFocus)
    local sendSets = CreateFrame("Button", nil, sendRow, "UIPanelButtonTemplate")
    sendSets:SetSize(70, 22)
    sendSets:SetPoint("LEFT", sendName, "RIGHT", 6, 0)
    sendSets:SetText("Send")
    sendSets:SetScript("OnClick", function()
      local target = Recipient(sendName, "your sets")
      if target then ns.SendSets(target) end
    end)
    local shareRaid = Action("Share with Raid", function() ns.SendSets() end, 140)
    local sendNote = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sendNote:SetPoint("LEFT", shareRaid, "RIGHT", 10, 0)
    sendNote:SetText("First Last; empty = target")
    sendNote:SetTextColor(RGB("muted"))
    Heading("Buff Inspection")
    Text("A row per player: ready answer, food, flask, elixirs, weapon stones or oils, the class buffs your"
      .. " group can give and durability. " .. Key("Compact view") .. " shows only what's missing."
      .. " The window's edge lights up green when everyone has everything, red when anyone is missing a buff.")
    -- Whether PallyPower is there to read assignments from (see BuffCheck.lua),
    -- checked each time the page shows.
    Heading("PallyPower")
    local pally = Text("")
    pages.inspection:SetScript("OnShow", function()
      if not PallyPower then
        pally:SetText("|cffff6b6bNot found.|r Blessings are counted by how many paladins are in your group.")
      elseif not (PallyPower.opt and PallyPower.opt.enabled) then
        pally:SetText("|cffff6b6bFound, but turned off in its options.|r Blessings are counted by how many paladins"
          .. " are in your group.")
      else
        pally:SetText("|cff6fd46fFound.|r Blessings follow its assignments once a paladin in your group has one.")
      end
    end)
    Heading("Gear Inspection")
    Text("Everyone's gear with item levels. Enchantable pieces are outlined green (enchanted), red (not) or"
      .. " orange (an enchant that likely doesn't suit the class).")
    Heading("Who can open it")
    Note("Anyone, any time, with the buttons here, /faa buffs or the marks bar. Weapon stones and durability"
      .. " only show for players running FAA.")

    -- Custom consumables panel: pick a raid, class and spec, then tick the
    -- flask and elixirs of that set (see Consumables.lua). What can't be added
    -- to it (a second flask, an elixir that doesn't stack) is greyed out. A
    -- gold star in the dropdowns marks where sets are. Every click is saved at once.
    local raid, class, spec = 0, select(2, UnitClass("player")), 0
    local ticks, dropdowns = {}, {}
    -- Clear buttons over the note at the panel's bottom (placed below).
    local function ClearButton(text)
      local b = CreateFrame("Button", nil, setPanel, "UIPanelButtonTemplate")
      b:SetSize(150, 22)
      b:SetText(text)
      return b
    end
    local clearSet, clearAll = ClearButton("Clear this set"), ClearButton("Clear all sets")
    local function DrawSet()
      local saved = ns.SavedSet(raid, class, spec) or {}
      for _, t in ipairs(ticks) do
        local on = saved[t.spellID] == true
        t.blocker = not on and ns.Blocker(saved, t.kind, t.consumable) or nil
        t:SetChecked(on)
        t:SetEnabled(not t.blocker)
        t.name:SetAlpha(t.blocker and 0.35 or 1)
      end
      for _, dd in ipairs(dropdowns) do dd:GenerateMenu() end
      clearSet:SetEnabled(next(saved) ~= nil)
      clearAll:SetEnabled(ns.CountSets() > 0)
      DrawSetCount()
    end
    -- Redraws the tab after your sets change other than by a tick.
    function ns.RefreshSets()
      if pages.inspection:IsVisible() then
        RefreshControls()
        DrawSet()
      end
      ApplySets()
    end
    clearSet:SetScript("OnClick", function()
      ns.ClearSet(raid, class, spec)
      ns.RefreshSets()
    end)
    clearAll:SetScript("OnClick", function()
      ns.Confirm(("Clear all your custom sets (%d), for every raid, class and spec?"):format(ns.CountSets()), "Clear all",
        CANCEL, function()
          ns.ReplaceSets({})
          ns.RefreshSets()
        end)
    end)
    -- Dropdown labelled text at y, showing current(). Choices() returns its
    -- { value, name, whether a set is there } entries; pick(value) runs on a
    -- click.
    local function Picker(text, y, Choices, current, pick)
      local label = setPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      label:SetPoint("TOPLEFT", 24, y - 6)
      label:SetText(text)
      local dd = CreateFrame("DropdownButton", nil, setPanel, "WowStyle1DropdownTemplate")
      dd:SetWidth(230)
      dd:SetPoint("TOPLEFT", 90, y)
      dd:SetupMenu(function(_, root)
        for _, c in ipairs(Choices()) do
          root:CreateRadio(c[2] .. (c[3] and " |cff" .. COLORS.accent .. "*|r" or ""),
            function() return current() == c[1] end, function()
              pick(c[1])
              DrawSet()
            end)
        end
      end)
      dropdowns[#dropdowns + 1] = dd
    end
    Picker("Raid", -48, function()
      local list = {}
      for i, r in ipairs(ns.SET_RAIDS) do list[i] = { r[1], r[2], db.buffSets[r[1]] ~= nil } end
      return list
    end, function() return raid end, function(v) raid = v end)
    Picker("Class", -78, function()
      local list = {}
      for token in pairs(ns.SPECS) do
        list[#list + 1] = { token, C_ClassColor.GetClassColor(token):WrapTextInColorCode(LOCALIZED_CLASS_NAMES_MALE[token]),
          db.buffSets[raid] and db.buffSets[raid][token] ~= nil }
      end
      table.sort(list, function(a, b) return a[1] < b[1] end)
      return list
    end, function() return class end, function(v) class, spec = v, 0 end)
    Picker("Spec", -108, function()
      local list = { { 0, "All specs", ns.SavedSet(raid, class, 0) } }
      for i, name in ipairs(ns.SPECS[class]) do list[i + 1] = { i, name, ns.SavedSet(raid, class, i) } end
      return list
    end, function() return spec end, function(v) spec = v end)

    local setNote = setPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    setNote:SetPoint("BOTTOMLEFT", 22, 20)
    setNote:SetPoint("BOTTOMRIGHT", -22, 20)
    setNote:SetJustifyH("LEFT")
    setNote:SetSpacing(3)
    setNote:SetTextColor(RGB("muted"))
    setNote:SetText("Each player is checked against one set, the closest there is: the raid you're in before All raids,"
      .. " then their spec before All specs. Players no set covers follow Required consumables."
      .. " |cff" .. COLORS.accent .. "*|r marks where you have sets.")

    clearSet:SetPoint("BOTTOMLEFT", setNote, "TOPLEFT", 0, 10)
    clearAll:SetPoint("LEFT", clearSet, "RIGHT", 8, 0)

    local scroll = CreateFrame("ScrollFrame", nil, setPanel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 18, -142)
    scroll:SetPoint("RIGHT", -40, 0)
    scroll:SetPoint("BOTTOM", clearSet, "TOP", 0, 10)
    local list = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(list)
    local y = 0
    for _, kind in ipairs({ { "flask", "Flask (pick one)" }, { "elixir", "Elixirs (every ticked one is needed)" } }) do
      local head = list:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      head:SetPoint("TOPLEFT", 6, y - 6)
      head:SetText(kind[2])
      y = y - 26
      for _, c in ipairs(ns.CONSUMABLES[kind[1]]) do
        local tick = CreateFrame("CheckButton", nil, list, "UICheckButtonTemplate")
        tick:SetSize(24, 24)
        tick:SetPoint("TOPLEFT", 2, y)
        tick:SetHitRectInsets(0, -260, 0, 0) -- the icon and name are clickable too
        tick:SetMotionScriptsWhileDisabled(true) -- so a greyed out one can say why
        tick.kind, tick.consumable, tick.spellID = kind[1], c, c[2]
        local name = tick:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        name:SetPoint("LEFT", tick, "RIGHT", 4, 0)
        name:SetText(ns.ConsumableText(c, 16))
        tick.name = name
        tick:SetScript("OnClick", function(self)
          ns.SetConsumable(raid, class, spec, c[2], self:GetChecked())
          DrawSet()
          ns.RefreshBuffCheck()
        end)
        tick:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_LEFT")
          GameTooltip:SetItemByID(c[1])
          if self.blocker then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine((kind[1] == "flask" and "Only one flask works at a time. Untick %s first."
              or "Doesn't stack with %s: they raise the same stat."):format(self.blocker[3]), 1, 0.42, 0.42, true)
          end
          GameTooltip:Show()
        end)
        tick:SetScript("OnLeave", GameTooltip_Hide)
        ticks[#ticks + 1] = tick
        y = y - 24
      end
      y = y - 8
    end
    list:SetSize(300, -y)
    setPanel:SetScript("OnShow", DrawSet)
  end

  ------------------------------------------------------------------------------
  -- Auto Mark: the click that marks, the mark order and fixed marks.
  ------------------------------------------------------------------------------
  left, right = Columns(pages.marking)
  Begin(left)
  Heading("Marking")
  Choice("Modifier + left click marks", "amModifier", ns.ApplyAutoMark, nil, 190, 100)
  Note("Hold the modifier and left-click a mob: it gets the next mark of the order below. One click sets one"
    .. " mark (the game's rule). In a raid, only the leader and assistants can mark.")
  Heading("Mark order")
  -- Raid target number m's icon and name, like "Skull".
  local function MarkText(m)
    return "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. m .. ":14|t "
      .. ns.MARK_NAMES[m]:gsub("^%l", string.upper)
  end
  Note("Skull first, Star last. Untick the marks you don't use:")
  -- One checkbox per mark, with its icon, in order: three to a row.
  for r = 0, 2 do
    local row = CreateFrame("Frame", nil, page)
    row:SetHeight(26)
    Place(row, r == 0 and 6 or 2, 0, true)
    for c = 1, r < 2 and 3 or 2 do
      local m = ns.MARK_ORDER[r * 3 + c]
      local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
      cb:SetSize(24, 24)
      cb:SetPoint("LEFT", (c - 1) * 100 - 4, 0)
      cb:SetScript("OnShow", function(self) self:SetChecked(db.amMarks[m]) end)
      cb:SetScript("OnClick", function(self)
        db.amMarks[m] = self:GetChecked()
        ns.ApplyAutoMark()
      end)
      local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      label:SetPoint("LEFT", cb, "RIGHT", 0, 0)
      label:SetText(MarkText(m))
    end
  end

  Begin(right)
  Heading("Options")
  Toggle("Only mark enemies", "amEnemies", ns.ApplyAutoMark)
  Toggle("Restart the order when combat ends", "amResetCombat", ns.ApplyAutoMark)
  Toggle("Restart after 15 seconds without marking", "amResetIdle", Nothing)
  Note("Mobs that already have a mark are skipped (checked out of combat).")
  -- Fixed marks. In a block so its locals don't add to this long function's (Lua allows 200).
  do
    Heading("Fixed marks")
    Note("A mob on this list always gets its mark. Names are read out of combat, so mark these before the pull.")
    -- The button opens the Fixed marks window (below); the count beside it.
    local fixedPanel
    local fixedButton = Action("Edit fixed marks", function() fixedPanel:SetShown(not fixedPanel:IsShown()) end, 160)
    local countText = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    countText:SetPoint("LEFT", fixedButton, "RIGHT", 10, 0)
    local function DrawCount()
      local n = #ns.FixedMarks()
      countText:SetText(n == 0 and Muted("None yet") or n == 1 and "1 target" or n .. " targets")
    end
    fixedButton:SetScript("OnShow", DrawCount)

    -- Fixed marks window: a panel beside the options window (like the Notes
    -- tab's Help) with a row per target: its name and a dropdown for its mark.
    -- Every edit is saved to amRules as "Name = mark" lines, the format
    -- AutoMark.lua reads; rows with no name are left out. Add target adds a
    -- row; the x on a row removes it. It closes with the Auto Mark tab.
    local fixed = {} -- the rows being edited: { name, raid target number }
    local rows, ROW_H = {}, 28
    fixedPanel = SidePanel(pages.marking, "Fixed marks")
    for _, col in ipairs({ { "Target name", 24 }, { "Mark", 190 } }) do
      local fs = fixedPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      fs:SetPoint("TOPLEFT", col[2], -52)
      fs:SetText(col[1])
    end
    local headRule = fixedPanel:CreateTexture(nil, "ARTWORK")
    headRule:SetHeight(1)
    headRule:SetPoint("TOPLEFT", 20, -68)
    headRule:SetPoint("TOPRIGHT", -20, -68)
    headRule:SetColorTexture(RGB("accent", 0.35))

    local fixedNote = fixedPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fixedNote:SetPoint("BOTTOMLEFT", 22, 20)
    fixedNote:SetPoint("BOTTOMRIGHT", -22, 20)
    fixedNote:SetJustifyH("LEFT")
    fixedNote:SetSpacing(4)
    fixedNote:SetTextColor(RGB("muted"))
    fixedNote:SetText("Type the name as the game shows it (any letter case). Names are read out of combat, so"
      .. " mark these before the pull.")
    local add = CreateFrame("Button", nil, fixedPanel, "UIPanelButtonTemplate")
    add:SetSize(120, 22)
    add:SetPoint("BOTTOMLEFT", fixedNote, "TOPLEFT", 0, 10)
    add:SetText("Add target")

    local scroll = CreateFrame("ScrollFrame", nil, fixedPanel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 18, -74)
    scroll:SetPoint("RIGHT", -40, 0)
    scroll:SetPoint("BOTTOM", add, "TOP", 0, 10)
    local list = CreateFrame("Frame", nil, scroll)
    list:SetSize(300, 1)
    scroll:SetScrollChild(list)
    local empty = fixedPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    empty:SetPoint("TOPLEFT", 24, -84)
    empty:SetText(Muted("No fixed marks yet. Click Add target."))

    local function SaveFixed()
      local lines = {}
      for _, f in ipairs(fixed) do
        local name = strtrim(f[1])
        if name ~= "" then lines[#lines + 1] = name .. " = " .. ns.MARK_NAMES[f[2]] end
      end
      db.amRules = table.concat(lines, "\n")
      DrawCount()
    end

    local DrawFixed
    -- Row i of the list: a name box, a mark dropdown and an x that removes it.
    local function FixedRow(i)
      local row = CreateFrame("Frame", nil, list)
      row:SetSize(300, ROW_H)
      row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
      row.name = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
      row.name:SetSize(160, 20)
      row.name:SetPoint("LEFT", 6, 0)
      row.name:SetAutoFocus(false)
      row.name:SetScript("OnEnterPressed", row.name.ClearFocus)
      row.name:SetScript("OnEscapePressed", row.name.ClearFocus)
      row.name:SetScript("OnTextChanged", function(self, user)
        if user then
          fixed[i][1] = self:GetText()
          SaveFixed()
        end
      end)
      row.mark = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
      row.mark:SetWidth(100)
      row.mark:SetPoint("LEFT", 172, 0)
      row.mark:SetupMenu(function(_, root)
        for _, m in ipairs(ns.MARK_ORDER) do
          root:CreateRadio(MarkText(m), function() return fixed[i] and fixed[i][2] == m end, function()
            fixed[i][2] = m
            SaveFixed()
          end)
        end
      end)
      local remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
      remove:SetSize(24, 24)
      remove:SetPoint("LEFT", row.mark, "RIGHT", 2, 0)
      remove:SetScript("OnClick", function()
        table.remove(fixed, i)
        SaveFixed()
        DrawFixed()
      end)
      return row
    end

    DrawFixed = function()
      for i, f in ipairs(fixed) do
        rows[i] = rows[i] or FixedRow(i)
        rows[i]:Show()
        if not rows[i].name:HasFocus() then rows[i].name:SetText(f[1]) end
        rows[i].mark:GenerateMenu()
      end
      for i = #fixed + 1, #rows do rows[i]:Hide() end
      list:SetHeight(math.max(1, #fixed * ROW_H))
      empty:SetShown(fixed[1] == nil)
    end

    add:SetScript("OnClick", function()
      fixed[#fixed + 1] = { "", 8 }
      DrawFixed()
      scroll:UpdateScrollChildRect()
      scroll:SetVerticalScroll(scroll:GetVerticalScrollRange())
      rows[#fixed].name:SetFocus()
    end)
    fixedPanel:SetScript("OnShow", function()
      fixed = ns.FixedMarks()
      DrawFixed()
    end)
  end
  Heading("Credits")
  Text("Auto Mark is adapted from " .. Key("Auto Marker by Felix") .. " (Mouseover Raid Marks for Tanks) by"
    .. " Felix Helleckes, used under the MIT License. Thank you, Felix!")

  ------------------------------------------------------------------------------
  -- Cooldowns: the tracker's settings and how it works (left); the cooldowns
  -- to track, one checkbox each with its class color and icon (right). In a
  -- block so its locals don't add to this long function's.
  ------------------------------------------------------------------------------
  do
    left, right = Columns(pages.cooldowns)
    Begin(left)
    Heading("Raid cooldowns")
    local function CdOff() return not db.cdOn end
    Toggle("Enable cooldown tracker", "cdOn", ns.RefreshCooldowns)
    Toggle("Only show in a group", "cdGroupOnly", ns.RefreshCooldowns, CdOff)
    Toggle("Compact view (one line per spell)", "cdCompact", ns.RefreshCooldowns, CdOff)
    Toggle("Lock its position", "cdLocked", Nothing, CdOff)
    Note("The window can be dragged in combat, unless locked. Right-click it for a menu.")
    Heading("How it works")
    Bullets({
      Key("FAA users") .. ": their FAA sends their exact cooldowns (talents included), missing reagents (seed,"
        .. " Ankh, soulstone, Symbol) and who got their soulstone.",
      Key("Everyone else") .. ": a cast the game shows starts the base cooldown, marked " .. Key("~") .. "."
        .. " Talent cooldowns show once used.",
      Key("In combat") .. ": FAA users' updates wait until combat ends, to keep FAA light in fights; casts the"
        .. " game shows count at once.",
      Key("Dead or offline") .. ": not counted as ready (Reincarnation still is while dead).",
      Key("Click a spell") .. ": posts who has it ready to raid or party chat.",
      Key("Compact view") .. ": shows how many are ready, or the soonest timer when none is. Hover a spell"
        .. " to see who has it.",
    })

    Begin(right)
    Heading("Track")
    for i, e in ipairs(ns.CD_SPELLS) do
      local row = CreateFrame("Frame", nil, page)
      row:SetHeight(24)
      Place(row, i == 1 and 6 or 0, 0, true)
      local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
      cb:SetSize(24, 24)
      cb:SetPoint("LEFT", -4, 0)
      cb:SetScript("OnShow", function(self) self:SetChecked(db.cdTrack[e.key]) end)
      cb:SetScript("OnClick", function(self)
        db.cdTrack[e.key] = self:GetChecked() or nil
        ns.RefreshCooldowns()
      end)
      local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
      label:SetText(ns.CooldownLabel(e) .. (e.talent and Muted("  talent") or ""))
    end
  end

  ------------------------------------------------------------------------------
  -- Instance Tracker: its settings (left); what it shows (right). In a block
  -- so its locals don't add to this long function's.
  ------------------------------------------------------------------------------
  do
    left, right = Columns(pages.tracker)
    Begin(left)
    Heading("Instance Tracker")
    local function ItOff() return not db.itOn end
    Toggle("Enable Instance Tracker", "itOn", ns.RefreshTracker)
    Toggle("Show runs this hour when I enter", "itMsg", Nothing, ItOff)
    Toggle("Tell my group when I reset instances", "itReset", Nothing, ItOff)
    Toggle("Say how much money I trade", "itTradeMsg", Nothing, ItOff)
    Stepper("Runs per dungeon an hour", "itLimit", 1, 30, 1, Nothing, ItOff, 220)
    Note("The game's limit is 5 since November 20, 2026. Change it here if Blizzard does.")
    Stepper("Instances to keep", "itKeep", 10, 500, 10, Nothing, ItOff, 220)
    Note("For all characters together. The oldest are deleted when you next enter an instance.")
    Heading("Run summary")
    Choice("When I leave, send it to", "itStats", Nothing, ItOff, 190, 130)
    Note("Party chat is for dungeon groups. Raids, battlegrounds and solo runs only show it to you.")
    -- Parts: a menu of the summary's parts to tick, and the shown ones beside it.
    local partsText = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local function DrawParts()
      local names = {}
      for _, s in ipairs(ns.IT_STATS) do
        if not db.itStatHide[s[1]] then names[#names + 1] = s[2] end
      end
      partsText:SetText(names[1] and table.concat(names, ", ") or Muted("All hidden"))
    end
    local partsButton = Action("Parts", function(self)
      MenuUtil.CreateContextMenu(self, function(_, root)
        root:CreateTitle("Show in the summary")
        for _, s in ipairs(ns.IT_STATS) do
          root:CreateCheckbox(s[2], function() return not db.itStatHide[s[1]] end, function()
            db.itStatHide[s[1]] = not db.itStatHide[s[1]] or nil
            DrawParts()
          end)
        end
      end)
    end, 80)
    partsText:SetPoint("LEFT", partsButton, "RIGHT", 10, 0)
    partsText:SetPoint("RIGHT", page, "RIGHT", -4, 0)
    partsText:SetJustifyH("LEFT")
    partsText:SetWordWrap(false)
    partsButton:SetScript("OnShow", DrawParts)
    Heading("Window")
    Action("Open Instance Tracker", ns.ToggleTracker)
    Action("Clear runs and trades", function()
      ns.Confirm("Delete every run and trade on all your characters?", DELETE, CANCEL, ns.ClearTracker)
    end)

    Begin(right)
    Heading("What it shows")
    Text("Click a row in the window for its details.")
    Bullets({
      Key("Runs") .. ": time inside, kills, XP, looted money, reputation, group, and rare and better loot with"
        .. " who won it, for each dungeon, raid and battleground.",
      Key("Characters") .. ": level, XP, money, bags, durability, professions, reagents and saved raids, as of"
        .. " each one's last login.",
      Key("Trades") .. ": who you traded with, and the money and items each way.",
    })
    Heading("Good to know")
    Bullets({
      Key("Same run or new one") .. ": going back in within 30 minutes counts as the same run, unless the"
        .. " instance was reset or you left your group. The game doesn't tell addons, so right-click a run to"
        .. " correct it.",
      Key("Instance ID") .. ": shown for raids you're saved to. Your visits with the same ID are one run. The game"
        .. " doesn't give one for dungeons.",
      Key("Resets") .. ": FAA only sees a reset if you did it, or your group leader runs FAA with this on.",
      Key("Hourly limit") .. ": counts runs on all your characters together, from when each started.",
      Key("Kills") .. ": ones that gave XP or that the game credits to your party.",
    })
  end

  ------------------------------------------------------------------------------
  -- Enemy Frames: General (what it shows, left; how it works, right) and
  -- Config (its look).
  ------------------------------------------------------------------------------
  do
    local Refresh = ns.RefreshEnemies

    -- Color setting db.efColors[key]: a swatch that opens the game's color
    -- picker, opacity included.
    local function Color(label, key)
      local sw = CreateFrame("Button", nil, page, "BackdropTemplate")
      sw:SetSize(18, 18)
      sw:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      sw:SetBackdropBorderColor(0.6, 0.6, 0.6)
      function sw:Draw() self:SetBackdropColor(unpack(db.efColors[key])) end
      local function Set(r, g, b, a)
        db.efColors[key] = { r, g, b, a }
        sw:Draw()
        Refresh()
      end
      sw:SetScript("OnClick", function()
        local r, g, b, a = unpack(db.efColors[key])
        local function Pick()
          local newR, newG, newB = ColorPickerFrame:GetColorRGB()
          Set(newR, newG, newB, ColorPickerFrame:GetColorAlpha())
        end
        ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, opacity = a, hasOpacity = true,
          swatchFunc = Pick, opacityFunc = Pick, cancelFunc = function() Set(r, g, b, a) end })
      end)
      AddControl(sw, label, 0)
    end
    -- Label setting key.
    local function LabelText(label, key)
      Input(label, function() return db[key] end, function(text)
        db[key] = text
        Refresh()
      end, nil, 165, 145)
    end

    local function IsList() return db.efCompact end
    left, right = Columns(pages.enemies)
    Begin(left)
    Heading("Enemy Frames")
    Text("A list of the enemies you're fighting, so you can see at a glance which ones a tank has.")
    Toggle("Enable Enemy Frames", "efOn", Refresh)
    Check("Show test enemies", ns.EnemyTestShown, ns.ShowEnemyTest)
    Toggle("Always Show", "efSolo", Refresh)
    Toggle("Compact list (off: raid-frame squares)", "efCompact", Refresh)
    Stepper("List width", "efListWidth", 120, 400, 10, Refresh, function() return not db.efCompact end, 200)
    Toggle("Only elites and bosses", "efElite", Refresh)
    Toggle("Show gray (low-level) enemies", "efTrivial", Refresh)
    Toggle("Show your focus on top", "efFocusTop", Refresh)
    Toggle("Crowd control icon and time left", "efCC", Refresh)
    Toggle("Tooltip on mouseover", "efTip", Refresh)
    Toggle("Class colors in the tooltip", "efTipClass", Refresh, function() return not db.efTip end)
    Toggle("Lock its position", "efLocked", Refresh)
    Toggle("Hide the title when locked", "efHideTitle", Refresh, function() return not db.efLocked end)

    Begin(right)
    Heading("How it works")
    Bullets({
      Key("Enemy nameplates") .. " must be on: the game only shows addons enemies that have one on your screen.",
      Key("Tanked") .. ": a tank or a pet has it, or you're solo. Tanks are players with the tank role or set as"
        .. " main tank.",
      Key("Untanked") .. ": someone who isn't a tank has it. In a group without a tank, that's every enemy.",
      Key("Crowd controlled") .. ": it's in combat but has no target. The game doesn't tell addons more than that, so"
        .. " a mob can show this color for a moment without being controlled.",
      Key("Idle") .. ": not in combat (your target or focus).",
      Key("Debuffs and buffs") .. ": the number you pick in Config: yours first, then ones you can apply, then the"
        .. " rest. The list has debuffs on its right and buffs on its left. The tooltip has them all, buffs in green.",
      Key("Casts in the list") .. ": the strip under the line fills, and the spell's name replaces the right label.",
      Key("Glow") .. ": it's casting a spell that can be interrupted.",
      Key("Your focus on top") .. " can also show in its usual spot, as addons can't always tell which nameplate is"
        .. " your focus.",
      Key("Moving it") .. ": drag the window by its title or edge.",
    })

    left, right = Columns(pages.enemylook)
    Begin(left)
    Heading("Size")
    Stepper("Most enemies shown", "efMax", 1, 40, 1, Refresh, nil, 200)
    Stepper("Squares in a row", "efPer", 1, 10, 1, Refresh, IsList, 200)
    Stepper("Square width", "efSqWidth", 60, 200, 5, Refresh, IsList, 200)
    Stepper("Square height", "efSqHeight", 40, 150, 2, Refresh, IsList, 200)
    Stepper("Space between them", "efGap", 0, 20, 1, Refresh, nil, 200)
    Stepper("Space around them", "efPad", 0, 20, 1, Refresh, nil, 200)
    Stepper("Scale (%)", "efScale", 50, 200, 5, Refresh, nil, 200)
    Heading("Debuffs and buffs")
    Toggle("Only my debuffs (others in the tooltip)", "efDebuffMine", Refresh)
    Stepper("Debuffs shown", "efDebuffMax", 0, 5, 1, Refresh, nil, 140)
    Stepper("Debuff size", "efDebuffSize", 8, 60, 2, Refresh, nil, 140)
    Choice("Debuff corner", "efDebuffPos", Refresh, IsList, 140, 150)
    Stepper("Buffs shown", "efBuffMax", 0, 5, 1, Refresh, nil, 140)
    Stepper("Buff size", "efBuffSize", 8, 60, 2, Refresh, nil, 140)
    Choice("Buff corner", "efBuffPos", Refresh, IsList, 140, 150)

    Begin(right)
    Heading("Colors")
    Color("Tanked", "tank")
    Color("Untanked", "loose")
    Color("Crowd controlled", "cc")
    Color("Idle", "idle")
    Color("Background", "back")
    Color("Border", "border")
    Heading("Font and texture")
    Choice("Font", "efFont", Refresh, nil, 140, 150)
    Stepper("Text size", "efFontSize", 6, 24, 1, Refresh, nil, 200)
    Choice("Bar texture", "efTexture", Refresh, nil, 140, 150)
    Heading("Labels")
    LabelText("Left (square: line 1)", "efSqLeft")
    LabelText("Right (square: line 2)", "efSqRight")
    Note("Use [name], [level], [%], [health], [maxhealth], [target], [type] and [threat] (yours, in"
      .. " percent).")
    Note("For example, " .. Key("[%]%") .. " shows 100%, and " .. Key("[health] ([%]%)") .. " shows 12,000 (100%).")
  end

  ------------------------------------------------------------------------------
  -- Looter: its settings (left); what it counts (right).
  ------------------------------------------------------------------------------
  do
    left, right = Columns(pages.looter)
    Begin(left)
    Heading("Looter")
    Text("Counts the gold you make in a session: looted coins, quest gold, and what the items you loot are"
      .. " worth. Open the window to start, pause or reset a session.")
    Action("Open Looter", ns.ToggleLooter)
    -- The history: a panel beside the options window (see Looter.lua).
    local log = SidePanel(pages.looter, "Loot History")
    log:SetWidth(412)
    ns.BuildLootHistory(log)
    Action("Loot history", function() log:SetShown(not log:IsShown()) end)
    Heading("Settings")
    Toggle("Modern look", "lootModern", ns.RestyleLooter)
    Note("A flat, dark Looter window. Untick it for the classic look, with the game's own frame, buttons and coins.")
    Toggle("Value items at Auctionator prices", "lootAH", Nothing)
    Note("Counts an item at its Auctionator price when that's higher than the vendor price. Needs Auctionator."
      .. " Items that bind when picked up always count at the vendor price.")
    Toggle("Count trades", "lootTrades", Nothing)
    Note("While a session is counting, money and items you get in a trade add to the totals, and what you give"
      .. " away subtracts from them.")
    Toggle("Start and end with each instance", "lootAuto", Nothing, function() return not db.itOn end)
    Note("Needs Instance Tracker on. Entering an instance starts a fresh session and moves the one you had to"
      .. " the history; leaving ends it. Its totals are saved on the run: click the run in the Instance Tracker.")
    Stepper("Sessions to keep", "lootKeep", 5, 100, 5, Nothing, nil, 220)
    Note("A session is saved when you click Reset or a new instance starts one. Loot history lists them, for all"
      .. " characters. Past this many, the oldest are deleted when the next is saved.")

    Begin(right)
    Heading("What it counts")
    Bullets({
      Key("Looted gold") .. ": coins you loot (your share in a group) and quest gold. Money from vendors, mail"
        .. " and the auction house isn't counted.",
      Key("Vendor price") .. ": what the items you loot or get from quests sell for at a vendor. Crafted items"
        .. " don't count.",
      Key("Auctionator price") .. ": the same items at their Auctionator price, or the vendor price when that's"
        .. " higher.",
      Key("Trades") .. ": what you got minus what you gave, with Count trades on.",
      Key("Vendor total") .. ": looted gold plus the vendor price of your items, and trades.",
      Key("Auctionator total") .. ": looted gold plus the Auctionator price of your items, and trades.",
      Key("Paused windows") .. ": items aren't counted while a vendor, mail, bank, guild bank or auction house"
        .. " window is open, since what you buy or take out isn't loot.",
      Key("Per hour") .. ": the Auctionator total over the time counted, or the vendor total without Auctionator."
        .. " Paused time doesn't count.",
    })
    Heading("Credits")
    Text("Counts the way MoneyLooter by Will0w7 does (MIT license).")
  end

  ------------------------------------------------------------------------------
  -- Logging
  ------------------------------------------------------------------------------
  Begin(pages.logging)
  Heading("Combat logging")
  Toggle("Log combat in raids", "logOn", ns.RefreshLogging)
  Toggle("Log combat in dungeons", "logDungeons", ns.RefreshLogging, function() return not db.logOn end)
  Heading("How it works")
  Bullets({
    Key("Starts and stops") .. ": logging turns on when you enter a raid (or a dungeon, if ticked) and off"
      .. " when you leave.",
    Key("Where the log goes") .. ": Logs\\WoWCombatLog.txt in your game folder, ready to upload to a log site.",
    Key("Advanced Combat Logging") .. ": log sites need it, so FAA turns it on for you if it's off (Options >"
      .. " System > Network).",
    Key("Your own logging") .. ": if you started logging yourself with /combatlog, FAA leaves it alone.",
  })

  ------------------------------------------------------------------------------
  -- Version Check: the list fills the rest of the page (see Versions.lua).
  ------------------------------------------------------------------------------
  do
    Begin(NewPage("versions"))
    Heading("Versions in your group")
    local counts = Text("")
    local versions = ns.BuildVersions(page, BOX, counts)
    Place(versions, 8, 0, true)
    versions:SetPoint("BOTTOM", 0, 56)
    local note = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    note:SetPoint("TOPLEFT", versions, "BOTTOMLEFT", 0, -6)
    note:SetPoint("RIGHT", page, "RIGHT", -4, 0)
    note:SetJustifyH("LEFT")
    note:SetTextColor(RGB("muted"))
    note:SetText("FAA and PallyPower versions take a few seconds to come in; reopen this page to ask again. DBM versions"
      .. " come from your own DBM, which gets them when someone joins. All wait during boss fights. PallyPower needs"
      .. " FAA 2.6.0 or newer on their side; only paladins are checked, against the newest in the group.")
  end

  ------------------------------------------------------------------------------
  -- Change log: the Change Log button at the top right shows every version's
  -- changes (ns.CHANGELOG, see Changelog.lua) in a scrolling page in place of
  -- the tabs. Clicking a sidebar row goes back.
  ------------------------------------------------------------------------------
  local log = NewPage("changelog")
  local SECTIONS = { { "added", "New" }, { "changed", "Changed" }, { "removed", "Removed" }, { "fixed", "Fixed" } }
  local scroll = CreateFrame("ScrollFrame", nil, log, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT")
  scroll:SetPoint("BOTTOMRIGHT", -26, 0)
  local body = CreateFrame("Frame", nil, scroll)
  scroll:SetScrollChild(body)
  local text = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("TOPLEFT", 4, -4)
  text:SetJustifyH("LEFT")
  text:SetSpacing(4)
  local function DrawLog()
    local accent = "|cff" .. COLORS.accent
    local bullet, lines = accent .. "\226\128\162|r  ", {}
    for _, v in ipairs(ns.CHANGELOG) do
      lines[#lines + 1] = accent .. "Version " .. v.version .. "|r  |cff9d9d9d" .. v.date .. "|r"
      for _, sec in ipairs(SECTIONS) do
        if v[sec[1]] then
          lines[#lines + 1] = "|cffffffff" .. sec[2] .. "|r"
          for _, item in ipairs(v[sec[1]]) do lines[#lines + 1] = bullet .. item end
        end
      end
      lines[#lines + 1] = " "
    end
    local w = scroll:GetWidth()
    body:SetWidth(w)
    text:SetWidth(w - 8)
    text:SetText(table.concat(lines, "\n"))
    body:SetHeight(text:GetStringHeight() + 8)
  end
  log:SetScript("OnShow", DrawLog)
  scroll:SetScript("OnSizeChanged", DrawLog)

  ------------------------------------------------------------------------------
  -- Sidebar: a row per tab. The selected row has the selected background and
  -- an accent bar on its left. A group's tabs (see ns.TABS) are
  -- indented below a row with its name, which folds them up and back out;
  -- while folded, it is marked when one of them is open.
  ------------------------------------------------------------------------------
  local nav = opt:CreateTexture(nil, "BACKGROUND", nil, 1)
  nav:SetPoint("TOPLEFT", INSET, -HEAD_H)
  nav:SetPoint("BOTTOMLEFT", INSET, INSET)
  nav:SetWidth(NAV_W - INSET)
  nav:SetColorTexture(RGB("nav"))
  local navLine = opt:CreateTexture(nil, "BORDER")
  navLine:SetPoint("TOPLEFT", nav, "TOPRIGHT")
  navLine:SetPoint("BOTTOMLEFT", nav, "BOTTOMRIGHT")
  navLine:SetWidth(1)
  navLine:SetColorTexture(RGB("border"))

  local rows = {} -- top to bottom; each has key (nil for a group) and group (the name of the one it is under)
  local groups = {} -- [name] = the group's row, with fold, its plus or minus sign
  local shown -- the key of the page that is open

  -- Places the sidebar's rows and marks the open page's.
  local function DrawNav()
    local y, openGroup = HEAD_H + 8, nil
    for _, r in ipairs(rows) do
      local on = r.key == shown
      if on then openGroup = r.group end
      r:SetShown(not (r.group and db.navFolded[r.group]))
      if r:IsShown() then
        r:SetPoint("TOPLEFT", INSET, -y)
        y = y + r:GetHeight()
      end
      r:Mark(on)
    end
    for name, r in pairs(groups) do
      local folded = db.navFolded[name] or false
      r:Mark(folded and openGroup == name)
      r.fold:SetTexture("Interface\\Buttons\\UI-" .. (folded and "Plus" or "Minus") .. "Button-Up")
    end
  end

  -- Shows page key (see NewPage), unfolding the group it is
  -- under.
  Select = function(key)
    shown = key
    for k, p in pairs(pages) do p:SetShown(k == key) end
    for _, r in ipairs(rows) do
      if r.group and r.key == key then db.navFolded[r.group] = nil end
    end
    DrawNav()
  end

  -- Adds a row labelled text; one under a group is indented and smaller.
  local function NavRow(text, key, under, onClick)
    local r = CreateFrame("Button", nil, opt)
    r:SetSize(NAV_W - INSET, under and 22 or 28)
    r.key, r.group = key, under
    r.bg = r:CreateTexture(nil, "BACKGROUND", nil, 2)
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(RGB("active"))
    r.bar = r:CreateTexture(nil, "ARTWORK")
    r.bar:SetPoint("TOPLEFT")
    r.bar:SetPoint("BOTTOMLEFT")
    r.bar:SetWidth(3)
    r.bar:SetColorTexture(RGB("accent"))
    r:SetHighlightTexture(WHITE)
    r:GetHighlightTexture():SetVertexColor(RGB("active", 0.6))
    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.label:SetPoint("LEFT", under and 28 or 16, 0)
    r.label:SetText(text)
    if not under then
      -- The game's fonts have no bold weight: 2 points larger with a thin outline.
      local file, size = r.label:GetFont()
      r.label:SetFont(file, size + 2, "OUTLINE")
    end
    function r:Mark(on)
      self.bg:SetShown(on)
      self.bar:SetShown(on)
      if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(RGB("muted")) end
    end
    r:SetScript("OnClick", onClick)
    rows[#rows + 1] = r
    return r
  end
  for _, info in ipairs(TABS) do
    local name = info[3]
    if name and not groups[name] then
      local group = NavRow(name, nil, nil, function()
        db.navFolded[name] = not db.navFolded[name] or nil
        DrawNav()
      end)
      group.fold = group:CreateTexture(nil, "ARTWORK")
      group.fold:SetSize(14, 14)
      group.fold:SetPoint("RIGHT", -8, 0)
      groups[name] = group
    end
    NavRow(info[2], info[1], name, function() Select(info[1]) end)
  end

  Select("general")
end

--------------------------------------------------------------------------------
-- Slash commands: /faa
--   /faa            open or close options
--   /faa notes      open or close the notes window
--   /faa maps       open or close the maps window
--   /faa inspect    Gear Inspection
--   /faa buffs      Buff Inspection
--   /faa ml         set the master looter now
--   /faa tanks      choose main tanks
--   /faa cd         turn the raid cooldown tracker on or off
--   /faa runs       open or close the Instance Tracker window
--   /faa enemies    turn Enemy Frames on or off
--   /faa pull [n]   pull timer of n seconds (the Mark Bar setting when left
--                   out; 0 cancels)
-- SLASH_FAA1 and SlashCmdList.FAA are globals the game requires.
--------------------------------------------------------------------------------
SLASH_FAA1 = "/faa"
SlashCmdList.FAA = function(msg)
  msg = strtrim(msg:lower())
  local cmd, arg = msg:match("^(%S*)%s*(.-)$")
  if cmd == "" then
    ns.ToggleOptions()
  elseif cmd == "notes" then
    ns.ToggleNotes()
  elseif cmd == "maps" then
    ns.ToggleMaps()
  elseif cmd == "inspect" then
    ns.OpenInspect()
  elseif cmd == "buffs" then
    ns.OpenBuffCheck()
  elseif cmd == "ml" then
    ns.AssignMasterLooter()
  elseif cmd == "tanks" then
    ns.OpenMainTanks()
  elseif cmd == "cd" then
    ns.ToggleCooldowns()
  elseif cmd == "runs" then
    ns.ToggleTracker()
  elseif cmd == "enemies" then
    ns.ToggleEnemies()
  elseif cmd == "pull" then
    C_PartyInfo.DoCountdown(tonumber(arg) or db.pullSec)
  else
    ns.Print("/faa, /faa notes, /faa maps, /faa inspect, /faa buffs, /faa ml, /faa tanks, /faa cd,"
      .. " /faa runs, /faa enemies, /faa pull [seconds]")
  end
end
