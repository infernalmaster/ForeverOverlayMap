-- Where the game's camera looks: its heading and how steeply. No function of the game tells it; but the game shows
-- its waypoint marker over the world, at the height of the character's feet. So for a moment the waypoint is put
-- in a place we know, where the marker is seen tells both angles, and the player's own waypoint is given back.
-- The camera's numbers (FOV, PIVOT, FAR) were measured by Starfall Trail (PxPerfectMike, MIT licence).
local _, ns = ...

local FOV = math.rad(52.98)                  -- from top to bottom, at the game's usual cameraFov of 90
local PIVOT = 2.556                          -- the camera turns about a point so high over the feet, yards
local FAR, NEAREST = .8782, 1.889            -- its distance: FAR * zoom + NEAREST
local HOLD = .6                              -- measured so long after the last sign of its moving, seconds
local LOW, STEEP = math.rad(8), math.rad(88) -- the map is not laid flatter nor steeper
local USUAL = math.rad(25)

local cam = { yaw = 0, pitch = USUAL, eye = 1, moves = 0 } -- what the map uses; eye: points; how often the marker was moved
ns.Camera = cam
local yaw, pitch                             -- as last measured, not smoothed; nil: not known
local probe                                  -- where the marker was put in the last frame, and the character then
local mine, saved                            -- whether the waypoint is ours now; what the player had
local guess                                  -- an answer not yet believed
local lost, waited, holds, pause = 0, 0, 0, 0
local ahead = 0                              -- of the character's facing the camera's heading, kept while not measured
local lastFacing, told

local Secret = issecretvalue or function() return false end
local function Num(v) if type(v) == "number" and not Secret(v) then return v end end
local function Turn(a) return (a + math.pi) % (2 * math.pi) - math.pi end
local function Distance() return FAR * (Num(GetCameraZoom()) or 15) + NEAREST end
local function Eye()
  local wide = Num(tonumber(GetCVar("cameraFov") or "")) or 90
  return UIParent:GetHeight() / 2 / (math.tan(FOV / 2) * math.tan(math.rad(wide) / 2))
end

-- The player's own waypoint and what they follow: kept, and given back ------------------
local function Kind() return C_SuperTrack.GetHighestPrioritySuperTrackingType() end
local hooked = false
local function Borrow()
  if not hooked and SuperTrackedFrame and SuperTrackedFrame.UpdateAlpha then -- our mark is not for the eye
    hooked = true
    hooksecurefunc(SuperTrackedFrame, "UpdateAlpha", function(self) if mine then self:SetAlpha(0) end end)
  end
  local T, kind = Enum.SuperTrackingType, Kind()
  saved = { point = C_Map.GetUserWaypoint(), kind = kind }
  if kind == T.Quest then saved.a = C_SuperTrack.GetSuperTrackedQuestID()
  elseif kind == T.MapPin then saved.a, saved.b = C_SuperTrack.GetSuperTrackedMapPin()
  elseif kind == T.Content then saved.a, saved.b = C_SuperTrack.GetSuperTrackedContent()
  elseif kind == T.Vignette then saved.a = C_SuperTrack.GetSuperTrackedVignette() end
  mine, probe, waited, guess = true, nil, 0, nil
  -- else the game says "you have arrived" at a mark near the character
  if SuperTrackedFrame then SuperTrackedFrame:UnregisterEvent("NAVIGATION_DESTINATION_REACHED") end
end
local function GiveBack(chosen)              -- chosen: the player has just begun to follow something else
  if not mine then return end
  local T, s = Enum.SuperTrackingType, saved
  mine, saved, probe = false, nil, nil
  cam.moves = cam.moves + 1
  if not chosen then C_SuperTrack.SetSuperTrackedUserWaypoint(false) end
  if s.point then C_Map.SetUserWaypoint(s.point) else C_Map.ClearUserWaypoint() end
  if not chosen then
    if s.kind == T.UserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    elseif s.kind == T.Quest and s.a and s.a ~= 0 then C_SuperTrack.SetSuperTrackedQuestID(s.a)
    elseif s.kind == T.MapPin and s.a then C_SuperTrack.SetSuperTrackedMapPin(s.a, s.b)
    elseif s.kind == T.Content and s.a then C_SuperTrack.SetSuperTrackedContent(s.a, s.b)
    elseif s.kind == T.Vignette and s.a then C_SuperTrack.SetSuperTrackedVignette(s.a) end
  end
  if SuperTrackedFrame then SuperTrackedFrame:RegisterEvent("NAVIGATION_DESTINATION_REACHED") end
end

-- A place in the world on a map that takes waypoints.
local sides = {}                             -- by map: north and west of its upper left corner, of its lower right
local function Place(north, west)
  local map = C_Map.GetBestMapForUnit("player")
  for _ = 1, 4 do
    if not Num(map) or map == 0 then return end
    local s = sides[map]
    if s == nil then
      local _, a = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(0, 0))
      local _, b = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(1, 1))
      s = a and b and a.x ~= b.x and a.y ~= b.y and C_Map.CanSetUserWaypointOnMap(map) and { a.x, a.y, b.x, b.y } or false
      sides[map] = s
    end
    if s then
      local x, y = (west - s[2]) / (s[4] - s[2]), (north - s[1]) / (s[3] - s[1])
      if x > 0 and x < 1 and y > 0 and y < 1 then return map, x, y end
    end
    local info = C_Map.GetMapInfo(map)
    map = info and info.parentMapID
  end
end
local function Mark(north, west, heading, far)
  local n, w = north + math.cos(heading) * far, west + math.sin(heading) * far
  local map, x, y = Place(n, w)
  if not map then probe = nil return end
  cam.moves = cam.moves + 1
  C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
  C_SuperTrack.SetSuperTrackedUserWaypoint(true)
  probe = { heading = heading, far = far, distance = Distance(), north = n, west = w }
end
-- Each move of the marker is told to every addon that listens. So it is left where it is as long as it is well in view,
-- and only where it is seen from is reckoned anew. False: it has to be moved.
local function Again(north, west)             -- the same marker, from where the character is now
  local n, w = probe.north - north, probe.west - west
  probe = { heading = math.atan2(w, n), far = math.sqrt(n * n + w * w), distance = Distance(), north = probe.north, west = probe.west, try = probe.try }
end
local function Stay(north, west, least, most)
  if not (probe and probe.x) or math.abs(probe.x) > UIParent:GetWidth() * .3 or math.abs(probe.y) > UIParent:GetHeight() * .47 then return false end
  local n, w = probe.north - north, probe.west - west
  local far = math.sqrt(n * n + w * w)
  if far < least or far > most then return false end
  Again(north, west)
  return true
end

-- Where the marker is seen, points from the middle of the screen; nil: it is not.
local function Seen()
  local f = C_Navigation.GetFrame()
  if not f or not C_Navigation.HasValidScreenPosition() or C_Navigation.WasClampedToScreen() then return end
  local x, y = f:GetCenter()
  x, y = Num(x), Num(y)
  if not (x and y) then return end
  local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
  return x * k - UIParent:GetWidth() / 2, y * k - UIParent:GetHeight() / 2
end
local function Project(h, p, eye)            -- where it would be with such a camera
  local side, on = probe.far * math.sin(h - probe.heading), probe.far * math.cos(h - probe.heading)
  local deep = on * math.cos(p) + probe.distance + PIVOT * math.sin(p)
  if deep < .3 then return end
  return eye * side / deep, eye * (on * math.sin(p) - PIVOT * math.cos(p)) / deep
end
local function Solve(x, y, h, p)             -- Newton's way, from a guess
  local eye = Eye()
  for _ = 1, 12 do
    local a, b = Project(h, p, eye)
    local ah, bh = Project(h + 1e-4, p, eye)
    local ap, bp = Project(h, p + 1e-4, eye)
    if not (a and ah and ap) then return end
    local xh, yh, xp, yp = (ah - a) * 1e4, (bh - b) * 1e4, (ap - a) * 1e4, (bp - b) * 1e4
    local det = xh * yp - xp * yh
    if math.abs(det) < 1e-6 then return end
    local ex, ey = x - a, y - b
    if math.abs(ex) < .01 and math.abs(ey) < .01 then break end
    h = h + math.max(-.5, math.min(.5, (ex * yp - ey * xp) / det))
    p = math.max(-1.4, math.min(1.56, p + math.max(-.3, math.min(.3, (ey * xh - ex * yh) / det))))
  end
  local a, b = Project(h, p, eye)
  if a and math.abs(a - x) < 1 and math.abs(b - y) < 1 and PIVOT + probe.distance * math.sin(p) > -.5 then return Turn(h), p end -- not from under the ground
end

-- How far ahead to put it: so far that the minimap does not show it, if that is seen on the screen.
local function Farthest(p)
  local need = p - (FOV / 2 - math.rad(3))
  if need < .001 then return math.huge end
  local d = Distance()
  return (PIVOT + d * math.sin(p)) / math.tan(need) - d * math.cos(p)
end
local function Beyond()
  local r = C_Minimap and C_Minimap.GetViewRadius and Num(C_Minimap.GetViewRadius())
  local w = Minimap and Num(Minimap:GetWidth())
  if not r or r <= 0 or not w or w <= 0 then return math.huge end
  if GetMinimapShape and GetMinimapShape() ~= "ROUND" then return r * 1.42 + 28 * r / w end
  return r + 28 * r / w
end
local LOOK = { 0, .7, -.7, 1.4, -1.4, 2.1, -2.1, math.pi } -- where to look for the camera, from the facing

function cam.Rest() GiveBack() lost, holds = 0, 0 end
-- What the player has chosen themselves, also while the marker is ours: their waypoint, the quest they follow.
function cam.Own()
  if mine then return saved.point, saved.kind == Enum.SuperTrackingType.Quest and saved.a ~= 0 and saved.a or nil end
  local id = C_SuperTrack and Kind and Kind() == Enum.SuperTrackingType.Quest and C_SuperTrack.GetSuperTrackedQuestID()
  return C_Map.GetUserWaypoint and C_Map.GetUserWaypoint(), id and id ~= 0 and id or nil
end
cam.Borrow, cam.GiveBack = Borrow, GiveBack  -- for Locate.lua, which uses the same marker in dungeons
function cam.Take(h, p)                      -- there it finds the camera too
  cam.yaw, cam.pitch, cam.eye = Turn(h), math.max(LOW, math.min(STEEP, p or USUAL)), Eye()
end

-- Whether nothing is being looked for: then, if nothing moves, it need not be asked each frame.
function cam.Idle() return not guess and lost == 0 and holds == 0 and (yaw or pause > 0) and true or false end

-- Each frame, while the map lies by the camera.
function cam.Step(elapsed, north, west, facing)
  local able = C_Navigation and C_SuperTrack and C_Map.SetUserWaypoint and UiMapPoint and true or false
  pause = math.max(0, pause - elapsed)
  if mine and probe and Kind() ~= Enum.SuperTrackingType.UserWaypoint then
    GiveBack(true)
    pause = 1
  end
  if WorldMapFrame and WorldMapFrame:IsShown() then able = false end -- there the player may set their own
  -- what the marker says
  if mine and probe and able then
    waited = waited + 1
    local x, y
    if waited > 2 then x, y = Seen() end     -- the first may still be of what was followed before
    probe.x, probe.y = x, y
    local h, p
    if x then
      if yaw then h, p = Solve(x, y, yaw, pitch) end
      for _, from in ipairs({ pitch or USUAL, .3, .8, 1.3 }) do -- it leapt, or was not known
        if h then break end
        h, p = Solve(x, y, probe.heading, from)
      end
    end
    -- One sight has sometimes two answers. So one far from what was known, or the first, is only a guess: the marker
    -- is put where that camera looks, and it is believed if it is seen there.
    local function Close(a, b) return a and math.abs(Turn(h - a)) + math.abs(p - b) < .3 end
    if h and (Close(yaw, pitch) or guess and guess.tried and Close(guess.yaw, guess.pitch)) then
      yaw, pitch, lost, ahead, guess = h, p, 0, Turn(h - facing), nil
    elseif guess then                        -- a frame passes before it is seen in the new place
      guess.frames = guess.frames + 1
      if guess.frames > 3 then guess, lost = nil, (math.floor(lost / 3) + 1) * 3 end
    elseif h then guess = { yaw = h, pitch = p, frames = 0 }
    elseif waited > 2 then lost = lost + 1 end
  end
  -- whether to go on
  local moved = lastFacing and math.abs(Turn(facing - lastFacing)) > .0005
  lastFacing = facing
  local dragged = IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")
  if moved or dragged then holds = HOLD end
  if lost > 100 then                         -- two rounds of looking without a sight of it
    GiveBack()
    if not yaw and not told then
      told = true
      print("|cffffd100Overlay map:|r the camera cannot be measured here; the map turns with the character.")
    end
    lost, pause, guess = 0, 5, nil              -- what was known last is kept
  end
  local hidden, farthest = Beyond(), Farthest(pitch or USUAL)
  local free = mine and (saved.kind == nil) or not mine and Kind and able and Kind() == nil
  local wide = hidden + 3 < farthest
  local still = free and wide                -- nobody sees that it is used: measure on
  if able and pause == 0 and (not yaw or holds > 0 or still) then
    if not mine then Borrow() end
    local heading, far = yaw or facing, wide and math.min(hidden + 20, farthest) or math.min(farthest * .7, 60)
    local least, try = wide and hidden + 1 or math.min(5, far * .6), nil
    if guess then
      try = guess
      heading, far, guess.tried = guess.yaw, math.min(Farthest(guess.pitch) * .7, 60), true
    elseif lost > 3 then                       -- each place for three frames, far and near
      local n = math.floor(lost / 3)
      heading = facing + LOOK[math.floor(n / 2) % #LOOK + 1]
      if n % 2 == 1 then far = 6 end
    end
    if not try and (lost > 0 or not yaw) then try = math.floor(lost / 3) end
    if try then                              -- moved once for each try: every move is dear, all who listen to it work
      if probe and probe.try == try then Again(north, west)
      else
        Mark(north, west, heading, far)
        if probe then probe.try = try end
      end
    elseif not Stay(north, west, least, math.max(farthest, 60)) then Mark(north, west, heading, far) end
    if not probe then lost = lost + 1 end
  else GiveBack() end
  holds = math.max(0, holds - elapsed)
  -- what the map gets: smooth when the camera stands, at once when it turns
  local h, p = mine and yaw or facing + ahead, pitch or USUAL
  if not yaw then h = facing end
  p = math.max(LOW, math.min(STEEP, p))
  local function Follow(now, to)
    local d = Turn(to - now)
    return now + d * (1 - math.exp(-elapsed * (4 + 3000 * math.abs(d))))
  end
  cam.yaw, cam.pitch = Turn(Follow(cam.yaw, h)), Follow(cam.pitch, p)
  cam.eye = Eye()
end

local leaving = CreateFrame("Frame")
leaving:RegisterEvent("PLAYER_LEAVING_WORLD")
leaving:RegisterEvent("PLAYER_LOGOUT")
leaving:SetScript("OnEvent", function() ns.Locate.Rest() cam.Rest() yaw, pitch = nil, nil end)
