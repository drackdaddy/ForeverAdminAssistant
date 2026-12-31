local _, ns = ...

--------------------------------------------------------------------------------
-- Skin
-- FAA's windows have two looks: classic (the game's own frames, buttons and
-- boxes, the default) and modern (flat and dark with thin gray lines). Every
-- window is made with the functions here, which build each part in the look in
-- use, so no window needs its own code for both.
-- The Modern look checkbox in the options window's header picks the look. It
-- changes on the next reload of the UI, as frames can't switch templates once
-- made; ns.modern (set on ADDON_LOADED, see Core.lua) is the look in use.
-- Menus and tooltips are the game's own and keep its look.
-- SavedVariables: modern
--------------------------------------------------------------------------------
local WHITE = "Interface\\Buttons\\WHITE8X8"
local FLAT = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
-- The game's dark dialog frame, and the thin rounded border of lists.
local DIALOG = { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", tile = true, tileSize = 32,
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32,
  insets = { left = 11, right = 11, top = 11, bottom = 11 } }
local BOX = { bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
  insets = { left = 3, right = 3, top = 3, bottom = 3 } }

-- Makes f (a BackdropTemplate frame) a window: its background and border, with
-- opacity alpha.
function ns.WindowLook(f, alpha)
  f:SetBackdrop(ns.modern and FLAT or DIALOG)
  ns.WindowAlpha(f, alpha)
end

-- Sets the opacity of a window's background and border.
function ns.WindowAlpha(f, alpha)
  if ns.modern then
    f:SetBackdropColor(0.04, 0.04, 0.04, alpha)
    f:SetBackdropBorderColor(0.4, 0.4, 0.4, alpha)
  else
    f:SetBackdropColor(1, 1, 1, alpha)
    f:SetBackdropBorderColor(1, 1, 1, alpha)
  end
end

-- Gives f (a BackdropTemplate frame) a list's thin border; the caller colors it.
function ns.BoxLook(f)
  f:SetBackdrop(ns.modern and FLAT or BOX)
end

-- New frame on parent with a list's border and a darker background.
function ns.Box(parent)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  ns.BoxLook(box)
  box:SetBackdropColor(0, 0, 0, 0.5)
  if ns.modern then
    box:SetBackdropBorderColor(0.28, 0.28, 0.28, 1)
  else
    box:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
  end
  return box
end

-- Colors tex as a dividing line.
function ns.LineLook(tex)
  if ns.modern then tex:SetColorTexture(0.4, 0.4, 0.4, 0.5) else tex:SetColorTexture(1, 0.82, 0, 0.35) end
end

-- New button on parent; the caller sizes it and sets its text. template: a
-- secure template to add, or nil.
function ns.Button(parent, template)
  template = template and template .. ", " or ""
  if not ns.modern then return CreateFrame("Button", nil, parent, template .. "UIPanelButtonTemplate") end
  local b = CreateFrame("Button", nil, parent, template .. "BackdropTemplate")
  b:SetBackdrop(FLAT)
  b:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
  b:SetBackdropBorderColor(0.32, 0.32, 0.32, 1)
  b:SetHighlightTexture(WHITE)
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
  b:SetNormalFontObject("GameFontHighlight")
  b:SetDisabledFontObject("GameFontDisable")
  b:SetPushedTextOffset(1, -1)
  return b
end

-- New button on parent that hides it, for a window's top right corner.
function ns.CloseButton(parent)
  if not ns.modern then return CreateFrame("Button", nil, parent, "UIPanelCloseButton") end
  local b = ns.Button(parent)
  b:SetSize(18, 18)
  b:SetText("x")
  b:SetScript("OnClick", function() parent:Hide() end)
  return b
end

-- A dark plate with a gray edge behind control f, its corners left, top and
-- right, bottom px from f's.
local function Plate(f, left, top, right, bottom)
  local edge = f:CreateTexture(nil, "BACKGROUND")
  edge:SetPoint("TOPLEFT", left, top)
  edge:SetPoint("BOTTOMRIGHT", right, bottom)
  edge:SetColorTexture(0.35, 0.35, 0.35)
  local fill = f:CreateTexture(nil, "BORDER")
  fill:SetPoint("TOPLEFT", edge, 1, -1)
  fill:SetPoint("BOTTOMRIGHT", edge, -1, 1)
  fill:SetColorTexture(0.08, 0.08, 0.08)
end

-- New checkbox on parent, about 24 px across, set by the caller.
function ns.Check(parent)
  if not ns.modern then return CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate") end
  local cb = CreateFrame("CheckButton", nil, parent)
  Plate(cb, 4, -4, -4, 4)
  cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  cb:SetDisabledCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
  cb:SetHighlightTexture(WHITE)
  local light = cb:GetHighlightTexture()
  light:SetVertexColor(1, 1, 1, 0.12)
  light:ClearAllPoints()
  light:SetPoint("TOPLEFT", 5, -5)
  light:SetPoint("BOTTOMRIGHT", -5, 5)
  return cb
end

-- New one-line text box on parent.
function ns.Edit(parent)
  local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  if ns.modern then
    eb.Left:Hide()
    eb.Middle:Hide()
    eb.Right:Hide()
    Plate(eb, -6, 0, 0, 0)
  end
  return eb
end

-- New dropdown on parent. In the modern look the template's art is see-through
-- instead of hidden, as its text is placed by the arrow.
function ns.Dropdown(parent)
  local dd = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  if ns.modern then
    dd.Background:SetAlpha(0)
    dd.Arrow:SetAlpha(0)
    Plate(dd, 0, -1, 0, 1)
    local arrow = dd:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    arrow:SetPoint("RIGHT", -9, 1)
    arrow:SetText("v")
  end
  return dd
end

-- New scroll frame on parent with its scroll bar to its right (leave 26 px). In
-- the modern look the bar is a thin line without arrow buttons.
function ns.Scroll(parent)
  local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  if ns.modern then
    local bar = sf.ScrollBar
    for _, b in ipairs({ bar.ScrollUpButton, bar.ScrollDownButton }) do
      b:SetAlpha(0)
      b:EnableMouse(false)
    end
    bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 6, 0)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("TOP")
    track:SetPoint("BOTTOM")
    track:SetWidth(6)
    track:SetColorTexture(1, 1, 1, 0.06)
    bar.ThumbTexture:SetColorTexture(0.45, 0.45, 0.45)
    bar.ThumbTexture:SetSize(6, 32)
  end
  return sf
end
