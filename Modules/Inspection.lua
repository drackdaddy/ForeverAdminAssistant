local _, ns = ...

--------------------------------------------------------------------------------
-- Inspection window
-- One window with a tab for each inspection: Buff Inspection (first, and the
-- one ready checks open; see BuffCheck.lua) and Gear Inspection, with
-- enchants (see Inspect.lua). The tabs sit in the title row; the open one is gold and
-- underlined. A tab click goes through that feature's own opener. Escape
-- closes the window. Drag its bottom right corner to scale it (see
-- ns.Scalable).
-- Fade out: Buff Inspection can fade the window out and close it after a
-- ready check; showing it again stops the fade.
-- Events: none
-- SavedVariables: inspScale
--------------------------------------------------------------------------------
local win, selected, lastTab, fade
local pages, tabs = {}, {}

-- Colors each tab: gold and underlined when open, grey otherwise.
local function DrawTabs()
  for key, tab in pairs(tabs) do
    local on = key == selected
    tab.text:SetTextColor(on and 1 or 0.6, on and 0.82 or 0.6, on and 0 or 0.6)
    tab.line:SetShown(on)
  end
end

-- Shows the window on the page for key (a key given to ns.InspectionPage).
function ns.ShowInspection(key)
  selected = key
  for k, page in pairs(pages) do page:SetShown(k == key) end
  DrawTabs()
  if fade then fade:Stop() end
  win:Show()
end

-- Fades the window out over a second, then closes it.
function ns.FadeInspection()
  if not win:IsShown() then return end
  if not fade then
    fade = win:CreateAnimationGroup()
    local alpha = fade:CreateAnimation("Alpha")
    alpha:SetFromAlpha(1)
    alpha:SetToAlpha(0)
    alpha:SetDuration(1)
    fade:SetScript("OnFinished", function() win:Hide() end)
  end
  fade:Play()
end

-- Adds a page for key, w x h px (the window grows to fit the largest), with a
-- tab labelled label that calls open(). Tabs line up in the order added.
-- Returns the page: a frame covering the window, shown while its tab is open.
function ns.InspectionPage(key, label, w, h, open)
  if not win then
    win = ns.Window("FAAInspectionFrame", w, h)
    ns.Scalable(win, "inspScale")
  end
  win:SetSize(math.max(win:GetWidth(), w), math.max(win:GetHeight(), h))
  local page = CreateFrame("Frame", nil, win)
  page:SetAllPoints()
  page:Hide()
  pages[key] = page

  local tab = CreateFrame("Button", nil, win)
  tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  tab.text:SetPoint("LEFT", 4, 0)
  tab.text:SetText(label)
  tab:SetSize(tab.text:GetStringWidth() + 8, 22)
  if lastTab then
    tab:SetPoint("LEFT", lastTab, "RIGHT", 14, 0)
  else
    tab:SetPoint("TOPLEFT", 16, ns.modern and -9 or -12)
  end
  lastTab = tab
  tab.line = tab:CreateTexture(nil, "ARTWORK")
  tab.line:SetPoint("BOTTOMLEFT", 4, 0)
  tab.line:SetPoint("BOTTOMRIGHT", -4, 0)
  tab.line:SetHeight(2)
  tab.line:SetColorTexture(1, 0.82, 0)
  tab:SetScript("OnClick", open)
  tab:SetScript("OnEnter", function(self)
    if key ~= selected then self.text:SetTextColor(1, 1, 1) end
  end)
  tab:SetScript("OnLeave", DrawTabs)
  tabs[key] = tab
  DrawTabs()
  return page
end
