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
--   and quest gold from QUEST_TURNED_IN. Money from vendors, mail, trades or
--   the auction house isn't counted.
-- Items: everything that goes into your bags from looting or a quest reward,
--   valued when first looted at its vendor price or, with lootAH on and
--   Auctionator loaded, its Auctionator price when that is higher (never for
--   items that bind when picked up). Crafted items don't count. While a
--   vendor, mail, bank, guild bank or auction house window is open, items
--   aren't counted, as what you buy or take out isn't loot.
-- Instances: with lootAuto on and the Instance Tracker on, each new visit to
--   an instance starts a fresh session and leaving ends it; the Tracker saves
--   its totals on the run (see Tracker.lua). Such a session is marked auto
--   until it is reset.
-- Window: "Looter" (the button on its options tab, or a minimap click): the
--   totals, Start/Pause and Reset, and the items looted, most valuable first
--   (hover one for its tooltip). Built when first opened.
-- Events (only while counting): CHAT_MSG_LOOT, CHAT_MSG_MONEY, PLAYER_LOGOUT
--   (shared with the Tracker), QUEST_TURNED_IN,
--   PLAYER_INTERACTION_MANAGER_FRAME_SHOW, PLAYER_INTERACTION_MANAGER_FRAME_HIDE
-- SavedVariables: lootAH, lootAuto, and lootSes, the session: { on
--   (counting), auto (started with an instance), secs (counted), money (gold,
--   copper), value (items, copper), items = { [link] = { count, worth (each,
--   copper) } } }
--------------------------------------------------------------------------------
local EVENTS = { "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "QUEST_TURNED_IN", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
  "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "PLAYER_LOGOUT" }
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
local STATS = { "Time", "Looted gold", "Item value", "Total", "Per hour" }
local GREY = "|cff9d9d9d"
local ROW_H = 18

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

-- Fills the window's totals and its buttons from the session.
local function Draw()
  local s = db.lootSes
  AddTime()
  local total = s.money + s.value
  local values = { ns.Duration(s.secs), ns.Coins(s.money), ns.Coins(s.value), ns.Coins(total),
    s.secs >= 60 and ns.Coins(math.floor(total / s.secs * 3600)) or "-" }
  for i, fs in ipairs(win.stats) do fs:SetText(values[i]) end
  win.toggle:SetText(s.on and "Pause" or s.secs > 0 and "Resume" or "Start")
  win.status:SetText(not s.on and GREY .. "Not counting.|r"
    or paused and GREY .. "Items aren't counted while this window is open.|r"
    or s.auto and "Counting this instance." or "Counting.")
end

-- Fills the window's list of items, most valuable first.
local function DrawList()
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
  s.secs, s.money, s.value, s.items, s.auto = 0, 0, 0, {}, auto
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

-- The totals of a session that started with an instance, { money, value }
-- (copper), or nil for any other session.
function ns.LooterRun()
  local s = db.lootSes
  if s.auto then return { money = s.money, value = s.value } end
end

-- What one of the item at link is worth, in copper: its vendor price, or
-- its Auctionator price when that is higher and it can be sold there.
local function Worth(link)
  local sell, _, _, bind = select(11, C_Item.GetItemInfo(link))
  local api = db.lootAH and bind ~= Enum.ItemBind.OnAcquire and Auctionator and Auctionator.API
    and Auctionator.API.v1
  local auction = api and api.GetAuctionPriceByItemLink(addonName, link)
  return math.max(auction or 0, sell or 0)
end

-- Adds n of the item at link to the session, once the game has its details.
local function AddItem(link, n)
  local item = Item:CreateFromItemLink(link)
  item:ContinueOnItemLoad(function()
    local s = db.lootSes
    local e = s.items[link]
    if not e then
      e = { 0, Worth(link) }
      s.items[link] = e
    end
    e[1] = e[1] + n
    s.value = s.value + n * e[2]
    Redraw(true)
  end)
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
-- Fills a list row: the item, how many, and what they are worth. Hovering it
-- shows the item's tooltip.
local function InitRow(row, data)
  if not row.item then
    row.item = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.item:SetPoint("LEFT", 4, 0)
    row.item:SetPoint("RIGHT", -96, 0)
    row.item:SetJustifyH("LEFT")
    row.item:SetWordWrap(false)
    row.worth = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.worth:SetPoint("RIGHT", -4, 0)
    row:SetMouseMotionEnabled(true)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(self.link)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end
  row.link = data.link
  local icon = C_Item.GetItemIconByID(data.link) or 134400
  row.item:SetText(("|T%s:14|t %s%s"):format(icon, data.link, data.n > 1 and " x" .. data.n or ""))
  row.worth:SetText(ns.Coins(data.worth))
end

local function BuildWindow()
  win = ns.Window("FAALooterFrame", 340, 420, "Looter")
  win.stats = {}
  for i, name in ipairs(STATS) do
    local y = -42 - (i - 1) * 18
    local label = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", 22, y)
    label:SetText(GREY .. name .. "|r")
    local value = win:CreateFontString(nil, "OVERLAY", i == 4 and "GameFontNormal" or "GameFontHighlight")
    value:SetPoint("TOPRIGHT", -24, y)
    win.stats[i] = value
  end
  win.status = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  win.status:SetPoint("TOPLEFT", 22, -136)
  win.status:SetPoint("RIGHT", -22, 0)
  win.status:SetJustifyH("LEFT")

  win.toggle = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  win.toggle:SetSize(100, 22)
  win.toggle:SetPoint("TOPLEFT", 18, -154)
  win.toggle:SetScript("OnClick", function() Count(not db.lootSes.on) end)
  local reset = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  reset:SetSize(100, 22)
  reset:SetPoint("LEFT", win.toggle, "RIGHT", 8, 0)
  reset:SetText(RESET)
  reset:SetScript("OnClick", function()
    ns.Confirm("Empty this Looter session?", RESET, CANCEL, function() Clear(nil) end)
  end)

  local rule = win:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("TOPLEFT", 18, -184)
  rule:SetPoint("TOPRIGHT", -18, -184)
  rule:SetHeight(1)
  rule:SetColorTexture(1, 0.82, 0, 0.35)
  win.list = ns.List(win, ROW_H, "Frame", InitRow)
  win.list:SetPoint("TOPLEFT", 18, -190)
  win.list:SetPoint("BOTTOMRIGHT", -34, 18)
  win.empty = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  win.empty:SetPoint("CENTER", win.list)
  win.empty:SetText("No items looted yet.")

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
