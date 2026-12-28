-- Where the character is in a dungeon. There no function of the game tells it. But the game still shows its marker over the
-- world for a flight master that is followed, even one far outside, and where those stand is known (ns.flights). So
-- they are followed in turn, unseen, and it is reckoned from where in the world, and turned how, the camera sees them so.
-- The character is before the camera, as far as it is zoomed out. That this can be done was found by the makers of
-- other addons (Dungeon Maps Navigation, MapUtils, One for All); the code here is our own.
local _, ns = ...

local loc = {}                               -- north, west, z: the character's feet; yaw, pitch: the camera's; nil: not known
ns.Locate = loc
local FOV, PIVOT = math.rad(52.98), 2.556    -- as in Camera.lua
local NOISE = .6                             -- points: how far off a reading may be
local sin, cos, abs, max, min, sqrt = math.sin, math.cos, math.abs, math.max, math.min, math.sqrt

local s                                      -- north, west, z (of the point the camera turns about), yaw, pitch, and how fast each changes
local P                                      -- how sure that is: the covariance of the ten
local at                                     -- the time s is for
local seen = {}                              -- while nothing is known: readings { flight master, x, y, time }, the newest last
local node, frames, order, turn              -- the one followed now, for how many frames; all in turn while nothing is known
local bad = 0                                -- readings in a row that did not fit
local pause = 0
local mine = false
local middle                                 -- where to begin: the middle of the dungeon

local Secret = issecretvalue or function() return false end
local function Num(v) if type(v) == "number" and not Secret(v) then return v end end
local function Turn(a) return (a + math.pi) % (2 * math.pi) - math.pi end

local eye, boom = 1, 15                      -- points; yards from the camera to the character
local function Lens()
  local wide = Num(tonumber(GetCVar("cameraFov") or "")) or 90
  eye = UIParent:GetHeight() / 2 / (math.tan(FOV / 2) * math.tan(math.rad(wide) / 2))
  boom = .8782 * (Num(GetCameraZoom()) or 15) + 1.889
end
local function See(n, w, z, h, p, f)         -- where flight master f is seen: points from the middle of the screen
  local ch, sh, cp, sp = cos(h), sin(h), cos(p), sin(p)
  local dn, dw, dz = f[2] - n + boom * cp * ch, f[3] - w + boom * cp * sh, f[4] - z - boom * sp
  local ahead = dn * ch + dw * sh
  local deep = ahead * cp - dz * sp
  if deep < 1 then return end
  return eye * (dn * sh - dw * ch) / deep, eye * (ahead * sp + dz * cp) / deep
end

local J = {}                                 -- how x (1 to 5) and y (6 to 10) change with each of the first five
local function Slopes(a, f)
  local x, y = See(a[1], a[2], a[3], a[4], a[5], f)
  if not x then return end
  for i = 1, 5 do
    local d = i < 4 and .5 or 2e-4
    local p, q = See(a[1] + (i == 1 and d or 0), a[2] + (i == 2 and d or 0), a[3] + (i == 3 and d or 0), a[4] + (i == 4 and d or 0), a[5] + (i == 5 and d or 0), f)
    if not p then return end
    J[i], J[i + 5] = (p - x) / d, (q - y) / d
  end
  return x, y
end

-- From nothing: the place and the turn that fit all the readings best, least squares by steps from a first guess.
-- base: the middle of the dungeon, or where the character was last; sure: how far off that may be.
-- Gives them and by how much they miss.
local FAR, NEAR = { 500, 500, 150, 9, 1 }, { 40, 40, 15, 9, 1 }
local base, sure = nil, FAR
local M, V = {}, {}
for i = 1, 5 do M[i] = {} end
local function Miss(a)
  local sum = 0
  for _, r in ipairs(seen) do
    local x, y = See(a[1], a[2], a[3], a[4], a[5], r[1])
    if not x then return math.huge, math.huge end
    sum = sum + (x - r[2]) ^ 2 + (y - r[3]) ^ 2
  end
  local all = sum
  for i = 1, 3 do all = all + ((a[i] - base[i]) / sure[i]) ^ 2 end
  return all, sqrt(sum / #seen)
end
local function Fit(q)
  local cost, miss = Miss(q)
  if cost == math.huge then return end
  local damp = 1e-3
  for _ = 1, 25 do
    for i = 1, 5 do
      V[i] = i < 4 and (base[i] - q[i]) / sure[i] ^ 2 or 0
      for k = 1, 5 do M[i][k] = i == k and 1 / sure[i] ^ 2 or 0 end
    end
    for _, r in ipairs(seen) do
      local x, y = Slopes(q, r[1])
      if not x then return end
      for i = 1, 5 do
        V[i] = V[i] + J[i] * (r[2] - x) + J[i + 5] * (r[3] - y)
        for k = 1, 5 do M[i][k] = M[i][k] + J[i] * J[k] + J[i + 5] * J[k + 5] end
      end
    end
    for i = 1, 5 do M[i][i] = M[i][i] * (1 + damp) end
    for c = 1, 5 do                          -- it is symmetric and has only positive weights: no change of rows is needed
      for i = c + 1, 5 do
        local g = M[i][c] / M[c][c]
        for k = c, 5 do M[i][k] = M[i][k] - g * M[c][k] end
        V[i] = V[i] - g * V[c]
      end
    end
    local try, step = {}, {}
    for i = 5, 1, -1 do
      local sum = V[i]
      for k = i + 1, 5 do sum = sum - M[i][k] * step[k] end
      step[i] = sum / M[i][i]
      try[i] = q[i] + step[i]
    end
    try[5] = max(-1.4, min(1.5, try[5]))
    local c, m = Miss(try)
    if c < cost then
      local little = cost - c < cost * 1e-5
      q, cost, miss, damp = try, c, m, damp * .1
      if little then break end
    else damp = damp * 10 if damp > 1e7 then break end end
  end
  return q, miss
end

-- Then each reading betters what is known by as much as it can tell (a Kalman filter): standing still, it gets ever surer.
local G, H = {}, {}
local function Better(off, first, noise)     -- off: seen minus expected; its slopes are J[first + 1 ...]
  local sum = noise * noise
  for i = 1, 10 do
    local g = 0
    for k = 1, 5 do g = g + P[i][k] * J[first + k] end
    G[i] = g
  end
  for k = 1, 5 do sum = sum + J[first + k] * G[k] end
  for i = 1, 10 do s[i] = s[i] + G[i] * off / sum end
  for i = 1, 10 do for k = i, 10 do
    local v = P[i][k] - G[i] * G[k] / sum
    P[i][k], P[k][i] = v, v
  end end
end
local function Loose(i, by) P[i][i] = P[i][i] + by end
local function Hold(i)                       -- this speed is none, surely
  s[i] = 0
  for k = 1, 10 do P[i][k], P[k][i] = 0, 0 end
end
local walks                                  -- whether the character moved at the last reading; nil: not told
local function Pass(t)                       -- time goes by
  local v = GetUnitSpeed and Num((GetUnitSpeed("player")))
  local falls = IsFalling and IsFalling()
  if Secret(falls) then falls = false end
  local moves = v == nil or v > 0 or falls
  if moves and not walks then
    local o = max(v or 0, 7) ^ 2 / 2
    s[6], s[7] = .8 * (v or 5) * cos(s[4]), .8 * (v or 5) * sin(s[4]) -- likely where the camera looks
    Loose(6, o) Loose(7, o) Loose(8, 9)
  elseif not moves then Hold(6) Hold(7) Hold(8) end
  walks = moves
  for i = 1, 5 do s[i] = s[i] + s[i + 5] * t end
  for i = 1, 5 do for k = 1, 10 do P[i][k] = P[i][k] + t * P[i + 5][k] end end
  for i = 1, 5 do for k = 1, 10 do P[k][i] = P[k][i] + t * P[k][i + 5] end end
  if moves then Loose(6, 60 * t) Loose(7, 60 * t) Loose(8, 20 * t) end
  local hand = IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton"))
  local free = hand and 6 or moves and 1 or .05
  Loose(9, free * t) Loose(10, free * t)
  local slow = 1 - min(1, t * 2)             -- what does not go on turning, stops
  if not hand then for i = 9, 10 do
    s[i] = s[i] * slow
    for k = 1, 10 do P[i][k] = P[i][k] * slow P[k][i] = P[k][i] * slow end
  end end
  -- how fast it goes is told, only not where to
  local fast = sqrt(s[6] ^ 2 + s[7] ^ 2)
  if v and v > 0 and fast > 2 and P[6][6] + P[7][7] < 12 then
    for i = 1, 10 do H[i] = (P[i][6] * s[6] + P[i][7] * s[7]) / fast end
    local sum, off = .25 + (H[6] * s[6] + H[7] * s[7]) / fast, v - fast
    for i = 1, 10 do s[i] = s[i] + H[i] * off / sum end
    for i = 1, 10 do for k = 1, 10 do P[i][k] = P[i][k] - H[i] * H[k] / sum end end
  end
end
local function Wide() return sqrt(max(0, P[1][1]) + max(0, P[2][2])) end -- how far off the place may be
local function Forget()
  s, P, bad, seen, walks = nil, nil, 0, {}, nil
  base, sure = middle, FAR
end
local lost = 0                               -- when it was last lost, and is sought near the last place first
local function Lose(now)
  Forget()
  if loc.north then base, sure, lost = { loc.north, loc.west, loc.z + PIVOT }, NEAR, now end
end

local function Begin()                       -- which way it looks: first tried all round from the middle, then the best few are fitted
  local tries = {}
  for i = 0, 71 do
    local least, one = math.huge, nil
    for k = 0, 6 do
      local a = { base[1], base[2], base[3], i * math.pi / 36, k * .1 }
      local all = Miss(a)
      if all < least then least, one = all, a end
    end
    if one then tries[#tries + 1] = { least, one } end
  end
  table.sort(tries, function(a, b) return a[1] < b[1] end)
  local best, least, other
  for i = 1, min(6, #tries) do
    local q, miss = Fit(tries[i][2])
    if q then
      if not least or miss < least - .01 then
        if best and (best[1] - q[1]) ^ 2 + (best[2] - q[2]) ^ 2 > 900 then other = least end
        best, least = q, miss
      elseif (best[1] - q[1]) ^ 2 + (best[2] - q[2]) ^ 2 > 900 then other = min(other or miss, miss) end
    end
  end
  if not best or least > 8 or other and other < least * 3 + 2 then return end -- two places that fit: more must be seen
  s, P = best, {}
  for i = 6, 10 do s[i] = 0 end
  for i = 1, 10 do P[i] = {} for k = 1, 10 do P[i][k] = i == k and (i < 4 and sure[i] ^ 2 or i < 6 and 1 or 0) or 0 end end
  for _, r in ipairs(seen) do
    if Slopes(best, r[1]) then Better(0, 0, NOISE + least) Better(0, 5, NOISE + least) end
  end
  at, bad, walks = seen[#seen][4], 0, false
  seen = {}
  return true
end
local tried = 0
local function Reckon(r)                     -- a new reading
  if not s then
    seen[#seen + 1] = r
    while r[4] - seen[1][4] > 6 do table.remove(seen, 1) end
    if #seen < 5 or r[4] - tried < .2 then return end
    tried = r[4]
    local all, late = seen, {}               -- the camera may have turned meanwhile: the last second alone, then all
    for _, q in ipairs(all) do if r[4] - q[4] < 1 then late[#late + 1] = q end end
    seen = late
    if #late >= 5 and Begin() then return end
    seen = all
    if #late < #all and Begin() then seen = {} end
    return
  end
  Pass(max(0, r[4] - at))
  at = max(at, r[4])
  local x, y = Slopes(s, r[1])
  if not x then bad = bad + 1 if bad > 12 then Lose(r[4]) end return end
  local a, b = NOISE ^ 2, NOISE ^ 2          -- how far off it may be, as far as is known
  for i = 1, 5 do for k = 1, 5 do a = a + J[i] * J[k] * P[i][k] b = b + J[i + 5] * J[k + 5] * P[i][k] end end
  local far = (r[2] - x) ^ 2 / a + (r[3] - y) ^ 2 / b
  if far > 16 then                           -- something changed: it turned, or began to walk
    bad = bad + 1
    if bad > 12 then return Lose(r[4]) end
    Loose(4, .001 + ((r[2] - x) / eye) ^ 2) Loose(5, .001 + ((r[3] - y) / eye) ^ 2) Loose(9, 1) Loose(10, .5)
    if walks then Loose(6, 25) Loose(7, 25) Loose(8, 9) Loose(1, bad) Loose(2, bad) Loose(3, bad) end
  else bad = 0 end
  Better(r[2] - x, 0, NOISE)
  x, y = Slopes(s, r[1])
  if x then Better(r[3] - y, 5, NOISE) end
end

-- Following ---------------------------------------------------------------------
local PIN
local quiet                                  -- what of the game listens to each change of it, and would stutter
local function Hush()
  if quiet or not GetFramesRegisteredForEvent then return end
  quiet = { GetFramesRegisteredForEvent("SUPER_TRACKING_CHANGED") }
  for _, f in ipairs(quiet) do f:UnregisterEvent("SUPER_TRACKING_CHANGED") end
end
local function Speak()
  for _, f in ipairs(quiet or {}) do f:RegisterEvent("SUPER_TRACKING_CHANGED") end
  quiet = nil
end
local function Stop(chosen)
  node, seen = nil, {}
  if not mine then return end
  mine = false
  if not chosen then C_SuperTrack.ClearSuperTrackedMapPin() end
  Speak()
  ns.Camera.GiveBack(chosen)
end
function loc.Rest()
  Stop()
  loc.north = nil
  Forget()
  base = nil
end
local function Follow(f)
  node, frames, f.asked = f, 0, GetTime()
  C_SuperTrack.SetSuperTrackedMapPin(PIN, f[1])
end

local function InView(f, a, room)
  local x, y = See(a[1], a[2], a[3], a[4], a[5], f)
  return x and abs(x) < UIParent:GetWidth() / 2 * room and abs(y) < UIParent:GetHeight() / 2 * room and x, y
end
local function Next(now)
  if s then                                  -- the one in view that would tell most of the place
    local best, most
    local room = bad > 1 and .7 or .92
    for _, f in ipairs(ns.flights) do
      if f ~= node and (f.dead or 0) < now and InView(f, s, room) and Slopes(s, f) then
        local worth = 0
        for first = 0, 5, 5 do
          local sum, n, w = NOISE ^ 2, 0, 0
          for i = 1, 5 do
            local g = 0
            for k = 1, 5 do g = g + P[i][k] * J[first + k] end
            sum = sum + g * J[first + i]
            if i == 1 then n = g elseif i == 2 then w = g elseif i > 3 then worth = worth + g * g * 100 / (sum + 1) end
          end
          worth = worth + (n * n + w * w) / sum
        end
        if not most or worth > most then best, most = f, worth end
      end
    end
    if best then return best end
  end
  local last = seen[#seen]
  if last and now - last[4] < .8 then        -- nothing known: those that lie the way the last one seen does
    local to = math.atan2(last[1][3] - base[2], last[1][2] - base[1])
    local best, least
    for _, f in ipairs(order) do
      if now - (f.asked or 0) > .7 then
        local off = abs(Turn(math.atan2(f[3] - base[2], f[2] - base[1]) - to))
        if off < 1 and (not least or off < least) then best, least = f, off end
      end
    end
    if best then return best end
  end
  turn = (turn or 0) % #ns.flights + 1       -- or all of them, those of all sides in turn
  return order[turn]
end

-- Another addon that does the same: both together would spoil it, so its place is taken.
local function Others()
  local a = type(D4_InstancePos) == "table" and D4_InstancePos.pos
  if type(a) == "table" and a.active == true then
    local f = a.fix
    if type(f) == "table" and f.valid == true then return true, Num(f.x), Num(f.y), Num(f.z) end
    return true
  end
  local b = DungeonNavLocator
  if type(b) == "table" and type(b.IsRunning) == "function" and type(b.Get) == "function" then
    local ok, runs = pcall(b.IsRunning)
    if ok and runs == true then
      local fine, x, y, z = pcall(b.Get)
      if fine then return true, Num(x), Num(y), Num(z) end
      return true
    end
  end
end

-- Each frame in a dungeon there is a map of. start: north, west, height of its middle.
function loc.Step(elapsed, start)
  pause = max(0, pause - elapsed)
  local theirs, n, w, z = Others()
  if theirs then
    Stop()
    if n and w then loc.north, loc.west, loc.z, loc.yaw, loc.pitch = n, w, z or start[3], nil, nil end
    return loc.north
  end
  if not (C_Navigation and C_SuperTrack and C_SuperTrack.SetSuperTrackedMapPin and Enum.SuperTrackingMapPinType) then return end
  PIN, middle = Enum.SuperTrackingMapPinType.TaxiNode, start
  if WorldMapFrame and WorldMapFrame:IsShown() then pause = max(pause, .3) end -- there the player may choose what to follow
  if mine and node then
    local kind, id = C_SuperTrack.GetSuperTrackedMapPin()
    if kind ~= PIN or id ~= node[1] then     -- the player has chosen something
      Stop(C_SuperTrack.GetHighestPrioritySuperTrackingType() ~= nil)
      pause = 2
    end
  end
  if pause > 0 then Stop() return loc.north end
  if not order then                          -- those near each other far apart in the list
    order = {}
    for _, f in ipairs(ns.flights) do order[#order + 1] = f end
    table.sort(order, function(a, b)
      local x, y = a[1] * 37 % 101, b[1] * 37 % 101
      return x < y or x == y and a[1] < b[1]
    end)
  end
  Lens()
  local now = GetTime()
  if sure == NEAR and not s and now - lost > 5 then base, sure = middle, FAR end
  base = base or middle
  if not mine then
    ns.Camera.Borrow()
    mine = true
    Hush()
    Follow(Next(now))
    return loc.north
  end
  frames = frames + 1
  local calm = s and bad == 0 and not walks and Wide() < 1.5
  if frames >= (calm and 6 or 2) then        -- it is shown in its place from the second frame on
    local f = C_Navigation.GetFrame()
    local held = C_Navigation.WasClampedToScreen()
    local valid = C_Navigation.HasValidScreenPosition()
    local x, y
    if f then x, y = f:GetCenter() end
    if Secret(held) or Secret(valid) or Secret(x) then -- not told in a fight: the last place stays
      Stop()
      pause = 2
      Forget()
      return loc.north
    end
    if x and y and valid and not held then
      local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
      -- a frame ago
      Reckon({ node, x * k - UIParent:GetWidth() / 2, y * k - UIParent:GetHeight() / 2, now - elapsed })
    elseif s then
      node.dead = now + .5
      if InView(node, s, .85) then           -- it should have been seen
        bad = bad + 1
        Loose(4, .003) Loose(9, 1)
      end
      if bad > 12 or Wide() > 60 then Lose(now) end
    end
    Follow(Next(now))
  end
  if s and Wide() < (loc.north and 25 or 7) then -- between two readings it goes on as it went
    local t = min(.3, now - at)
    loc.north, loc.west, loc.z = s[1] + s[6] * t, s[2] + s[7] * t, s[3] + s[8] * t - PIVOT
    loc.yaw, loc.pitch, loc.speed = Turn(s[4] + s[9] * t), s[5] + s[10] * t, sqrt(s[6] ^ 2 + s[7] ^ 2)
    loc.way = loc.speed > 3 and math.atan2(s[7], s[6]) or loc.way -- the way it walks, as a facing
  end
  return loc.north
end
