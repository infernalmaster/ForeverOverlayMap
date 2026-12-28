-- The window of choices: /fom. Everything is seen on the map at once.
local _, ns = ...

BINDING_NAME_FOREVEROVERLAYMAP_TOGGLE = "Show or hide the map"
BINDING_NAME_FOREVEROVERLAYMAP_ZOOMIN = "Zoom in"
BINDING_NAME_FOREVEROVERLAYMAP_ZOOMOUT = "Zoom out"
BINDING_NAME_FOREVEROVERLAYMAP_STYLE = "Next style"
BINDING_NAME_FOREVEROVERLAYMAP_TURN = "Turn the map with the character, or north up"

local W, PAD = 430, 14                       -- of a column; there are two
local win, tab                               -- the window; "out" or "inn": whose choices it shows
local parts = {}                             -- functions that show what is chosen
local filling                                -- while they run, a slider's own word is not the player's

local function Text(parent, words, font)
  local t = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
  t:SetText(words)
  return t
end
local function Button(parent, words, w, click)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetText(words)
  b:SetScript("OnClick", click)
  return b
end
local function Check(parent, words, get, set)
  local c = CreateFrame("CheckButton", nil, parent)
  c:SetSize(24, 24)
  c:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
  c:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
  c:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
  c:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  if words then Text(c, words):SetPoint("LEFT", c, "RIGHT", 2, 0) end
  parts[#parts + 1] = function() c:SetChecked(get()) end
  return c
end
local function Slider(parent, words, from, to, get, set, say)
  local s = CreateFrame("Slider", nil, parent)
  s:SetOrientation("HORIZONTAL")
  s:SetSize(200, 16)
  local bar = s:CreateTexture(nil, "BACKGROUND")
  bar:SetPoint("LEFT") bar:SetPoint("RIGHT") bar:SetHeight(4)
  bar:SetColorTexture(.45, .42, .36, .9)
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  s:SetMinMaxValues(from, to)
  s:SetValueStep((to - from) / 100)
  s:SetObeyStepOnDrag(true)
  Text(s, words):SetPoint("RIGHT", s, "LEFT", -12, 0)
  local value = Text(s, "", "GameFontNormal")
  value:SetPoint("LEFT", s, "RIGHT", 10, 0)
  s:SetScript("OnValueChanged", function(_, v)
    value:SetText(say(v))
    if not filling then set(v) end
  end)
  parts[#parts + 1] = function() s:SetValue(get()) value:SetText(say(get())) end
  return s
end
local function Swatch(parent, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(20, 20)
  local rim = b:CreateTexture(nil, "BACKGROUND")
  rim:SetAllPoints()
  rim:SetColorTexture(.75, .7, .6, 1)
  local c = b:CreateTexture(nil, "ARTWORK")
  c:SetPoint("TOPLEFT", 2, -2) c:SetPoint("BOTTOMRIGHT", -2, 2)
  local function Show() local v = get() c:SetColorTexture(v[1], v[2], v[3], 1) end
  b:SetScript("OnClick", function()
    local r, g, bl = unpack(get())
    local put = set                          -- of this tab, also if another is opened meanwhile
    ColorPickerFrame:SetupColorPickerAndShow({
      r = r, g = g, b = bl, hasOpacity = false,
      swatchFunc = function() put({ ColorPickerFrame:GetColorRGB() }) Show() end,
      cancelFunc = function() put({ r, g, bl }) Show() end,
    })
  end)
  parts[#parts + 1] = Show
  return b
end

local function Fill()
  ns.Button()
  if not (win and win:IsShown()) then return end
  filling = true
  for _, show in ipairs(parts) do show() end
  filling = false
end
ns.Changed = Fill

local function Percent(v) return ("%d%%"):format(v * 100 + .5) end
local function Mine() ns.db.style = nil end  -- no ready look any more

-- The key that shows and hides the map: click, then press it. Right click: none.
local TOGGLE = "FOREVEROVERLAYMAP_TOGGLE"
local function KeyButton(parent)
  local b, waits, asked
  local function Show() waits, asked = false, nil b:EnableKeyboard(false) b:SetText(GetBindingKey(TOGGLE) or "none: click to choose") end
  local function Bind(key)
    if InCombatLockdown() then print("|cffffd100Overlay map:|r keys cannot be changed in a fight.") return Show() end
    for _, old in ipairs({ GetBindingKey(TOGGLE) }) do SetBinding(old) end
    if key then SetBinding(key, TOGGLE) end
    SaveBindings(GetCurrentBindingSet())
    Show()
  end
  b = Button(parent, "", 196, function(_, which)
    if which == "RightButton" then return Bind() end
    if waits then return Show() end
    waits = true
    b:EnableKeyboard(true)
    b:SetText("press a key...")
  end)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnKeyDown", function(_, key)
    if not waits or key:find("SHIFT") or key:find("CTRL") or key:find("ALT") or key == "UNKNOWN" then return end
    if key == "ESCAPE" then return Show() end
    key = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
    local other = GetBindingAction(key)
    if other and other ~= "" and other ~= TOGGLE and asked ~= key then -- not taken from the game unasked
      asked = key
      b:SetText(key .. " is in use: again?")
      print(("|cffffd100Overlay map:|r %s is now \"%s\". Press it again to take it, Escape to leave it."):format(key, _G["BINDING_NAME_" .. other] or other))
      return
    end
    Bind(key)
  end)
  b:SetScript("OnHide", Show)
  parts[#parts + 1] = function() if not waits then Show() end end
  return b
end

local function Build()
  win = CreateFrame("Frame", "ForeverOverlayMapWindow", UIParent)
  win:SetSize(2 * W, 610)
  win:SetPoint("LEFT", 60, 0)
  win:SetFrameStrata("DIALOG")
  win:SetClampedToScreen(true)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ForeverOverlayMapWindow") -- Escape closes it
  local rim = win:CreateTexture(nil, "BACKGROUND", nil, -2)
  rim:SetAllPoints()
  rim:SetColorTexture(.55, .47, .32, 1)
  local back = win:CreateTexture(nil, "BACKGROUND", nil, -1)
  back:SetPoint("TOPLEFT", 1, -1) back:SetPoint("BOTTOMRIGHT", -1, 1)
  back:SetColorTexture(.07, .06, .05, .94)
  Text(win, "Forever Overlay Map", "GameFontNormalLarge"):SetPoint("TOPLEFT", PAD, -PAD)
  local x = Button(win, "X", 24, function() win:Hide() end)
  x:SetPoint("TOPRIGHT", -8, -8)

  local y = -44
  Check(win, "Show the map", function() return ns.db.shown end, function(v) ns.db.shown = v ns.Button() end):SetPoint("TOPLEFT", PAD, y)
  Check(win, "Icon at the minimap", function() return ns.db.button.shown end, function(v) ns.db.button.shown = v ns.Button() end):SetPoint("TOPLEFT", PAD + 204, y)
  y = y - 28
  Text(win, "Key to show or hide it"):SetPoint("TOPLEFT", PAD + 4, y - 5)
  KeyButton(win):SetPoint("TOPLEFT", PAD + 204, y)
  y = y - 34
  Text(win, "Ready styles", "GameFontNormal"):SetPoint("TOPLEFT", PAD, y)
  y = y - 18
  for i, s in ipairs(ns.styles) do
    local b = Button(win, s.name, 196, function() ns.UseStyle(i) ns.Refresh() Fill() end)
    b:SetPoint("TOPLEFT", PAD + (i - 1) % 2 * 204, y - math.floor((i - 1) / 2) * 25)
    parts[#parts + 1] = function() b:SetEnabled(ns.db.style ~= i) end
  end
  y = y - 25 * math.ceil(#ns.styles / 2)
  Button(win, "Author's choice (reset all settings)", 400, function() ns.Reset() ns.Refresh() Fill() end):SetPoint("TOPLEFT", PAD, y)
  y = y - 25 - 14

  local note = Text(win, "", "GameFontNormal")
  note:SetPoint("TOPLEFT", PAD, y)
  local both = {}
  for i, t in ipairs({ { "out", "Outdoors" }, { "inn", "Under a roof" } }) do
    local b = Button(win, t[2], 110, function() tab = t[1] Fill() end)
    b:SetPoint("TOPLEFT", 170 + (i - 1) * 114, y + 5)
    both[i] = b
    parts[#parts + 1] = function() b:SetEnabled(tab ~= t[1]) end
  end
  note:SetText("Settings for:")
  y = y - 34

  local function P() return ns.db[tab] end
  local function Row(slider) slider:SetPoint("TOPLEFT", 130, y) y = y - 27 end
  Row(Slider(win, "Lines", 0, 1, function() return P().line end, function(v)
    local was = P().line
    P().line = v
    Mine()
    if (was > 0) ~= (v > 0) then ns.Refresh() else ns.Retint() end
  end, Percent))
  Row(Slider(win, "Fill", 0, .6, function() return P().fill end, function(v)
    local was = P().fill
    P().fill = v
    Mine()
    if (was > 0) ~= (v > 0) then ns.Refresh() else ns.Retint() end
  end, Percent))
  Row(Slider(win, "Darken game", 0, .6, function() return P().dim end, function(v) P().dim = v Mine() ns.Refresh() end, Percent))
  local lo, hi = math.log(ns.zoomRange[1]), math.log(ns.zoomRange[2])
  local zoom = Slider(win, "Zoom", lo, hi, function() return math.log(P().zoom) end, function(v) ns.SetZoom(tab, math.exp(v)) end,
    function(v) return ("x%.2g"):format(math.exp(v)) end)
  Row(zoom)
  local function Step(way) return function() ns.SetZoom(tab, P().zoom * 1.25 ^ way) Fill() end end
  Button(win, "-", 24, Step(-1)):SetPoint("LEFT", zoom, "RIGHT", 46, 0)
  Button(win, "+", 24, Step(1)):SetPoint("LEFT", zoom, "RIGHT", 72, 0)
  Row(Slider(win, "Map size", .3, 1, function() return ns.db.size end, function(v) ns.db.size = v ns.Refresh() end, Percent))

  y = y - 10
  Text(win, "Layers", "GameFontNormal"):SetPoint("TOPLEFT", PAD, y)
  Text(win, "Line", "GameFontNormal"):SetPoint("TOPLEFT", 190, y)
  Text(win, "Fill", "GameFontNormal"):SetPoint("TOPLEFT", 300, y)
  y = y - 18
  -- the rows of both places, one lot shown at a time
  for _, place in ipairs({ "out", "inn" }) do
    local box = CreateFrame("Frame", nil, win)
    box:SetPoint("TOPLEFT", 0, y)
    box:SetSize(W, #ns.layers[place] * 27)
    parts[#parts + 1] = function() box:SetShown(tab == place) end
    for i, l in ipairs(ns.layers[place]) do
      local row = -(i - 1) * 27
      local function Own() return ns.db[place].layers[l.key] end
      Text(box, l.name):SetPoint("TOPLEFT", PAD, row - 5)
      local function Pair(at, on, color)
        Check(box, nil, function() return Own()[on] end, function(v) Own()[on] = v Mine() ns.Refresh() Fill() end):SetPoint("TOPLEFT", at, row)
        Swatch(box, function() return Own()[color] end, function(c) Own()[color] = c Mine() ns.Retint() end):SetPoint("TOPLEFT", at + 30, row - 2)
      end
      Pair(186, "line", "lineColor")
      if l.f then Pair(296, "fill", "fillColor") end
    end
  end
  local low = y - math.max(#ns.layers.out, #ns.layers.inn) * 27

  -- the right column: names, icons, the arrow; what there are icons of; how the map lies
  local left = W + PAD
  y = -44
  Text(win, "Opacity", "GameFontNormal"):SetPoint("TOPLEFT", W + 160, y)
  y = y - 20
  for _, m in ipairs({ { "Place names", "names", "name" }, { "Icons", "icons", "icon" }, { "Waypoint, quest", nil, "goal" }, { "Arrow", nil, "arrow" } }) do
    local on, alpha, color = m[2], m[3] .. "Alpha", m[3] .. "Color"
    if on then
      Check(win, m[1], function() return ns.db[on] end, function(v) ns.db[on] = v ns.Refresh() end):SetPoint("TOPLEFT", left, y)
    else Text(win, m[1]):SetPoint("TOPLEFT", left + 26, y - 6) end
    local s = Slider(win, "", 0, 1, function() return ns.db[alpha] end, function(v) ns.db[alpha] = v ns.Remark() end, Percent)
    s:SetPoint("TOPLEFT", W + 160, y - 4)
    local c = m[3] ~= "goal" and Swatch(win, function() return ns.db[color] end, function(v) ns.db[color] = v ns.Remark() end)
    if c then c:SetPoint("TOPLEFT", W + 130, y - 2) end
    if on == "icons" then parts[#parts + 1] = function() c:SetShown(ns.db.iconSet == "line") end end
    y = y - 27
  end

  y = y - 10
  Text(win, "Icons", "GameFontNormal"):SetPoint("TOPLEFT", left, y)
  for i, t in ipairs({ { "game", "Coloured" }, { "line", "Outlines" } }) do
    local b = Button(win, t[2], 110, function() ns.db.iconSet = t[1] ns.Refresh() Fill() end)
    b:SetPoint("TOPLEFT", W + 170 + (i - 1) * 114, y + 5)
    parts[#parts + 1] = function() b:SetEnabled(ns.db.iconSet ~= t[1]) end
  end
  y = y - 24
  local has, n = {}, 0
  for _, s in pairs(ns.spaces) do for k in pairs(s.icons) do has[k] = true end end
  for _, k in ipairs(ns.kinds) do
    if has[k.key] or k.goal then
      local c = Check(win, nil, function() return ns.db.kinds[k.key] end, function(v) ns.db.kinds[k.key] = v ns.Refresh() end)
      c:SetPoint("TOPLEFT", left + n % 2 * 200, y - math.floor(n / 2) * 25)
      local pic = win:CreateTexture(nil, "ARTWORK")
      pic:SetPoint("CENTER", c, "RIGHT", 12, 0)
      parts[#parts + 1] = function() ns.Picture(pic, k.key, 20) end
      Text(win, k.name):SetPoint("LEFT", c, "RIGHT", 28, 0)
      n = n + 1
    end
  end
  y = y - math.ceil(n / 2) * 25
  Check(win, "Outside cities only flight masters and innkeepers", function() return ns.db.few end, function(v) ns.db.few = v ns.Refresh() end):SetPoint("TOPLEFT", left, y)
  y = y - 25
  Check(win, "All trainers, not only of your class and professions", function() return ns.db.allTrainers end, function(v) ns.db.allTrainers = v ns.Refresh() end):SetPoint("TOPLEFT", left, y)
  y = y - 25 - 12

  Text(win, "How the map lies", "GameFontNormal"):SetPoint("TOPLEFT", left, y)
  for i, t in ipairs({ { "flat", "Flat" }, { "fixed", "Fixed tilt" }, { "camera", "By camera" } }) do
    local b = Button(win, t[2], 90, function() ns.Lie(t[1]) end)
    b:SetPoint("TOPLEFT", W + 130 + (i - 1) * 94, y + 5)
    parts[#parts + 1] = function() b:SetEnabled(ns.db.lie ~= t[1]) end
  end
  y = y - 24
  -- the rows that have a say in the way chosen
  local own = CreateFrame("Frame", nil, win)
  own:SetPoint("TOPLEFT", 0, y)
  own:SetSize(2 * W, 3 * 27)
  Check(own, "Turn with the character", function() return ns.db.turn end, function(v) ns.db.turn = v ns.Refresh() end):SetPoint("TOPLEFT", left, 0)
  Slider(own, "Up or down", -.4, .4, function() return ns.db.shift end, function(v) ns.db.shift = v ns.Refresh() end, function(v) return ("%+.0f%%"):format(v * 100) end):SetPoint("TOPLEFT", W + 130, -30)
  local tilt = Slider(own, "Tilt", 10, 75, function() return ns.db.tilt end, function(v) ns.db.tilt = v ns.Refresh() end, function(v) return ("%.0f\194\176"):format(v) end)
  tilt:SetPoint("TOPLEFT", W + 130, -57)
  local byCamera = Text(win, "The map lies on the ground as the camera sees it. To know the camera, the addon uses the game's waypoint for a moment and gives yours back.", "GameFontHighlightSmall")
  byCamera:SetPoint("TOPLEFT", left, y - 4)
  byCamera:SetWidth(W - 2 * PAD)
  byCamera:SetJustifyH("LEFT")
  local ahead = Slider(win, "Up or down", -.3, .3, function() return ns.db.height end, function(v) ns.db.height = v ns.Refresh() end, function(v) return ("%+.0f%%"):format(v * 100) end)
  ahead:SetPoint("TOPLEFT", W + 130, y - 57)
  local often = Slider(win, "Updates a second", 15, 120, function() return ns.db.often end, function(v) ns.db.often = v end, function(v) return ("%.0f"):format(v) end)
  often:SetPoint("TOPLEFT", W + 130, y - 84)
  local fine = Check(win, "Finer tiles: sharper lines, more CPU", function() return ns.db.fine end, function(v) ns.db.fine = v ns.Refresh() end)
  fine:SetPoint("TOPLEFT", left, y - 108)
  local dear = Text(win, "High CPU usage: a tilted map. Flat uses almost none.", "GameFontHighlightSmall")
  dear:SetPoint("TOPLEFT", left, y - 138)
  dear:SetTextColor(1, .5, .25)
  parts[#parts + 1] = function()
    fine:SetShown(ns.db.lie ~= "flat")
    dear:SetShown(ns.db.lie ~= "flat")
    often:SetShown(ns.db.lie ~= "flat")
    ahead:SetShown(ns.db.lie == "camera")
    own:SetShown(ns.db.lie ~= "camera")
    byCamera:SetShown(ns.db.lie == "camera")
    tilt:SetShown(ns.db.lie == "fixed")
  end
  y = math.min(low, y - 138 - 20) - 6

  local help = Text(win, "/fom opens this. Also: /fom show, /fom hide, /fom +, /fom -, /fom style, /fom turn, /fom flat, /fom fixed, /fom camera. Keys for them: Options > Keybindings > Forever Overlay Map.", "GameFontHighlightSmall")
  help:SetPoint("TOPLEFT", PAD, y)
  help:SetWidth(2 * W - 2 * PAD)
  help:SetJustifyH("LEFT")
  win:SetHeight(-y + 30)
  win:SetScript("OnShow", Fill)
end

function ns.PlaceChanged()                   -- the character went in or out: the window follows
  tab = ns.Place()
  Fill()
end

function ForeverOverlayMap_Options()
  if not ns.db then return end
  if win and win:IsShown() then return win:Hide() end
  tab = ns.Place()
  if win then win:Show() else Build() Fill() end
  if ns.nowhere then print("|cffffd100Overlay map:|r there is no map of this place.") end
end

SLASH_FOREVEROVERLAYMAP1 = "/fom"
SlashCmdList.FOREVEROVERLAYMAP = function(typed)
  typed = strtrim(typed or ""):lower()
  if typed == "show" or typed == "hide" then
    if ns.db.shown ~= (typed == "show") then ForeverOverlayMap_Toggle() end
  elseif typed == "+" then ForeverOverlayMap_Zoom(1)
  elseif typed == "-" then ForeverOverlayMap_Zoom(-1)
  elseif typed == "turn" then ForeverOverlayMap_Turn()
  elseif typed == "flat" or typed == "fixed" or typed == "camera" then ns.Lie(typed)
  elseif typed == "cpu" then ns.Watch()
  elseif typed == "style" then ForeverOverlayMap_NextStyle()
  else ForeverOverlayMap_Options() end
end
