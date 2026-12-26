local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Looter
-- How much gold you make in a session: the coins you loot, quest gold, and
-- what the items you loot are worth. The way it counts follows MoneyLooter by
-- Will0w7 (MIT license); the code is FAA's own.
-- Session: Start begins counting, Pause stops it (Resume goes on), Reset
--   empties it. Only time while counting goes into gold per hour. A session
--   lasts through /reload and logging out.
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
--   (both add the gold and trades). Gold per hour uses the Auctionator total,
--   or the vendor total without Auctionator's prices.
-- Trades: with lootTrades on, the money and items you get in a trade add to
--   the totals and those you give subtract from them. The Tracker reads the
--   trades (see Tracker.lua).
-- Instances: with lootAuto on and the Instance Tracker on, each new visit to
--   an instance starts a fresh session and leaving ends it; the Tracker saves
--   its totals on the run (see Tracker.lua). Such a session is marked auto
--   until it is reset.
-- Window: "Looter" (the button on its options tab, or a minimap click): the
--   totals, Start/Pause and Reset, and the items looted, most valuable first
--   (hover one for its tooltip). It can be moved, resized and locked, its
--   background made more or less see-through and its text size picked (see
--   ns.Adjustable). Its menu puts the items below, right or left of the
--   totals, or hides them (lootItems). Built when first opened.
-- Events (only while counting): CHAT_MSG_LOOT, CHAT_MSG_MONEY, PLAYER_LOGOUT,
--   TRADE_SHOW, TRADE_ACCEPT_UPDATE, UI_INFO_MESSAGE (shared with the
--   Tracker, which handles the trade ones), QUEST_TURNED_IN,
--   PLAYER_INTERACTION_MANAGER_FRAME_SHOW, PLAYER_INTERACTION_MANAGER_FRAME_HIDE
-- SavedVariables: lootAH, lootAuto, lootTrades, lootAlpha, lootLocked, lootFontSize,
--   lootItems, lootWin, and lootSes, the session: { on
--   (counting), auto (started with an instance), secs (counted), money (gold,
--   copper), value (items, copper), vendor (the same items at vendor prices),
--   trades (got minus given, copper), vendorTrades (the same with items at
--   vendor prices), items = { [link] = { count, worth (each,
--   copper) } } }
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
local STATS = { "Time", "Looted gold", "Vendor price", "Auctionator price", "Trades",
  "Vendor total", "Auctionator total", "Per hour" }
local TOTALS = { [6] = true, [7] = true } -- the totals' places in STATS
local GREY = "|cff9d9d9d"
local ROW_GAP = 6 -- a line is this much higher than its text
-- The window's size (width, height) when the items move to each place.
local SIDE = { 560, 278 }
local SIZES = { below = { 340, 474 }, right = SIDE, left = SIDE, hide = { 340, 266 } }

local since -- when counting time was last added up (GetTime), while counting
local paused -- a PAUSE window is open
local win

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

-- Fills the window's totals and its buttons from the session.
local function Draw()
  local s = db.lootSes
  AddTime()
  local coin, auction = db.lootFontSize - 1, Auction()
  local vendorTotal, auctionTotal = s.money + s.vendor + s.vendorTrades, s.money + s.value + s.trades
  local values = { ns.Duration(s.secs), ns.Coins(s.money, coin), ns.Coins(s.vendor, coin),
    auction and ns.Coins(s.value, coin) or "-", ns.Coins(auction and s.trades or s.vendorTrades, coin),
    ns.Coins(vendorTotal, coin), auction and ns.Coins(auctionTotal, coin) or "-",
    s.secs >= 60 and ns.Coins(math.floor((auction and auctionTotal or vendorTotal) / s.secs * 3600), coin) or "-" }
  for i, fs in ipairs(win.stats) do fs:SetText(values[i]) end
  win.toggle:SetText(s.on and "Pause" or s.secs > 0 and "Resume" or "Start")
  win.status:SetText(not s.on and GREY .. "Not counting.|r"
    or paused and GREY .. "Items aren't counted while this window is open.|r"
    or s.auto and "Counting this instance." or "Counting.")
end

-- Fills the window's list of items, most valuable first.
local function DrawList()
  if db.lootItems == "hide" then return end
  local rows = {}
  for link, e in pairs(db.lootSes.items) do rows[#rows + 1] = { link = link, n = e[1], worth = e[1] * e[2] } end
  table.sort(rows, function(a, b) return a.worth > b.worth end)
  win.list:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)
  win.empty:SetShown(rows[1] == nil)
end

-- Redraws the window if it is open; list: the items changed too.
local function Redraw(list)
  if not (win and win:IsShown()) then return end
  Draw()
  if list then DrawList() end
end

-- Starts (on) or stops counting.
local function Count(on)
  AddTime()
  db.lootSes.on, since, paused = on, on and GetTime() or nil, false
  for _, event in ipairs(EVENTS) do ns.Listen(event, on, "looter") end
  Redraw()
end

-- Empties the session; auto: it starts with an instance.
local function Clear(auto)
  local s = db.lootSes
  s.secs, s.money, s.value, s.vendor, s.trades, s.vendorTrades, s.items, s.auto = 0, 0, 0, 0, 0, 0, {}, auto
  Redraw(true)
end

-- Starts a fresh session. auto: it starts with an instance (used by the
-- Tracker).
function ns.StartLooter(auto)
  Clear(auto)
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
    row:SetMouseMotionEnabled(true)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(self.link)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end
  row.link = data.link
  local px, file = db.lootFontSize, GameFontHighlight:GetFont()
  row.item:SetFont(file, px, "")
  row.worth:SetFont(file, px, "")
  local icon = C_Item.GetItemIconByID(data.link) or 134400
  row.item:SetText(("|T%s:%d|t %s%s"):format(icon, px + 2, data.link, data.n > 1 and " x" .. data.n or ""))
  row.worth:SetText(ns.Coins(data.worth, px - 1))
end

-- Applies the text size and the items' place: fonts, line spacing, where the
-- totals and the items go, and the smallest window that still fits them
-- (growing it if needed).
local function Arrange()
  local px, file = db.lootFontSize, GameFontHighlight:GetFont()
  for i, value in ipairs(win.stats) do
    local y = -42 - (i - 1) * (px + ROW_GAP)
    value:SetFont(file, px, "")
    value:SetPoint("TOPRIGHT", -24, y)
    value.label:SetFont(file, px, "")
    value.label:SetPoint("TOPLEFT", 22, y)
  end
  win.status:SetFont(file, px, "")
  win.empty:SetFont(file, px, "")
  win.list:GetView():SetElementExtent(px + ROW_GAP)

  local place, totals, items = db.lootItems, win.totals, win.items
  local totalsW = math.max(250, px * 18)
  local w, h = totalsW, 122 + px * 12
  totals:ClearAllPoints()
  items:ClearAllPoints()
  if place == "right" then
    totals:SetPoint("TOPLEFT")
    totals:SetPoint("BOTTOMLEFT")
    items:SetPoint("TOPLEFT", totals, "TOPRIGHT", 0, -42)
    items:SetPoint("BOTTOMRIGHT", win, -34, 26)
  elseif place == "left" then
    totals:SetPoint("TOPRIGHT")
    totals:SetPoint("BOTTOMRIGHT")
    items:SetPoint("TOPLEFT", win, 18, -42)
    items:SetPoint("BOTTOMRIGHT", totals, "BOTTOMLEFT", -16, 26)
  else
    totals:SetAllPoints()
    items:SetPoint("TOPLEFT", win.toggle, "BOTTOMLEFT", 0, -14)
    items:SetPoint("BOTTOMRIGHT", win, -34, 26)
  end
  if place == "right" or place == "left" then
    totals:SetWidth(totalsW)
    w = totalsW + px * 16
  elseif place == "below" then
    h = 182 + px * 11
  end
  items:SetShown(place ~= "hide")
  win.rule:SetShown(place == "below")
  win:SetResizeBounds(w, h, 1200, 1200)
  win:SetSize(math.max(w, win:GetWidth()), math.max(h, win:GetHeight()))
  win.SavePlace()
end

-- The window's menu: where the items go, opacity, text size and lock.
local function Menu(_, root)
  root:CreateTitle("Looter")
  local items = root:CreateButton("Items looted")
  for _, o in ipairs(ns.LISTS.lootItems) do
    items:CreateRadio(o[2], function() return db.lootItems == o[1] end, function()
      local size = SIZES[o[1]]
      -- Right and left share a size, so swapping them keeps the player's own.
      if size ~= SIZES[db.lootItems] then win:SetSize(size[1], size[2]) end
      db.lootItems = o[1]
      Arrange()
      Redraw(true)
    end)
  end
  ns.LookMenu(root, win, "loot", function()
    Arrange()
    Redraw(true)
  end)
end

local function BuildWindow()
  win = ns.Window("FAALooterFrame", db.lootWin.w, db.lootWin.h, "Looter")
  ns.Adjustable(win, "loot", Menu)
  local totals = CreateFrame("Frame", nil, win)
  win.totals = totals
  win.stats = {}
  for i, name in ipairs(STATS) do
    local value = totals:CreateFontString(nil, "OVERLAY", TOTALS[i] and "GameFontNormal" or "GameFontHighlight")
    value.label = totals:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value.label:SetText(GREY .. name .. "|r")
    win.stats[i] = value
  end
  win.status = totals:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.status:SetPoint("TOPLEFT", win.stats[#STATS].label, "BOTTOMLEFT", 0, -10)
  win.status:SetPoint("RIGHT", -22, 0)
  win.status:SetJustifyH("LEFT")

  win.toggle = CreateFrame("Button", nil, totals, "UIPanelButtonTemplate")
  win.toggle:SetSize(100, 22)
  win.toggle:SetPoint("TOPLEFT", win.status, "BOTTOMLEFT", -4, -6)
  win.toggle:SetScript("OnClick", function() Count(not db.lootSes.on) end)
  local reset = CreateFrame("Button", nil, totals, "UIPanelButtonTemplate")
  reset:SetSize(100, 22)
  reset:SetPoint("LEFT", win.toggle, "RIGHT", 8, 0)
  reset:SetText(RESET)
  reset:SetScript("OnClick", function()
    ns.Confirm("Empty this Looter session?", RESET, CANCEL, function() Clear(nil) end)
  end)

  win.items = CreateFrame("Frame", nil, win)
  win.list = ns.List(win.items, db.lootFontSize + ROW_GAP, "Frame", InitRow)
  win.list:SetAllPoints()
  win.rule = win.items:CreateTexture(nil, "ARTWORK")
  win.rule:SetPoint("BOTTOMLEFT", win.items, "TOPLEFT", 0, 5)
  win.rule:SetPoint("BOTTOMRIGHT", win.items, "TOPRIGHT", 16, 5)
  win.rule:SetHeight(1)
  win.rule:SetColorTexture(1, 0.82, 0, 0.35)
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

-- Opens or closes the window.
function ns.ToggleLooter()
  if not win then BuildWindow() end
  win:SetShown(not win:IsShown())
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
