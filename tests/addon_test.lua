-- The addon run without the game: a stand-in for the game's functions, strict about unknown methods.
-- luajit addon_test.lua <addon folder> <out folder>; writes what is on the screen for addon_test.py to draw.
local dir, out = arg[1], arg[2]
local SW, SH = tonumber(os.getenv "SW") or 2704, tonumber(os.getenv "SH") or 1756
local US = .64                                -- UI scale
local UW, UH = SW * 768 / SH / US, 768 / US
local all = {}
local M = {}
local function Obj(kind, parent)
  local o = { kind = kind, parent = parent, shown = true, alpha = 1, points = {}, scripts = {}, layer = "ARTWORK", sub = 0, id = #all + 1, masks = {} }
  all[#all + 1] = o
  return setmetatable(o, { __index = function(_, k) local f = M[k] if not f and k:match("^[A-Z]") then error("no such method: " .. k, 2) end return f end })
end
for _, k in ipairs { "SetFrameStrata", "SetClampedToScreen", "SetMovable", "RegisterForDrag", "SetOrientation", "SetValueStep", "SetObeyStepOnDrag",
  "SetNormalTexture", "SetPushedTexture", "SetHighlightTexture", "SetCheckedTexture", "SetThumbTexture", "SetSnapToPixelGrid", "SetTexelSnappingBias",
  "StartMoving", "StopMovingOrSizing", "SetJustifyH", "EnableMouse", "RegisterForClicks", "EnableKeyboard", "SetDesaturated" } do M[k] = function() end end
function M:SetFrameLevel(n) self.flevel = n end
function M:SetPoint(p, a, b, c, d)
  local rel, rp, x, y = self.parent, p, 0, 0
  if type(a) == "table" then rel, rp, x, y = a, b or p, c or 0, d or 0 elseif a then x, y = a, b or 0 end
  assert(x == x and y == y, "nan") local q = self.points[p] if q then q[1], q[2], q[3], q[4] = rel, rp, x, y else self.points[p] = { rel, rp, x, y } end -- no garbage: see GARBAGE
end
function M:SetAllPoints(o) self.points = {} self:SetPoint("TOPLEFT", o or self.parent, "TOPLEFT") self:SetPoint("BOTTOMRIGHT", o or self.parent, "BOTTOMRIGHT") end
function M:ClearAllPoints() self.points = {} end
function M:SetSize(w, h) self.w, self.h = w, h end
function M:SetWidth(w) self.w = w end function M:SetHeight(h) self.h = h end
local FX = { LEFT = 0, RIGHT = 1 } local FY = { TOP = 1, BOTTOM = 0 }
local function F(p) local x, y = .5, .5
  if p:find "LEFT" then x = 0 elseif p:find "RIGHT" then x = 1 end if p:find "TOP" then y = 1 elseif p:find "BOTTOM" then y = 0 end return x, y end
local function Rect(o)
  if o.root then return 0, 0, UW, UH end
  local xs, ys, n = {}, {}, 0
  for p, a in pairs(o.points) do n = n + 1
    local l, b, w, h = Rect(a[1]) local rx, ry = F(a[2]) local fx, fy = F(p)
    xs[fx] = l + rx * w + a[3] ys[fy] = b + ry * h + a[4] end
  assert(n > 0, o.kind .. " has no place: " .. tostring(o.text or o.tex))
  local w, h = o.w or (o.text and #o.text * o:Fs() * .5) or 0, o.h or (o.text and o:Fs()) or 0
  if xs[0] and xs[1] then w = xs[1] - xs[0] end if ys[0] and ys[1] then h = ys[1] - ys[0] end
  local l = xs[0] or xs[1] and xs[1] - w or xs[.5] - w / 2 local b = ys[0] or ys[1] and ys[1] - h or ys[.5] - h / 2
  return l, b, w, h
end
function M:Fs() return self.font or 12 end
function M:GetWidth() local _, _, w = Rect(self) return w end
function M:GetHeight() local _, _, _, h = Rect(self) return h end
function M:Show() if not self.shown then self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
function M:Hide() self.shown = false end
function M:SetShown(v) assert(type(v) == "boolean") if v then self:Show() else self:Hide() end end
function M:IsShown() return self.shown end
function M:SetAlpha(a) assert(a >= 0 and a <= 1, a) self.alpha = a end
function M:SetTexture(t) self.color = nil if type(t) == "number" then t = "game\\ForeverOverlayMap\\file\\" .. t end self.tex = t if t:find "^game" then return end
  local f = t:gsub("^Interface\\AddOns\\ForeverOverlayMap", dir):gsub("\\", "/")
  if f:sub(1, #dir) == dir then local h = io.open(f .. ".blp") or io.open(f .. ".tga") or f:find "png$" and io.open(f) assert(h, "no file " .. f) h:close() end end
function M:SetColorTexture(r, g, b, a) self.tex, self.color = nil, { r, g, b, a or 1 } end
-- as in the game, the alpha of the colour and the region's own are one number: whoever sets it last has the say
function M:SetVertexColor(r, g, b, a) a = a or 1 assert(r and g and b and a >= 0 and a <= 1) self.tint, self.alpha = { r, g, b, 1 }, a end
-- the game's own pictures: that of an atlas is a file of its own here. NOATLAS=1: the game has none
C_Texture = { GetAtlasInfo = function(n) assert(type(n) == "string") if os.getenv "NOATLAS" then return end return { file = "game\\ForeverOverlayMap\\atlas\\" .. n, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 } end }
local function KindOf(tex) if not tex then return end local own = tex:match "Art\\line\\(%a+)$" if own then return own end local n = tex:match "^game\\ForeverOverlayMap\\%a+\\(.+)$"
  if n then for k, g in pairs(NS.game) do if tostring(g[1]) == n then return k end end error("unknown picture " .. n) end end
function M:SetTexCoord(a, b, c, d) self.tc = { a, b, c, d } end
function M:SetVertexOffset(i, x, y) assert(i >= 1 and i <= 4 and x == x and y == y) local v = self.vo if not v then v = { { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 } } self.vo = v end v = v[i] v[1], v[2] = x, y end
C_Timer = { After = function(_, f) f() end }
function M:SetDrawLayer(l, s) assert(s >= -8 and s <= 7) self.layer, self.sub = l, s end
function M:SetRotation(r) self.rot = r end
function M:AddMaskTexture(m) self.masks[1] = m end
function M:CreateTexture(_, l, _, s) local o = Obj("tex", self) o.layer, o.sub = l or "ARTWORK", s or 0 return o end
function M:CreateMaskTexture() return Obj("mask", self) end
function M:CreateFontString(_, l, f) local o = Obj("text", self) o.layer = l o.font = f == "GameFontNormalLarge" and 16 or f == "GameFontHighlightSmall" and 10 or 12 o.tint = f and f:find "Normal" and { 1, .82, 0, 1 } or { 1, 1, 1, 1 } o.hasfont = f return o end
function M:SetFont(_, s) self.font, self.hasfont = s, true end
function M:SetText(t) if self.kind == "text" then assert(self.hasfont, "font not set") end self.text = t end
function M:SetTextColor(r, g, b, a) self.tint, self.alpha = { r, g, b, 1 }, a or 1 end
function M:GetStringWidth() return #self.text * self:Fs() * .5 end
function M:SetScript(n, f) self.scripts[n] = f end
function M:RegisterEvent() end
function M:SetEnabled(v) assert(type(v) == "boolean") self.enabled = v end
function M:GetChecked() return self.checked end function M:SetChecked(v) assert(type(v) == "boolean") self.checked = v end
function M:SetMinMaxValues(a, b) self.lo, self.hi = a, b end
function M:SetValue(v) v = math.max(self.lo, math.min(self.hi, v)) if v ~= self.value then self.value = v if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end end end
function M:GetEffectiveScale() return US end
UIParent = Obj("frame") UIParent.root = true
function CreateFrame(k, n, p, t) local o = Obj("frame", p) o.ftype, o.template = k, t if n then _G[n] = o end return o end
UISpecialFrames, SlashCmdList, STANDARD_TEXT_FONT = {}, {}, "font" tinsert = table.insert
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function GetPhysicalScreenSize() return SW, SH end
function UnitFactionGroup() return "Alliance" end
local me = {} local facing = .6
function UnitPosition() if me.inst then return end return me[1], me[2], 0, me[3] end
function GetInstanceInfo() return "x", "party", 0, "", 5, 0, false, me.inst or me[3] or 0 end
Clock = 1000 function GetTime() return Clock end function debugprofilestop() return os.clock() * 1000 end function GetFramesRegisteredForEvent() return Listener end
Speed = 0 function GetUnitSpeed() return Speed end function IsFalling() return false end
function GetPlayerFacing() return facing end
C_Map = { GetBestMapForUnit = function() return me.map end }
ColorPickerFrame = { SetupColorPickerAndShow = function(self, i) self.i = i end, GetColorRGB = function() return .1, .9, .2 end }
-- a true camera, and the waypoint marker as the game would draw it after a frame, read in the next one
Eyes = { yaw = 1, pitch = .5, zoom = 15 } local wp, follow, navx, navy, navok = nil, nil, 0, 0, false Mouse = false FovWide = "90"
Enum = { SuperTrackingType = { Quest = 0, UserWaypoint = 1, Corpse = 2, Scenario = 3, Content = 4, PartyMember = 5, MapPin = 6, Vignette = 7 }, SuperTrackingMapPinType = { AreaPOI = 0, TaxiNode = 2 } }
function CreateVector2D(x, y) return { x = x, y = y } end
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m, x, y } end }
local BOX = { -9000, 3000, 7000 } -- north, west of the corner; size
C_Map.GetWorldPosFromMapPos = function(_, v) return 0, { x = BOX[1] + BOX[3] - v.y * BOX[3], y = BOX[2] - v.x * BOX[3] } end
C_Map.CanSetUserWaypointOnMap = function() return true end C_Map.GetMapInfo = function() end
Marked = 0 C_Map.SetUserWaypoint = function(p) wp = p Marked = Marked + 1 end C_Map.GetUserWaypoint = function() if wp then wp.uiMapID, wp.position = wp[1], { x = wp[2], y = wp[3] } end return wp end C_Map.ClearUserWaypoint = function() wp = nil end
C_SuperTrack = { GetHighestPrioritySuperTrackingType = function() return follow and follow[1] end, GetSuperTrackedQuestID = function() return follow[2] end,
  SetSuperTrackedUserWaypoint = function(v) if v then follow = { 1 } elseif follow and follow[1] == 1 then follow = nil end end, SetSuperTrackedQuestID = function(q) follow = { 0, q } end,
  SetSuperTrackedMapPin = function(t, id) follow = { 6, t, id } end, GetSuperTrackedMapPin = function() if follow and follow[1] == 6 then return follow[2], follow[3] end end,
  ClearSuperTrackedMapPin = function() if follow and follow[1] == 6 then follow = nil end end }
C_Navigation = { GetFrame = function() return follow and { GetCenter = function() return navx, navy end, GetEffectiveScale = function() return 1 end } end,
  HasValidScreenPosition = function() return follow ~= nil end, WasClampedToScreen = function() return not navok end }
C_Minimap = { GetViewRadius = function() return Radius end } Radius = 230 Minimap = Obj('frame') Minimap:SetSize(200, 200) Minimap:SetPoint('TOPRIGHT', UIParent, 'TOPRIGHT', -20, -20) function M:GetCenter() local l, b, w, h = Rect(self) return l + w / 2, b + h / 2 end
GameTooltip = setmetatable({}, { __index = function() return function() end end }) function GetCursorPosition() local x, y = Minimap:GetCenter() return x * US, (y + 90) * US end
Settings = { RegisterCanvasLayoutCategory = function(f, n) f:SetSize(600, 500) f:SetPoint('CENTER', UIParent) return { f, n } end, RegisterAddOnCategory = function(c) Page = c end } SettingsPanel = {} function HideUIPanel(p) assert(p == SettingsPanel and not Fight) Closed = true end
Keys = { M = 'TOGGLEWORLDMAP' } function GetBindingKey(c) for k, v in pairs(Keys) do if v == c then return k end end end function GetBindingAction(k) return Keys[k] or '' end function SetBinding(k, c) Keys[k] = c end
function SaveBindings() end function GetCurrentBindingSet() return 1 end function InCombatLockdown() return Fight end function IsAltKeyDown() return false end IsControlKeyDown = IsAltKeyDown function IsShiftKeyDown() return Shift end
function GetCameraZoom() return Eyes.zoom end function GetCVar() return FovWide end function IsMouseButtonDown() return Mouse end
function M:UnregisterEvent() end
SuperTrackedFrame = Obj("frame", UIParent) SuperTrackedFrame.UpdateAlpha = function(s) s:SetAlpha(1) end
function hooksecurefunc(o, k, f) local was = o[k] o[k] = function(...) was(...) f(...) end end
local function Draw() SuperTrackedFrame:UpdateAlpha() navok = false if not (follow and wp and me[1]) then return end
  local n, w = BOX[1] + BOX[3] - wp[3] * BOX[3] - me[1], BOX[2] - wp[2] * BOX[3] - me[2]
  local h, p, D = Eyes.yaw, Eyes.pitch, .8782 * Eyes.zoom + 1.889
  local on, side = n * math.cos(h) + w * math.sin(h), n * math.sin(h) - w * math.cos(h)
  local along, down = on + D * math.cos(p), 2.556 + D * math.sin(p)
  local deep, up, f = along * math.cos(p) + down * math.sin(p), along * math.sin(p) - down * math.cos(p), UH / 2 / math.tan(math.rad(52.98 / 2))
  if deep < .2 then return end local x, y = UW / 2 + f * side / deep, UH / 2 + f * up / deep
  navok = x > 0 and x < UW and y > 0 and y < UH navx, navy = x * US, y * US end
Listener = Obj("frame", UIParent) Listener.on = true function Listener.UnregisterEvent() Listener.on = false end function Listener.RegisterEvent() Listener.on = true end
local Flight = {}
local function DrawPin() -- a flight master far away, from where the character stands in a dungeon; read two frames later
  SuperTrackedFrame:UpdateAlpha() navok = false local q = follow and follow[1] == 6 and Flight[follow[3]] if not q then return end
  local h, p, D = Eyes.yaw, Eyes.pitch, .8782 * Eyes.zoom + 1.889
  local n, w, z = q[2] - me[1] + D * math.cos(p) * math.cos(h), q[3] - me[2] + D * math.cos(p) * math.sin(h), q[4] - (me.z + 2.556 + D * math.sin(p))
  local along, side = n * math.cos(h) + w * math.sin(h), n * math.sin(h) - w * math.cos(h)
  local deep, up, f = along * math.cos(p) - z * math.sin(p), along * math.sin(p) + z * math.cos(p), UH / 2 / math.tan(math.rad(52.98 / 2))
  if deep < 1 then return end local x, y = UW / 2 + f * side / deep + (math.random() - .5) * .6, UH / 2 + f * up / deep + (math.random() - .5) * .6
  navok = x > 0 and x < UW and y > 0 and y < UH navx, navy = x * US, y * US end
Class, Skills = "MAGE", { nil, 12, nil, nil, 14 } function UnitClass() return "x", Class end function GetProfessions() return Skills[1], Skills[2], Skills[3], Skills[4], Skills[5] end
function GetProfessionInfo(i) if i == 12 then return "Alchimie", 1, 1, 75, 1, 1, 171 end assert(i == 14) return "Cooking", 1, 1, 75, 1, 1, 185 end -- in another language too
Quests = {} C_QuestLog = { GetQuestsOnMap = function() local r = {} for id, q in pairs(Quests) do if q[1] then r[#r + 1] = { questID = id, x = q[1], y = q[2] } end end return r end,
  IsComplete = function(id) return Quests[id] and Quests[id].done or false end, ReadyForTurnIn = function() return nil end, GetNextWaypoint = function(id) local q = Quests[id] if q and q.way then return 1426, q.way[1], q.way[2] end end }
local ns = {} NS = ns
for f in io.open(dir .. "/ForeverOverlayMap.toc"):read "*a":gmatch "[^\r\n]+" do if f:match "%.lua$" then assert(loadfile(dir .. "/" .. f))("ForeverOverlayMap", ns) end end
local driver for _, o in ipairs(all) do if o.scripts.OnUpdate then driver = o end end
local function Tick(n) for _ = 1, n or 1 do driver.scripts.OnUpdate(driver, .6) end end
Tick() driver.scripts.OnEvent(driver, "ADDON_LOADED", "Other") driver.scripts.OnEvent(driver, "ADDON_LOADED", "ForeverOverlayMap")
local MID = 32 * 1600 / 3
local Sp = setmetatable({ dm = { u = 15265, v = 20944 } }, { __index = ns.spaces }) -- places are told from the corner of Dun Morogh
local function Stand(key, x, y) local s = Sp[key] me[1], me[2], me[3], me.map = MID - s.v - y, MID - s.u - x, 0, key == "if" and 1455 or 1426 Tick(2) end
local function Vis(o) while o do if not o.shown then return false end o = o.parent end return true end
local function Alpha(o) local a = 1 while o do a = a * o.alpha o = o.parent end return a end
local function Count() local n = 0 for _, o in ipairs(all) do if o.kind == "tex" and o.tex and o.tex:find "Tiles\\" or o.tex and o.tex:find "full" then if Vis(o) then n = n + 1 end end end return n end
local LAY = { BACKGROUND = 0, BORDER = 1, ARTWORK = 2, OVERLAY = 3 }
function Corners(o, l, b, w, h, px) -- on the screen: upper left, lower left, upper right, lower right
  local v, r = o.vo, {} for i, c in ipairs { { l, b + h }, { l, b }, { l + w, b + h }, { l + w, b } } do r[#r + 1] = (c[1] + v[i][1]) * px r[#r + 1] = SH - (c[2] + v[i][2]) * px end return table.concat(r, ",") end
local function Dump(name)
  local h = io.open(out .. "/" .. name .. ".txt", "w") local px = SH / 768 * US
  for _, o in ipairs(all) do if not (o.kind == "tex" and o.tex and not o.tex:find "ForeverOverlayMap") and (o.kind == "tex" or o.kind == "text" or o.template or o.ftype == "CheckButton" or o.ftype == "Slider") and Vis(o) and next(o.points) and (o.kind ~= "text" or o.text) then
    local l, b, w, hh = Rect(o) local win = false local q = o while q do if q == ForeverOverlayMapWindow then win = true end q = q.parent end
    local c = o.color or o.tint or { 1, 1, 1, 1 }
    local lev = (win and 1000 or 0) + (o.kind == "frame" and 50 or o.parent.flevel and o.parent.flevel * 10 or 0) + LAY[o.layer] * 1 + o.sub / 20 + (o.kind == "text" and .5 or 0)
    h:write(table.concat({ lev, o.kind == "frame" and (o.ftype .. (o.checked and "+" or "") .. (o.enabled == false and "-" or "")) or o.kind, o.tex or "", l * px, SH - (b + hh) * px, w * px, hh * px, c[1], c[2], c[3], (c[4] or 1) * Alpha(o),
      o.tc and table.concat(o.tc, ",") or "0,1,0,1", o.rot or 0, #o.masks, (o.font or 12) * px, o.value and (o.value - o.lo) / (o.hi - o.lo) or 0, o.text or "", o.vo and Corners(o, l, b, w, hh, px) or "" }, "\t"), "\n") end end
  h:close()
end
-- DUNGEON=1: is the place in a dungeon found from the marks, and the storey; is it kept while one walks and turns
if os.getenv "DUNGEON" then
  for _, q in ipairs(ns.flights) do Flight[q[1]] = q end math.randomseed(7) facing = nil
  local function Go(n, f) for i = 1, n do if f then f(i) end Clock = Clock + 1 / 60 driver.scripts.OnUpdate(driver, 1 / 60) DrawPin() end end
  local function Off() local L = ns.Locate if not L.north then return 9999, 9999 end return math.sqrt((L.north - me[1]) ^ 2 + (L.west - me[2]) ^ 2), math.abs(L.z - me.z) end
  local function Key() for _, o in ipairs(all) do if o.bent ~= nil or o.file then if Vis(o) and o.file then return o.file:match "Tiles\\(d[^\\]+)" end end end end
  me.map = nil if os.getenv 'NOSPEED' then Speed = nil end around = 0 local tried, found, right, sum, walk, worst, long, first = 0, 0, 0, 0, 0, 0, 0, 0
  for id, D in pairs(ns.dungeons) do for _, st in ipairs(D) do if st.floor and #st.floor.rows > 3 then
    local cells = {} for y, row in ipairs(st.floor.rows) do for x = 1, #row do local b = row:byte(x) if b > 34 then cells[#cells + 1] = { x, y, st.floor.low + st.floor.step * (b > 92 and b - 36 or b - 35) } end end end
    local c = cells[math.random(#cells)] me[1], me[2], me.z, me.inst = MID - st.v - c[2] * 8 + 4, MID - st.u - c[1] * 8 + 4, c[3], id
    follow, wp = { 0, 777 }, nil Eyes.yaw, Eyes.pitch, Eyes.zoom = math.random() * 6.28, math.rad(8 + math.random() * 12), 6 + math.random() * 9
    ns.db.lie = math.random() < .5 and "camera" or "flat" tried = tried + 1
    local t0, got = Clock Go(420, function() if not got and Off() < 6 then got = Clock - t0 end end) local a, b = Off()
    if a > 6 then around = around + 1 Go(1080, function(i) Mouse = i % 120 < 20 if Mouse then Eyes.yaw = Eyes.yaw + .045 end if not got and Off() < 6 then got = Clock - t0 end if got and i % 120 == 119 then i = 0 end end) a, b = Off() Mouse = false end -- looks around
    if a < 6 and b < 6 then found = found + 1 sum = sum + a first = first + (got or 0) long = math.max(long, got or 0) if Key() == st.key then right = right + 1 end
      assert(Listener.on == false) local h = math.random() < .7 and Eyes.yaw + math.random() * .5 - .25 or math.random() * 6.28 -- a run of 5 seconds, mostly where the camera looks; it turns
      local bad = 0 Speed = 7 if os.getenv 'NOSPEED' then Speed = nil end Go(300, function(i) me[1], me[2] = me[1] + 7 / 60 * math.cos(h), me[2] + 7 / 60 * math.sin(h) Eyes.yaw = Eyes.yaw + (i > 100 and i < 200 and .02 or 0) if i > 30 then bad = math.max(bad, (Off())) end end) Speed = os.getenv 'NOSPEED' and nil or 0 runs = runs or {} runs[#runs + 1] = bad Go(480, function(i) Mouse = i % 120 < 20 if Mouse then Eyes.yaw = Eyes.yaw + .045 end end) Mouse = false after = (after or 0) + (Off() < 6 and 1 or 0) walk = walk + bad if bad > 12 then print('lost on the run', st.key, bad) end worst = math.max(worst, bad)
    else local n = 0 for _, q in pairs(Flight) do follow = { 6, 2, q[1] } DrawPin() if navok then n = n + 1 end end print('not found', st.key, a, b, math.deg(Eyes.pitch), n .. ' in view', ns.Locate.Wide and ns.Locate.Wide()) follow = { 6, 2, 0 } end
    me.inst, me[3] = nil, 0 Go(2) assert(follow and follow[1] == 0 and follow[2] == 777 and Listener.on, "what was followed is not given back") end end end
  table.sort(runs) print("had to look around", around, ("worst moment of a run: half below %.1f, nine of ten below %.1f; right again 8 s after it %d of %d"):format(runs[math.ceil(#runs / 2)], runs[math.ceil(#runs * .9)], after, #runs)) print(("%d storeys, found %d, the right storey %d; off by %.1f yards, first after %.1f s, at most %.1f; on a run off by %.1f at the worst moment, %.1f of all"):format(tried, found, right, sum / found, first / found, long, walk / found, worst))
  -- looking down: it holds the last place, and says what to do if there is none
  me.inst = 36 local D = ns.dungeons[36] me[1], me[2], me.z = D.middle[1], D.middle[2], D.middle[3] Eyes.pitch = math.rad(60) ns.Locate.Rest() Go(400) assert(not ns.Locate.north) local hints = 0 for _, o in ipairs(all) do if o.text and o.text:find "ower the camera" and Vis(o) then hints = hints + 1 end end assert(hints == 1, "no hint")
  Eyes.pitch = .2 Go(400) assert(Off() < 6) follow = { 0, 999 } Go(1) assert(follow[2] == 999 and Listener.on, "the player's choice lost") Go(200) me.inst = nil Go(2) assert(follow[2] == 999)
  for _, id in ipairs { 36, 230, 429, 43 } do local D = ns.dungeons[id] local st = D[#D] for _, q in ipairs(D) do if #q.floor.rows > #st.floor.rows then st = q end end local cells = {} for y, row in ipairs(st.floor.rows) do for x = 1, #row do local b = row:byte(x) if b > 34 then cells[#cells + 1] = { x, y, st.floor.low + st.floor.step * (b > 92 and b - 36 or b - 35) } end end end
    local c = cells[math.floor(#cells / 2)] me[1], me[2], me.z, me.inst = MID - st.v - c[2] * 8 + 4, MID - st.u - c[1] * 8 + 4, c[3], id Eyes.yaw, Eyes.pitch = 1, .25 ns.db.lie, ns.db.turn = "flat", false Go(420) for _ = 1, 14 do if Off() > 3 then Mouse = true Go(20, function() Eyes.yaw = Eyes.yaw + .045 end) Mouse = false Go(100) end end assert(Off() < 6, id) ns.UseStyle(1) ns.db.nameAlpha, ns.db.iconAlpha, ns.db.inn.zoom = .95, .95, 3.3 ns.Refresh() Dump("dungeon-" .. id) end
  local c = os.clock() Go(600) print(("a frame of measuring %.2f ms (stand-in)"):format((os.clock() - c) / 600 * 1000)) print "dungeons ok" os.exit(0) end
-- TOUR=1: pictures of places all over, and a walk over the whole of every map
if os.getenv "TOUR" then
  local function At(u, v, w, map) me[1], me[2], me[3], me.map = MID - v, MID - u, w, map Tick(2) end
  for _, p in ipairs { { "stormwind", 16150, 25600, 0, 1453 }, { "orgrimmar", 21450, 15260, 1, 1454 }, { "thunderbluff", 17060, 18270, 1, 1456 }, { "darnassus", 14690, 7190, 1, 1457 },
    { "undercity", 16687, 15509, 0, 1458 }, { "goldshire", 17003, 26546, 0, 1429 }, { "zephras", 15650, 13980, 2991, 2521 }, { "bootybay", 16497, 31343, 0, 1434 } } do
    ns.db.lie, ns.db.turn = "flat", false At(p[2], p[3], p[4], p[5]) ns.Refresh() assert(view_ == nil and Count() > 0, p[1]) Dump("tour-" .. p[1]) print(p[1], Count()) end
  local n, most, slow = 0, 0, 0 facing = 1 for _, lie in ipairs { "flat", "fixed" } do ns.Lie(lie) for w, key in pairs { [0] = "ek", [1] = "kal", [2991] = "zep" } do local s = ns.spaces[key]
    for x = 100, s.w, 450 do for y = 100, s.h, 450 do local c = os.clock() At(s.u + x, s.v + y, w, 0) slow = math.max(slow, os.clock() - c) n = n + 1 if n % 20 == 0 then most = math.max(most, Count()) end end end end end
  print("stood in", n, "most tiles", most, ("longest %.0f ms (stand-in)"):format(slow * 1000)) print "tour ok" os.exit(0) end
-- FUZZ=1: whatever is chosen and wherever one goes, only what the map has is shown: each square once, its own picture, colour and place
if os.getenv "FUZZ" then math.randomseed(tonumber(os.getenv "FUZZ")) wp, follow, facing = nil, nil, 1
  local function Run(n) for _ = 1, n do Clock = Clock + 1 / 60 driver.scripts.OnUpdate(driver, 1 / 60) Draw() end end
  local function Look(what) local seen, n = {}, 0
    for _, o in ipairs(all) do if o.ofLayer and Vis(o) then n = n + 1
      local s = o.file and ns.spaces[o.file:match "Tiles\\([^\\]+)"] local own = ns.db.out.layers[o.ofLayer.key] or ns.db.inn.layers[o.ofLayer.key] local c = o.ofKind == "l" and own.lineColor or own.fillColor
      assert(math.abs(o.tint[1] - c[1]) + math.abs(o.tint[2] - c[2]) + math.abs(o.tint[3] - c[3]) < 1e-6, what .. ": a wrong colour") assert(o.file and o.tex == o.file or not o.file and (o.tex:find "full" and not o.sea or o.sea and o.tex:find "sea"), what .. ": a wrong picture")
      if o.file then local r, a, k, x, y = o.file:match "([%d.]+)_(%a+)_(%a)_(%d+)_(%d+)%.png" local row for _, l in ipairs(s.levels) do if l.name == r then row = l[a][k][tonumber(y)] end end assert(row and row:sub(x + 1, x + 1) == "1" and a == o.ofLayer.key and k == o.ofKind, what .. ": not of the map " .. o.file) end
      if not o.vo or not ns.db.turn and ns.db.lie == "flat" then local l, b, w, h = Rect(o) local id = ("%s%s %.0f %.0f"):format(o.ofLayer.key, o.ofKind, l, b) assert(not seen[id], what .. ": twice " .. id) seen[id] = true
        for i = 1, 4 do assert(not o.vo or o.vo[i][1] == 0 and o.vo[i][2] == 0, what .. ": bent") end end end end return n end
  local z = { .2, .4, .5, .7, 1, 2.4, 5 } local most = 0
  Stand("ek", 4600, 15600) for i = 1, 220 do local r = math.random(6) local what = i .. "/" .. r
    if r == 1 then ns.Lie(({ "flat", "fixed", "camera" })[math.random(3)]) if ns.db.lie == "flat" then ns.db.turn = math.random() < .3 ns.Refresh() end elseif r == 2 then ns.SetZoom("out", z[math.random(#z)])
    elseif r == 3 then me[1], me[2] = me[1] + math.random(-1500, 1500), me[2] + math.random(-800, 800) elseif r == 4 then Mouse = true Eyes.yaw, Eyes.pitch = math.random() * 6, .15 + math.random() * 1.3
    elseif r == 5 then ns.UseStyle(math.random(#ns.styles)) ns.Refresh() else facing = math.random() * 6 end
    if Count() == 0 then Stand("ek", 9000, 16200) end Run(math.random(40)) Mouse = false Run(3) most = math.max(most, Look(what)) end
  print("fuzz ok, most shown", most, "objects", #all)
  ns.Reset() Stand("dm", 4925 * .463, 3283 * .462) for _, z in ipairs { .2, .32, .5, 1, 2.4 } do ns.SetZoom("out", z) for _, lie in ipairs { "flat", "camera" } do ns.db.turn = false ns.Lie(lie) Eyes.pitch = .6 Mouse = true Run(200) Mouse = false Run(60)
    local calls = {} for _, k in ipairs { "SetPoint", "SetVertexOffset", "SetAlpha", "SetTexCoord", "SetVertexColor" } do local was = M[k] calls[k] = 0 M[k] = function(...) calls[k] = calls[k] + 1 return was(...) end end
    for _, way in ipairs { "stand", "turn" } do for k in pairs(calls) do calls[k] = 0 end collectgarbage() Marked = 0 local g = collectgarbage "count" local t = os.clock() for i = 1, 60 do if way == "turn" then Mouse = true Eyes.yaw = Eyes.yaw + .02 end Run(1) end local marked = Marked Mouse = false t = (os.clock() - t) / 60 * 1000 local sum = 0 local w = {} for k, v in pairs(calls) do sum = sum + v / 60 w[#w + 1] = ("%s %.0f"):format(k, v / 60) end
      local on, pics = 0, 0 for _, o in ipairs(all) do if o.ofLayer and Vis(o) and o.alpha > .01 then on = on + 1 if o.file then pics = pics + 1 end end end io.write(("marker moved %.2f a frame, "):format(marked / 60)) io.write(("seen %d (%d of files) garbage %.0f KB/frame "):format(on, pics, (collectgarbage "count" - g) / 60)) print(("zoom %.2f %s %s: %d squares, %.2f ms, %.0f calls a frame (%s)"):format(z, lie, way, Look "count", t, sum, table.concat(w, ", "))) end end end
  os.exit(0) end
-- ZONE=1: the whole of Dun Morogh on one screen, and Kharanos as it is in play; the author's choice
if os.getenv "ZONE" then ns.Reset() for _, q in ipairs { { "zone-all", 4925 / 2, 3283 / 2, .5 }, { "zone-play", 4925 * .463, 3283 * .462, 2.4 } } do
  Stand("dm", q[2], q[3]) ns.db.out.zoom = q[4] ns.Refresh() Dump(q[1]) print(q[1], Count()) end os.exit(0) end
-- 1426 46.3,46.2 is Kharanos; 1455 33.7,48.1 the bank side of Ironforge
local K, I = { tonumber(arg[5]) or 4925 * .463, tonumber(arg[6]) or 3283 * .462 }, { tonumber(arg[3]) or 200, tonumber(arg[4]) or 270 }
Stand("dm", K[1], K[2]) local first = Count() assert(first > 0) Dump("out1")
for i = 1, #ns.styles do ns.UseStyle(i) ns.Refresh() io.write(ns.styles[i].name, " ", Count(), "; ") if i == 5 or i == 6 or i == 10 then Dump("out" .. i) end end print()
ns.UseStyle(1) assert(SLASH_FOREVEROVERLAYMAP1 == "/fom" and not SLASH_FOREVEROVERLAYMAP2)
do -- the author's choice: whatever was changed, all is as in a new install
  local function Say(v) if type(v) ~= "table" then return tostring(v) end local k = {} for a, b in pairs(v) do k[#k + 1] = tostring(a) .. "=" .. Say(b) end table.sort(k) return "{" .. table.concat(k, ",") .. "}" end
  local was = ns.db ForeverOverlayMapDB = nil ns.Load() local fresh = Say(ns.db) ForeverOverlayMapDB = was ns.Load()
  ns.UseStyle(6) ns.db.lie, ns.db.tilt, ns.db.height, ns.db.turn, ns.db.iconSet, ns.db.size, ns.db.out.zoom, ns.db.nameAlpha, ns.db.kinds.bank = "camera", 33, .2, true, "line", .5, 7, .1, false
  assert(Say(ns.db) ~= fresh) ns.Reset() assert(Say(ns.db) == fresh, Say(ns.db)) ns.db.shown = false ns.Reset() assert(ns.db.shown == false) ns.db.shown = true ns.Refresh() end SlashCmdList.FOREVEROVERLAYMAP("") Dump("window")
do -- 0.7.12: water and slime were in lava's layer: a choice saved before is kept for them, and Ironforge has both
  local L = ns.db.inn.layers ns.UseStyle(9) L = ns.db.inn.layers L.water, L.slime = nil, nil L.lava.line = false ns.Load()
  for n, k in ipairs { "water", "slime" } do assert(L[k].line == false and L[k].fill == true) for i = 1, 3 do assert(math.abs(L[k].fillColor[i] - (ns.layers.inn[4 + n].color[i] * .4 + .6)) < 1e-6, k) end end
  ns.Reset() local lava, water, slime = 0, 0, 0 for _, l in ipairs(Sp["if"].levels) do if l.lava then lava = lava + 1 end if l.water then water = water + 1 end if l.slime then slime = slime + 1 end end assert(lava > 0 and water > 0 and slime == 0)
  for _, l in ipairs(Sp.uc.levels) do assert(not l.lava and not l.water) end end
do -- the icon at the minimap and the key
  local b, o = ForeverOverlayMapButton, nil assert(Vis(b) and ns.db.shown) b.scripts.OnClick(b, "LeftButton") assert(not ns.db.shown) b.scripts.OnClick(b, "LeftButton") assert(ns.db.shown) b.scripts.OnEnter(b)
  b.scripts.OnClick(b, "RightButton") assert(not ForeverOverlayMapWindow.shown) b.scripts.OnClick(b, "RightButton") assert(ForeverOverlayMapWindow.shown)
  b.scripts.OnDragStart(b) b.scripts.OnUpdate(b) b.scripts.OnDragStop(b) assert(math.abs(ns.db.button.at - 90) < .01 and not b.scripts.OnUpdate) ns.Reset() assert(math.abs(ns.db.button.at - 90) < .01)
  for _, q in ipairs(all) do if q.scripts.OnKeyDown then o = q end end local function Key(k) o.scripts.OnKeyDown(o, k) end
  Key "K" assert(not Keys.K) o.scripts.OnClick(o, "LeftButton") Key "ESCAPE" Key "K" assert(not Keys.K) o.scripts.OnClick(o, "LeftButton") Key "M" assert(Keys.M == "TOGGLEWORLDMAP") Key "M" assert(Keys.M == "FOREVEROVERLAYMAP_TOGGLE")
  Shift = true o.scripts.OnClick(o, "LeftButton") Key "LSHIFT" Key "M" Shift = false assert(Keys["SHIFT-M"] and not Keys.M and o.text == "SHIFT-M") Fight = true o.scripts.OnClick(o, "RightButton") assert(Keys["SHIFT-M"]) Fight = false o.scripts.OnClick(o, "RightButton") assert(not Keys["SHIFT-M"]) assert(Page[2] == "Forever Overlay Map") for _, q in ipairs(all) do if q.parent == Page[1] and q.scripts.OnClick then ForeverOverlayMapWindow:Hide() q.scripts.OnClick(q) assert(Closed and ForeverOverlayMapWindow.shown) q.scripts.OnClick(q) assert(ForeverOverlayMapWindow.shown) Closed = nil Fight = true q.scripts.OnClick(q) Fight = false assert(not Closed) Page = nil break end end assert(not Page) print "icon and key ok" end
-- everything in the window pressed, dragged, chosen
local function Press() local n = 0 for i = 1, #all do local o = all[i]
  if o.parent and Vis(o) and o.parent ~= Minimap and o.text ~= "X" then
    if o.scripts.OnClick then n = n + 1 if o.ftype == "CheckButton" then for _ = 1, 2 do o.checked = not o.checked o.scripts.OnClick(o) Tick() end
      else o.scripts.OnClick(o) local c = ColorPickerFrame.i if c then c.swatchFunc() c.cancelFunc() ColorPickerFrame.i = nil end end
    elseif o.ftype == "Slider" then n = n + 1 local v = o.value for _, x in ipairs { o.lo, o.hi, (o.lo + o.hi) / 2, v } do o:SetValue(x) Tick() end end end end return n end
print("pressed out", Press())
Stand("if", I[1], I[2]) print("pressed in", Press()) ns.UseStyle(1) ns.db.lie, ns.db.turn, ns.db.shift, ns.db.iconSet = "flat", false, 0, "game" ns.db.inn.zoom, ns.db.out.zoom, ns.db.size = 4, 2.4, 1 ns.Refresh() ns.Changed() Dump("innwin")
ForeverOverlayMapWindow:Hide() Dump("inn1") ns.UseStyle(6) ns.Refresh() Dump("inn6") ns.UseStyle(1) ns.Refresh()
-- zoom all the way, both places; most tiles at once and in all
local most = 0
for _, key in ipairs { "dm", "if" } do Stand(key, key == "dm" and K[1] or I[1], key == "dm" and K[2] or I[2]) for _, w in ipairs { -1, 1 } do for _ = 1, 20 do ForeverOverlayMap_Zoom(w) Tick() most = math.max(most, Count()) end end end
ns.db.out.zoom, ns.db.inn.zoom = 2.4, 4 ns.Refresh()
-- a walk across: what is moved over must equal what a fresh look gives
Stand("dm", 300, 300)
local before = #all
for i = 1, 600 do Stand("dm", 300 + i * 7, 300 + i * 4) if i % 50 == 0 then local a = Count() ns.Refresh() local b = Count() if math.abs(a - b) > 6 then print("walk differs", i, a, b) end end end
print("most tiles", most, "objects made on a walk", #all - before, "in all", #all)
-- where there is no map: hidden; numbers withheld: hidden; back: shown
local view for _, o in ipairs(all) do if o.kind == "frame" and o.parent == UIParent and o ~= SuperTrackedFrame and o ~= Listener then view = o break end end
me[1] = nil Tick() assert(not view.shown) Stand("dm", -5000, 0) assert(not view.shown) Stand("dm", K[1], K[2]) assert(view.shown) me[3] = 36 Tick() assert(not view.shown) me[3] = 0 Tick()
ForeverOverlayMap_Toggle() Tick() assert(not view.shown) ForeverOverlayMap_Toggle() Tick() assert(view.shown) facing = nil Tick() for _ = 1, 12 do ForeverOverlayMap_NextStyle() end
-- choices kept over a restart
ns.db.out.line = .33 local ns2 = { layers = ns.layers } ns.Load() assert(ns.db.out.line == .33)
ns.db.nameAlpha, ns.db.iconColor = nil, nil ns.Load() assert(ns.db.nameAlpha == .95 and ns.db.iconColor[1] == 1 and ns.db.out.line == .33)
ns.db.nameAlpha, ns.db.iconAlpha, ns.db.nameColor, ns.db.iconColor = .4, .6, { .3, 1, .5 }, { 1, .5, .2 } ns.db.iconSet = "line" ns.Refresh()
local names, icons = 0, 0
for _, o in ipairs(all) do if Vis(o) and o.parent and o.parent.parent and o.parent.parent.parent == UIParent and o.alpha > 0 then
  if o.kind == "text" then names = names + 1 assert(o.alpha <= .4 and o.tint[1] == .3)
  elseif o.kind == "tex" and o.layer == "ARTWORK" and o.tex and o.tex:find "Art" then icons = icons + 1 assert(o.alpha <= .6 and o.tint[2] == .5) end end end
assert(names > 0 and icons > 0) print("names, icons recoloured", names, icons) ns.Changed() ForeverOverlayMapWindow:Show() Dump("marks")
do -- every kind has a picture in both sets, of the right part of its file, not larger than its square
  local was, set, info = ns.db.iconSet, ns.db.iconSet, C_Texture.GetAtlasInfo local t = CreateFrame("Frame", nil, UIParent):CreateTexture()
  for _, s in ipairs { "game", "line" } do ns.db.iconSet = s for _, k in ipairs(ns.kinds) do ns.Picture(t, k.key, 28) assert(KindOf(t.tex) == k.key) assert(math.max(t.w, t.h) <= 28 and math.max(t.w, t.h) > 26, k.key)
    assert((s == "game" and ns.game[k.key] ~= nil and not os.getenv "NOATLAS") == (t.tex:find "^game" ~= nil) or type(ns.game[k.key][1]) == "number") end end
  if not os.getenv "NOATLAS" then ns.db.iconSet = "game" C_Texture.GetAtlasInfo = function() return { file = 1, leftTexCoord = .5, rightTexCoord = .75, topTexCoord = .25, bottomTexCoord = .5 } end
    ns.Picture(t, "mail", 28) local c = t.tc assert(math.abs(c[1] - (.5 + 17 / 128 / 4)) < 1e-9 and math.abs(c[2] - (.5 + 126 / 128 / 4)) < 1e-9 and math.abs(c[3] - (.25 + 34 / 128 / 4)) < 1e-9 and math.abs(c[4] - (.25 + 112 / 128 / 4)) < 1e-9)
    C_Texture.GetAtlasInfo = info end t.tex = nil t:Hide() t.parent:Hide() ns.db.iconSet = was end
do -- out of the cities only flight masters and innkeepers
  local function Kinds() local s, n = {}, 0 for _, o in ipairs(all) do local k = o.kind == "tex" and o.layer == "ARTWORK" and o.tex and KindOf(o.tex) if k and Vis(o) and o.parent.parent ~= ForeverOverlayMapWindow and o.parent ~= ForeverOverlayMapWindow then s[k] = true n = n + 1 end end return s, n end
  ForeverOverlayMapWindow:Hide() ns.db.iconSet = "game" ns.db.icons = true for k in pairs(ns.db.kinds) do ns.db.kinds[k] = true end
  local sw = Sp.ek local x, y = MID - 640 - sw.u, MID + 8850 - sw.v ns.SetZoom("out", .8)
  local function At(map) Stand("ek", x, y) me.map = map Tick(3) return Kinds() end
  local s, few = At(1429) for k in pairs(s) do assert(k == "flight" or k == "inn", "out of the city: " .. k) end assert(few > 0)
  local s, many = At(1453) assert(s.vendor or s.repair or s.mail) assert(many > few) ns.db.few = false local _, free = At(1429) assert(free == many) ns.db.few = true ns.Refresh() assert(select(2, Kinds()) == few)
  print("icons out of the city", few, "in it", many) ns.SetZoom("out", 2.4) Stand("dm", K[1], K[2]) end
do -- trainers: only of one's own class and professions, or all
  local real, had = ns.Picture, {} ns.Picture = function(t, k, s) t.shows = k return real(t, k, s) end
  local function Seen() local n = { class = 0, profession = 0 } ns.Refresh() for _, o in ipairs(all) do if n[o.shows] and o.on == nil and o.points.CENTER and Vis(o) then n[o.shows] = n[o.shows] + 1 end end return n end
  for _, o in ipairs(all) do if o.scripts.OnEvent and o ~= driver then had[#had + 1] = o end end
  local function Learn(c, p) Class, Skills = c, p for _, o in ipairs(had) do if o.scripts.OnEvent then pcall(o.scripts.OnEvent, o, "SKILL_LINES_CHANGED") end end end
  Learn("MAGE", { nil, 12, nil, nil, 14 }) local n, own = 0, 0 for _, s in pairs(ns.spaces) do for _, k in ipairs { "class", "profession" } do for _, i in ipairs(s.icons[k] or {}) do n = n + 1
    local want = i.c == "MAGE" or i.c == "Alchemy" or i.c == "Cooking" assert(ns.Taught(i) == want, tostring(i.c)) if want then own = own + 1 end end end end
  assert(own > 0) Learn("HUNTER", {}) for _, i in ipairs(ns.spaces["if"].icons.profession) do assert(not ns.Taught(i)) end for _, i in ipairs(ns.spaces["if"].icons.class) do assert(ns.Taught(i) == (i.c == "HUNTER")) end
  ns.db.allTrainers = true for _, s in pairs(ns.spaces) do for _, k in ipairs { "class", "profession" } do for _, i in ipairs(s.icons[k] or {}) do assert(ns.Taught(i)) end end end
  assert(ns.Taught { k = "mail" }) ns.db.allTrainers = false assert(ns.Taught { k = "mail" }) Learn("MAGE", { nil, 12, nil, nil, 14 }) ns.Picture = real print("trainers: of all", n, "own of a mage, alchemist and cook", own) end
do -- the waypoint and the quest followed: in their place if in view, else at the edge with a pointer the right way
  local function Go(n) for _ = 1, n or 40 do driver.scripts.OnUpdate(driver, 1 / 60) end end
  local function Pics() local r = {} for _, o in ipairs(all) do local k = o.kind == "tex" and o.tex and o.parent.flevel == 4 and (o.tex:find "pointer$" and "pointer" or KindOf(o.tex)) if k and Vis(o) then local l, b, w, h = Rect(o) assert(not r[k] or k == "pointer" or k == "dots", "twice " .. k) r[k] = { l + w / 2 - UW / 2, b + h / 2 - UH / 2 - (ns.db.lie == "camera" and 0 or ns.db.shift * UH), o.rot } r.n = (r.n or 0) + 1 end end return r end
  local function On(north, west) return (BOX[2] - west) / BOX[3], (BOX[1] + BOX[3] - north) / BOX[3] end -- a place in the world, on the stand-in's map
  ns.db.iconSet, ns.db.size, ns.db.icons = "game", 1, true ns.Lie("flat") ns.db.turn = false ns.SetZoom("out", 2.4) Stand("dm", K[1], K[2]) facing = 1 wp, follow, Quests = nil, nil, {} Go() assert(not Pics().n)
  local zoom = 2.4 * SH / 1756 * 768 / SH / US -- points a yard
  local x, y = On(me[1] + 50, me[2] - 80) wp = { 1426, x, y } Go() local p = Pics() assert(p.n == 1 and math.abs(p.waypoint[1] - 80 * zoom) < 1.1 and math.abs(p.waypoint[2] - 50 * zoom) < 1.1, "the waypoint is not in its place")
  x, y = On(me[1] - 900, me[2] - 900) Quests[5] = { x, y } Go() assert(Pics().n == 1, "a quest not followed is shown") follow = { 0, 5 } Go() p = Pics() assert(p.n == 4 or os.getenv "NOATLAS" and p.n == 3) assert(p.todo and p.pointer and (os.getenv "NOATLAS" or p.dots))
  local function Edge(q) return (q[1] / (UW / 2 * .71)) ^ 2 + (q[2] / (UH / 2 * .62)) ^ 2 end assert(math.abs(Edge(p.todo) - 1) < 1e-6 and math.abs(p.todo[1] + p.todo[2]) < 1e-6 and p.todo[1] > 0) assert(math.abs(p.pointer[3] + .75 * math.pi) < 1e-6 and p.pointer[1] > p.todo[1] and p.pointer[2] < p.todo[2])
  do -- their own opacity, at once; at first a little stronger than the icons; it leaves the icons alone
    local function Strength() for _, o in ipairs(all) do if o.kind == "tex" and o.tex and o.parent.flevel == 4 and Vis(o) and KindOf(o.tex) == "todo" then return Alpha(o) end end end
    local was, icon = ns.db.goalAlpha, ns.db.iconAlpha ns.db.goalAlpha = .3 ns.Remark() assert(math.abs(Strength() - .3) < 1e-9) ns.db.iconAlpha = .1 ns.Remark() assert(math.abs(Strength() - .3) < 1e-9)
    ns.db.goalAlpha, ns.db.iconAlpha = nil, .5 ns.Load() assert(ns.db.goalAlpha == .7) ns.db.goalAlpha, ns.db.iconAlpha = nil, .95 ns.Load() assert(ns.db.goalAlpha == 1) ns.db.goalAlpha = 0 ns.Load() assert(ns.db.goalAlpha == 0) ns.db.goalAlpha, ns.db.iconAlpha = .7, .5 ns.Refresh() assert(math.abs(Strength() - .7) < 1e-9) Dump("goals-flat") ns.db.iconAlpha = icon ns.Refresh() end
  Quests[5].done = true Go() p = Pics() assert(p.quest and not p.todo and not p.dots) Quests[5].done = nil Quests[5][1] = nil Go(200) assert(Pics().n == 1) Quests[5].way = { x, y } Go(200) assert(Pics().todo, "the way to it is not shown") Quests[5][1] = x
  -- it rides with the map, by whole pixels
  local px, at = SH / UH, Pics().waypoint for i = 1, 100 do me[2] = me[2] - .0731 driver.scripts.OnUpdate(driver, 1 / 60) end local q = Pics().waypoint local d = (q[1] - at[1]) * px assert(d < -3 and math.abs(d - math.floor(d + .5)) < 1e-6 and q[2] == at[2])
  local function Move(t, f) local was, worst = nil, 0 for i = 1, t do f(i) driver.scripts.OnUpdate(driver, 1 / 60) Draw() local z = Pics() if was and z.waypoint and was.waypoint then worst = math.max(worst, math.abs(z.waypoint[1] - was.waypoint[1]) + math.abs(z.waypoint[2] - was.waypoint[2])) end was = z end return worst end
  -- walking away it goes to the edge without a leap; round it, in every way the map lies, it is always in the view
  local leap = Move(900, function() me[2] = me[2] + .5 end) assert(Pics().pointer and leap < 4, "leaps by " .. leap)
  for _, lie in ipairs { "flat", "fixed", "camera" } do ns.db.often = 1e4 ns.Lie(lie) ns.db.turn = true ns.Refresh() for _, pitch in ipairs { .15, .5, 1.4 } do for _, h in ipairs { -.3, 0, .3 } do ns.db.height = h ns.Refresh() Eyes.pitch = pitch Mouse = true
    for i = 1, 120 do facing = i / 120 * 6.28 Eyes.yaw = facing driver.scripts.OnUpdate(driver, 1 / 60) Draw() local z = Pics() if i > 60 then assert(z.waypoint and z.todo, lie .. ": lost") for _, k in ipairs { "waypoint", "todo" } do assert(Edge(z[k]) < 1.01, lie .. ": out of the view") end end end end end
    ns.db.height = 0 Mouse = false end
  Eyes.pitch, facing = .5, 1 Eyes.yaw = 1 ns.Refresh() Mouse = true Go(1) for _ = 1, 100 do driver.scripts.OnUpdate(driver, 1 / 60) Draw() end Mouse = false Dump("goals-camera")
  -- while the marker is ours the player's own are shown, not it
  assert(wp and wp[1] == 1426) Mouse = true for i = 1, 90 do Eyes.yaw = Eyes.yaw + .02 driver.scripts.OnUpdate(driver, 1 / 60) Draw() end assert(ns.Camera.Own()[2] ~= nil and select(2, ns.Camera.Own()) == 5) Mouse = false for _ = 1, 90 do driver.scripts.OnUpdate(driver, 1 / 60) Draw() end assert(follow[2] == 5)
  ns.Lie("flat") ns.db.turn = false ns.Refresh() ns.db.iconSet = "line" ns.Refresh() Go() p = Pics() assert(p.todo and p.waypoint and not p.dots) ns.db.iconSet = "game" ns.db.kinds.waypoint = false ns.Refresh() Go(1) assert(not Pics().waypoint and Pics().todo) ns.db.kinds.quest = false ns.Refresh() Go(1) assert(not Pics().n) ns.db.kinds.waypoint, ns.db.kinds.quest = true, true
  me[3] = 1 Go() assert(not Pics().n, "of another continent") me[3] = 0 wp, follow, Quests = nil, nil, {} Go() assert(not Pics().n) print("waypoint and quest ok, at most", leap, "points a frame") ns.Refresh() Stand("dm", K[1], K[2]) end
ns.db.often = 1e4 -- what follows looks at single frames
-- turned, leaning, both: pictures, how many pieces, the time of a frame in motion
ns.db.iconSet = "game" ns.db.nameAlpha, ns.db.iconAlpha, ns.db.nameColor, ns.db.iconColor = .95, .95, { 1, .89, .59 }, { 1, 1, 1 } ForeverOverlayMapWindow:Hide()
ns.UseStyle(1) ns.db.out.zoom, ns.db.inn.zoom = 2.4, 4
for _, w in ipairs { { "turn", true, 0, 0 }, { "ground", true, 60, -.08 }, { "tilt", false, 45, 0 }, { "steep", true, 75, 0 } } do
  ns.db.turn, ns.db.tilt, ns.db.shift, ns.db.lie = w[2], math.max(10, w[3]), w[4], w[3] > 0 and "fixed" or "flat"
  for _, key in ipairs { "if", "dm" } do local P = key == "if" and I or K facing = key == "if" and .6 or 5.5 Stand(key, P[1], P[2]) ns.Refresh() Dump(w[1] .. "-" .. key)
    local n, c = 0, os.clock() for _, o in ipairs(all) do if o.vo and o.bent and Vis(o) then n = n + 1 end end
    for i = 1, 200 do facing = (facing + .01) % 6.28 me[2] = me[2] + .1 driver.scripts.OnUpdate(driver, .016) end
    -- what is seen after moving and turning, against a fresh look, all the way round
    local took = (os.clock() - c) * 5
    for i = 1, 90 do facing = (facing + .07) % 6.28 me[1] = me[1] + 1 driver.scripts.OnUpdate(driver, .016) if i % 9 == 0 then
      local function Seen() local s, n = {}, 0 for _, o in ipairs(all) do if o.bent and Vis(o) and o.alpha > .02 then s[o.ofLayer.key .. o.ofKind .. o.gx .. "," .. o.gy] = true n = n + 1 end end return s, n end
      local a = Seen() ns.Refresh() local b = Seen() for k in pairs(b) do assert(a[k], "missing on the move: " .. k) end end end
    print(("%s %s: %d pieces, a frame %.2f ms (stand-in)"):format(w[1], key, n, took)) end end
-- by the camera: is it found, followed, and is the player's own waypoint given back
local function Off(a, b) return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi) end
local function Run(n, f) for i = 1, n do if f then f(i) end driver.scripts.OnUpdate(driver, 1 / 60) Draw() end end
local function Sure(what, most) local a, b = Off(ns.Camera.yaw, Eyes.yaw), math.abs(ns.Camera.pitch - math.max(math.rad(8), Eyes.pitch)) print(("camera, %s: off by %.2f and %.2f degrees"):format(what, math.deg(a), math.deg(b))) assert(a < math.rad(most) and b < math.rad(most), what) end
-- GARBAGE=1: what the addon leaves in memory a frame, by part: /fom cpu with kilobytes for milliseconds
if os.getenv "GARBAGE" then local say = print
  for _, q in ipairs { { "camera", "camera turns", function() Mouse = true Eyes.yaw = Eyes.yaw + .02 end }, { "camera", "walking", function() me[2] = me[2] - .12 end },
    { "fixed", "walking and turning", function() me[2] = me[2] - .12 facing = facing + .01 end }, { "flat", "walking", function() me[2] = me[2] - .12 end } } do
    for _, z in ipairs { 2.4, .5 } do ns.db.turn = q[1] == "fixed" ns.Lie(q[1]) ns.SetZoom("out", z) Stand("dm", K[1], K[2]) facing = 1 Eyes.pitch = .5 Mouse = true Run(120) Mouse = false Run(60)
      debugprofilestop = function() return collectgarbage "count" end collectgarbage() collectgarbage "stop" local lines = {} print = function(l) lines[#lines + 1] = l end
      ns.Watch() local g = collectgarbage "count" Run(601, q[3]) g = collectgarbage "count" - g print = say Mouse = false collectgarbage "restart"
      local parts = {} for _, l in ipairs(lines) do local k, v = l:match "^%s+(%a+): ([%d.]+)%%" if k then parts[#parts + 1] = ("%s %.1f"):format(k, v / 6) end end
      say(("garbage, %s, %s, zoom %.1f: %.1f KB a frame (%s; the rest is the stand-in's and the driver's)"):format(q[1], q[2], z, g / 601, table.concat(parts, ", "))) end end
  os.exit(0) end
Stand("dm", K[1], K[2]) wp, follow, facing = { 1426, .3, .4 }, { 0, 777 }, 1
local own = wp
ns.Lie("camera") Run(90) Sure("found", .3) assert(follow[1] == 0 and follow[2] == 777 and wp == own, "quest not given back")
for _, p in ipairs { 5, 15, 35, 55, 75, 87 } do for _, r in ipairs { 60, 230 } do for _, turned in ipairs { 0, 2.5 } do Radius = r Eyes.pitch, Eyes.yaw = math.rad(p), facing + turned Mouse = true Run(150) Mouse = false Sure(("pitch %d, minimap %d, turned %.1f"):format(p, r, turned), .5) end end end
Run(60) assert(follow[2] == 777 and wp == own)
Eyes.pitch, Eyes.yaw = .5, 1 facing = 1 Mouse = true Run(200) local worst = 0
Run(300, function(i) Eyes.yaw = Eyes.yaw + .03 Eyes.pitch = .5 + .35 * math.sin(i / 40) me[1] = me[1] + .15 assert(SuperTrackedFrame.alpha == 0 or i < 3) if i > 20 then worst = math.max(worst, Off(ns.Camera.yaw, Eyes.yaw), Off(ns.Camera.pitch, Eyes.pitch)) end end)
print(("dragged at 103 degrees a second: behind by at most %.1f degrees"):format(math.deg(worst))) assert(worst < math.rad(6)) Mouse = false
Run(60) assert(follow[2] == 777 and SuperTrackedFrame.alpha == 1)
facing = Eyes.yaw % 6.28 Run(120) Run(200, function() facing = (facing + .03) % (2 * math.pi) Eyes.yaw = facing end) Run(60) Sure("turned by keys", .6)
Mouse = true Run(3) follow = { 0, 888 } Run(1) Mouse = false Run(90) assert(follow[2] == 888 and wp == own, "the player's new choice lost") -- a quest chosen meanwhile
wp, follow = nil, nil Radius = 60 Eyes.pitch = .4 Mouse = true Run(90) Mouse = false Run(60) Sure("nothing followed", .3) assert(follow and follow[1] == 1) ForeverOverlayMap_Toggle() Run(2) assert(not wp and not follow, "waypoint left behind") ForeverOverlayMap_Toggle()
WorldMapFrame = { IsShown = function() return true end } Run(3) assert(not wp and not follow) WorldMapFrame = nil
Eyes.pitch = math.rad(28) for _, key in ipairs { "if", "dm" } do local P = key == "if" and I or K facing = key == "if" and .6 or 5.5 Eyes.yaw = facing + .5 Stand(key, P[1], P[2]) Mouse = true Run(120) Mouse = false ns.Refresh() Dump("camera-" .. key)
  local function Seen() local s = {} for _, o in ipairs(all) do if o.bent and Vis(o) and o.alpha > .02 then s[o.ofLayer.key .. o.ofKind .. o.gx .. "," .. o.gy] = true end end return s end
  Mouse = true Run(300, function(i) Eyes.yaw = Eyes.yaw + .02 Eyes.pitch = .6 + .4 * math.sin(i / 30) if i % 10 == 0 then local a = Seen() ns.Refresh() for k in pairs(Seen()) do if not a[k] then local o for _, q in ipairs(all) do if q.bent and Vis(q) and q.ofLayer.key .. q.ofKind .. q.gx .. "," .. q.gy == k then o = q end end local l, b, w, h = Rect(o) error(("missing by the camera: %s alpha %.3f of the screen x %.2f..%.2f y %.2f..%.2f pitch %.2f"):format(k, o.alpha, l / UW, (l + w) / UW, b / UH, (b + h) / UH, ns.Camera.pitch)) end end end end) Mouse = false end
do -- at rest nothing is done but a glance now and then; and any move is seen
  local function Off() return math.abs((ns.Camera.yaw - Eyes.yaw + math.pi) % (2 * math.pi) - math.pi) end
  local function Go(n, f) for i = 1, n do Clock = Clock + 1 / 60 if f then f(i) end driver.scripts.OnUpdate(driver, 1 / 60) Draw() end end
  for _, lie in ipairs { "camera", "fixed", "flat" } do for _, quest in ipairs { false, true } do
    ns.Camera.Rest() wp, follow = nil, quest and { 0, 77 } or nil Stand("dm", K[1], K[2]) facing = 1 Eyes.yaw, Eyes.pitch = 1, .3 ns.Lie(lie) Mouse = true Go(60) Mouse = false Go(200)
    local calls, undo = 0, {} for k, f in pairs(M) do if type(f) == "function" then undo[k] = f M[k] = function(...) calls = calls + 1 return f(...) end end end
    local hook = SuperTrackedFrame.UpdateAlpha SuperTrackedFrame.UpdateAlpha = function() end
    Go(600) SuperTrackedFrame.UpdateAlpha = hook for k, f in pairs(undo) do M[k] = f end
    print(("at rest, %s%s: %.2f calls a frame"):format(lie, quest and ", quest followed" or "", calls / 600)) assert(calls / 600 < 4)
    if lie == "camera" then
      if not quest then Go(60, function() Eyes.yaw = Eyes.yaw + .02 end) Go(30) assert(Off() < .02, "a camera moving by itself is not seen") Go(200) end
      Mouse = true Go(30, function() Eyes.yaw = Eyes.yaw + .03 end) assert(Off() < .1, "late after a rest " .. Off()) Mouse = false Go(200) end
    local x = me[2] me[2] = x + 30 Go(4) local o = 0 for _, t in ipairs(all) do if t.ofLayer and Vis(t) then o = o + 1 end end assert(o > 0) end end
  ns.Camera.Rest() wp, follow = nil, nil ns.Lie("camera") Stand("dm", K[1], K[2]) end
do -- a flat map that turns: walking moves it whole, and it lies as if laid anew; a turn is not lost
  local function Go(n, f) for i = 1, n do Clock = Clock + 1 / 60 if f then f(i) end driver.scripts.OnUpdate(driver, 1 / 60) Draw() end end
  local function Lies() local r = {} for _, o in ipairs(all) do if o.ofLayer and o.vo and Vis(o) then local l, b, w, h = Rect(o) local c = {}
    for i, q in ipairs { { l, b + h }, { l, b }, { l + w, b + h }, { l + w, b } } do c[#c + 1] = q[1] + o.vo[i][1] c[#c + 1] = q[2] + o.vo[i][2] end
    r[o.ofLayer.key .. o.ofKind .. o.gx .. "," .. o.gy .. "/" .. (o.which or 0)] = c end end return r end
  local function Same(what) local a = Lies() ns.Refresh() local b, n, most = Lies(), 0, 0
    local x0, x1, y0, y1 = UW / 2 * (1 - ns.db.size), UW / 2 * (1 + ns.db.size), UH / 2 * (1 - ns.db.size), UH / 2 * (1 + ns.db.size)
    for k, c in pairs(b) do local inside = false for i = 1, 7, 2 do if c[i] > x0 and c[i] < x1 and c[i + 1] > y0 and c[i + 1] < y1 then inside = true end end
      local was = a[k] if inside then n = n + 1 assert(was, what .. ": a piece is missing " .. k) end
      if was then for i = 1, 8 do most = math.max(most, math.abs(was[i] - c[i])) end end end
    assert(n > 0) return n, most end
  local turn, was, calls = ns.db.turn, M.SetVertexOffset, 0 M.SetVertexOffset = function(...) calls = calls + 1 return was(...) end
  local often = ns.db.often ns.db.often = 30
  for _, z in ipairs { 2.4, .5 } do ns.Lie("flat") ns.db.turn = true ns.SetZoom("out", z) Stand("dm", K[1], K[2]) facing = 1 Go(30)
    calls = 0 Go(300, function() me[2] = me[2] - .1 me[1] = me[1] + .06 end) local walking = calls / 300 / 4
    local n, off = Same("walked") assert(off < 1.6 * UH / SH, "walked: lies wrong by " .. off) -- a pixel is let be, and it is hung on whole ones
    calls = 0 local laid, before = 0, 0 Go(120, function() if calls > before then laid = laid + 1 end before = calls facing = facing + .02 me[2] = me[2] - .1 end) local turning = calls / 120 / 4 assert(laid <= 61, "laid too often: " .. laid) Go(1, function() facing = facing + .004 end) Go(1)
    local _, off2 = Same("turned") assert(off2 < 1.6 * UH / SH, "turned: lies wrong by " .. off2) local _, off3 = Same("anew") assert(off3 < 1e-6)
    print(("flat and turning, zoom %.1f: %d pieces in view; squares moved a frame: %.1f walking, %.1f turning, laid %d times in 120 frames; off by %.3f and %.3f points"):format(z, n, walking, turning, laid, off, off2))
    assert(walking < turning / 4) end
  -- names and icons of a map that does not lean: all move at once, by whole pixels, so none trembles
  local canvas for _, o in ipairs(all) do if o.ofLayer then canvas = o.parent break end end
  for _, how in ipairs { false, true } do ns.Lie("flat") ns.db.turn = how ns.SetZoom("out", 2.4) Stand("dm", K[1], K[2]) facing = 1 Go(30)
    local px, at, n, moved = SH / UH, {}, 0, 0
    local function Each(f) for _, o in ipairs(all) do if o.parent == canvas and (o.kind == "text" or KindOf(o.tex)) and o.points.CENTER and Vis(o) then local l, b, w, h = Rect(o) f(o, (l + w / 2) * px, (b + h / 2) * px)
      elseif o.ofLayer and Vis(o) then local l, b, w, h = Rect(o) local v = o.vo and o.vo[1] or { 0, 0 } f(o, (l + v[1]) * px, (b + h + v[2]) * px, o.gx and o.gx .. "," .. o.gy or tostring(o.file)) end end end -- and the map under them
    local tiles = 0 Each(function(o, x, y, tile) at[o] = { x, y, tile } if tile then tiles = tiles + 1 else n = n + 1 end end) assert(tiles > 3) assert(n > 3, "no names to look at")
    Go(200, function() me[2] = me[2] - .0731 me[1] = me[1] + .0417 local dx, dy
      Each(function(o, x, y, tile) local was = at[o] if was and was[3] == tile then local a, b = x - was[1], y - was[2] dx, dy = dx or a, dy or b
        assert(math.abs(a - dx) < 1e-6 and math.abs(b - dy) < 1e-6, "names move apart, or from the map: " .. (tile or "name")) if o.kind == "text" then local q = o.points.CENTER assert(math.abs(q[3] * px % 1 - .25) < 1e-6 and math.abs(q[4] * px % 1 - .25) < 1e-6, "a name not a quarter off a pixel") end assert(math.abs(a - math.floor(a + .5)) < 1e-6 and math.abs(b - math.floor(b + .5)) < 1e-6, "a name between pixels") end end)
      moved = math.max(moved, math.abs(dx or 0)) end)
    assert(moved > 3, "the names did not move") print(("names, flat%s: %d ride together, by whole pixels (%d in all)"):format(how and " and turning" or "", n, moved)) end
  -- names of a leaning map: a wavering camera does not make them leap to and fro; icons move freely
  do ns.Lie("fixed") ns.SetZoom("out", 2.4) Stand("dm", K[1], K[2]) facing = 1 Go(30) local put, names, icons, px = M.SetPoint, 0, 0, SH / UH
    M.SetPoint = function(o, ...) if o.parent == canvas and o.points.CENTER then if o.kind == "text" then names = names + 1 else icons = icons + 1 end end return put(o, ...) end
    Go(120, function(i) facing = 1 + (i % 2) * .0011 end) M.SetPoint = put
    local seen, pics = 0, 0 for _, o in ipairs(all) do if o.parent == canvas and o.kind == "tex" and not o.ofLayer and o.points.CENTER and Vis(o) then pics = pics + 1 end end
    for _, o in ipairs(all) do if o.parent == canvas and o.kind == "text" and o.points.CENTER and Vis(o) then seen = seen + 1 local q = o.points.CENTER
      assert(math.abs(q[3] * px % 1 - .25) < 1e-6 and math.abs(q[4] * px % 1 - .25) < 1e-6, "a name not a quarter off a pixel") end end
    print(("names, leaning, the view wavering: %d names put %d times, %d icons %d times"):format(seen, names, pics, icons)) assert(seen > 3 and pics > 0 and icons >= 30 * pics and names < icons / pics * seen * .6) end
  M.SetVertexOffset = was ns.db.often = often ns.db.turn = turn ns.SetZoom("out", 2.4) ns.Lie("camera") Stand("dm", K[1], K[2]) end
-- no holes: each point of the screen where a tile lies is covered by a piece of it, however low the camera
local function Holes(what, key)
  local s, r, cam = ns.spaces[key == "dm" and "ek" or key], nil, ns.Camera
  local tall, zoom = SH, ns.db[key == "if" and "inn" or "out"].zoom * SH / 1756
  local best, n = math.huge, 0 for i, l in ipairs(s.levels) do local d = math.abs(math.log(zoom / l.r)) if d < best and l.r > .2 then best, n = d, i end end
  r = s.levels[ns.db.fine and n or math.min(n + 1, #s.levels)].r
  local yards, scale, at, list = 254 / r, zoom * 768 / SH / US, {}, 0
  for _, o in ipairs(all) do if o.bent and o.gx then local id = o.gx .. "," .. o.gy at[id] = at[id] or {} local k = o.ofLayer.key .. o.ofKind at[id][k] = at[id][k] or {} if o.far == 0 then at[id][k].gone = true end at[id][k].grid = at[id][k].grid or o.grid if Vis(o) then table.insert(at[id][k], o) end end end
  local CT, ST, C, S = math.sin(cam.pitch), math.cos(cam.pitch), math.cos(cam.yaw), math.sin(cam.yaw)
  local base = math.min(0, cam.eye * CT / ST * .5) local px, py = MID - me[2] - s.u, MID - me[1] - s.v local holes, points = 0, 0
  for sy = -.49, .02, .03 do for sx = -.45, .45, .05 do
    local X, Y = sx * UW, sy * UH local q = (Y - base) / (CT - Y * ST / cam.eye) local w = 1 + q * ST / cam.eye local p = X * w
    local a, b = p * C - q * S, p * S + q * C local x, y = (px + a / scale) / yards, (py - b / scale) / yards
    for _, pieces in pairs(at[math.floor(x) .. "," .. math.floor(y)] or {}) do if not pieces.gone then points = points + 1 local hit = false
      for _, o in ipairs(pieces) do local l, bb, ww, h = Rect(o) local v = o.vo
        local c = { { l + v[1][1], bb + h + v[1][2] }, { l + v[3][1] + ww, bb + h + v[3][2] }, { l + ww + v[4][1], bb + v[4][2] }, { l + v[2][1], bb + v[2][2] } } local plus, minus = 0, 0
        for i = 1, 4 do local e, f = c[i], c[i % 4 + 1] local z = (f[1] - e[1]) * (Y + UH / 2 - e[2]) - (f[2] - e[2]) * (X + UW / 2 - e[1]) if z > .01 then plus = 1 elseif z < -.01 then minus = 1 end end
        if plus * minus == 0 then hit = true break end end
      if not hit and pieces.grid and not pieces.grid[5 + math.floor(y % 1 * 4) * 4 + math.floor(x % 1 * 4)] then hit = true end -- nothing is drawn there
      if not hit then holes = holes + 1 end end end end end
  local n = 0 for _, o in ipairs(all) do if o.bent and Vis(o) then n = n + 1 end end
  print(("%s: %d holes of %d points, %d pieces"):format(what, holes, points, n)) return holes end
do local bad = 0 for _, key in ipairs { "if", "dm" } do local P = key == "if" and I or K Stand(key, P[1], P[2]) for _, d in ipairs { 5, 9, 14, 20, 28, 50, 85 } do for _, yaw in ipairs { .3, 2, 4 } do
  Eyes.pitch, Eyes.yaw = math.rad(d), yaw Mouse = true Run(200) ns.Refresh() bad = bad + Holes(("%s pitch %d yaw %.1f"):format(key, d, yaw), key) end end end assert(bad == 0, "holes in the map")
  -- the most pieces and the longest frame, of all zooms
  local many, long, where = 0, 0 for _, key in ipairs { "if", "dm" } do local P, pl = key == "if" and I or K, ns.db[key == "if" and "inn" or "out"] Stand(key, P[1], P[2]) local was = pl.zoom
    for _, z in ipairs { .2, .5, 1, 1.7, 2.4, 4, 6, 8 } do pl.zoom = z ns.Refresh() for _, d in ipairs { 6, 12, 25 } do for _, yaw in ipairs { 1, 2, 4 } do Eyes.pitch, Eyes.yaw = math.rad(d), yaw Mouse = true Run(90)
      local c = os.clock() Run(40, function() Eyes.yaw = Eyes.yaw + .01 end) c = (os.clock() - c) / 40 * 1000 local n = 0 for _, o in ipairs(all) do if o.bent and Vis(o) then n = n + 1 end end
      if n > many then many, where = n, key .. " zoom " .. z .. " pitch " .. d end long = math.max(long, c) end end end pl.zoom = was ns.Refresh() end
  print(("at most %d pieces (%s), a frame %.1f ms (stand-in), %d objects made in all"):format(many, where, long, #all)) end
Eyes.pitch, Eyes.zoom = math.rad(9), 4 Mouse = true Run(200) Mouse = false Dump("low-dm") do local x, y, h = me[1], me[2], facing Stand("if", I[1], I[2]) Eyes.yaw = 2 Eyes.pitch = math.rad(12) Run(200) Dump("low-if") Stand("dm", K[1], K[2]) end for _, o in ipairs(all) do if o.tex and o.tex:find "arrow" and o.vo and o.points.CENTER then assert(math.abs(o.points.CENTER[4]) < UH * .01, "the character is not in the middle") end end Eyes.zoom = 15 Mouse = true Eyes.pitch = math.rad(28) Run(90) Mouse = false
Eyes.pitch = math.rad(28) ns.Changed() ForeverOverlayMapWindow:Show() Dump("camwin") ForeverOverlayMapWindow:Hide()
C_Navigation.HasValidScreenPosition = function() return false end leavingAll = true for _, o in ipairs(all) do if o.scripts.OnEvent and o ~= driver then o.scripts.OnEvent(o, "PLAYER_LEAVING_WORLD") end end
Run(400) assert(not wp and not follow and Off(ns.Camera.yaw, facing) < .01, "no way out when it cannot be measured")
ns.Lie("flat") Run(2) ns.db.turn, ns.db.shift, facing = false, 0, .6 ns.Refresh()
for _, o in ipairs(all) do if o.vo and Vis(o) and not o.bent then for i = 1, 4 do assert(o.vo[i][1] == 0 and o.vo[i][2] == 0, "still bent") end end end
local t = os.clock() for i = 1, 20000 do driver.scripts.OnUpdate(driver, .016) end print(("a frame takes %.4f ms here"):format((os.clock() - t) / 20))
print "ok"
