local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Markdown
-- Draws note text written in Markdown into a frame, used by the notes window
-- and the editor's preview. Each line of the note stays its own line (raid
-- notes are usually one assignment per line). Supported:
--   # / ## / ###      headings
--   - item, * item    bullets (indent with two spaces per level)
--   1. item           numbered lines
--   > text            quote
--   --- or ***        divider
--   ``` ... ```       code block
--   **bold**  *italic*  `code`  inline (bold is gold, italic light blue,
--                     code light green: the game's fonts have no bold or italic)
--   {star} {circle} {diamond} {triangle} {moon} {square} {cross} {skull}
--                     raid icons ({rt1}..{rt8} and {x} work too)
--   {tank} {healer} {melee} {ranged}  role icons ({dps}, the name before
--                     1.0.7, shows {melee})
--   {warrior} {paladin} {hunter} {rogue} {priest} {shaman} {mage} {warlock}
--   {druid}           class icons
--   {map:Boss Name}   a link that opens and closes that boss's map (see
--                     Maps.lua); the frame's OnHyperlinkClick handles it
-- Icons are FAA's own pictures in Assets\Emoji, drawn at the line's height.
-- Names of people in your group (you included) are shown in their class
-- color, in any letter case: a full name ("First Last") anywhere, and a
-- first name on its own when no one else in the group shares it. Names the
-- game keeps secret (in combat) are left plain. Notes.lua redraws the notes
-- window when the group changes.
-- Text is drawn at the notes text size (the notes window's menu): body text
-- at that size, headings larger; indents and spacing grow with it.
-- Font strings and textures are kept per frame and reused on every redraw.
-- Events: none
-- SavedVariables: noteFontSize
--------------------------------------------------------------------------------
local EMOJI = "Interface\\AddOns\\" .. addonName .. "\\Assets\\Emoji\\"
-- Every icon name and its picture, plus the game's raid target numbers ({rt1}
-- is the star), {x} for the cross and {dps} in notes from before 1.0.7.
local ICONS = {
  star = "star", circle = "circle", diamond = "diamond", triangle = "triangle", moon = "moon",
  square = "square", cross = "cross", skull = "skull", x = "cross",
  rt1 = "star", rt2 = "circle", rt3 = "diamond", rt4 = "triangle", rt5 = "moon", rt6 = "square",
  rt7 = "cross", rt8 = "skull",
  tank = "tank", healer = "healer", melee = "melee", ranged = "ranged", dps = "melee",
  warrior = "warrior", paladin = "paladin", hunter = "hunter", rogue = "rogue", priest = "priest",
  shaman = "shaman", mage = "mage", warlock = "warlock", druid = "druid",
}
local BULLET = "\226\128\162"
local HEADINGS = { 1.7, 1.35, 1.1 } -- # / ## / ### size, times the body size
local GAP, BLANK, HEAD_GAP = 3, 8, 8 -- px between lines, for a blank line, above a heading

-- Texture escape for icon name (see ICONS), or nil for an unknown name.
local function Icon(name)
  local file = ICONS[name:lower()]
  if file then return "|T" .. EMOJI .. file .. ":0|t" end
end

-- Group members' class colors by lower-case full name ("first last") and by
-- first name (false when two members share it); filled by ns.RenderMarkdown
-- before each draw.
local fullColors, firstColors = {}, {}

-- Fills fullColors and firstColors from the current group.
local function ReadGroup()
  wipe(fullColors)
  wipe(firstColors)
  for _, unit in ipairs(ns.GroupUnits()) do
    local first, last = UnitName(unit)
    local _, class = UnitClass(unit)
    if first and class and not issecretvalue(first) and not issecretvalue(last) then
      local color = C_ClassColor.GetClassColor(class)
      first = first:lower()
      if last and last ~= "" then fullColors[first .. " " .. last:lower()] = color end
      if firstColors[first] == nil then firstColors[first] = color else firstColors[first] = false end
    end
  end
end

-- s with group members' names in their class colors: two words with one
-- space between them that make a full name, or a first name on its own.
local function Names(s)
  local words, out, pos, i = {}, {}, 1, 1
  for start, word, stop in s:gmatch("()([%a\128-\255]+)()") do words[#words + 1] = { start, word, stop } end
  while words[i] do
    local a, b = words[i], words[i + 1]
    local color, last
    if b and b[1] == a[3] + 1 and s:sub(a[3], a[3]) == " " then
      color = fullColors[(a[2] .. " " .. b[2]):lower()]
      last = color and b
    end
    color = color or firstColors[a[2]:lower()]
    if color then
      local stop = (last or a)[3]
      out[#out + 1] = s:sub(pos, a[1] - 1)
      out[#out + 1] = color:WrapTextInColorCode(s:sub(a[1], stop - 1))
      pos = stop
    end
    i = i + (last and 2 or 1)
  end
  out[#out + 1] = s:sub(pos)
  return table.concat(out)
end

-- text in color (an RRGGBB string), keeping that color after any color
-- reset (|r) inside it, such as the end of a colored name.
local function Colored(color, text)
  return "|cff" .. color .. text:gsub("|r", "|r|cff" .. color) .. "|r"
end

-- Inline Markdown of one line turned into the game's color and texture codes.
-- Code spans and icon codes are set aside first, so nothing inside them is
-- changed or taken for a name.
local function Inline(s)
  local kept = {}
  local function Keep(text)
    kept[#kept + 1] = text
    return "\1" .. #kept .. "\1"
  end
  s = s:gsub("`([^`]+)`", function(c) return Keep("|cffa6e3a1" .. c .. "|r") end)
  s = s:gsub("{(%w+)}", function(n)
    local icon = Icon(n)
    if icon then return Keep(icon) end
  end)
  s = s:gsub("{map:([^}]+)}", function(name)
    local boss = ns.MapBoss(name)
    if boss then return Keep(("|cff71d5ff|Haddon:FAA:map:%d|h[Map: %s]|h|r"):format(boss.id, boss.name)) end
  end)
  s = Names(s)
  s = s:gsub("%*%*(.-)%*%*", function(t) return Colored("ffd100", t) end)
  s = s:gsub("%*([^%*%s][^%*]-)%*", function(t) return Colored("8fc7ff", t) end)
  return (s:gsub("\1(%d+)\1", function(i) return kept[tonumber(i)] end))
end

-- Next free font string (font: { file, size }) or texture from frame's pool.
local function Take(frame, kind, font)
  local pool = frame.mdPool
  pool.used[kind] = pool.used[kind] + 1
  local list = pool[kind]
  local r = list[pool.used[kind]]
  if not r then
    if kind == "fs" then
      r = frame:CreateFontString(nil, "OVERLAY")
      r:SetJustifyH("LEFT")
      r:SetWordWrap(true)
      r:SetNonSpaceWrap(true)
    else
      r = frame:CreateTexture(nil, "ARTWORK")
    end
    list[#list + 1] = r
  end
  if font then r:SetFont(font[1], font[2], "") end
  r:ClearAllPoints()
  r:Show()
  return r
end

-- Draws text into frame, width px wide, from its top left. Returns the height
-- used.
function ns.RenderMarkdown(frame, text, width)
  frame.mdPool = frame.mdPool or { fs = {}, tex = {}, used = {} }
  local pool = frame.mdPool
  pool.used.fs, pool.used.tex = 0, 0
  ReadGroup()
  local y, inCode, first = 0, false, true
  local file = GameFontHighlight:GetFont()
  local k = db.noteFontSize / 12 -- indents and spacing grow with the text
  local GAP, BLANK, HEAD_GAP = GAP * k, BLANK * k, HEAD_GAP * k

  -- Places one wrapped line of text at x px in (before scaling), its size
  -- the body size times scale, with marker (a bullet or number) in the space
  -- before it when given.
  local function Line(str, x, scale, r, g, b, marker)
    x = x * k
    local font = { file, math.floor(db.noteFontSize * scale + 0.5) }
    local fs = Take(frame, "fs", font)
    fs:SetWidth(math.max(20, width - x))
    fs:SetPoint("TOPLEFT", x, -y)
    fs:SetText(str)
    if r then fs:SetTextColor(r, g, b) end
    if marker then
      local m = Take(frame, "fs", font)
      m:SetWidth(0)
      m:SetPoint("TOPRIGHT", fs, "TOPLEFT", -4, 0)
      m:SetText(marker)
      m:SetTextColor(1, 0.82, 0)
    end
    local h = fs:GetStringHeight()
    y = y + h + GAP
    return fs, h
  end

  for raw in (text .. "\n"):gmatch("(.-)\r?\n") do
    local indent = #raw:match("^ *")
    local line = strtrim(raw)
    if line:match("^```") then
      inCode = not inCode
    elseif inCode then
      Line(raw ~= "" and raw or " ", 10, 1, 0.65, 0.89, 0.63)
    elseif line == "" then
      y = y + BLANK
    elseif line:match("^([-*_])%s*%1%s*%1[%s%-%*_]*$") then
      local hr = Take(frame, "tex")
      hr:SetColorTexture(1, 1, 1, 0.25)
      hr:SetHeight(1)
      hr:SetPoint("TOPLEFT", 0, -(y + 4))
      hr:SetPoint("RIGHT", frame, "LEFT", width, 0)
      y = y + 10
    elseif line:match("^#") then
      local hashes, title = line:match("^(#+)%s*(.*)$")
      if not first then y = y + HEAD_GAP end
      Line(Inline(title), 0, HEADINGS[math.min(#hashes, 3)], 1, 0.82, 0)
    elseif line:match("^>") then
      local _, h = Line(Inline(line:match("^>%s?(.*)$")), 12, 1, 0.75, 0.75, 0.75)
      local bar = Take(frame, "tex")
      bar:SetColorTexture(1, 0.82, 0, 0.6)
      bar:SetSize(2, h)
      bar:SetPoint("TOPLEFT", 2, -(y - h - GAP))
    else
      local x = math.floor(indent / 2) * 14
      local bullet = line:match("^[-*+]%s+(.*)$")
      local num, item = line:match("^(%d+[.)])%s+(.*)$")
      if bullet then
        Line(Inline(bullet), x + 14, 1, 1, 1, 1, BULLET)
      elseif num then
        Line(Inline(item), x + 24, 1, 1, 1, 1, num)
      else
        Line(Inline(line), x, 1, 1, 1, 1)
      end
    end
    first = false
  end

  for kind, list in pairs({ fs = pool.fs, tex = pool.tex }) do
    for i = pool.used[kind] + 1, #list do list[i]:Hide() end
  end
  return y
end
