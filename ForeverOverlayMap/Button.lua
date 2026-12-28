-- The icon at the minimap: click to show or hide the map, right click for the choices, drag it round the minimap.
local _, ns = ...

local b = CreateFrame("Button", "ForeverOverlayMapButton", Minimap)
b:SetSize(31, 31)
b:SetFrameStrata("MEDIUM")
b:SetFrameLevel(8)
b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
b:RegisterForDrag("LeftButton")
b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
local back = b:CreateTexture(nil, "BACKGROUND")
back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
back:SetSize(24, 24)
back:SetPoint("CENTER")
local icon = b:CreateTexture(nil, "ARTWORK")
icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
icon:SetTexCoord(.08, .92, .08, .92)
icon:SetSize(18, 18)
icon:SetPoint("CENTER")
local rim = b:CreateTexture(nil, "OVERLAY")
rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
rim:SetSize(53, 53)
rim:SetPoint("TOPLEFT")
b:Hide()

function ns.Button()                         -- as chosen; grey while the map is hidden
  if not ns.db then return end
  local a, r = math.rad(ns.db.button.at), Minimap:GetWidth() / 2 + 5
  b:ClearAllPoints()
  b:SetPoint("CENTER", Minimap, "CENTER", r * math.cos(a), r * math.sin(a))
  icon:SetDesaturated(not ns.db.shown)
  b:SetShown(ns.db.button.shown)
end

local function Follow()                      -- while it is dragged
  local x, y = GetCursorPosition()
  local mx, my = Minimap:GetCenter()
  local s = Minimap:GetEffectiveScale()
  if not (mx and x) then return end
  ns.db.button.at = math.deg(math.atan2(y / s - my, x / s - mx))
  ns.Button()
end
b:SetScript("OnDragStart", function() GameTooltip:Hide() b:SetScript("OnUpdate", Follow) end)
b:SetScript("OnDragStop", function() b:SetScript("OnUpdate", nil) end)
b:SetScript("OnHide", function() b:SetScript("OnUpdate", nil) end)
b:SetScript("OnClick", function(_, which)
  if which == "RightButton" then ForeverOverlayMap_Options() else ForeverOverlayMap_Toggle() end
end)
b:SetScript("OnEnter", function()
  GameTooltip:SetOwner(b, "ANCHOR_LEFT")
  GameTooltip:SetText("Forever Overlay Map")
  GameTooltip:AddLine("Click: show or hide the map", 1, 1, 1)
  GameTooltip:AddLine("Right click: settings", 1, 1, 1)
  GameTooltip:AddLine("Drag: move this icon", 1, 1, 1)
  local key = GetBindingKey("FOREVEROVERLAYMAP_TOGGLE")
  if key then GameTooltip:AddLine("Key: " .. key, 1, .82, 0) end
  GameTooltip:Show()
end)
b:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- Options > AddOns: a page with one button, that opens the choices.
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
  local page = CreateFrame("Frame")
  page:Hide()
  local title = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Forever Overlay Map")
  local open = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
  open:SetSize(200, 26)
  open:SetPoint("TOPLEFT", 16, -50)
  open:SetText("Open settings")
  open:SetScript("OnClick", function()
    if SettingsPanel and not InCombatLockdown() then HideUIPanel(SettingsPanel) end -- it would lie over them; not allowed in a fight
    if not (ForeverOverlayMapWindow and ForeverOverlayMapWindow:IsShown()) then ForeverOverlayMap_Options() end
  end)
  Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(page, "Forever Overlay Map"))
end
