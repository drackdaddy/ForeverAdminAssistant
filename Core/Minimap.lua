local addonName, ns = ...
local db = ns.db

--------------------------------------------------------------------------------
-- Minimap icon
-- A round button on the minimap's edge with the FAA logo. Left-click and
-- right-click, each with or without Shift, open the window picked for them on
-- General > Config (see ns.MINIMAP_CLICKS and ns.WINDOWS). Drag: move it around
-- the edge; the spot is saved as an angle. Built from plain textures with the
-- game's own minimap button art, so it needs no library. Hidden with "Show
-- minimap icon" under General > Config.
-- Events: none
-- SavedVariables: minimapOff, minimapAngle, minimapLeft, minimapRight,
--   minimapShiftLeft, minimapShiftRight
--------------------------------------------------------------------------------
local ICON = "Interface\\AddOns\\" .. addonName .. "\\Assets\\icon"
local GAP = 5 -- px between the minimap's edge and the button's centre ring
local button

-- Puts the button on the minimap's edge at db.minimapAngle (degrees,
-- counterclockwise from the right).
local function Place()
  local a = math.rad(db.minimapAngle)
  local r = Minimap:GetWidth() / 2 + GAP
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

-- While dragging: follows the cursor around the minimap's edge.
local function FollowCursor()
  local mx, my = Minimap:GetCenter()
  local cx, cy = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  db.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx)) % 360
  Place()
end

-- Applies the minimap settings; used when built and from General > Config.
function ns.RefreshMinimap()
  Place()
  button:SetShown(not db.minimapOff)
end

-- The entry of ns.WINDOWS picked for setting key (see ns.MINIMAP_CLICKS).
local function Picked(key)
  for _, w in ipairs(ns.WINDOWS) do
    if w[1] == db[key] then return w end
  end
end

function ns.BuildMinimap()
  -- Named so minimap-button collectors can find it; they skip unnamed buttons.
  button = CreateFrame("Button", "FAAMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local back = button:CreateTexture(nil, "BACKGROUND")
  back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  back:SetSize(24, 24)
  back:SetPoint("CENTER")
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON)
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER")
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(50, 50)
  border:SetPoint("TOPLEFT")

  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", function(_, mouse)
    local side = mouse == "RightButton" and "Right" or "Left"
    local open = Picked("minimap" .. (IsShiftKeyDown() and "Shift" or "") .. side)[3]
    if open then ns[open]() end
  end)
  button:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", FollowCursor)
  end)
  button:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("FAA - Forever Admin Assistant", 1, 1, 1)
    for _, click in ipairs(ns.MINIMAP_CLICKS) do
      local w = Picked(click[1])
      if w[3] then GameTooltip:AddDoubleLine(click[2], w[2], nil, nil, nil, 1, 1, 1) end
    end
    GameTooltip:AddDoubleLine("Drag", "Move this icon", nil, nil, nil, 1, 1, 1)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", GameTooltip_Hide)

  ns.RefreshMinimap()
end
