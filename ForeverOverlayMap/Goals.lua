-- Where the player is going: their waypoint and the quest they follow. In view they stand in their place on the map;
-- out of it at its edge, with a pointer towards them. And whose trainers are shown: the character's own.
local _, ns = ...

local MID = 32 * 1600 / 3                    -- see Map.lua
local SIZE, POINTER, OUT = 38, 26, 32        -- of an icon and of the pointer, how far apart; points
local LOOK, AGAIN = .5, 3                    -- how often it is looked what is followed, and where a quest is, seconds
local GOLD = { 1, .84, .27 }

local Secret = issecretvalue or function() return false end
local function Num(v) if type(v) == "number" and not Secret(v) then return v end end

-- Trainers ------------------------------------------------------------------
-- By the game's numbers of the skills: their names are in the player's language.
local SKILLS = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism", [185] = "Cooking", [186] = "Mining",
  [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [356] = "Fishing", [393] = "Skinning", [129] = "First Aid" }
local mine = {}                              -- the class and the professions learned; weapons and riding are never among them
local function Learned()                     -- true: something has changed
  local now, changed = {}, false
  local _, class = UnitClass("player")
  if class then now[class] = true end
  if GetProfessions and GetProfessionInfo then
    local all = { GetProfessions() }         -- with holes in it
    for i = 1, 7 do
      if all[i] then
        local name, _, _, _, _, _, line = GetProfessionInfo(all[i])
        name = SKILLS[line] or name
        if name then now[name] = true end
      end
    end
  end
  for k in pairs(now) do changed = changed or not mine[k] end
  for k in pairs(mine) do changed = changed or not now[k] end
  mine = now
  return changed
end
function ns.Taught(icon)                     -- whether such a trainer is shown; all else is
  return icon.k ~= "class" and icon.k ~= "profession" or ns.db.allTrainers or icon.c ~= nil and mine[icon.c] == true
end
local skills = CreateFrame("Frame")
skills:RegisterEvent("PLAYER_ENTERING_WORLD")
skills:RegisterEvent("SKILL_LINES_CHANGED")
skills:SetScript("OnEvent", function() if Learned() and ns.db then ns.Refresh() end end)

-- Goals -----------------------------------------------------------------------
local holder = CreateFrame("Frame", nil, ns.view) -- under the character's arrow, over names and icons
holder:SetAllPoints()
holder:SetFrameLevel(4)
holder:EnableMouse(false)
ns.goals = holder                            -- its opacity is set with that of the names and icons, in Map.lua
local function Make()
  local g = { pic = holder:CreateTexture(nil, "ARTWORK"), dots = holder:CreateTexture(nil, "OVERLAY"), pointer = holder:CreateTexture(nil, "ARTWORK") }
  g.pointer:SetTexture(ns.ART .. "pointer")
  g.pointer:SetSize(POINTER, POINTER)
  g.pointer:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
  for _, t in ipairs({ g.pic, g.dots, g.pointer }) do t:Hide() end
  return g
end
local waypoint, quest = Make(), Make()       -- and: north, west, kind (nil: there is none)

local function Dress(g, kind)                -- its picture; anew if another set of icons is chosen
  local set = ns.db.iconSet
  if g.kind == kind and g.set == set then return end
  g.kind, g.set, g.x = kind, set, nil
  if not kind then g.pic:Hide() g.dots:Hide() g.pointer:Hide() return end
  local games = ns.Picture(g.pic, kind, SIZE)
  local c = games and { 1, 1, 1 } or GOLD    -- our outline is white
  g.pic:SetVertexColor(c[1], c[2], c[3])
  g.dotted = kind == "todo" and games and ns.Picture(g.dots, "dots", SIZE / 2) or false
  g.pic:Show()
  g.dots:SetShown(g.dotted)
end

-- A place on one of the game's maps -> north and west in the world the character is in; nil: it is in another.
local function World(map, x, y, world)
  if not (Num(map) and Num(x) and Num(y)) then return end
  local continent, at = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
  if at and continent == world and Num(at.x) and Num(at.y) then return at.x, at.y end
end

-- Where a quest is, as the game's own map shows it: on the map of the zone, else on those it is part of;
-- else the next step of the way there. For an unfinished one that is where its work is, for a finished one who takes it.
local function Find(id, world)
  local L, map = C_QuestLog, C_Map.GetBestMapForUnit("player")
  for _ = 1, 4 do
    if not Num(map) or map == 0 then break end
    for _, q in ipairs(L.GetQuestsOnMap and L.GetQuestsOnMap(map) or {}) do
      if q.questID == id then
        local north, west = World(map, q.x, q.y, world)
        if north then return north, west end
      end
    end
    local info = C_Map.GetMapInfo(map)
    map = info and info.parentMapID
  end
  if L.GetNextWaypoint then
    local at, x, y = L.GetNextWaypoint(id)
    return World(at, x, y, world)
  end
end

local since, found = LOOK, { age = 0 }       -- the quest as last found: id, done, world, age, north, west
local function Look()
  local kinds, point, id = ns.db.kinds, ns.Camera.Own()
  local world = Num((select(4, UnitPosition("player")))) -- in a dungeon the game does not tell it: nothing is shown there
  local kind
  if world and ns.db.icons and kinds.waypoint and point and point.position then
    waypoint.north, waypoint.west = World(point.uiMapID, point.position.x, point.position.y, world)
    if waypoint.north then kind = "waypoint" end
  end
  Dress(waypoint, kind)
  kind = nil
  if world and ns.db.icons and kinds.quest and id and C_QuestLog then
    local done = C_QuestLog.IsComplete(id) or C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id) or false
    local f = found
    f.age = f.age + since
    if f.id ~= id or f.done ~= done or f.world ~= world or f.age >= AGAIN then
      f.id, f.done, f.world, f.age = id, done, world, 0
      f.north, f.west = Find(id, world)
    end
    quest.north, quest.west = f.north, f.west
    if f.north then kind = done and "quest" or "todo" end
  end
  Dress(quest, kind)
end

local function Place(g)
  if not g.kind then return end
  local x, y, way = ns.Toward(MID - g.west, MID - g.north)
  if not x then return end
  if x == g.x and y == g.y and way == g.way then return end
  g.x, g.y, g.way = x, y, way
  g.pic:SetPoint("CENTER", holder, "CENTER", x, y)
  if g.dotted then g.dots:SetPoint("CENTER", holder, "CENTER", x, y) end
  if way then
    g.pointer:SetPoint("CENTER", holder, "CENTER", x + math.cos(way) * OUT, y + math.sin(way) * OUT)
    g.pointer:SetRotation(way - math.pi / 2) -- the picture points up
  end
  g.pointer:SetShown(way ~= nil)
end

local laid                                   -- the map as it lay when they were last put in their places
function ns.Goals(elapsed)                   -- each frame, after the map
  if not ns.view:IsShown() then return end
  since = since + elapsed
  local looked = since >= LOOK
  if looked then
    Look()
    since = 0
  end
  if looked or laid ~= ns.laid then
    laid = ns.laid
    Place(waypoint)
    Place(quest)
  end
end
function ns.LookAgain() since, found.age = LOOK, AGAIN end -- a choice changed
