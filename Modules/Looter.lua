local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Looter
-- How much gold you make in a session: the coins you loot, quest gold, and
-- what the items you loot are worth. The way it counts follows MoneyLooter by
-- Will0w7 (MIT license); the code is FAA's own.
-- Session: Start begins counting, Pause stops it (Resume goes on), Reset
--   saves it in the history and empties it. Only time while counting goes into
--   gold per hour. A session lasts through /reload and logging out.
-- History: a session that counted anything is saved when Reset or a new
--   instance empties it, the last lootKeep of them, for all your characters.
--   Loot history on the options tab lists them in a panel beside the options:
--   click one for its totals and items, right-click it to delete it.
-- Gold: looted coins (your share in a group) from the loot money messages,
--   and quest gold from QUEST_TURNED_IN. Money from vendors, mail or the
--   auction house isn't counted.
-- Items: everything that goes into your bags from looting or a quest reward,
--   valued when first looted at its vendor price or, with lootAH on and
--   Auctionator loaded, its Auctionator price when that is higher (never for
--   items that bind when picked up). Crafted items don't count. While a
--   vendor, mail, bank, guild bank or auction house window is open, items
--   aren't counted, as what you buy or take out isn't loot.
-- Totals: one with the items at their vendor prices, one with Auctionator's
--   (both add the gold and trades), and gold per hour for each.
-- Trades: with lootTrades on, the money and items you get in a trade add to
--   the totals and those you give subtract from them. The Tracker reads the
--   trades (see Tracker.lua).
-- Instances: with lootAuto on and the Instance Tracker on, each new visit to
--   an instance starts a fresh session and leaving ends it; the Tracker saves
--   its totals on the run (see Tracker.lua). Such a session is marked auto
--   until it is reset.
-- Window: "Looter" (the button on its options tab, or a minimap click): where the session began, the totals, Start/Pause, Reset and
--   Menu, and the items looted, most valuable first (hover one for its
--   tooltip). It can be moved, resized and locked, its
--   background made more or less see-through and its text size picked (see
--   ns.Adjustable). Its menu puts the items below, right or left of the
--   totals, or hides them (lootItems); the button under the others hides them
--   and brings them back (lootShown). The two gold per hour lines are closed at
--   first; clicking one opens it to show its parts (lootOpen). It has a modern look (the flat style)
--   and a classic one (the game's dialog style and coin icons), picked with
--   lootModern in its menu or on the options tab; each is a window of its own,
--   built when first used. Built when first opened.
-- Events (only while counting): CHAT_MSG_LOOT, CHAT_MSG_MONEY, PLAYER_LOGOUT,
--   TRADE_SHOW, TRADE_ACCEPT_UPDATE, UI_INFO_MESSAGE (shared with the
--   Tracker, which handles the trade ones), QUEST_TURNED_IN,
--   PLAYER_INTERACTION_MANAGER_FRAME_SHOW, PLAYER_INTERACTION_MANAGER_FRAME_HIDE
-- SavedVariables: lootAH, lootAuto, lootTrades, lootAlpha, lootLocked, lootFontSize,
--   lootModern, lootOpen, lootItems, lootShown, lootWin, lootKeep, and lootSes, the session: { t (when it
--   began), place (the instance or zone it began in), me (character), on
--   (counting), auto (started with an instance), secs (counted), money (gold,
--   copper), value (items, copper), vendor (the same items at vendor prices),
--   trades (got minus given, copper), vendorTrades (the same with items at
--   vendor prices), items = { [link] = { count, worth (each,
--   copper) } } }, and lootLog, the history, oldest first, of the same without
--   on and auto
--------------------------------------------------------------------------------
local EVENTS = { "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "QUEST_TURNED_IN", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
  "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "PLAYER_LOGOUT", "TRADE_SHOW", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE" }
-- Items you get, as loot or pushed into your bags (quest rewards): the link
-- and, for the first two, how many.
local GOT = { ns.Pattern(LOOT_ITEM_SELF_MULTIPLE), ns.Pattern(LOOT_ITEM_PUSHED_SELF_MULTIPLE),
  ns.Pattern(LOOT_ITEM_SELF), ns.Pattern(LOOT_ITEM_PUSHED_SELF) }
-- Windows that put items in your bags that aren't loot.
local PAUSE = {
  [Enum.PlayerInteractionType.Merchant] = true, [Enum.PlayerInteractionType.MailInfo] = true,
  [Enum.PlayerInteractionType.Banker] = true, [Enum.PlayerInteractionType.GuildBanker] = true,
  [Enum.PlayerInteractionType.Auctioneer] = true,
}
-- The window's lines. fold: clicking it shows or hides the lines that are part
-- of it, which are smaller and set in (a key of lootOpen).
local STATS = {
  { "Vendor gold per hour", fold = "vendor" }, { "Looted gold", part = "vendor" }, { "Vendor price", part = "vendor" },
  { "Trades", part = "vendor" }, { "Vendor total", part = "vendor" },
  { "Auction gold per hour", fold = "auction" }, { "Looted gold", part = "auction" },
  { "Auctionator price", part = "auction" }, { "Trades", part = "auction" }, { "Auctionator total", part = "auction" },
  { "Session time" },
}
local GREY, GOLD = "|cff9d9d9d", "|cffffd100"
local ROW_GAP = 6 -- a line is this much higher than its text
-- A look's measures in px: the window's side margins (pad), its title bar
-- (head), under its content (foot), and its frame's edge (edge).
local MODERN = { pad = 14, head = 32, foot = 22, edge = 1 }
local CLASSIC = { pad = 22, head = 42, foot = 26, edge = 11 }
-- The window's size (width, height) when the items move to each place.
local SIDE = { 590, 312 }
-- The history panel's columns (see ns.SetCells), for its list and for one
-- session.
local SESSION_COLUMNS = { { nil, 78 }, { nil, 112 }, { nil, 46, true }, { nil, 100, true } }
local DETAIL_COLUMNS = { { nil, 238 }, { nil, 110, true } }
local SIZES = { below = { 340, 400 }, right = SIDE, left = SIDE }
local HIDDEN_W = 340 -- its width when items beside the totals are hidden; its height then fits the totals

local since -- when counting time was last added up (GetTime), while counting
local paused -- a PAUSE window is open
local win -- the window in the look in use
local wins = {} -- the windows built, by look (MODERN, CLASSIC)
local history -- the history panel (see ns.BuildLootHistory)
local viewed -- the session of lootLog it shows; nil: the list of them

--------------------------------------------------------------------------------
-- Session
--------------------------------------------------------------------------------
-- Adds the time since the last call to the session.
local function AddTime()
  if not since then return end
  local now = GetTime()
  db.lootSes.secs = db.lootSes.secs + now - since
  since = now
end

-- Auctionator's functions for other addons, or nil when it isn't loaded or
-- its prices aren't wanted.
local function Auction()
  return db.lootAH and Auctionator and Auctionator.API and Auctionator.API.v1
end

-- Copper as text for the window: "78g 47s 64c" without leading zero coins, or
-- with coin icons in the classic look; "-" when there is none. A loss has a red
-- minus sign.
local function Money(copper)
  if copper == 0 then return "-" end
  if not win.flat then return ns.Coins(copper, db.lootFontSize - 1) end
  local n = math.abs(copper)
  local g, s, c = math.floor(n / 10000), math.floor(n / 100) % 100, n % 100
  local text = g > 0 and ("%d|cffffd100g|r %02d|cffb8b8b8s|r %02d|cffd0824ac|r"):format(g, s, c)
    or s > 0 and ("%d|cffb8b8b8s|r %02d|cffd0824ac|r"):format(s, c)
    or ("%d|cffd0824ac|r"):format(c)
  return copper > 0 and text or "|cffff4040-|r" .. text
end

-- Fills the window's totals and its buttons from the session.
local function Draw()
  local s = db.lootSes
  AddTime()
  local auction, sec = Auction(), math.floor(s.secs)
  local vendorTotal, auctionTotal = s.money + s.vendor + s.vendorTrades, s.money + s.value + s.trades
  local function PerHour(total) return s.secs >= 60 and Money(math.floor(total / s.secs * 3600)) or "-" end
  local values = {
    PerHour(vendorTotal), Money(s.money), Money(s.vendor), Money(s.vendorTrades), Money(vendorTotal),
    auction and PerHour(auctionTotal) or "-", Money(s.money), auction and Money(s.value) or "-",
    auction and Money(s.trades) or "-", auction and Money(auctionTotal) or "-",
    ("%02d:%02d:%02d"):format(math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60) }
  for i, fs in ipairs(win.stats) do fs:SetText(values[i]) end
  win.toggle:SetText(s.on and "Pause" or s.secs > 0 and "Resume" or "Start")
  win.place:SetText(s.place or "")
  win.status:SetText(not s.on and GREY .. "Not counting.|r"
    or paused and GREY .. "Items on hold while this window is open.|r"
    or s.auto and "Counting this instance." or "Counting.")
end

-- A session's items as { link, n (count), worth (all of them) }, most
-- valuable first.
local function SortedItems(s)
  local rows = {}
  for link, e in pairs(s.items) do rows[#rows + 1] = { link = link, n = e[1], worth = e[1] * e[2] } end
  table.sort(rows, function(a, b) return a.worth > b.worth end)
  return rows
end

-- An entry of SortedItems as text, with its icon size px high.
local function ItemText(item, size)
  local icon = C_Item.GetItemIconByID(item.link) or 134400
  return ("|T%s:%d|t %s%s"):format(icon, size, item.link, item.n > 1 and " x" .. item.n or "")
end

-- Fills the window's list of items.
local function DrawList()
  if db.lootItems == "hide" then return end
  local rows = SortedItems(db.lootSes)
  win.list:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
  win.empty:SetShown(rows[1] == nil)
end

-- Redraws the window if it is open; list: the items changed too.
local function Redraw(list)
  if not (win and win:IsShown()) then return end
  Draw()
  if list then DrawList() end
end

-- Notes when and where the session begins. place: the instance it starts
-- with; nil: the zone you are in.
local function Begin(place)
  local s = db.lootSes
  s.t, s.place, s.me = GetServerTime(), place or GetRealZoneText(), ns.me
end

-- Starts (on) or stops counting.
local function Count(on)
  AddTime()
  if on and not db.lootSes.t then Begin() end
  db.lootSes.on, since, paused = on, on and GetTime() or nil, false
  for _, event in ipairs(EVENTS) do ns.Listen(event, on, "looter") end
  Redraw()
end

-- Lists the saved sessions, newest first, or shows the one picked. top:
-- scroll to the top.
local function DrawHistory(top)
  if not (history and history:IsShown()) then return end
  local rows, sum = {}, 0
  if viewed then
    local function Add(label, value) rows[#rows + 1] = { GREY .. label .. "|r", value } end
    Add("Started", ns.Stamp(viewed.t))
    Add("Character", viewed.me)
    Add("Time", ns.Duration(viewed.secs))
    ns.LooterTotals(viewed, viewed.secs, Add)
    if next(viewed.items) then rows[#rows + 1] = { GOLD .. "Items looted|r" } end
    for _, item in ipairs(SortedItems(viewed)) do
      rows[#rows + 1] = { ItemText(item, 12), ns.Coins(item.worth), link = item.link }
    end
  else
    for i = #db.lootLog, 1, -1 do
      local s = db.lootLog[i]
      local total = s.money + s.value + s.trades
      sum = sum + total
      rows[#rows + 1] = { ns.Stamp(s.t), s.place, ns.Duration(s.secs), ns.Coins(total), session = s }
    end
  end
  history.title:SetText(viewed and viewed.place or "Loot History")
  history.back:SetShown(viewed ~= nil)
  ns.SetCells(history.header, "GameFontNormalSmall", SESSION_COLUMNS,
    viewed and {} or { "Started", "Where", "Time", "Total" })
  history.list:SetDataProvider(CreateDataProvider(rows), not top)
  history.empty:SetShown(rows[1] == nil)
  history.footer:SetText(viewed and "" or ("%d of %d sessions.  Total: %s"):format(#rows, db.lootKeep, ns.Coins(sum)))
end

-- Saves the session in the history, unless it counted nothing, and deletes
-- the oldest ones past lootKeep.
local function Save()
  AddTime()
  local s, log = db.lootSes, db.lootLog
  if not next(s.items) and s.money == 0 and s.trades == 0 and s.vendorTrades == 0 then return end
  -- A session from before 2.6.0 that was never resumed has no start.
  log[#log + 1] = { t = s.t or GetServerTime(), place = s.place or "-", me = s.me or ns.me, secs = s.secs,
    money = s.money, value = s.value, vendor = s.vendor, trades = s.trades, vendorTrades = s.vendorTrades,
    items = s.items }
  while #log > db.lootKeep do table.remove(log, 1) end
  DrawHistory()
end

-- Saves the session in the history and empties it; auto: the new one starts
-- with an instance.
local function Clear(auto)
  Save()
  local s = db.lootSes
  s.secs, s.money, s.value, s.vendor, s.trades, s.vendorTrades, s.items, s.auto = 0, 0, 0, 0, 0, 0, {}, auto
  s.t = nil
  if s.on then Begin() end
  Redraw(true)
end

-- Starts a fresh session with the instance named place (used by the Tracker).
function ns.StartLooter(place)
  Clear(true)
  Begin(place)
  Count(true)
end

-- Stops a session that started with an instance (used by the Tracker when
-- you leave).
function ns.EndLooterRun()
  if db.lootSes.auto and db.lootSes.on then Count(false) end
end

-- The totals of a session that started with an instance, { money, value,
-- vendor, trades, vendorTrades } (copper), or nil for any other session.
function ns.LooterRun()
  local s = db.lootSes
  if s.auto then
    return { money = s.money, value = s.value, vendor = s.vendor, trades = s.trades, vendorTrades = s.vendorTrades }
  end
end

-- Lists the totals of session s, which counted for secs, with Add(label,
-- value). Also used for a run's details in the Tracker.
function ns.LooterTotals(s, secs, Add)
  local vendorTotal, auctionTotal = s.money + s.vendor + s.vendorTrades, s.money + s.value + s.trades
  Add("Looted gold", ns.Coins(s.money))
  Add("Vendor price", ns.Coins(s.vendor))
  if s.value ~= s.vendor then Add("Auctionator price", ns.Coins(s.value)) end
  if s.trades ~= 0 then Add("Trades", ns.Coins(s.trades)) end
  Add("Vendor total", ns.Coins(vendorTotal))
  if auctionTotal ~= vendorTotal then Add("Auctionator total", ns.Coins(auctionTotal)) end
  if secs >= 60 then Add("Per hour", ns.Coins(math.floor(auctionTotal / secs * 3600))) end
end

-- What one of the item at link is worth, in copper: its vendor price, or
-- its Auctionator price when that is higher and it can be sold there. Also
-- returns the vendor price.
local function Worth(link)
  local sell, _, _, bind = select(11, C_Item.GetItemInfo(link))
  local api = bind ~= Enum.ItemBind.OnAcquire and Auction()
  local auction = api and api.GetAuctionPriceByItemLink(addonName, link)
  sell = sell or 0
  return math.max(auction or 0, sell), sell
end

-- Adds n of the item at link to the session, once the game has its details.
local function AddItem(link, n)
  local item = Item:CreateFromItemLink(link)
  item:ContinueOnItemLoad(function()
    local s = db.lootSes
    local e = s.items[link]
    local worth, sell = Worth(link)
    if not e then
      e = { 0, worth }
      s.items[link] = e
    end
    e[1] = e[1] + n
    s.value, s.vendor = s.value + n * e[2], s.vendor + n * sell
    Redraw(true)
  end)
end

-- Counts completed trade t (see itTrades in Tracker.lua; used by the
-- Tracker). An item looted this session counts for what it did then, so
-- giving it away cancels it out.
function ns.LooterTrade(t)
  local s = db.lootSes
  if not (db.lootTrades and s.on) then return end
  s.trades, s.vendorTrades = s.trades + t.got - t.gave, s.vendorTrades + t.got - t.gave
  local function AddItems(items, sign)
    for _, text in ipairs(items) do -- "link" or "link x2"
      local link, n = text:match("(|c[^|]*|Hitem:.-|h.-|h|r)"), tonumber(text:match("|r x(%d+)$")) or 1
      if link then
        Item:CreateFromItemLink(link):ContinueOnItemLoad(function()
          local e, worth, sell = s.items[link], Worth(link)
          s.trades = s.trades + sign * n * (e and e[2] or worth)
          s.vendorTrades = s.vendorTrades + sign * n * sell
          Redraw()
        end)
      end
    end
  end
  AddItems(t.itemsIn, 1)
  AddItems(t.itemsOut, -1)
  Redraw()
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
-- Fills a list row: the item, how many, and what they are worth. Hovering it
-- shows the item's tooltip.
local function InitRow(row, data)
  if not row.item then
    row.worth = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.worth:SetPoint("RIGHT", -4, 0)
    row.item = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.item:SetPoint("LEFT", 4, 0)
    row.item:SetPoint("RIGHT", row.worth, "LEFT", -6, 0)
    row.item:SetJustifyH("LEFT")
    row.item:SetWordWrap(false)
  end
  ns.ItemTip(row, data.link)
  local px, file = db.lootFontSize, GameFontHighlight:GetFont()
  row.item:SetFont(file, px, "")
  row.worth:SetFont(file, px, "")
  row.item:SetText(ItemText(data, px + 2))
  row.worth:SetText(Money(data.worth))
end

-- Applies the text size, the lines opened and the items' place: fonts, line
-- spacing, where the totals and the items go, and the smallest window that
-- still fits them. The window grows or shrinks with the totals.
local function Arrange()
  local px, file = db.lootFontSize, GameFontHighlight:GetFont()
  local PAD, HEAD, FOOT = win.look.pad, win.look.head, win.look.foot
  win.status:SetFont(file, px, "")
  win.empty:SetFont(file, px, "")
  win.list:GetView():SetElementExtent(px + ROW_GAP)
  local y = HEAD + px + 16 -- down from the window's top
  win.statusRule:SetPoint("TOPLEFT", PAD, -y)
  win.statusRule:SetPoint("TOPRIGHT", -PAD, -y)
  y = y + 9
  for i, value in ipairs(win.stats) do
    local stat = STATS[i]
    local main, shown = not stat.part, not stat.part or db.lootOpen[stat.part] or false
    local size = main and px + 1 or px - 1
    value:SetShown(shown)
    value.label:SetShown(shown)
    if shown then
      value:SetFont(file, size, "")
      value:SetPoint("TOPRIGHT", -PAD, -y)
      value.label:SetFont(file, size, "")
      value.label:SetPoint("TOPLEFT", main and PAD or PAD + 12, -y)
      if stat.fold then
        value.label:SetText(stat[1] .. GREY .. (db.lootOpen[stat.fold] and " [-]|r" or " [+]|r"))
        value.fold:SetPoint("TOPLEFT", PAD - 4, 3 - y)
        value.fold:SetPoint("TOPRIGHT", 4 - PAD, 3 - y)
        value.fold:SetHeight(size + 6)
      end
      y = y + size + (main and ROW_GAP + 2 or ROW_GAP)
    end
  end
  win.toggle:SetPoint("TOPLEFT", PAD, -y - 4)
  win.hide:SetText(db.lootItems == "hide" and "Show looted items" or "Hide looted items")
  y = y + 54 -- the bottom of the buttons
  local grown = y - (win.bottom or y)
  win.bottom = y

  local place, totals, items, rule = db.lootItems, win.totals, win.items, win.rule
  local beside = place == "right" or place == "left"
  local totalsW = math.max(270, px * 22 - 10) + 2 * PAD
  local w, h = totalsW, y + FOOT
  totals:ClearAllPoints()
  items:ClearAllPoints()
  rule:ClearAllPoints()
  if place == "right" then
    totals:SetPoint("TOPLEFT")
    totals:SetPoint("BOTTOMLEFT")
    items:SetPoint("TOPLEFT", totals, "TOPRIGHT", PAD - 4, -HEAD - 8)
    items:SetPoint("BOTTOMRIGHT", win, -PAD - 12, FOOT)
    rule:SetPoint("TOP", totals, "TOPRIGHT", 0, -HEAD - 8)
    rule:SetPoint("BOTTOM", totals, "BOTTOMRIGHT", 0, FOOT)
  elseif place == "left" then
    totals:SetPoint("TOPRIGHT")
    totals:SetPoint("BOTTOMRIGHT")
    items:SetPoint("TOPLEFT", PAD - 4, -HEAD - 8)
    items:SetPoint("BOTTOMRIGHT", totals, "BOTTOMLEFT", -24, FOOT)
    rule:SetPoint("TOP", totals, "TOPLEFT", 0, -HEAD - 8)
    rule:SetPoint("BOTTOM", totals, "BOTTOMLEFT", 0, FOOT)
  else
    totals:SetAllPoints()
    items:SetPoint("TOPLEFT", PAD - 4, -y - 18)
    items:SetPoint("BOTTOMRIGHT", -PAD - 12, FOOT)
    rule:SetPoint("TOPLEFT", win, PAD, -y - 10)
    rule:SetPoint("TOPRIGHT", win, -PAD, -y - 10)
  end
  if beside then
    totals:SetWidth(totalsW)
    rule:SetWidth(1)
    w = totalsW + px * 16
  else
    rule:SetHeight(1)
    if place == "below" then h = y + 18 + 3 * (px + ROW_GAP) + FOOT end
  end
  items:SetShown(place ~= "hide")
  win:SetResizeBounds(w, h, 1200, place == "hide" and h or 1200)
  win:SetSize(math.max(w, win:GetWidth()), place == "hide" and h or math.max(h, win:GetHeight() + grown))
  if place == "hide" then db.lootShown.h = db.lootShown.h + grown end
  win.SavePlace()
end

-- Anchors the window by its top corner on the totals' side (right: the right
-- one), so the totals stay where they are when its size changes.
local function Pin(right)
  local top = win:GetTop() - UIParent:GetTop()
  local x = right and win:GetRight() - UIParent:GetRight() or win:GetLeft() - UIParent:GetLeft()
  local corner = right and "TOPRIGHT" or "TOPLEFT"
  win:ClearAllPoints()
  win:SetPoint(corner, UIParent, corner, x, top)
end

-- Shows or hides the parts of a gold per hour line (a key of lootOpen).
local function Fold(key)
  db.lootOpen[key] = not db.lootOpen[key] or nil
  Pin(db.lootItems == "left")
  Arrange()
end

-- Puts the items at place (a key of ns.LISTS.lootItems) and gives the window a
-- size to match: hiding them shrinks it, and showing them again where they
-- were restores its size.
local function PlaceItems(place)
  local old, shown = db.lootItems, db.lootShown
  if place == old then return end
  local w, h = win:GetWidth(), win:GetHeight()
  if place == "hide" then
    db.lootShown = { place = old, w = w, h = h }
    w = old == "below" and w or HIDDEN_W
  elseif old == "hide" and shown.place == place then
    w, h = shown.w, shown.h
  elseif SIZES[place] ~= SIZES[old] then -- right and left share a size
    w, h = SIZES[place][1], SIZES[place][2]
  end
  Pin(place == "left" or old == "left")
  win:SetSize(w, h)
  db.lootItems = place
  Arrange()
  Redraw(true)
end

-- The window's menu: where the items go, opacity, text size and lock.
local function Menu(_, root)
  root:CreateTitle("Looter")
  local items = root:CreateButton("Items looted")
  for _, o in ipairs(ns.LISTS.lootItems) do
    items:CreateRadio(o[2], function() return db.lootItems == o[1] end, function() PlaceItems(o[1]) end)
  end
  root:CreateCheckbox("Modern look", function() return db.lootModern end, function()
    db.lootModern = not db.lootModern
    ns.RestyleLooter()
    return MenuResponse.CloseAll -- the menu belongs to the window just hidden
  end)
  ns.LookMenu(root, win, "loot", function()
    Arrange()
    Redraw(true)
  end)
end

-- Fills a history row: a session (click opens it, right-click deletes it), or
-- a line of the open one.
local function InitHistoryRow(row, data)
  if not row.data then
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    row:SetScript("OnClick", function(self, mouse)
      local s = self.data.session
      if not s then return end
      if mouse == "RightButton" then
        MenuUtil.CreateContextMenu(self, function(_, root)
          root:CreateTitle(s.place)
          root:CreateButton(DELETE, function()
            ns.Remove(db.lootLog, s)
            DrawHistory()
          end)
        end)
        return
      end
      viewed = s
      DrawHistory(true)
    end)
  end
  row.data = data
  ns.ItemTip(row, data.link)
  row:EnableMouse(data.session ~= nil or data.link ~= nil)
  ns.SetCells(row, "GameFontHighlightSmall", data.session and SESSION_COLUMNS or DETAIL_COLUMNS, data)
end

-- Fills panel, a side panel of the options window, with the history. It opens
-- at the list.
function ns.BuildLootHistory(panel)
  history = panel
  history.back = CreateFrame("Button", nil, history, "UIPanelButtonTemplate")
  history.back:SetSize(56, 20)
  history.back:SetPoint("TOPRIGHT", -36, -16)
  history.back:SetText("Back")
  history.back:SetScript("OnClick", function()
    viewed = nil
    DrawHistory(true)
  end)
  history.title:SetPoint("RIGHT", history.back, "LEFT", -6, 0)
  history.title:SetJustifyH("LEFT")
  history.title:SetWordWrap(false)
  history.header = CreateFrame("Frame", nil, history)
  history.header:SetPoint("TOPLEFT", 18, -48)
  history.header:SetPoint("RIGHT", -34, 0)
  history.header:SetHeight(16)
  history.list = ns.List(history, 16, "Button", InitHistoryRow)
  history.list:SetPoint("TOPLEFT", 18, -66)
  history.list:SetPoint("BOTTOMRIGHT", -34, 40)
  history.empty = history:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  history.empty:SetPoint("CENTER", history.list)
  history.empty:SetText("No sessions yet. Reset saves the one you have.")
  history.footer = history:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  history.footer:SetPoint("BOTTOMLEFT", 22, 20)
  history:SetScript("OnShow", function()
    viewed = nil
    DrawHistory(true)
  end)
end

-- A line on parent in the window's look, 1 px high until resized; the caller
-- places it.
local function Rule(parent)
  local rule = parent:CreateTexture(nil, "ARTWORK")
  if win.flat then rule:SetColorTexture(0.4, 0.4, 0.4, 0.5) else rule:SetColorTexture(1, 0.82, 0, 0.35) end
  rule:SetHeight(1)
  return rule
end

-- A button on parent in the window's look, 22 px high.
local function Button(parent, text)
  local b = win.flat and ns.FlatButton(parent) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetHeight(22)
  b:SetText(text)
  return b
end

-- Builds the window in look (MODERN or CLASSIC).
local function BuildWindow(look)
  local flat = look == MODERN
  local PAD, HEAD, edge = look.pad, look.head, look.edge
  win = ns.Window(flat and "FAALooterFrame" or "FAALooterClassicFrame", db.lootWin.w, db.lootWin.h, "Looter", flat)
  wins[look], win.look = win, look
  ns.Adjustable(win, "loot", Menu)
  -- The title bar's text is centered between the frame's edge and the line.
  local middle = -(edge + HEAD) / 2
  win.title:ClearAllPoints()
  win.title:SetPoint("LEFT", win, "TOPLEFT", PAD, middle)
  win.place = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  win.place:SetPoint("LEFT", win.title, "RIGHT", 12, 0)
  win.place:SetPoint("RIGHT", win, "TOPRIGHT", -PAD - 20, middle)
  win.place:SetJustifyH("RIGHT")
  win.place:SetWordWrap(false)
  win.place:SetTextColor(0.68, 0.68, 0.68)
  local head = Rule(win)
  head:SetPoint("TOPLEFT", edge, -HEAD)
  head:SetPoint("TOPRIGHT", -edge, -HEAD)

  local totals = CreateFrame("Frame", nil, win)
  win.totals = totals
  win.status = totals:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.status:SetPoint("TOPLEFT", PAD, -HEAD - 8)
  win.status:SetPoint("RIGHT", -PAD, 0)
  win.status:SetJustifyH("LEFT")
  win.status:SetWordWrap(false)
  win.statusRule = Rule(totals)
  win.stats = {}
  for i, stat in ipairs(STATS) do
    local value = totals:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value.label = totals:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value.label:SetText(stat[1] .. ":")
    if stat.part then value.label:SetTextColor(0.68, 0.68, 0.68) end
    if stat.fold then
      value.fold = CreateFrame("Button", nil, totals)
      value.fold:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
      value.fold:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
      value.fold:SetScript("OnClick", function() Fold(stat.fold) end)
    end
    win.stats[i] = value
  end

  win.toggle = Button(totals, "Start")
  win.toggle:SetScript("OnClick", function() Count(not db.lootSes.on) end)
  local reset = Button(totals, RESET)
  reset:SetPoint("LEFT", win.toggle, "RIGHT", 8, 0)
  reset:SetScript("OnClick", function()
    ns.Confirm("Save this Looter session in the history and start a new one?", RESET, CANCEL, function() Clear(nil) end)
  end)
  win.menu:SetParent(totals)
  win.menu:ClearAllPoints()
  win.menu:SetHeight(22)
  win.menu:SetPoint("LEFT", reset, "RIGHT", 8, 0)
  win.hide = Button(totals, "")
  win.hide:SetPoint("TOPLEFT", win.toggle, "BOTTOMLEFT", 0, -6)
  win.hide:SetPoint("TOPRIGHT", win.menu, "BOTTOMRIGHT", 0, -6)
  win.hide:SetScript("OnClick", function()
    PlaceItems(db.lootItems == "hide" and db.lootShown.place or "hide")
  end)
  -- The three buttons in a row share the width.
  local toggle, menu = win.toggle, win.menu
  local function Fit()
    local each = (totals:GetWidth() - 2 * PAD - 16) / 3
    toggle:SetWidth(each)
    reset:SetWidth(each)
    menu:SetWidth(each)
  end
  totals:SetScript("OnSizeChanged", Fit)
  totals:SetScript("OnShow", Fit)

  win.items = CreateFrame("Frame", nil, win)
  win.list = ns.List(win.items, db.lootFontSize + ROW_GAP, "Frame", InitRow)
  win.list:SetAllPoints()
  win.rule = Rule(win.items)
  win.empty = win.items:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  win.empty:SetPoint("CENTER")
  win.empty:SetText("No items looted yet.")
  Arrange()

  -- The time counts up while it is open.
  local ticker
  win:SetScript("OnShow", function()
    Draw()
    DrawList()
    ticker = C_Timer.NewTicker(1, Draw)
  end)
  win:SetScript("OnHide", function() ticker:Cancel() end)
end

-- Makes win the window in the look picked, at the saved place and size.
local function PickWindow()
  local look = db.lootModern and MODERN or CLASSIC
  win = wins[look]
  if not win then
    BuildWindow(look)
  else
    win.Restore()
    win.bottom = nil -- the saved size already fits the lines open now
    Arrange()
  end
end

-- Opens or closes the window.
function ns.ToggleLooter()
  if not win then PickWindow() end
  win:SetShown(not win:IsShown())
end

-- Switches the window to the look picked with lootModern; also used by the
-- Looter tab.
function ns.RestyleLooter()
  if not win then return end
  local open = win:IsShown()
  win:Hide()
  PickWindow()
  win:SetShown(open)
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
-- Runs handler with the event's first value (text or copper) when it isn't
-- secret.
local function OnValue(event, handler)
  ns.On(event, function(value)
    if not issecretvalue(value) then handler(value) end
  end, true)
end

function ns.BuildLooter()
  OnValue("CHAT_MSG_LOOT", function(text)
    if paused then return end
    for _, pattern in ipairs(GOT) do
      local a, b = text:match(pattern)
      if a then
        -- Some languages put the count before the item.
        local link, n = a, b
        if not a:find("|Hitem:") then link, n = b, a end
        link = link and link:match("|c[^|]*|Hitem:.-|h.-|h|r")
        if link then AddItem(link, tonumber(n) or 1) end
        return
      end
    end
  end)
  OnValue("CHAT_MSG_MONEY", function(text)
    db.lootSes.money = db.lootSes.money + ns.LootedMoney(text)
    Redraw()
  end)
  ns.On("QUEST_TURNED_IN", function(_, _, money)
    if issecretvalue(money) or not money then return end
    db.lootSes.money = db.lootSes.money + money
    Redraw()
  end, true)
  ns.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
    if PAUSE[kind] then
      paused = true
      Redraw()
    end
  end, true)
  ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
    if PAUSE[kind] then
      paused = false
      Redraw()
    end
  end, true)
  ns.On("PLAYER_LOGOUT", AddTime, true)

  if db.lootSes.on then Count(true) end
end
