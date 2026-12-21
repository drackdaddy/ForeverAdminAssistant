local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Notes
-- Raid notes written in Markdown (see Markdown.lua), each filed under a raid.
-- Notes are written on the options page's Notes tab and shared from there:
--   Push to Raid: the group leader or a raid assistant sends a note to every
--     FAA user in the group, who gets it at once and sees it pop up in their
--     notes window.
--   to one player: any player, in the group or not, can be sent a note; they
--     are asked whether to keep it.
-- Updates: a note's id starts with its author's full name, and sharing it
-- again replaces everyone's copy (same id). Anyone can edit their copy of a
-- note. The group leader and raid assistants can share their changes to any
-- note with the group, and everyone's copy takes them, the author's too
-- (it stays theirs). Its author can always push an update, leader or not: to
-- the group (taken by everyone who already has the note) or to a player who
-- already kept it (taken without asking again). A new note from someone who
-- isn't a leader is ignored, and a note you wrote is only replaced by a
-- leader's or assistant's shared changes. Every note or update taken from a
-- push to the group opens in the notes window.
-- The notes window shows one note at a time. It can be moved, resized and
-- locked, its background made more or less see-through, its text size picked, and its menu (top
-- right) lists your notes by raid to switch between them.
-- Names of group members are shown in their class color (see Markdown.lua);
-- the window is redrawn when the group changes so new members get theirs.
-- Import and export: notes as plain text (see ns.ExportNotes), for the
-- Import/Export tab on the options page.
-- Sample notes: four notes filed under the raid "Sample", added once
-- (noteSamples) so players have examples to copy from. Deleted ones stay
-- deleted.
-- Events: GROUP_ROSTER_UPDATE (addon messages N and W, see Core.lua)
-- SavedVariables: notes, noteSeq, noteShown, noteAlpha, noteLocked, noteWin,
--   noteFontSize, noteSamples
--------------------------------------------------------------------------------
-- Raids offered when filing a note: WoW Forever's raids. A note can also use
-- any other name (type it in the Raid box), so raids added later need no
-- update to be used.
ns.RAIDS = { "General", "Barrow Deeps", "Hyjal Summit", "Onyxia's Lair" }

-- The sample notes: title and Markdown text.
local SAMPLES = {
  { "1. How notes work", [[
# How notes work
Notes are written in **Markdown**. Each line stays its own line, so one assignment per line reads best.

## Headings
Start a line with `#`, `##` or `###`.

## Lists
- A bullet starts with a dash
  - Indent two spaces for a sub-bullet
1. Numbered lines start with a number and a dot

## Styles
**Bold** shows in gold, *italic* in light blue and `code` in light green.

> A line starting with > is a quote, good for reminders.

---

## Icons
Raid icons: {star} {circle} {diamond} {triangle} {moon} {square} {cross} {skull}
Roles: {tank} {healer} {melee} {ranged}
Classes: {warrior} {paladin} {hunter} {rogue} {priest} {shaman} {mage} {warlock} {druid}

Use the **Icons** and **Raid members** buttons above the editor to insert them. Names of people in your group show in their class color.
]] },
  { "2. Boss assignments", [[
# Sample Boss
> Replace the names with your raiders' First Last names.

## Tanks
{tank} {skull} Main tank: **Tank One**
{tank} {cross} Off tank: **Tank Two**

## Healers
{healer} Tank One: **Healer One**, **Healer Two**
{healer} Tank Two: **Healer Three**
{healer} Raid: everyone else

## Interrupts
1. **Rogue One**
2. **Warrior One**
3. **Shaman One**

## Phase 2
- Stack on {star} when the boss takes off
- Move out of fire, then back to {star}
- `Bloodlust` on the pull of phase 2
]] },
  { "3. Trash kill order", [[
# Trash kill order
Kill in this order. Tanks pick up the marks below.

{skull} Kill first
{cross} Kill second
{square} {mage} Polymorph
{moon} {hunter} Freezing Trap
{triangle} Off tank holds until {skull} and {cross} are dead

---

- **Don't** pull before the tank says go
- Stay out of the next pack's range
- Mana break after each pull if healers need it
]] },
  { "4. Raid rules", [[
# Raid rules
## Before the raid
- Be on time: invites go out 15 minutes before the pull
- Bring **flasks**, **food** and **weapon stones or oils**
- Repair to full durability
- Have FAA installed so Buff Inspection can see your buffs

## During the raid
- Answer every ready check
- Keep chat clear on pulls
- Follow the marks: {skull} first, then {cross}

## Loot
- Master looter hands out loot by priority
- Main spec before off spec
- Ask questions in whispers, not raid chat
]] },
}

local win, scroll, body, grip
local redrawSoon -- a redraw is waiting (group changes come in bursts)

-- Ids of the notes filed under raid (every note when raid is nil), sorted by
-- raid, then title.
function ns.SortedNotes(raid)
  local ids = {}
  for id, n in pairs(db.notes) do
    if not raid or n.raid == raid then ids[#ids + 1] = id end
  end
  table.sort(ids, function(a, b)
    local x, y = db.notes[a], db.notes[b]
    if x.raid ~= y.raid then return x.raid < y.raid end
    return x.title:lower() < y.title:lower()
  end)
  return ids
end

-- The preset raids, then any other raid a note is filed under.
function ns.RaidList()
  local list, seen, extra = {}, {}, {}
  for _, raid in ipairs(ns.RAIDS) do
    list[#list + 1] = raid
    seen[raid] = true
  end
  for _, n in pairs(db.notes) do
    if not seen[n.raid] then
      seen[n.raid] = true
      extra[#extra + 1] = n.raid
    end
  end
  table.sort(extra)
  for _, raid in ipairs(extra) do list[#list + 1] = raid end
  return list
end

-- Creates an empty note filed under raid; returns its id.
function ns.NewNote(raid)
  db.noteSeq = db.noteSeq + 1
  local id = ns.me .. ":" .. db.noteSeq
  db.notes[id] = { title = "New note", raid = raid or ns.RAIDS[1], text = "", time = time() }
  return id
end

-- Redraws the notes window (after the shown note changed).
function ns.DrawNotes()
  if not win:IsShown() then return end
  local n = db.notes[db.noteShown]
  win.title:SetText(n and n.title or "Notes")
  local w = scroll:GetWidth()
  body:SetWidth(w)
  local text = n and n.text or "No note shown. Pick one from the menu at the top right."
  body:SetHeight(math.max(1, ns.RenderMarkdown(body, text, w - 4)))
end

-- Shows note id in the notes window.
function ns.ShowNote(id)
  db.noteShown = id
  win:Show()
  ns.DrawNotes()
end

function ns.ToggleNotes()
  win:SetShown(not win:IsShown())
end

function ns.DeleteNote(id)
  db.notes[id] = nil
  if db.noteShown == id then db.noteShown = "" end
  ns.DrawNotes()
end

--------------------------------------------------------------------------------
-- Sharing
--------------------------------------------------------------------------------
-- True when the player named name (a full name) wrote note id.
local function IsAuthor(id, name)
  local author = id:match("^(.+):%d+$")
  return author ~= nil and ns.Key(author) == ns.Key(name)
end

-- A note field on one line, without the tabs that separate fields.
local function Field(s)
  return (s:gsub("[\t\r\n]", " "))
end

-- Sends note id to target (a full name, "First Last"), or to the group when
-- target is nil.
function ns.SendNote(id, target)
  local n = db.notes[id]
  local payload = id .. "\t" .. Field(n.raid) .. "\t" .. Field(n.title) .. "\t" .. n.text
  if target then
    ns.Send("W", payload, "WHISPER", target)
    ns.Print(('Sending "%s" to %s. They need FAA to get it.'):format(n.title, target))
    return
  end
  local channel = ns.GroupChannel()
  local lead = channel and ns.IsLead("player")
  if not lead and not (channel and IsAuthor(id, ns.me)) then
    ns.Print("Only the group leader, a raid assistant or the note's author can push notes to the raid.")
    return
  end
  ns.Send("N", payload, channel)
  if lead then
    ns.Print(('Pushing "%s" to the raid.'):format(n.title))
  else
    ns.Print(('Pushing your update of "%s" to everyone in the group who already has it.'):format(n.title))
  end
end

-- Saves a received note (payload from ns.SendNote) from sender; returns its
-- id and title, or nothing when it would replace one of your own notes and
-- byLead (sender is the group leader or an assistant) isn't set.
local function Store(payload, sender, byLead)
  local id, raid, title, text = payload:match("^(.-)\t(.-)\t(.-)\t(.*)$")
  local old = id and db.notes[id]
  local mine = old and not old.from
  if not id or (mine and not byLead) then return end
  -- A note you wrote stays yours (no "Shared by"), with their changes in it.
  db.notes[id] = { title = title, raid = raid, text = text, from = not mine and sender or nil, time = time() }
  if ns.RefreshEditor then ns.RefreshEditor() end
  if db.noteShown == id then ns.DrawNotes() end
  return id, title
end

ns.comm.N = function(sender, payload, channel)
  local unit = ns.UnitByName(sender)
  local noteId = payload:match("^(.-)\t")
  if channel == "WHISPER" or not unit or not noteId then return end
  local update = db.notes[noteId] ~= nil
  local byLead = ns.IsLead(unit)
  if not (byLead or (update and IsAuthor(noteId, sender))) then return end
  local id, title = Store(payload, sender, byLead)
  if not id then return end
  ns.Print(('%s %s the note "%s".'):format(sender, update and "updated" or "pushed", title))
  ns.ShowNote(id)
end

ns.comm.W = function(sender, payload, channel)
  local noteId, title = payload:match("^(.-)\t.-\t(.-)\t")
  if channel ~= "WHISPER" or not title then return end
  -- The author's update of a note you already kept is taken without asking.
  if db.notes[noteId] and IsAuthor(noteId, sender) then
    if Store(payload, sender) then ns.Print(('%s updated the note "%s".'):format(sender, title)) end
  else
    ns.Confirm(('%s sent you the note "%s". Keep it?'):format(sender, title), ACCEPT, DECLINE, function()
      local id = Store(payload, sender)
      if id then ns.ShowNote(id) end
    end)
  end
end

--------------------------------------------------------------------------------
-- Import and export
-- Plain text anyone can read and edit: each note starts with the line MARK,
-- then a "Raid: " line and a "Title: " line, then its Markdown.
--------------------------------------------------------------------------------
local MARK = "@@ FAA note"

-- The notes with ids (a list) as text to copy.
function ns.ExportNotes(ids)
  local parts = {}
  for _, id in ipairs(ids) do
    local n = db.notes[id]
    parts[#parts + 1] = MARK .. "\nRaid: " .. Field(n.raid) .. "\nTitle: " .. Field(n.title) .. "\n" .. n.text
  end
  return table.concat(parts, "\n")
end

-- Saves the notes in text (as ns.ExportNotes writes them). One with the same
-- title as a note you have (upper or lower case alike) replaces that note's
-- raid and text, keeping who shared it, so a later push of it still updates
-- it. Returns how many notes were added and how many replaced.
function ns.ImportNotes(text)
  local found, cur = {}, nil
  for line in (text:gsub("\r\n?", "\n") .. "\n"):gmatch("(.-)\n") do
    if line == MARK then
      cur = {}
      found[#found + 1] = cur
    elseif cur and cur.raid == nil then
      cur.raid = line:match("^Raid: (.*)$") or false
    elseif cur and cur.title == nil then
      cur.title = line:match("^Title: (.*)$") or false
    elseif cur then
      cur[#cur + 1] = line
    end
  end
  local byTitle = {}
  for id, n in pairs(db.notes) do byTitle[n.title:lower()] = id end
  local added, replaced = 0, 0
  for _, f in ipairs(found) do
    if f.raid and f.title then
      local title = strtrim(f.title)
      if title == "" then title = "Untitled" end
      local raid = strtrim(f.raid)
      if raid == "" then raid = ns.RAIDS[1] end
      local id = byTitle[title:lower()]
      if id then
        replaced = replaced + 1
      else
        id, added = ns.NewNote(raid), added + 1
        byTitle[title:lower()] = id
      end
      db.notes[id] = { title = title, raid = raid, text = (table.concat(f, "\n"):gsub("%s+$", "")),
        from = db.notes[id].from, time = time() }
    end
  end
  ns.DrawNotes()
  return added, replaced
end

--------------------------------------------------------------------------------
-- Notes window
--------------------------------------------------------------------------------
-- Applies the opacity and lock settings.
local function Look()
  win:SetBackdropColor(1, 1, 1, db.noteAlpha)
  win:SetBackdropBorderColor(1, 1, 1, db.noteAlpha)
  grip:SetShown(not db.noteLocked)
end

local function SavePlace()
  local point, _, _, x, y = win:GetPoint()
  db.noteWin = { point = point, x = x, y = y, w = win:GetWidth(), h = win:GetHeight() }
end

-- The window's menu: notes by raid, opacity, text size, lock and the editor.
local function Menu(_, root)
  root:CreateTitle("Notes")
  local any
  for _, raid in ipairs(ns.RaidList()) do
    local ids = ns.SortedNotes(raid)
    if ids[1] then
      any = true
      local sub = root:CreateButton(raid)
      for _, id in ipairs(ids) do
        sub:CreateRadio(db.notes[id].title, function() return db.noteShown == id end, function() ns.ShowNote(id) end)
      end
    end
  end
  if not any then root:CreateTitle("No notes yet") end
  root:CreateDivider()
  local opacity = root:CreateButton("Opacity")
  for pct = 100, 10, -10 do
    opacity:CreateRadio(pct .. "%", function() return math.floor(db.noteAlpha * 100 + 0.5) == pct end, function()
      db.noteAlpha = pct / 100
      Look()
    end)
  end
  local size = root:CreateButton("Text size")
  for px = 10, 24, 2 do
    size:CreateRadio(tostring(px), function() return db.noteFontSize == px end, function()
      db.noteFontSize = px
      ns.DrawNotes()
      if ns.RefreshEditor then ns.RefreshEditor() end
    end)
  end
  root:CreateCheckbox("Lock window", function() return db.noteLocked end, function()
    db.noteLocked = not db.noteLocked
    Look()
  end)
  root:CreateButton("Edit notes...", function() ns.OpenOptions("notes") end)
end

function ns.BuildNotes()
  -- Fixed ids (no player is named "FAA Sample"), so they never replace a
  -- player's own notes. "Shared by FAA" in the editor marks them as FAA's.
  if not db.noteSamples then
    db.noteSamples = true
    for i, sample in ipairs(SAMPLES) do
      db.notes["FAA Sample:" .. i] = { title = sample[1], raid = "Sample", text = strtrim(sample[2]), from = "FAA",
        time = time() }
    end
  end
  -- Unnamed, so Escape doesn't close it in the middle of a fight.
  win = ns.Window(nil, db.noteWin.w, db.noteWin.h, "Notes")
  win:ClearAllPoints()
  win:SetPoint(db.noteWin.point, UIParent, db.noteWin.point, db.noteWin.x, db.noteWin.y)
  win:SetFrameStrata("MEDIUM")
  win:SetScript("OnDragStart", function(self)
    if not db.noteLocked then self:StartMoving() end
  end)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePlace()
  end)
  win:SetResizable(true)
  win:SetResizeBounds(220, 140, 1200, 1200)
  win:SetScript("OnShow", function()
    Look()
    ns.DrawNotes()
  end)
  win:SetScript("OnSizeChanged", ns.DrawNotes)

  local menu = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  menu:SetSize(56, 20)
  menu:SetPoint("TOPRIGHT", -32, -12)
  menu:SetText("Menu")
  menu:SetScript("OnClick", function(self) MenuUtil.CreateContextMenu(self, Menu) end)
  win.title:SetPoint("RIGHT", menu, "LEFT", -6, 0)

  scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 18, -40)
  scroll:SetPoint("BOTTOMRIGHT", -34, 18)
  body = CreateFrame("Frame", nil, scroll)
  body:SetSize(1, 1)
  scroll:SetScrollChild(body)

  -- Drag the corner to resize (hidden while locked).
  grip = CreateFrame("Button", nil, win)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -8, 8)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function()
    win:StopMovingOrSizing()
    SavePlace()
  end)

  ns.On("GROUP_ROSTER_UPDATE", function()
    if redrawSoon or not win:IsShown() then return end
    redrawSoon = true
    C_Timer.After(0.5, function()
      redrawSoon = nil
      ns.DrawNotes()
    end)
  end)
end
