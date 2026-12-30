local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Visual Maps
-- A planner for each raid boss: its room from above (see MapData.lua), with
-- raiders, roles, raid marks, areas, boss abilities, arrows and notes placed on
-- it, in phases that can be stepped through or played one after another.
-- Plans are made on the options page's Visual Maps tab (ns.BuildMapsPage) and
-- each change is saved at once. You have one plan per boss. Shared from there:
--   Push to Raid: the group leader or a raid assistant sends the plan to every
--     FAA user in the group; it pops up in their maps window.
--   to one player: they are asked whether to keep it.
-- A plan you get is kept beside your own and never replaces it, unless you
-- pick "Use as my plan" in the maps window's menu.
-- The maps window shows a plan to read, not edit: move, resize and lock it like
-- the notes window (see ns.Adjustable). On both, dragging the map moves it and
-- the mouse wheel zooms; the place is saved with the plan, so raiders see the
-- part of the map its author chose.
-- Maps in notes: a note can be linked to one boss's map, which opens with the
-- note. Sharing the note sends the map ahead of it, and whoever takes the note
-- gets the map too (see Notes.lua).
-- The page and the window are only made the first time they are opened, and do
-- nothing while closed.
-- A plan: { x, y = the yards at the middle of the view, w = yards across,
--   from = who shared it (nil for your own), phases = { { name, pieces } } }.
-- A piece: { k = kind, x, y = its place in yards } and, by kind,
--   "icon": icon = one of ICONS, label (a raider: their class and name)
--   "spell": id = spell ID, label, r = radius in yards, c = its color
--   "area": r, c, label     "arrow": x2, y2 = its tip, c     "note": label
-- Events: VOICE_CHAT_TTS_PLAYBACK_STARTED, VOICE_CHAT_TTS_PLAYBACK_FINISHED,
--   VOICE_CHAT_TTS_PLAYBACK_FAILED (addon messages MP and MW, see Core.lua)
-- SavedVariables: maps, mapShared, mapWin, mapAlpha, mapLocked, mapFontSize,
--   mapVoice, mapVoiceName, mapVoiceVolume
--------------------------------------------------------------------------------
local EMOJI = "Interface\\AddOns\\" .. addonName .. "\\Assets\\Emoji\\"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- a white disc
local WHITE = "Interface\\Buttons\\WHITE8X8"
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark" -- for a spell the game doesn't know
local ICON = 24 -- px: size of a piece's icon
local MAX_PHASES, MAX_PIECES, MAX_LABEL = 6, 100, 60 -- MAX_LABEL: letters
local MIN_W, MAX_W = 30, 2500 -- yards the view may be across

local MARKS = { "star", "circle", "diamond", "triangle", "moon", "square", "cross", "skull" }
local ROLES = { "tank", "healer", "melee", "ranged" }
local CLASSES = { "warrior", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid" }
local ICONS = {} -- [name] = true for every icon a piece may use, or its color for a class
for _, list in ipairs({ MARKS, ROLES }) do
  for _, name in ipairs(list) do ICONS[name] = true end
end
for _, class in ipairs(CLASSES) do ICONS[class] = C_ClassColor.GetClassColor(class:upper()) end
local RADII = { 3, 5, 8, 10, 12, 15, 20, 25, 30, 40 }
local COLORS = { { "Red", 1, 0.2, 0.2 }, { "Orange", 1, 0.55, 0.1 }, { "Yellow", 1, 0.9, 0.2 },
  { "Green", 0.3, 0.9, 0.3 }, { "Blue", 0.3, 0.6, 1 }, { "Purple", 0.7, 0.4, 1 }, { "White", 1, 1, 1 } }

local BOSSES, BY_NAME = {}, {} -- [encounter ID], [lower-case name] = its entry in ns.MAP_RAIDS
for _, raid in ipairs(ns.MAP_RAIDS) do
  for _, boss in ipairs(raid.bosses) do BOSSES[boss.id], BY_NAME[boss.name:lower()] = boss, boss end
end

local win -- the maps window
local shown, shownShared = ns.MAP_RAIDS[1].bosses[1], false -- the boss it shows; whether it is the plan you were sent
local page -- the Visual Maps tab, once made; page.Draw redraws it

--------------------------------------------------------------------------------
-- Plans
--------------------------------------------------------------------------------
-- A spell entry of a boss (see ns.MAP_RAIDS) as spell ID, radius (or nil).
local function SpellOf(entry)
  if type(entry) == "table" then return entry[1], entry[2] end
  return entry
end

-- Points plan's view at boss.
local function ResetView(plan, boss) plan.x, plan.y, plan.w = boss.x, boss.y, boss.w end

local fresh = {} -- [encounter ID] = your plan for a boss, until its first change saves it

-- Saves plan as yours for boss if it is new; call when it changes.
local function Save(boss, plan)
  if fresh[boss.id] == plan then db.maps[boss.id], fresh[boss.id] = plan, nil end
end

-- Your plan for boss; a new one has two phases with only the boss placed.
local function MyPlan(boss)
  local plan = db.maps[boss.id] or fresh[boss.id]
  if not plan then
    plan = { phases = {} }
    ResetView(plan, boss)
    for i, name in ipairs({ "Preparation", "The fight" }) do
      plan.phases[i] = { name = name,
        pieces = { { k = "spell", id = SpellOf(boss.spells[1]), x = boss.x, y = boss.y, label = boss.name } } }
    end
    fresh[boss.id] = plan
  end
  return plan
end

-- Whether v is an ordinary number from low to high (not NaN).
local function InRange(v, low, high) return type(v) == "number" and v >= low and v <= high end

-- text as a label: one line without the codes that color text or draw icons.
-- Nil when it is empty or not a text. Longer than MAX_LABEL letters of up to 4
-- bytes each: dropped.
local function Label(text)
  if type(text) ~= "string" or #text > MAX_LABEL * 4 then return nil end
  text = strtrim((text:gsub("[|%c]", " ")))
  return text ~= "" and text or nil
end

-- A received piece with only the fields its kind uses, or nil when it isn't valid.
local function CleanPiece(p)
  if type(p) ~= "table" or not InRange(p.x, -5000, 5000) or not InRange(p.y, -5000, 5000) then return nil end
  local new = { k = p.k, x = p.x, y = p.y, label = Label(p.label) }
  local color, radius = COLORS[p.c] and p.c or 1, InRange(p.r, 1, 100) and p.r or nil
  if p.k == "icon" and ICONS[p.icon] then
    new.icon = p.icon
  elseif p.k == "spell" and InRange(p.id, 1, 2 ^ 31 - 1) then
    new.id, new.r, new.c = math.floor(p.id), radius, color
  elseif p.k == "area" and radius then
    new.r, new.c = radius, color
  elseif p.k == "arrow" and InRange(p.x2, -5000, 5000) and InRange(p.y2, -5000, 5000) then
    new.x2, new.y2, new.c = p.x2, p.y2, color
  elseif p.k ~= "note" or not new.label then
    return nil
  end
  return new
end

-- The boss and plan in payload (from Pack), checked piece by piece since it
-- comes from another player; nothing when it isn't a valid plan.
local function Unpack(payload)
  local ok, t = pcall(function()
    return C_EncodingUtil.DeserializeCBOR(C_EncodingUtil.DecompressString(C_EncodingUtil.DecodeBase64(payload)))
  end)
  if not ok or type(t) ~= "table" or type(t.phases) ~= "table" then return end
  local boss = BOSSES[t.boss]
  if not boss or not InRange(t.x, -5000, 5000) or not InRange(t.y, -5000, 5000) or not InRange(t.w, MIN_W, MAX_W) then
    return
  end
  local plan = { x = t.x, y = t.y, w = t.w, phases = {} }
  for i = 1, math.min(#t.phases, MAX_PHASES) do
    local ph = t.phases[i]
    if type(ph) ~= "table" or type(ph.pieces) ~= "table" then return end
    local pieces = {}
    for j = 1, math.min(#ph.pieces, MAX_PIECES) do pieces[#pieces + 1] = CleanPiece(ph.pieces[j]) end
    plan.phases[i] = { name = Label(ph.name) or "Phase " .. i, pieces = pieces }
  end
  if plan.phases[1] then return boss, plan end
end

-- plan for boss as text for an addon message.
local function Pack(boss, plan)
  return C_EncodingUtil.EncodeBase64(C_EncodingUtil.CompressString(C_EncodingUtil.SerializeCBOR({
    boss = boss.id, x = plan.x, y = plan.y, w = plan.w, phases = plan.phases })))
end

-- Asks for a line of text in a small window; onOK(text) runs unless it is left
-- empty or closed.
local input
local function AskText(title, text, onOK)
  if not input then
    input = ns.Window("FAAMapText", 320, 110, "")
    input:SetFrameStrata("DIALOG")
    input.box = CreateFrame("EditBox", nil, input, "InputBoxTemplate")
    input.box:SetSize(270, 20)
    input.box:SetPoint("TOP", 2, -42)
    input.box:SetMaxLetters(MAX_LABEL)
    input.box:SetScript("OnEscapePressed", function() input:Hide() end)
    input.ok = CreateFrame("Button", nil, input, "UIPanelButtonTemplate")
    input.ok:SetSize(100, 22)
    input.ok:SetPoint("BOTTOM", 0, 16)
    input.ok:SetText(OKAY)
    input.box:SetScript("OnEnterPressed", function() input.ok:Click() end)
  end
  input.title:SetText(title)
  input.box:SetText(text or "")
  input.ok:SetScript("OnClick", function()
    input:Hide()
    local answer = Label(input.box:GetText())
    if answer then onOK(answer) end
  end)
  input:Show()
  input.box:SetFocus()
  input.box:HighlightText()
end

--------------------------------------------------------------------------------
-- Reading aloud
-- Play reads each phase's name and notes with the game's own text to speech, at
-- the speed set in the game's Text to Speech options and FAA's own volume. The
-- voices are those the computer has for it. Only you hear it. The speech events
-- are on only while something is read.
--------------------------------------------------------------------------------
local playing -- the canvas Play is running on
local speech -- what is being read: { id = its number, once it started, Done }

local function ListenSpeech(on)
  ns.Listen("VOICE_CHAT_TTS_PLAYBACK_STARTED", on)
  ns.Listen("VOICE_CHAT_TTS_PLAYBACK_FINISHED", on)
  ns.Listen("VOICE_CHAT_TTS_PLAYBACK_FAILED", on)
end

ns.On("VOICE_CHAT_TTS_PLAYBACK_STARTED", function(id)
  if speech and not speech.id then speech.id = id end
end, true)

-- Speech number id ended; other addons and the game's chat reader have theirs.
local function Ended(id)
  if not speech or speech.id ~= id then return end
  local Done = speech.Done
  speech = nil
  ListenSpeech(false)
  Done()
end
ns.On("VOICE_CHAT_TTS_PLAYBACK_FINISHED", Ended, true)
ns.On("VOICE_CHAT_TTS_PLAYBACK_FAILED", Ended, true)

-- Stops reading, without running Done.
local function Hush()
  if not speech then return end
  speech = nil
  ListenSpeech(false)
  C_VoiceChat.StopSpeakingText()
end

-- Whether what Speak was given can be heard now.
local function Speaking() return speech ~= nil and speech.id ~= nil end

-- Words in the names of the voices that sound least robotic.
local NATURAL = { "natural", "neural", "premium", "enhanced" }

-- The voice to read with ({ voiceID, name }); nil when the computer has none.
-- The one picked in FAA; else a natural one; else the one picked in the game's
-- options; else the first there is.
local function Voice()
  local voices, gameId = C_VoiceChat.GetTtsVoices(), C_TTSSettings.GetVoiceOptionID(Enum.TtsVoiceType.Standard)
  local natural, game
  for _, v in ipairs(voices) do
    if v.name == db.mapVoiceName then return v end
    for _, word in ipairs(NATURAL) do
      if v.name:lower():find(word, 1, true) then natural = natural or v end
    end
    if v.voiceID == gameId then game = v end
  end
  return natural or game or voices[1]
end

-- Reads text aloud, then runs Done. Does nothing when the computer has no voice.
local function Speak(text, Done)
  local voice = Voice()
  if not voice then return end
  speech = { Done = Done }
  ListenSpeech(true)
  C_VoiceChat.SpeakText(voice.voiceID, text, C_TTSSettings.GetSpeechRate(), db.mapVoiceVolume, false)
end

-- Turns reading aloud on or off. Turned off while reading, Play moves on.
local function ToggleVoice()
  db.mapVoice = not db.mapVoice
  if db.mapVoice or not speech then return end
  local Done = speech.Done
  Hush()
  Done()
end

-- Opens a window on adding a voice. The game reads Windows' SAPI 5 voices; those
-- added in Windows' Settings are of another kind (OneCore).
local voiceHelp
local function ShowVoiceHelp()
  if not voiceHelp then
    voiceHelp = ns.Window(nil, 420, 330, "How to add a voice")
    local text = voiceHelp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 22, -46)
    text:SetPoint("RIGHT", -22, 0)
    text:SetJustifyH("LEFT")
    text:SetSpacing(4)
    text:SetText("FAA can only use the voices the game finds on your computer. Try the ones in the list first.\n\n"
      .. "On Windows, the game only finds the older |cffffd100Desktop|r voices, such as David and Zira. Voices you add"
      .. " in Windows' own Settings don't show up here, and neither do its natural voices.\n\nTo add one that does:\n"
      .. "1. Install a voice made for |cffffd100SAPI 5|r, from a maker you trust.\n"
      .. "2. Exit the game completely and start it again.\n"
      .. "3. Right-click the |cffffd100Voice|r button on the map and pick it.")
  end
  voiceHelp:Show()
end

-- Stops Play and reads a sample, to hear a voice or volume just picked.
local function Sample()
  if playing then playing.Stop() end
  Hush()
  Speak("This is the voice that reads your maps.", function() end)
end

-- Adds the computer's voices to menu, with the volume and how to add more;
-- picking a voice or volume reads a sample.
local function VoiceMenu(menu)
  local voices = C_VoiceChat.GetTtsVoices()
  menu:CreateButton("How to add a voice...", ShowVoiceHelp)
  menu:CreateDivider()
  if not voices[1] then
    menu:CreateTitle("The game found no voices")
    return
  end
  menu:SetScrollMode(300)
  local volume = menu:CreateButton("Volume")
  for pct = 100, 20, -20 do
    volume:CreateRadio(pct .. "%", function() return db.mapVoiceVolume == pct end, function()
      db.mapVoiceVolume = pct
      Sample()
    end)
  end
  menu:CreateDivider()
  local function Add(text, name)
    menu:CreateRadio(text, function() return db.mapVoiceName == name end, function()
      db.mapVoiceName = name
      Sample()
    end)
  end
  Add("Automatic (most natural)", "")
  for _, v in ipairs(voices) do Add(v.name, v.name) end
end

-- What is read for phase: its name, then its notes from top to bottom.
local function PhaseText(phase)
  local notes = {}
  for _, p in ipairs(phase.pieces) do
    if p.k == "note" then notes[#notes + 1] = p end
  end
  table.sort(notes, function(a, b)
    if a.y ~= b.y then return a.y < b.y end
    return a.x < b.x
  end)
  local lines = { phase.name }
  for _, p in ipairs(notes) do lines[#lines + 1] = p.label end
  -- The voice takes <...> as commands, and a map can come from another player.
  return (table.concat(lines, ". "):gsub("[<>&]", " "))
end

--------------------------------------------------------------------------------
-- Map canvas
-- Draws one phase of a plan on its boss's map, for the page and the window.
--------------------------------------------------------------------------------
-- Entry i of pool, made with New() when there is none yet; shown.
local function Take(pool, i, New)
  if not pool[i] then pool[i] = New() end
  pool[i]:Show()
  return pool[i]
end

-- Hides pool's entries after the first n.
local function HideRest(pool, n)
  for i = n + 1, #pool do pool[i]:Hide() end
end

-- New canvas on parent. edit: nil for one that only shows, or the page's
-- functions: Down(button) for a click on the map (true: it was used), Grab(piece,
-- tip) for a left click on a piece (tip: on an arrow's tip), and Menu(piece)
-- for a right click on one. c.Phase() runs when Play changes the phase.
local function NewCanvas(parent, edit)
  local c = CreateFrame("Frame", nil, parent)
  c:SetClipsChildren(true)
  c:EnableMouse(true)
  local back = c:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(0.05, 0.05, 0.06)
  -- The pictures are placed once, 1 px to the yard; zooming scales their frame.
  local map = CreateFrame("Frame", nil, c)
  map:SetSize(1, 1)
  -- The pieces are drawn on a frame that isn't scaled, so icons keep their size.
  local layer = CreateFrame("Frame", nil, c)
  layer:SetAllPoints()
  layer:SetFrameLevel(map:GetFrameLevel() + 2)
  local tiles, icons, discs, lines = {}, {}, {}, {}
  c.phase = 1

  -- Pixels per yard, and the yards at the canvas's top left corner.
  local function View()
    local s = c:GetWidth() / c.plan.w
    return s, c.plan.x - c.plan.w / 2, c.plan.y - c:GetHeight() / s / 2
  end

  -- The mouse's place on the map, in yards.
  function c.Mouse()
    local s, left, top = View()
    local x, y = GetCursorPosition()
    local px = c:GetEffectiveScale()
    return left + (x / px - c:GetLeft()) / s, top + (c:GetTop() - y / px) / s
  end

  -- Runs Move() on each frame while a mouse button is held, from when the mouse
  -- has moved a few pixels; Begin (optional) runs right before the first.
  function c.Drag(Move, Begin)
    local x0, y0 = GetCursorPosition()
    local moving
    c:SetScript("OnUpdate", function()
      if not IsMouseButtonDown() then
        c:SetScript("OnUpdate", nil)
        return
      end
      local x, y = GetCursorPosition()
      if not moving and math.abs(x - x0) + math.abs(y - y0) > 4 then
        moving = true
        if Begin then Begin() end
      end
      if moving then Move() end
    end)
  end

  -- Lets the mouse pull the map along.
  local function Pan()
    local x0, y0 = c.Mouse()
    c.Drag(function()
      local x, y = c.Mouse()
      c.plan.x, c.plan.y = c.plan.x + x0 - x, c.plan.y + y0 - y
      Save(c.boss, c.plan)
      c.Draw()
    end)
  end

  -- Shows by times as many yards (under 1: closer), keeping the spot at x, y
  -- (yards; nil: the middle) where it is.
  function c.Zoom(by, x, y)
    local plan = c.plan
    local w = math.max(MIN_W, math.min(MAX_W, plan.w * by))
    by = w / plan.w
    x, y = x or plan.x, y or plan.y
    plan.x, plan.y, plan.w = x + (plan.x - x) * by, y + (plan.y - y) * by, w
    Save(c.boss, plan)
    c.Draw()
  end

  local function NewIcon()
    local b = CreateFrame("Button", nil, layer)
    b:RegisterForClicks("RightButtonUp")
    b:SetMouseClickEnabled(edit ~= nil)
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetAllPoints()
    b.back:SetColorTexture(0, 0, 0, 0.7)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b:SetScript("OnEnter", function(self)
      if self.piece.k ~= "spell" then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetSpellByID(self.piece.id)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    if edit then
      b:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and not edit.Down(button) then edit.Grab(self.piece, self.tip) end
      end)
      b:SetScript("OnClick", function(self, button)
        if not edit.Down(button) then edit.Menu(self.piece) end
      end)
    end
    return b
  end
  local function NewDisc()
    local t = layer:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(CIRCLE)
    return t
  end
  local function NewLine()
    local l = layer:CreateLine(nil, "ARTWORK")
    l:SetThickness(3)
    return l
  end

  -- Draws the current phase's pieces.
  local function DrawPieces()
    local s, left, top = View()
    local font = GameFontHighlight:GetFont()
    local nIcon, nDisc, nLine = 0, 0, 0
    local function X(x) return (x - left) * s end
    local function Y(y) return (top - y) * s end
    -- A button for piece p at x, y (yards), size px across.
    local function Icon(p, x, y, size)
      nIcon = nIcon + 1
      local b = Take(icons, nIcon, NewIcon)
      b.piece, b.tip = p, nil
      b:SetSize(size, size)
      b:ClearAllPoints()
      b:SetPoint("CENTER", c, "TOPLEFT", X(x), Y(y))
      b.back:Hide()
      b.tex:SetVertexColor(1, 1, 1)
      b.label:SetFont(font, db.mapFontSize, "OUTLINE")
      b.label:ClearAllPoints()
      b.label:SetPoint("TOP", b, "BOTTOM", 0, -1)
      b.label:SetTextColor(1, 1, 1)
      b.label:SetText(p.label or "")
      return b
    end
    local function Line(color, x1, y1, x2, y2)
      nLine = nLine + 1
      local l = Take(lines, nLine, NewLine)
      l:SetColorTexture(color[2], color[3], color[4])
      l:SetStartPoint("TOPLEFT", c, x1, y1)
      l:SetEndPoint("TOPLEFT", c, x2, y2)
    end
    for _, p in ipairs(c.plan.phases[c.phase].pieces) do
      local color = COLORS[p.c or 1]
      if p.r then
        nDisc = nDisc + 1
        local d = Take(discs, nDisc, NewDisc)
        d:SetSize(p.r * 2 * s, p.r * 2 * s)
        d:ClearAllPoints()
        d:SetPoint("CENTER", c, "TOPLEFT", X(p.x), Y(p.y))
        d:SetVertexColor(color[2], color[3], color[4], 0.35)
      end
      if p.k == "icon" then
        local b = Icon(p, p.x, p.y, ICON)
        b.tex:SetTexture(EMOJI .. p.icon)
        if ICONS[p.icon] ~= true then b.label:SetTextColor(ICONS[p.icon]:GetRGB()) end
      elseif p.k == "spell" then
        Icon(p, p.x, p.y, ICON).tex:SetTexture(C_Spell.GetSpellTexture(p.id) or UNKNOWN)
      elseif p.k == "note" then
        local b = Icon(p, p.x, p.y, ICON)
        b.tex:SetTexture(nil)
        b.back:Show()
        b.label:ClearAllPoints()
        b.label:SetPoint("CENTER")
        b:SetSize(b.label:GetStringWidth() + 10, b.label:GetStringHeight() + 8)
      else -- an area, or an arrow's two ends: dots to take hold of
        local b = Icon(p, p.x, p.y, 12)
        b.tex:SetTexture(CIRCLE)
        b.tex:SetVertexColor(color[2], color[3], color[4])
        if p.k == "arrow" then
          local x1, y1, x2, y2 = X(p.x), Y(p.y), X(p.x2), Y(p.y2)
          Line(color, x1, y1, x2, y2)
          local angle = math.atan2(y1 - y2, x1 - x2)
          for _, turn in ipairs({ -0.5, 0.5 }) do
            Line(color, x2, y2, x2 + 14 * math.cos(angle + turn), y2 + 14 * math.sin(angle + turn))
          end
          local tip = Icon(p, p.x2, p.y2, 12)
          tip.tip = true
          tip.label:SetText("")
          tip.tex:SetTexture(CIRCLE)
          tip.tex:SetVertexColor(color[2], color[3], color[4], edit and 0.6 or 0)
        end
      end
    end
    HideRest(icons, nIcon)
    HideRest(discs, nDisc)
    HideRest(lines, nLine)
  end

  -- Redraws the view and the pieces.
  function c.Draw()
    local plan = c.plan
    if not plan then return end
    c.phase = math.min(c.phase, #plan.phases)
    if c:GetWidth() < 1 then return end
    local info = ns.MAPS[c.boss.map]
    plan.x, plan.y = math.max(0, math.min(info.w, plan.x)), math.max(0, math.min(info.h, plan.y))
    local s, left, top = View()
    map:SetScale(s)
    map:ClearAllPoints()
    map:SetPoint("TOPLEFT", c, "TOPLEFT", -left, top) -- in map's own scale, so in yards
    DrawPieces()
  end

  local function NewTile()
    local t = map:CreateTexture(nil, "ARTWORK")
    -- Without these, thin gaps show between pictures at some zooms.
    t:SetSnapToPixelGrid(false)
    t:SetTexelSnappingBias(0)
    return t
  end

  -- Shows plan on boss's map, from phase 1 when it isn't the one shown.
  function c.Load(boss, plan)
    if c.plan ~= plan then
      c.Stop()
      c.phase = 1
    end
    c.plan = plan
    if c.boss ~= boss then
      c.boss = boss
      local info, hide = ns.MAPS[boss.map], {}
      for _, file in ipairs(boss.hide or {}) do hide[file] = true end
      local n = 0
      for _, p in ipairs(info.pieces) do
        if not hide[p[1]] then
          n = n + 1
          local t = Take(tiles, n, NewTile)
          -- Later pictures go over earlier ones; a layer has 16 levels at most.
          t:SetDrawLayer("ARTWORK", math.min(7, math.floor(n / 9) - 8))
          -- Clear outside the picture: turned pictures leave their box's corners empty.
          t:SetTexture(p[1], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
          t:SetSize(p[4] or info.size[1], p[5] or info.size[2])
          t:ClearAllPoints()
          t:SetPoint("TOPLEFT", map, "TOPLEFT", p[2], -p[3])
          if p[6] then t:SetTexCoord(unpack(p, 6)) else t:SetTexCoord(unpack(info.coords)) end
        end
      end
      HideRest(tiles, n)
    end
    c.Draw()
  end

  local timer
  function c.Stop()
    if playing ~= c then return end
    playing = nil
    timer:Cancel()
    Hush()
  end

  -- Shows the phase Play is at and reads it out. The next one follows when it
  -- has been read, and after 3 seconds at least; with nothing to hear (reading
  -- is off or doesn't start), after 3 seconds.
  local function PlayPhase()
    local waited, read
    local function Next()
      if c.phase >= #c.plan.phases then
        c.Stop()
        return
      end
      timer:Cancel()
      Hush()
      c.phase = c.phase + 1
      PlayPhase()
    end
    timer = C_Timer.NewTimer(3, function()
      waited = true
      if read or not Speaking() then
        Next()
      else
        timer = C_Timer.NewTimer(60, Next) -- in case the game never says it ended
      end
    end)
    c.Phase()
    if not db.mapVoice then return end
    Speak(PhaseText(c.plan.phases[c.phase]), function()
      read = true
      if waited then Next() end
    end)
  end

  -- Plays the phases from the first; again: stops. One map plays at a time.
  function c.Play()
    if playing == c then
      c.Stop()
      return
    end
    if playing then playing.Stop() end
    Hush() -- a voice's sample
    playing = c
    c.phase = 1
    PlayPhase()
  end

  c:SetScript("OnMouseDown", function(_, button)
    if not (edit and edit.Down(button)) and button == "LeftButton" then Pan() end
  end)
  c:SetScript("OnMouseWheel", function(_, delta) c.Zoom(delta > 0 and 1 / 1.2 or 1.2, c.Mouse()) end)
  c:SetScript("OnSizeChanged", c.Draw)
  c:SetScript("OnHide", function()
    c:SetScript("OnUpdate", nil)
    c.Stop()
  end)
  return c
end

--------------------------------------------------------------------------------
-- Maps window
--------------------------------------------------------------------------------
-- Draws the window's plan, its title and phase name.
local function DrawWindow()
  local plan = shownShared and db.mapShared[shown.id] or MyPlan(shown)
  win.title:SetText(shown.name .. (plan.from and "  |cffa0a0a0from " .. plan.from .. "|r" or ""))
  win.canvas.Load(shown, plan)
  win.phase:SetText(("%d/%d  %s"):format(win.canvas.phase, #plan.phases, plan.phases[win.canvas.phase].name))
end

-- Redraws the window if it is open, after the page changed a plan.
local function RefreshWindow()
  if win and win:IsShown() then DrawWindow() end
end

-- The window's menu: your plans by raid, the plans you were sent, and its look.
local function Menu(_, root)
  -- Adds boss's plan (yours, or the one you were sent) to menu.
  local function Add(menu, boss, shared, text)
    menu:CreateRadio(text, function() return shown == boss and shownShared == shared end,
      function() ns.ShowMap(boss, shared) end)
  end
  root:CreateTitle("My plans")
  for _, raid in ipairs(ns.MAP_RAIDS) do
    local sub = root:CreateButton(raid.name)
    for _, boss in ipairs(raid.bosses) do Add(sub, boss, false, boss.name) end
  end
  if next(db.mapShared) then
    local sub = root:CreateButton("Shared with me")
    for _, raid in ipairs(ns.MAP_RAIDS) do
      for _, boss in ipairs(raid.bosses) do
        local plan = db.mapShared[boss.id]
        if plan then Add(sub, boss, true, ("%s (from %s)"):format(boss.name, plan.from)) end
      end
    end
  end
  if shownShared then
    root:CreateButton("Use as my plan", function()
      local boss = shown
      ns.Confirm(("Replace your own plan for %s with this one?"):format(boss.name), ACCEPT, CANCEL, function()
        local plan = CopyTable(db.mapShared[boss.id])
        plan.from = nil
        db.maps[boss.id], fresh[boss.id] = plan, nil
        ns.ShowMap(boss, false)
        if page and page:IsVisible() then page.Draw() end
      end)
    end)
  end
  root:CreateDivider()
  ns.LookMenu(root, win, "map", DrawWindow)
  VoiceMenu(root:CreateButton("Voice"))
  root:CreateButton("Edit maps...", function() ns.OpenOptions("maps") end)
end

local function BuildWindow()
  -- Unnamed, so Escape doesn't close it in the middle of a fight.
  win = ns.Window(nil, db.mapWin.w, db.mapWin.h, "")
  ns.Adjustable(win, "map", Menu)
  win:SetFrameStrata("MEDIUM")
  win:SetResizeBounds(340, 260, 1200, 1000)
  win.canvas = NewCanvas(win)
  win.canvas:SetPoint("TOPLEFT", 16, -38)
  win.canvas:SetPoint("BOTTOMRIGHT", -16, 42)
  win.canvas.Phase = DrawWindow
  local function Button(text, w, point, x, onClick)
    local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetPoint(point, x, 15)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
  end
  -- Shows the phase by steps on.
  local function Step(by)
    win.canvas.Stop()
    win.canvas.phase = math.max(1, math.min(#win.canvas.plan.phases, win.canvas.phase + by))
    DrawWindow()
  end
  Button("<", 26, "BOTTOMLEFT", 16, function() Step(-1) end)
  Button(">", 26, "BOTTOMLEFT", 44, function() Step(1) end)
  Button("Play", 54, "BOTTOMRIGHT", -30, function() win.canvas.Play() end)
  -- Reading aloud: click for on and off, right-click to pick the voice and volume.
  local voice = Button("", 74, "BOTTOMRIGHT", -88)
  local function Label() voice:SetText(db.mapVoice and "Voice on" or "Voice off") end
  Label()
  voice:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  voice:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      MenuUtil.CreateContextMenu(self, function(_, root) VoiceMenu(root) end)
    else
      ToggleVoice()
      Label()
    end
  end)
  voice:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Read aloud on Play", 1, 1, 1)
    GameTooltip:AddLine("Click to turn on or off. Right-click to pick the voice and volume. Only you hear it.", nil, nil, nil, true)
    GameTooltip:Show()
  end)
  voice:SetScript("OnLeave", GameTooltip_Hide)
  win.phase = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.phase:SetPoint("BOTTOMLEFT", 80, 20)
  win.phase:SetPoint("RIGHT", voice, "LEFT", -6, 0)
  win.phase:SetJustifyH("LEFT")
  win.phase:SetWordWrap(false)
  win:SetScript("OnShow", DrawWindow)
end

-- Shows boss's plan in the maps window: the one you were sent when shared is
-- true, else your own.
function ns.ShowMap(boss, shared)
  if not win then BuildWindow() end
  shown, shownShared = boss, shared
  if win:IsShown() then DrawWindow() else win:Show() end
end

function ns.ToggleMaps()
  if win and win:IsShown() then win:Hide() else ns.ShowMap(shown, shownShared) end
end

--------------------------------------------------------------------------------
-- Sharing
--------------------------------------------------------------------------------
-- Sends your plan for boss to target (a full name), or to the group when
-- target is nil.
local function SendMap(boss, target)
  local plan = MyPlan(boss)
  if target then
    ns.Send("MW", Pack(boss, plan), "WHISPER", target)
    ns.Print(("Sending your map of %s to %s. They need FAA 2.7.0 or newer to get it."):format(boss.name, target))
    return
  end
  local channel = ns.GroupChannel()
  if not channel or not ns.IsLead("player") then
    ns.Print("Only the group leader or a raid assistant can push maps to the raid.")
    return
  end
  ns.Send("MP", Pack(boss, plan), channel)
  ns.Print(("Pushing your map of %s to the raid."):format(boss.name))
end

-- Keeps a plan sender shared, and shows it.
local function Keep(boss, plan, sender)
  plan.from = sender
  db.mapShared[boss.id] = plan
  ns.ShowMap(boss, true)
end

ns.comm.MP = function(sender, payload, channel)
  local unit = ns.UnitByName(sender)
  if channel == "WHISPER" or not unit or not ns.IsLead(unit) then return end
  local boss, plan = Unpack(payload)
  if not boss then return end
  ns.Print(("%s pushed a map of %s."):format(sender, boss.name))
  Keep(boss, plan, sender)
end

ns.comm.MW = function(sender, payload, channel)
  local boss, plan = Unpack(payload)
  if channel ~= "WHISPER" or not boss then return end
  ns.Confirm(("%s sent you a map of %s. Keep it?"):format(sender, boss.name), ACCEPT, DECLINE,
    function() Keep(boss, plan, sender) end)
end

--------------------------------------------------------------------------------
-- Maps in notes
--------------------------------------------------------------------------------
-- The boss called name, in any letter case (see ns.MAP_RAIDS), or nil.
function ns.MapBoss(name) return BY_NAME[strtrim(name):lower()] end

-- The boss whose map note is linked to; nil without a note or a link.
function ns.NoteBoss(note) return note and BOSSES[note.map] end

-- Whether note's map is the plan sent with it, not your own.
local function SentPlan(note) return note.mapSent and db.mapShared[note.map] ~= nil or false end

-- Opens the map note is linked to, if any.
function ns.OpenNoteMap(note)
  local boss = ns.NoteBoss(note)
  if boss then ns.ShowMap(boss, SentPlan(note)) end
end

-- Closes the map note is linked to when it is open, else opens it.
function ns.ToggleNoteMap(note)
  if win and win:IsShown() and shown == ns.NoteBoss(note) and shownShared == SentPlan(note) then
    win:Hide()
  else
    ns.OpenNoteMap(note)
  end
end

-- The map note is linked to, as you see it, packed for an addon message; nil
-- without one.
function ns.PackNoteMap(note)
  local boss = ns.NoteBoss(note)
  return boss and Pack(boss, SentPlan(note) and db.mapShared[boss.id] or MyPlan(boss))
end

-- Keeps the map in pack that sender sent with a note, without opening it.
-- Returns its boss's encounter ID, or nil when it isn't valid.
function ns.KeepNoteMap(pack, sender)
  local boss, plan = Unpack(pack)
  if not boss then return end
  plan.from = sender
  db.mapShared[boss.id] = plan
  RefreshWindow()
  return boss.id
end

--------------------------------------------------------------------------------
-- Import and export
-- For the Import/Export tab: each map is one line, "@@ FAA map <boss>: " and
-- the plan as Pack writes it. It can stand between exported notes (see
-- ns.ImportNotes, which skips these lines).
--------------------------------------------------------------------------------
-- The bosses you have a plan for, as { encounter ID, name, raid }, in the
-- raids' order.
function ns.SavedMaps()
  local list = {}
  for _, raid in ipairs(ns.MAP_RAIDS) do
    for _, boss in ipairs(raid.bosses) do
      if db.maps[boss.id] then list[#list + 1] = { boss.id, boss.name, raid.name } end
    end
  end
  return list
end

-- Your plan for the boss with encounter ID id, as text to copy.
function ns.ExportMap(id)
  return ("@@ FAA map %s: %s"):format(BOSSES[id].name, Pack(BOSSES[id], db.maps[id]))
end

-- Saves the maps in text as your plans, replacing the one you have for the same
-- boss. Returns how many were added, replaced and unreadable.
function ns.ImportMaps(text)
  local added, replaced, bad = 0, 0, 0
  for payload in text:gmatch("@@ FAA map [^:\r\n]*:[ \t]*([%w+/=]*)") do
    local boss, plan = Unpack(payload)
    if boss then
      if db.maps[boss.id] then replaced = replaced + 1 else added = added + 1 end
      db.maps[boss.id], fresh[boss.id] = plan, nil
    else
      bad = bad + 1
    end
  end
  RefreshWindow()
  return added, replaced, bad
end

-- Deletes your plan for the boss with encounter ID id; it starts over.
function ns.DeleteMap(id)
  db.maps[id] = nil
  RefreshWindow()
end

--------------------------------------------------------------------------------
-- Visual Maps page
-- The raid's bosses on the left, the map with its tools in the middle, its
-- phases and the share buttons below, and the boss's abilities in a panel
-- beside the options window. Picking a tool or an ability takes a piece in
-- hand; the next click on the map puts it there.
--------------------------------------------------------------------------------
-- Fills P, the options page. BOX: the backdrop of its lists. SidePanel(P,
-- title) makes a panel beside the window; Recipient(box, what) reads who to
-- send to (both from Options.lua). Runs when the page is first opened.
function ns.BuildMapsPage(P, BOX, SidePanel, Recipient)
  local LEFT, TOP, BOTTOM = 160, -56, 60 -- the map's edges on the page
  page = P
  P.boss = shown
  local raid = ns.MAP_RAIDS[1]
  local held -- the piece in hand
  local undo, redo = {}, {} -- the phases before each change, and those undone
  local canvas, hint, undoButton, redoButton

  local function Button(parent, text, w, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
  end

  ------------------------------------------------------------------------------
  -- Changes, undo and the piece in hand
  ------------------------------------------------------------------------------
  local function Hint()
    hint:SetText(held and "|cffffd100Click the map to place it.|r Right-click to cancel."
      or "Drag a piece to move it, right-click it for more. Drag the map to move around; the wheel zooms.")
  end

  -- Keeps the phases as they are now, for Undo. Call before each change.
  local function Remember()
    Save(P.boss, canvas.plan)
    undo[#undo + 1] = CopyTable(canvas.plan.phases)
    if #undo > 30 then table.remove(undo, 1) end
    wipe(redo)
  end

  -- Goes back to the last entry of from, keeping the present in to.
  local function Swap(from, to)
    to[#to + 1] = canvas.plan.phases
    canvas.plan.phases = table.remove(from)
    Save(P.boss, canvas.plan)
    P.Draw()
  end

  local function Hold(piece)
    held = piece
    Hint()
  end

  -- The pieces of the phase shown.
  local function Pieces() return canvas.plan.phases[canvas.phase].pieces end

  -- Yards to a tenth, which keeps shared plans short.
  local function Round(v) return math.floor(v * 10 + 0.5) / 10 end

  -- Moves piece with the mouse while a button is held; with tip, moves an
  -- arrow's tip, right to the mouse. Begin (optional): see Drag.
  local function Follow(piece, tip, Begin)
    local kx, ky = tip and "x2" or "x", tip and "y2" or "y"
    local x0, y0 = canvas.Mouse()
    local dx, dy = tip and 0 or piece[kx] - x0, tip and 0 or piece[ky] - y0
    canvas.Drag(function()
      local x, y = canvas.Mouse()
      piece[kx], piece[ky] = Round(x + dx), Round(y + dy)
      canvas.Draw()
      RefreshWindow()
    end, Begin)
  end

  local edit = {}
  function edit.Down(button)
    if not held then return false end
    if button == "LeftButton" then
      if #Pieces() >= MAX_PIECES then
        ns.Print(("A phase holds %d pieces at most."):format(MAX_PIECES))
      else
        Remember()
        local piece = held
        local x, y = canvas.Mouse()
        piece.x, piece.y = Round(x), Round(y)
        -- Drag to draw an arrow; a click alone leaves one 10 yards long.
        if piece.k == "arrow" then piece.x2, piece.y2 = piece.x + 10, piece.y end
        table.insert(Pieces(), piece)
        Follow(piece, piece.k == "arrow")
      end
    end
    Hold(nil)
    P.Draw()
    return true
  end

  function edit.Grab(piece, tip)
    Follow(piece, tip, function()
      Remember()
      P.Draw()
    end)
  end

  function edit.Menu(piece)
    -- A change made from the menu.
    local function Set(key, value)
      Remember()
      piece[key] = value
      P.Draw()
    end
    MenuUtil.CreateContextMenu(canvas, function(_, root)
      if piece.k ~= "arrow" then
        root:CreateButton(piece.k == "note" and "Edit text..." or "Name...", function()
          AskText("Text on the map", piece.label, function(text) Set("label", text) end)
        end)
      end
      if piece.k == "spell" or piece.k == "area" then
        local size = root:CreateButton("Radius")
        if piece.k == "spell" then
          size:CreateRadio("None", function() return piece.r == nil end, function() Set("r", nil) end)
        end
        for _, r in ipairs(RADII) do
          size:CreateRadio(r .. " yards", function() return piece.r == r end, function() Set("r", r) end)
        end
      end
      if piece.r or piece.k == "arrow" then
        local colors = root:CreateButton("Color")
        for i, color in ipairs(COLORS) do
          colors:CreateRadio(color[1], function() return (piece.c or 1) == i end, function() Set("c", i) end)
        end
      end
      root:CreateButton(DELETE, function()
        Remember()
        ns.Remove(Pieces(), piece)
        P.Draw()
      end)
    end)
  end

  canvas = NewCanvas(P, edit)
  canvas:SetPoint("TOPLEFT", LEFT, TOP)
  canvas:SetPoint("BOTTOMRIGHT", 0, BOTTOM)
  P.canvas = canvas

  ------------------------------------------------------------------------------
  -- Tools: a row over the map; the view and undo buttons over that.
  ------------------------------------------------------------------------------
  -- Button in the row y px from the top, x px from the map's left edge.
  local function Tool(text, w, x, y, onClick)
    local b = Button(P, text, w, onClick)
    b:SetPoint("TOPLEFT", LEFT + x, y)
    return b
  end
  -- Tool whose menu lists names, each of which takes that icon in hand.
  local function IconTool(text, x, names)
    Tool(text, 78, x, -28, function(self)
      MenuUtil.CreateContextMenu(self, function(_, root)
        for _, name in ipairs(names) do
          root:CreateButton("|T" .. EMOJI .. name .. ":16|t  " .. name:gsub("^%l", string.upper),
            function() Hold({ k = "icon", icon = name }) end)
        end
      end)
    end)
  end
  Tool("Raider", 78, 0, -28, function(self)
    MenuUtil.CreateContextMenu(self, function(_, root)
      local names = {}
      for _, unit in ipairs(ns.GroupUnits()) do
        local name = ns.FullName(unit)
        local _, class = UnitClass(unit)
        if name and class and ICONS[class:lower()] then names[#names + 1] = { name, class:lower() } end
      end
      table.sort(names, function(a, b) return a[1] < b[1] end)
      root:CreateTitle(IsInGroup() and "Your group" or "Not in a group")
      for _, e in ipairs(names) do
        root:CreateButton(ICONS[e[2]]:WrapTextInColorCode(e[1]),
          function() Hold({ k = "icon", icon = e[2], label = e[1] }) end)
      end
      root:CreateDivider()
      root:CreateTitle("Any of a class")
      for _, class in ipairs(CLASSES) do
        root:CreateButton("|T" .. EMOJI .. class .. ":16|t  " .. class:gsub("^%l", string.upper),
          function() Hold({ k = "icon", icon = class }) end)
      end
    end)
  end)
  IconTool("Role", 82, ROLES)
  IconTool("Mark", 164, MARKS)
  Tool("Area", 78, 246, -28, function(self)
    MenuUtil.CreateContextMenu(self, function(_, root)
      for _, r in ipairs(RADII) do
        root:CreateButton(r .. " yards around", function() Hold({ k = "area", r = r, c = 1 }) end)
      end
    end)
  end)
  Tool("Arrow", 78, 328, -28, function() Hold({ k = "arrow", c = 3 }) end)
  Tool("Note", 78, 410, -28, function()
    AskText("Note", nil, function(text) Hold({ k = "note", label = text }) end)
  end)

  undoButton = Tool("Undo", 60, 0, -2, function() Swap(undo, redo) end)
  redoButton = Tool("Redo", 60, 64, -2, function() Swap(redo, undo) end)
  Tool("-", 26, 140, -2, function() canvas.Zoom(1.4) end)
  Tool("+", 26, 168, -2, function() canvas.Zoom(1 / 1.4) end)
  Tool("Reset view", 86, 198, -2, function()
    ResetView(canvas.plan, P.boss)
    canvas.Draw()
  end)

  ------------------------------------------------------------------------------
  -- Abilities: a panel beside the window. The texts are the game's own, which
  -- loads them when asked, so they are drawn again a moment later.
  ------------------------------------------------------------------------------
  local panel = SidePanel(P, "Abilities")
  Tool("Abilities", 90, 398, -2, function() panel:SetShown(not panel:IsShown()) end)
  local about = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  about:SetPoint("TOPLEFT", 22, -42)
  about:SetText("Click one, then click the map. Hover for all of it.")
  local abilities = ns.List(panel, 62, "Button", function(row, entry)
    if not row.icon then
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(32, 32)
      row.icon:SetPoint("TOPLEFT", 4, -6)
      row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      row.name:SetPoint("TOPLEFT", 44, -5)
      row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.text:SetPoint("TOPLEFT", 44, -20)
      row.text:SetPoint("RIGHT", -4, 0)
      row.text:SetJustifyH("LEFT")
      row.text:SetMaxLines(3)
      row:SetHighlightTexture(WHITE)
      row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
      row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self.id)
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", GameTooltip_Hide)
    end
    local id, radius = SpellOf(entry)
    local info = C_Spell.GetSpellInfo(id)
    row.id = id
    row.icon:SetTexture(info and info.iconID or UNKNOWN)
    row.name:SetText((info and info.name or "Spell " .. id)
      .. (radius and ("  |cffa0a0a0%d yards|r"):format(radius) or ""))
    row.text:SetText(C_Spell.GetSpellDescription(id) or "")
    row:SetScript("OnClick", function() Hold({ k = "spell", id = id, r = radius, c = radius and 1 or nil }) end)
  end)
  abilities:SetPoint("TOPLEFT", 18, -60)
  abilities:SetPoint("BOTTOMRIGHT", -34, 18)
  local function DrawAbilities() abilities:SetDataProvider(CreateDataProvider(P.boss.spells)) end

  ------------------------------------------------------------------------------
  -- Raid and boss list
  ------------------------------------------------------------------------------
  local bossRows = {}
  -- Shows boss's plan on the page.
  local function Pick(boss)
    P.boss = boss
    wipe(undo)
    wipe(redo)
    Hold(nil)
    for _, entry in ipairs(boss.spells) do C_Spell.RequestLoadSpellData((SpellOf(entry))) end
    P.Draw()
    DrawAbilities()
    C_Timer.After(1, function()
      if P:IsVisible() and P.boss == boss then DrawAbilities() end
    end)
  end
  local raidDD = CreateFrame("DropdownButton", nil, P, "WowStyle1DropdownTemplate")
  raidDD:SetWidth(LEFT - 10)
  raidDD:SetPoint("TOPLEFT", 0, -2)
  raidDD:SetupMenu(function(_, root)
    for _, r in ipairs(ns.MAP_RAIDS) do
      root:CreateRadio(r.name, function() return raid == r end, function()
        raid = r
        Pick(r.bosses[1])
      end)
    end
  end)
  local box = CreateFrame("Frame", nil, P, "BackdropTemplate")
  box:SetBackdrop(BOX)
  box:SetBackdropColor(0, 0, 0, 0.5)
  box:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
  box:SetPoint("TOPLEFT", 0, -34)
  box:SetSize(LEFT - 10, 13 * 24 + 12) -- room for the longest list
  local function DrawBosses()
    for i, boss in ipairs(raid.bosses) do
      local r = Take(bossRows, i, function()
        local b = CreateFrame("Button", nil, box)
        b:SetSize(LEFT - 22, 24)
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 24)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(0.23, 0.19, 0.09)
        b:SetHighlightTexture(WHITE)
        b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetPoint("LEFT", 4, 0)
        b.text:SetPoint("RIGHT", -4, 0)
        b.text:SetJustifyH("LEFT")
        b.text:SetWordWrap(false)
        return b
      end)
      r.text:SetText(boss.name)
      r.bg:SetShown(boss == P.boss)
      r:SetScript("OnClick", function() Pick(boss) end)
    end
    HideRest(bossRows, #raid.bosses)
  end
  hint = P:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -8)
  hint:SetWidth(LEFT - 18)
  hint:SetJustifyH("LEFT")
  hint:SetSpacing(3)

  ------------------------------------------------------------------------------
  -- Phases: a tab for each below the map; right-click one to change it.
  ------------------------------------------------------------------------------
  local tabs = {}
  local function PhaseMenu(tab, i)
    MenuUtil.CreateContextMenu(tab, function(_, root)
      local phases = canvas.plan.phases
      local phase = phases[i]
      -- Swaps phase i with phase j and stays on it.
      local function Move(j)
        Remember()
        phases[i], phases[j] = phases[j], phases[i]
        canvas.phase = j
        P.Draw()
      end
      root:CreateButton("Rename...", function()
        AskText("Name of the phase", phase.name, function(text)
          Remember()
          phase.name = text
          P.Draw()
        end)
      end)
      root:CreateButton("Move earlier", function() Move(i - 1) end):SetEnabled(i > 1)
      root:CreateButton("Move later", function() Move(i + 1) end):SetEnabled(i < #phases)
      root:CreateButton("Remove all pieces", function()
        Remember()
        wipe(phase.pieces)
        P.Draw()
      end)
      root:CreateButton("Delete phase", function()
        Remember()
        table.remove(phases, i)
        P.Draw()
      end):SetEnabled(#phases > 1)
    end)
  end
  local play = Button(P, "Play", 50, function() canvas.Play() end)
  play:SetPoint("BOTTOMLEFT", LEFT, 32)
  local add = Button(P, "+ phase", 64, function()
    Remember()
    local phases = canvas.plan.phases
    local new = CopyTable(phases[canvas.phase]) -- starts as a copy, to move on from
    new.name = "Phase " .. #phases + 1
    phases[#phases + 1] = new
    canvas.phase = #phases
    P.Draw()
  end)
  add:SetPoint("BOTTOMRIGHT", 0, 32)
  local function DrawPhases()
    local phases = canvas.plan.phases
    local w = math.min(110, (P:GetWidth() - LEFT - 50 - 64 - 8) / #phases - 2)
    for i, ph in ipairs(phases) do
      local t = Take(tabs, i, function()
        local b = Button(P, "", 10)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(self, button)
          canvas.Stop()
          canvas.phase = i
          P.Draw()
          if button == "RightButton" then PhaseMenu(self, i) end
        end)
        b:GetFontString():SetWordWrap(false)
        return b
      end)
      t:SetWidth(w)
      t:SetPoint("BOTTOMLEFT", LEFT + 54 + (i - 1) * (w + 2), 32)
      t:SetText(i .. " " .. ph.name)
      t:GetFontString():SetWidth(w - 10)
      if i == canvas.phase then t:LockHighlight() else t:UnlockHighlight() end
    end
    HideRest(tabs, #phases)
    add:SetEnabled(#phases < MAX_PHASES)
  end

  ------------------------------------------------------------------------------
  -- Sharing
  ------------------------------------------------------------------------------
  local show = Button(P, "Show in window", 120, function() ns.ShowMap(P.boss, false) end)
  show:SetPoint("BOTTOMLEFT", LEFT, 4)
  local push = Button(P, "Push to Raid", 110, function() SendMap(P.boss) end)
  push:SetPoint("LEFT", show, "RIGHT", 4, 0)
  local send = Button(P, "Send", 54)
  send:SetPoint("BOTTOMRIGHT", 0, 4)
  local nameBox = CreateFrame("EditBox", nil, P, "InputBoxTemplate")
  nameBox:SetSize(120, 20)
  nameBox:SetPoint("RIGHT", send, "LEFT", -6, 0)
  nameBox:SetAutoFocus(false)
  nameBox:SetScript("OnEnterPressed", nameBox.ClearFocus)
  nameBox:SetScript("OnEscapePressed", nameBox.ClearFocus)
  local sendLabel = P:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  sendLabel:SetPoint("RIGHT", nameBox, "LEFT", -10, 0)
  sendLabel:SetText("Send to")
  send:SetScript("OnClick", function()
    local target = Recipient(nameBox, "a map")
    if target then SendMap(P.boss, target) end
  end)

  -- Redraws the page (not the ability list), and the window if it is open.
  function P.Draw()
    canvas.Load(P.boss, MyPlan(P.boss))
    DrawBosses()
    DrawPhases()
    undoButton:SetEnabled(undo[1] ~= nil)
    redoButton:SetEnabled(redo[1] ~= nil)
    RefreshWindow()
  end
  canvas.Phase = P.Draw

  P:HookScript("OnShow", function()
    P.Draw()
    panel:Show()
  end)
  P:HookScript("OnHide", function() Hold(nil) end)
  for _, r in ipairs(ns.MAP_RAIDS) do
    if tContains(r.bosses, P.boss) then raid = r end
  end
  raidDD:GenerateMenu()
  Pick(P.boss)
  panel:Show()
end
