local _, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Gear Inspection
-- The second tab of the inspection window (see Inspection.lua), listing
-- everyone in the group with how many of their enchantable pieces are
-- enchanted and their gear in three groups (armor; rings and trinkets;
-- weapons). Each item shows its icon and its item level; hover it for its
-- tooltip and, for enchantable pieces, the enchant verdict.
-- Enchants: an enchantable piece is outlined green when enchanted (armor kits
--   count: they use the same enchant slot), red when not, orange when
--   enchanted with something that likely does that class no good. Other
--   pieces are outlined in their quality color. Enchantable: head, shoulders, back, chest, wrists,
--   hands, legs, feet, main hand, an off-hand weapon or shield, and a hunter's
--   bow, gun or crossbow.
--   "No good" is a broad class rule, read from the enchant's text: caster
--   stats (Intellect, Spirit, spell damage, healing, mana) on warriors and
--   rogues; physical ones (Strength, Agility, attack power, melee weapon
--   procs) on mages, priests and warlocks; Strength or caster stats on
--   hunters. Paladins, druids and shamans can use both, so are never flagged.
-- Gear sharing: opening the tab or Refresh asks the group's FAA users for
-- their gear (GR, see ns.Ask in Core.lua); each answers with GE: their FAA
-- version, then the item string of each worn slot. Their gear shows within
-- a second or two, at any distance, with no inspect.
-- Everyone else is inspected one at a time while the tab is open, out of
-- combat only, and never while the game's own Inspect window is open.
-- Inspecting starts SHARE_WAIT seconds after asking, so shared gear comes in
-- first, and skips anyone whose gear came in the last ASK_GAP seconds.
-- Opening the tab only inspects members not seen in the last FRESH seconds,
-- so reopening it shows the gear at once; Refresh inspects everyone again.
-- A member who doesn't answer (the server can drop inspect requests) is
-- tried once more at the end. Members out of inspect range are skipped;
-- Refresh tries again.
-- Specs: every inspect also reads the player's spec for custom consumables
-- (see Consumables.lua). While those are on, Buff Inspection inspects the
-- members whose spec isn't known yet, the same way: one at a time, out of
-- combat, while the window is open.
-- Anyone can open it.
-- Events: INSPECT_READY, PLAYER_REGEN_ENABLED, GROUP_ROSTER_UPDATE,
--   GET_ITEM_INFO_RECEIVED (only while the tab shows)
-- SavedVariables: buffCustom (read only)
--------------------------------------------------------------------------------
-- Gear slots in the order shown: head, neck, shoulders, back, chest, wrist,
-- hands, waist, legs, feet, rings, trinkets, main hand, off hand, ranged.
local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
-- Slot groups: label and the number of slots in each, in SLOTS order.
local GROUPS = { { "Armor", 10 }, { "Rings & trinkets", 4 }, { "Weapons", 3 } }
-- Slots that take an enchant (the off hand and ranged slots only for some
-- items, see Enchantable).
local ENCHANTABLE = { [1] = true, [3] = true, [15] = true, [5] = true, [9] = true, [10] = true, [7] = true,
  [8] = true, [16] = true, [17] = true, [18] = true }
local CASTER = { "intellect", "spirit", "spell", "healing", "mana" }
local PHYSICAL = { "strength", "agility", "attack power", "crusader", "fiery", "icy chill", "lifestealing",
  "unholy", "demonslaying" }
-- Words in an enchant's text that mark it wrong for a class.
local WRONG = {
  WARRIOR = CASTER, ROGUE = CASTER, MAGE = PHYSICAL, PRIEST = PHYSICAL, WARLOCK = PHYSICAL,
  HUNTER = { "strength", "spell", "healing", "spirit" },
}
local ROW_H, ICON, SLOT_GAP, GROUP_GAP, MAX_ROWS = 38, 28, 5, 14, 40
local NAME_X, ENCH_X, GEAR_X = 8, 168, 244 -- column starts, px from a row's left
local slotX = {} -- x of each slot (by index in SLOTS) from a row's left
do
  local x, j = GEAR_X, 0
  for _, g in ipairs(GROUPS) do
    for _ = 1, g[2] do
      j = j + 1
      slotX[j] = x
      x = x + ICON + SLOT_GAP
    end
    x = x + GROUP_GAP
  end
end
local ROW_W = slotX[#SLOTS] + ICON + 8
local page, scroll, body, status -- page: the Gear Inspection tab
local rows = {}
local gear = {} -- [GUID] = { [slot] = item link, at = GetTime() it was read }
local FRESH = 300 -- seconds gear stays current when the tab opens
local SHARE_WAIT = 1.5 -- seconds from asking for shared gear to the first inspect
local retried = {} -- [GUID] = true once tried again this round
local texts = {} -- [item link] = its enchant's text, once read
local queue, current, timeout = {}, nil, nil
local drawSoon

-- Whether the item link in slot can take an enchant (class: its wearer's).
local function Enchantable(slot, link, class)
  if not ENCHANTABLE[slot] then return false end
  local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(link)
  if slot == 17 then
    return classID == Enum.ItemClass.Weapon
      or (classID == Enum.ItemClass.Armor and subclassID == Enum.ItemArmorSubclass.Shield)
  elseif slot == 18 then
    return class == "HUNTER" and classID == Enum.ItemClass.Weapon
      and (subclassID == Enum.ItemWeaponSubclass.Bows or subclassID == Enum.ItemWeaponSubclass.Guns
        or subclassID == Enum.ItemWeaponSubclass.Crossbow)
  end
  return true
end

-- Whether link carries a permanent enchant (its enchant field is set).
local function Enchanted(link)
  local id = link:match("item:%-?%d+:(%-?%d*)")
  return id ~= nil and id ~= "" and id ~= "0"
end

-- The enchant line of link's tooltip, or nil when the game hasn't sent it yet.
local function EnchantText(link)
  if texts[link] then return texts[link] end
  local data = C_TooltipInfo.GetHyperlink(link)
  for _, line in ipairs(data and data.lines or {}) do
    if line.type == Enum.TooltipDataLineType.ItemEnchantmentPermanent and line.leftText then
      texts[link] = line.leftText
      return line.leftText
    end
  end
end

-- Whether enchant text is likely of no use to class.
local function Wrong(class, text)
  local lower = text and text:lower()
  for _, word in ipairs(lower and WRONG[class] or {}) do
    if lower:find(word, 1, true) then return true end
  end
  return false
end

-- Your gear as GE's payload: your FAA version, then "slot=item string" for
-- each worn slot, ";" between. The item string drops the fields that only
-- tell copies apart (unique ID, link level, spec) and trailing empty ones.
local function MyGear()
  local parts = { ns.version }
  for _, slot in ipairs(SLOTS) do
    local s = (GetInventoryItemLink("player", slot) or ""):match("item:([%-%d:]+)")
    if s then
      local f = { strsplit(":", s) }
      for i = 8, 10 do if f[i] then f[i] = "" end end
      parts[#parts + 1] = slot .. "=" .. table.concat(f, ":"):gsub(":+$", "")
    end
  end
  return table.concat(parts, ";")
end

-- Saves unit's gear.
local function Read(unit)
  local items = {}
  for _, slot in ipairs(SLOTS) do items[slot] = GetInventoryItemLink(unit, slot) end
  items.at = GetTime()
  gear[UnitGUID(unit)] = items
end

-- Outlines slot button b for link, worn by class: by its enchant when it
-- takes one (setting the tooltip's verdict too), else in its quality color.
-- Returns whether it takes an enchant, and whether it has one.
local function Outline(b, slot, link, class)
  b.verdict = nil
  if link and Enchantable(slot, link, class) then
    if not Enchanted(link) then
      b.border:SetColorTexture(1, 0.2, 0.2, 1)
      b.verdict = "|cffff4040Not enchanted|r"
      return true, false
    elseif Wrong(class, EnchantText(link)) then
      b.border:SetColorTexture(1, 0.6, 0, 1)
      b.verdict = "|cffff9900This enchant likely does a " .. (LOCALIZED_CLASS_NAMES_MALE[class] or class) .. " no good.|r"
    else
      b.border:SetColorTexture(0.2, 0.9, 0.3, 1)
      b.verdict = "|cff6fd46fEnchanted|r"
    end
    return true, true
  end
  local quality = link and C_Item.GetItemQualityByID(link)
  local qc = quality and ITEM_QUALITY_COLORS[quality]
  b.border:SetColorTexture(qc and qc.r or 0.25, qc and qc.g or 0.25, qc and qc.b or 0.25, 1)
  return false, false
end

local function Draw()
  local list = {}
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.FullName(unit)
    if name then
      list[#list + 1] = { name = name, class = select(2, UnitClass(unit)), guid = UnitGUID(unit) }
    end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  local done = 0
  for i, row in ipairs(rows) do
    local e = list[i]
    row:SetShown(e ~= nil)
    if e then
      local color = e.class and C_ClassColor.GetClassColor(e.class)
      row.name:SetText(color and color:WrapTextInColorCode(e.name) or e.name)
      local items = gear[e.guid]
      if items then done = done + 1 end
      local need, have = 0, 0
      for j, slot in ipairs(SLOTS) do
        local link = items and items[slot]
        local b = row.slots[j]
        b.link = link
        b.icon:SetTexture(link and select(5, C_Item.GetItemInfoInstant(link)) or nil)
        b.ilvl:SetText(link and C_Item.GetDetailedItemLevelInfo(link) or "")
        local takes, has = Outline(b, slot, link, e.class)
        if takes then need = need + 1 end
        if has then have = have + 1 end
      end
      if items then
        local all = have == need
        row.ench:SetText(have .. " / " .. need)
        row.ench:SetTextColor(all and 0.44 or 1, all and 0.83 or 0.4, all and 0.44 or 0.25)
      else
        row.ench:SetText("-")
        row.ench:SetTextColor(0.6, 0.6, 0.6)
      end
    end
  end
  body:SetHeight(math.max(1, math.min(#list, MAX_ROWS) * ROW_H))
  if InCombatLockdown() then
    status:SetText("Paused in combat.")
  elseif current or queue[1] then
    status:SetText(("Inspecting... %d of %d"):format(done, #list))
  else
    status:SetText(("%d of %d seen. Out of range members without FAA are skipped: Refresh tries again."):format(done, #list))
  end
end

-- Inspects the next queued member, if the window is open and it is allowed now.
local function Next()
  current = nil
  if page:GetParent():IsVisible() and not InCombatLockdown() and not (InspectFrame and InspectFrame:IsShown()) then
    while queue[1] do
      local unit = table.remove(queue, 1)
      local skip
      if page:IsVisible() then
        local items = gear[UnitGUID(unit)]
        skip = items and GetTime() - items.at < ns.ASK_GAP -- shared or read just now
      else
        local name = ns.FullName(unit)
        skip = not name or select(2, ns.SpecOf(name)) -- their FAA sent it
      end
      if not skip and UnitIsConnected(unit) and UnitIsVisible(unit) and CanInspect(unit) then
        current = { unit = unit, guid = UnitGUID(unit) }
        NotifyInspect(unit)
        -- No answer: try them once more at the end of the queue, and go on.
        timeout = C_Timer.NewTimer(2, function()
          if not retried[current.guid] then
            retried[current.guid] = true
            queue[#queue + 1] = current.unit
          end
          Next()
        end)
        break
      end
    end
  end
  if page:IsVisible() then Draw() end
end

-- Asks FAA users for their gear and queues group members for inspecting:
-- everyone when all is true, else only those not seen in the last FRESH
-- seconds. Your own gear is read at once.
local function Refresh(all)
  wipe(queue)
  wipe(retried)
  for _, unit in ipairs(ns.GroupUnits()) do
    local items = gear[UnitGUID(unit)]
    if UnitIsUnit(unit, "player") then
      Read(unit)
    elseif all or not items or GetTime() - items.at > FRESH then
      queue[#queue + 1] = unit
    end
  end
  if ns.Ask("GR") then
    C_Timer.After(SHARE_WAIT, function()
      if not current then Next() end
    end)
  elseif not current then
    Next()
  end
end

-- For custom consumables on the Buff Inspection tab: reads your spec and queues
-- group members for inspecting whose spec isn't known, or with all, everyone
-- whose FAA didn't send it. Waits for those answers first, as Refresh does.
function ns.InspectSpecs(all)
  if not db.buffCustom or page:IsVisible() or not page:GetParent():IsVisible() then return end
  wipe(queue)
  wipe(retried)
  ns.SawSpec(ns.me, ns.ReadSpec())
  for _, unit in ipairs(ns.GroupUnits()) do
    local name = ns.FullName(unit)
    if name and not UnitIsUnit(unit, "player") then
      local spec, sent = ns.SpecOf(name)
      if not spec or all and not sent then queue[#queue + 1] = unit end
    end
  end
  if queue[1] then
    C_Timer.After(SHARE_WAIT, function()
      if not current then Next() end
    end)
  end
end

-- A group member asked for everyone's gear.
ns.OnAsk("GR", function()
  local channel = ns.GroupChannel()
  if channel then ns.Send("GE", MyGear(), channel) end
end)

-- Opens the tab.
function ns.OpenInspect()
  ns.ShowInspection("gear")
  Refresh(false)
end

function ns.BuildInspect()
  page = ns.InspectionPage("gear", "Gear Inspection", ROW_W + 54, 560, ns.OpenInspect)
  -- Hidden by closing the window or picking another tab: stop inspecting.
  page:SetScript("OnShow", function() ns.Listen("GET_ITEM_INFO_RECEIVED", true) end)
  page:SetScript("OnHide", function()
    ns.Listen("GET_ITEM_INFO_RECEIVED", false)
    if timeout then timeout:Cancel() end
    current = nil
  end)

  -- Column headers (x from a row's left, which is 18 px in), with an
  -- underline under each slot group.
  local function Header(text, x, w)
    local fs = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 18 + x, -46)
    fs:SetText(text)
    if w then
      local line = page:CreateTexture(nil, "ARTWORK")
      line:SetPoint("TOPLEFT", 18 + x, -62)
      line:SetSize(w, 1)
      line:SetColorTexture(1, 0.82, 0, 0.35)
    end
  end
  Header("Name", NAME_X)
  Header("Enchants", ENCH_X - 8)
  local j = 1
  for _, g in ipairs(GROUPS) do
    Header(g[1], slotX[j], g[2] * (ICON + SLOT_GAP) - SLOT_GAP)
    j = j + g[2]
  end

  scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 18, -70)
  scroll:SetPoint("BOTTOMRIGHT", -36, 48)
  body = CreateFrame("Frame", nil, scroll)
  body:SetSize(ROW_W, 1)
  scroll:SetScrollChild(body)

  for i = 1, MAX_ROWS do
    local row = CreateFrame("Frame", nil, body)
    row:SetSize(ROW_W, ROW_H)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    if i % 2 == 0 then -- every other row striped, to follow a row across
      local stripe = row:CreateTexture(nil, "BACKGROUND")
      stripe:SetAllPoints()
      stripe:SetColorTexture(1, 1, 1, 0.04)
    end
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", NAME_X, 0)
    row.name:SetWidth(ENCH_X - NAME_X - 16)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.ench = row:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    row.ench:SetPoint("LEFT", ENCH_X, 0)
    row.slots = {}
    for k = 1, #SLOTS do
      local b = CreateFrame("Button", nil, row)
      b:SetSize(ICON, ICON)
      b:SetPoint("LEFT", slotX[k], 0)
      -- A 2 px frame colored by the enchant or the item's quality (see Outline).
      b.border = b:CreateTexture(nil, "BACKGROUND")
      b.border:SetPoint("TOPLEFT", -2, 2)
      b.border:SetPoint("BOTTOMRIGHT", 2, -2)
      local bg = b:CreateTexture(nil, "BORDER")
      bg:SetAllPoints()
      bg:SetColorTexture(0.06, 0.06, 0.06, 1)
      b.icon = b:CreateTexture(nil, "ARTWORK")
      b.icon:SetAllPoints()
      b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      b.ilvl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
      b.ilvl:SetPoint("BOTTOMRIGHT", 0, 1)
      b:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        if self.verdict then
          GameTooltip:AddLine(" ")
          GameTooltip:AddLine(self.verdict, nil, nil, nil, true)
        end
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", GameTooltip_Hide)
      row.slots[k] = b
    end
    rows[i] = row
  end

  status = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  status:SetPoint("BOTTOMLEFT", 36, 24) -- right of the window's scale grip
  status:SetPoint("RIGHT", -120, 0)
  status:SetJustifyH("LEFT")
  local refresh = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  refresh:SetSize(90, 22)
  refresh:SetPoint("BOTTOMRIGHT", -20, 18)
  refresh:SetText("Refresh")
  refresh:SetScript("OnClick", function() Refresh(true) end)

  ns.On("INSPECT_READY", function(guid)
    if not current or guid ~= current.guid then return end
    timeout:Cancel()
    if UnitGUID(current.unit) == guid then
      Read(current.unit)
      ns.SawSpec(ns.FullName(current.unit), ns.ReadSpec(true))
      ns.RefreshBuffCheck()
    end
    ClearInspectPlayer()
    current = nil
    C_Timer.After(0.5, Next)
  end)
  ns.On("PLAYER_REGEN_ENABLED", function()
    if not current then Next() end
  end)
  local function DrawSoon()
    if not page:IsVisible() or drawSoon then return end
    drawSoon = true
    C_Timer.After(0.3, function()
      drawSoon = nil
      Draw()
    end)
  end
  ns.On("GROUP_ROSTER_UPDATE", DrawSoon)
  ns.On("GET_ITEM_INFO_RECEIVED", DrawSoon, true)

  -- A group member's shared gear (see MyGear).
  ns.comm.GE = function(sender, payload)
    local unit = ns.UnitByName(sender)
    if not unit then return end
    ns.SawVersion(sender, payload:match("^([^;]*)"))
    local items = { at = GetTime() }
    for slot, s in payload:gmatch("(%d+)=([^;]+)") do items[tonumber(slot)] = "item:" .. s end
    gear[UnitGUID(unit)] = items
    DrawSoon()
  end
end
