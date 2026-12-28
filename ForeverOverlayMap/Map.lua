-- The map over the game: the character in the middle, north up, everything else moves under it.
-- Tiles hang on one small frame, the canvas; only the canvas is moved each frame.
local addon, ns = ...

local PATH = "Interface\\AddOns\\" .. addon .. "\\"
ns.ART = PATH .. "Art\\"
local MID = 32 * 1600 / 3                    -- the game's zero, in our yards east and south
local TEXELS = 254                           -- of its level a tile covers
local TALL = 1756                            -- the zoom is pixels a yard on a screen so tall
local ZOOM_MIN, ZOOM_MAX, ZOOM_STEP = .2, 8, 1.25
local LANDS = { [0] = "ek", [1] = "kal", [2991] = "zep" } -- by the game's number of the world
local CITIES = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true } -- the same, of all cities
local FEW = { flight = true, inn = true }    -- what there are icons of out of the cities, else there are dozens
local ROOFED = { [1455] = "if", [1458] = "uc" } -- cities under a roof, by the game's number of their map

local Secret = issecretvalue or function() return false end
local function Num(v) if type(v) == "number" and not Secret(v) then return v end end

local view = CreateFrame("Frame", nil, UIParent) -- what shows of the map
view:SetFrameStrata("BACKGROUND")
view:SetFrameLevel(0)
view:EnableMouse(false)
view:SetPoint("CENTER")
view:Hide()
ns.view, ns.laid = view, 0                   -- laid: how often the map was moved, for Goals.lua
local dim = view:CreateTexture(nil, "BACKGROUND")
dim:SetAllPoints()
dim:SetColorTexture(.03, .04, .06, 1)

local canvas = CreateFrame("Frame", nil, view)
canvas:SetSize(1, 1)
canvas:SetPoint("CENTER")
canvas:EnableMouse(false)
-- Names and icons hang on this. The game draws letters on whole pixels: hung on the canvas, each would leap to the next
-- pixel at its own moment as the map slides, and they would tremble. This is moved by whole pixels, all of them at once.
local pins = CreateFrame("Frame", nil, view)
pins:SetSize(1, 1)
pins:SetPoint("CENTER")
pins:EnableMouse(false)
local fade = canvas:CreateMaskTexture()      -- the map ends softly before the edge of the view
fade:SetTexture(PATH .. "Art\\fade", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
fade:SetAllPoints(view)
dim:AddMaskTexture(fade)

local top = CreateFrame("Frame", nil, view)  -- the arrow stands still
top:SetAllPoints()
top:SetFrameLevel(5)
top:EnableMouse(false)
local arrow = top:CreateTexture(nil, "OVERLAY")
arrow:SetTexture(PATH .. "Art\\arrow")
arrow:SetSize(26, 26)
arrow:SetPoint("CENTER")

-- Tiles ---------------------------------------------------------------------
local pool, live = {}, {}                    -- textures not in use; in use by "layer kind x_y"
local places = {}                            -- of a leaning map, where its tiles are seen: see Bend
local watch                                  -- while /fom cpu measures: by part { milliseconds, times, the longest }
local perPoint = 1                           -- pixels of the screen a point
local space, place, level, scale = nil, nil, nil, 1  -- the map shown, "out" or "inn", its level, points a yard
local X, Y = 0, 0                            -- the character, yards from the map's corner
local OX, OY = 0, 0                          -- the place the canvas is hung by: near, for a continent is too wide for exact numbers

local function Free(key)
  local t = live[key]
  live[key] = nil
  if t.id then places[t.id], t.id = nil, nil end
  t.on = false
  t:Hide()
  pool[#pool + 1] = t
  for _, piece in ipairs(t.pieces or {}) do piece.on = false piece:Hide() piece.gx = nil pool[#pool + 1] = piece end
  t.pieces, t.gx = nil, nil
end
local function FreeAll() for key in pairs(live) do Free(key) end end

local function New()
  local t = table.remove(pool)
  if t then
    if t.bent then
      t.bent = false
      for i = 1, 4 do t:SetVertexOffset(i, 0, 0) end
    end
    t.far, t.grid = nil, nil
    return t
  end
  t = canvas:CreateTexture()
  t:AddMaskTexture(fade)
  -- as it lies, not pulled to whole pixels: else the map shivers as it moves, and tiles part
  if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) t:SetTexelSnappingBias(0) end
  return t
end

-- The map turned with the character, or leaning back as if it lay on the ground: then nothing hangs on the canvas,
-- the corners of every tile are put where they are seen. A picture on a square with its corners
-- pulled is only straight if the square is small, so near the eye tiles are cut in pieces: see Lay.
local bent = false                           -- whether so
-- A flat map that turns is in pieces as well, but walking does not change how they lie: then the canvas they hang on
-- is moved whole, as for a map that does not turn. They are laid anew for a turn, or ROOM points from where they were.
local slid = false                           -- whether so
local ROOM = 64
local BX, BY, BA = 0, 0, 0                   -- where and at what turn the pieces were laid
local C, S, CT, ST = 1, 0, 1, 0              -- of the turn and of the lean
local pinX, pinY = 0, 0                      -- where the pins are, points from the middle of the view
local function Whole(a) return math.floor(a * perPoint + .5) / perPoint end -- on a pixel
-- A map that does not lean is moved by whole pixels, and the pins with it: so nothing on it moves against anything else.
-- The pins are reckoned from the place the canvas was first hung by, not from where the pieces were last laid: so the
-- names keep their numbers when the map is laid anew. sure: the pieces were laid anew, the canvas is to be hung again.
local function Hang(sure)
  local x, y = 0, 0
  if slid or not bent then
    local a, b = (OX - X) * scale, (Y - OY) * scale
    x, y = Whole(a * C + b * S), Whole(b * C - a * S)
  end
  if x == pinX and y == pinY and not sure then return end
  pinX, pinY = x, y
  pins:SetPoint("CENTER", view, "CENTER", x, y)
  if slid then                               -- its pieces lie about another place
    local a, b = (BX - OX) * scale, (OY - BY) * scale
    x, y = x + a * C + b * S, y + b * C - a * S
  end
  canvas:SetPoint("CENTER", view, "CENTER", x, y)
end
local halfW, halfH, eye, reach = 1, 1, 1, 1  -- half the view; the eye's distance; how far the map is drawn; in points
local base = 0                               -- the character over the middle of the view, points
local facing, aim = 0, 0                     -- the character's; what is up on the map
local function See(x, y)                     -- yards from the map's corner -> points from the middle, right and up; nil: behind the eye
  local a, b = (x - X) * scale, (Y - y) * scale
  local p, q = a * C + b * S, b * C - a * S
  if ST == 0 then return p, q, 1 end
  local w = 1 + q * ST / eye
  if w < .25 then return end
  return p / w, (base + q * CT) / w, w
end
-- Where a goal is seen, points from the middle of the view; if that is not well within the view, where the way to it leaves an
-- ellipse in the view, and that way's angle on the screen. The ellipse keeps clear of what the game has at the edges.
local WIDE, HIGH = .71, .62                  -- its halves, parts of the view's
function ns.Toward(u, v)                     -- yards east and south from the corner of the world
  if not space then return end
  local rx, ry = halfW * WIDE, halfH * HIGH
  local a, b = (u - space.u - X) * scale, (Y - v + space.v) * scale
  local p, q = a * C + b * S, b * C - a * S
  local w = 1 + q * ST / eye
  if w >= .25 then
    local x, y = p / w, (base + q * CT) / w
    if x * x / rx / rx + y * y / ry / ry <= 1 then
      if slid or not bent then               -- it rides on the map, by whole pixels
        a, b = (u - space.u - OX) * scale, (OY - v + space.v) * scale
        x, y = pinX + Whole(a * C + b * S), pinY + Whole(b * C - a * S)
      end
      return x, y
    end
  end
  q = q * (CT - base * ST / eye)             -- a straight way on the ground is straight on the screen: so it sets out
  local from = math.max(-ry / 2, math.min(ry / 2, base))
  local k, m, n = p * p / rx / rx + q * q / ry / ry, from * q / ry / ry, from * from / ry / ry - 1
  if k == 0 then return end
  local t = (math.sqrt(m * m - k * n) - m) / k
  return t * p, from + t * q, math.atan2(q, p)
end
local function Angles()
  local db, cam = ns.db, ns.Camera
  aim, base, eye, CT, ST = 0, 0, UIParent:GetHeight(), 1, 0
  if db.lie == "camera" then
    aim, eye, CT, ST = cam.yaw, cam.eye, math.sin(cam.pitch), math.cos(cam.pitch)
    -- The character is always at the height chosen, not at their feet: with the camera low or near those are at the
    -- bottom of the screen. It is the same as to slide the map over the ground, so it still lies on it.
    base = math.min(db.height * UIParent:GetHeight(), eye * CT / ST * .5) -- and well under the horizon
  else
    if db.turn then aim = facing end
    if db.lie == "fixed" then CT, ST = math.cos(math.rad(db.tilt)), math.sin(math.rad(db.tilt)) end
  end
  C, S = math.cos(aim), math.sin(aim)
  reach = math.max(halfW, halfH) * 1.02
  if ST > 0 then                             -- to where the upper edge of the view is on the map, but not to the horizon
    local rest = CT - halfH * ST / eye
    reach = math.max(reach, math.min(rest > 0 and (halfH - base) / rest * 1.3 or math.huge, halfH * 3.5))
  end
end

-- The arrow: in the middle; by the camera, lying on the ground.
local laid = false
local function Point()
  if ns.db.lie ~= "camera" then
    if laid then
      laid = false
      arrow:ClearAllPoints()
      arrow:SetPoint("CENTER")
      for i = 1, 4 do arrow:SetVertexOffset(i, 0, 0) end
    end
    arrow:SetRotation(ns.db.turn and 0 or facing)
    return
  end
  if not laid then arrow:SetRotation(0) end
  laid = true
  arrow:SetPoint("CENTER", view, "CENTER", 0, base)
  local c, s = math.cos(facing - aim), math.sin(facing - aim)
  for i = 1, 4 do                            -- upper left, lower left, upper right, lower right
    local x, y = i < 3 and -13 or 13, i % 2 == 1 and 13 or -13
    local p, q = (x * c - y * s) * 1.5, (x * s + y * c) * 1.5
    local w = 1 + q * ST / eye
    arrow:SetVertexOffset(i, p / w - x, (base + q * CT) / w - base - y)
  end
end

-- A picture's alpha and its colour's are one number in the game: it is always set here, whole.
local function Tint(t)
  local p, l = ns.db[place], t.ofLayer
  local own = p.layers[l.key]
  local c = t.ofKind == "l" and own.lineColor or own.fillColor
  local a = math.min(1, t.ofKind == "l" and p.line * l.k or p.fill * l.f) * (t.far or 1)
  t:SetVertexColor(c[1], c[2], c[3], a)
  for _, piece in ipairs(t.pieces or {}) do piece:SetVertexColor(c[1], c[2], c[3], a) end
end

-- Whether a tile may be seen before the tiles are looked through again: a turn of TURNED or a tenth of a tile later.
local TURNED = .2
local function Near(x, y, yards)
  local a, b = ((x + .5) * yards - X) * scale, (Y - (y + .5) * yards) * scale
  local p, q = a * C + b * S, b * C - a * S
  local room = yards * scale * .85 + math.sqrt(p * p + q * q) * TURNED
  local low = (halfH + base) / (CT + halfH * ST / eye) -- how far the view goes towards the eye
  return q > -low - room and q < reach * 1.08 + room and math.abs(p) < halfW * math.max(.3, 1 + q * ST / eye) + room
end

local function Dress(t)
  t:SetDrawLayer(t.ofKind == "f" and "BACKGROUND" or "BORDER", t.ofPlace)
  if t.file then t:SetTexture(t.file, "CLAMP", "CLAMP") else t:SetTexture(PATH .. (t.sea and "Art\\sea.png" or "Art\\full"), "CLAMP", "CLAMP") end
  t:ClearAllPoints()
  t.hung, t.which = nil, nil
end

-- Which parts of a tile have anything drawn: by the number Lay gives a square, true or false; nil: all may have.
-- Most of a tile of roads is empty, and each square laid costs.
local grids = setmetatable({}, { __mode = "v" })
local function Grid(L, layer, row, x, y)
  local m = ns.masks[space.key]
  m = m and m[L.name]
  m = m and m[layer]
  m = m and m[y]
  if not m then return end
  local _, n = row:sub(1, x):gsub("1", "")   -- of the tiles with a picture in this row, which
  local hex = m:sub(n * 4 + 1, n * 4 + 4)
  local g = grids[hex]
  if g then return g end
  local bits = tonumber(hex, 16)
  if not bits then return end
  g = { [0] = true, false, false, false, false }
  for v = 0, 3 do
    for u = 0, 3 do
      local on = math.floor(bits / 2 ^ (15 - v * 4 - u)) % 2 == 1
      g[5 + v * 4 + u] = on
      if on then g[1 + math.floor(v / 2) * 2 + math.floor(u / 2)] = true end
    end
  end
  grids[hex] = g
  return g
end

-- The sea of a continent ends with its data, in a straight line. So there is some more round it, that goes out softly:
-- Art\sea.png is a quarter of a disc, full in its upper left corner; each tile takes its part of it.
local SEA = 6096                             -- yards, whole tiles of every level
local SEAS = { ek = true, kal = true }
local function Sea(L, rows, x, y)            -- where in the picture such a tile begins and ends; nil: none is there
  if not SEAS[space.key] then return end
  if not L.wide then L.wide, L.tall = #rows[0], #rows + 1 end
  local n = SEA * L.r / TEXELS
  local function Out(a, size)                -- how far out its two sides are, 0 to 1
    if a < 0 then return -a / n, (-a - 1) / n end
    if a >= size then return (a - size) / n, (a - size + 1) / n end
    return 0, 0
  end
  if x >= 0 and y >= 0 and x < L.wide and y < L.tall or x < -n or y < -n or x >= L.wide + n or y >= L.tall + n then return end
  local u0, u1 = Out(x, L.wide)
  local v0, v1 = Out(y, L.tall)
  local function At(a) return (.5 + a * 63) / 64 end
  return { At(u0), At(u1), At(v0), At(v1) }
end

local seen = {}
local function Cover(L, shown)               -- the tiles of one level: { layer, its place among them, "f" or "l", its tiles }
  local yards = TEXELS / L.r                 -- a side of a tile
  local w, h = view:GetWidth() / 2 / scale + yards * .15, view:GetHeight() / 2 / scale + yards * .15
  if bent then w = reach / scale h = w end
  local x0, x1 = math.floor((X - w) / yards), math.floor((X + w) / yards)
  local y0, y1 = math.floor((Y - h) / yards), math.floor((Y + h) / yards)
  for y = y0, y1 do
    for x = x0, x1 do
      if not bent or Near(x, y, yards) then
        local at = x .. "_" .. y
        -- a row of tiles is a string, a letter a tile: 1 it has a picture, 2 it is all full
        for _, one in ipairs(shown) do
          local l, n, kind, row = one[1], one[2], one[3], one[4][y]
          local what = row and x >= 0 and (row:byte(x + 1) or 48) - 48 or 0
          local sea
          if what == 0 and kind == "f" and l.key == "water" then
            local had = live[l.key .. kind .. at]
            if had then sea = had.sea else sea = Sea(L, one[4], x, y) end
            if sea then what = 2 end
          end
          if what > 0 then
            local key = l.key .. kind .. at
            seen[key] = true
            if not live[key] then
              local t = New()
              t.ofLayer, t.ofKind, t.ofPlace, t.side = l, kind, n, yards
              t.file = what ~= 2 and ("%sTiles\\%s\\%s_%s_%s_%s.png"):format(PATH, space.key, L.name, l.key, kind, at) or nil
              t.sea = sea
              t.rim = what == 2 and 0 or kind == "l" and 1 / 256 or .5 / 128
              Dress(t)
              if sea then t:SetTexCoord(sea[1], sea[2], sea[3], sea[4]) else t:SetTexCoord(t.rim, 1 - t.rim, t.rim, 1 - t.rim) end
              if bent then
                t.bent, t.gx, t.gy = true, x, y
                t.grid = t.file and Grid(L, l.key .. kind, row, x, y)
                t.id = ((x + y * 1024) * 8 + L.n) * 2 + (t.file and 1 or 0)
                t.on = false
                t:Hide()                     -- until it is put in its place
              else
                t:SetPoint("TOPLEFT", canvas, "CENTER", (x * yards - OX) * scale, (OY - y * yards) * scale)
                t:SetSize(yards * scale, yards * scale)
                t.on = true
                t:Show()
              end
              Tint(t)
              live[key] = t
            end
          end
        end
      end
    end
  end
end
local function Tiles()
  local p = ns.db[place]
  for key in pairs(seen) do seen[key] = nil end
  for at = level, math.min(level + 1, #space.levels) do -- a layer not cut so fine is taken from the next level
    local L, shown = space.levels[at], {}
    for n, l in ipairs(ns.layers[place]) do
      local own, has = p.layers[l.key], L[l.key]
      if has and (at == level or not space.levels[level][l.key]) then
        if l.f and own.fill and p.fill > 0 and has.f then shown[#shown + 1] = { l, n, "f", has.f } end
        if own.line and p.line > 0 and has.l then shown[#shown + 1] = { l, n, "l", has.l } end
      end
    end
    if #shown > 0 then Cover(L, shown) end
  end
  for key in pairs(live) do if not seen[key] then Free(key) end end
end

-- Where a square of the ground is seen, or its four quarters, if it is large for being so near the eye: into `out`,
-- thirteen numbers a square: which part of the tile it is in, for the grid (0 the whole, 1 to 4 a quarter, 5 to 20
-- a sixteenth); one number for its place in the tile; its corners, as SetVertexOffset wants them for a picture 2 points
-- large in the middle; u, v, part: the square in its tile, 0 to 1.
-- p, q: its upper left corner, points right and ahead of the character; s: its side; whole: a full tile, of one colour.
-- A corner is seen at p / w, (base + q * CT) / w; behind the eye w is below 0, but which side of the view's edge
-- it is on is known without dividing. This is the dearest part of the addon: what is the same for all is reckoned in Bend.
local cut, DEEP = .15, 6                     -- a side seen larger than so much of the eye's distance is cut; so many times at most
local min, max, floor = math.min, math.max, math.floor
local out, used
local K, SK, CK, SY, CY, EDGE, SKEW = 0, 0, 0, 0, 0, 0, 0 -- how w and the height seen change ahead, and along a side of the tile
local wider = 0                              -- so many points past the view's edge are laid too
local function Lay(whole, u, v, part, p, q, s, deep)
  local sS, sC = s * S, s * C
  local pb, pc = p - sS, p + sC              -- lower left; upper right; lower right
  local pd = pb + sC
  local wa, wx, wy = 1 + q * K, s * SK, s * CK
  local wb, wc = wa - wy, wa - wx
  local wd = wb - wx
  local W, H = halfW + wider, halfH + wider
  if p > 0 then
    if p > W * wa and pb > W * wb and pc > W * wc and pd > W * wd then return end
  elseif p < -W * wa and pb < -W * wb and pc < -W * wc and pd < -W * wd then return end
  local ya, yx, yy = base + q * CT, s * SY, s * CY
  local yb, yc = ya - yy, ya - yx
  local yd = yb - yx
  if ya > H * wa and yb > H * wb and yc > H * wc and yd > H * wd then return end
  if ya < -H * wa and yb < -H * wb and yc < -H * wc and yd < -H * wd then return end
  local near = wa                            -- the least of them
  if wb < near then near = wb end
  if wc < near then near = wc end
  if wd < near then near = wd end
  -- by how much a picture in it would be askew is s * s * K / near / near / 8 points: small ones need no cutting
  if near < .02 or not whole and s * EDGE > near and s * s * SKEW > near * near then
    if deep < DEEP then
      local h, m = part / 2, s / 2
      local x, y, mS, mC = u + h, v + h, sS / 2, sC / 2
      deep = deep + 1
      Lay(whole, u, v, h, p, q, m, deep)
      Lay(whole, x, v, h, p + mC, q - mS, m, deep)
      Lay(whole, u, y, h, p - mS, q - mC, m, deep)
      Lay(whole, x, y, h, p + mC - mS, q - mS - mC, m, deep)
      return
    end
    if near < .02 then return end
  end
  local o, n = out, used
  used = n + 13
  o[n + 1] = part == 1 and 0 or part == .5 and 1 + v * 4 + u * 2 or 5 + floor(v * 4) * 4 + floor(u * 4)
  o[n + 2] = u + v * 64 + part * 4096
  wa, wb, wc, wd = 1 / wa, 1 / wb, 1 / wc, 1 / wd
  o[n + 3], o[n + 4], o[n + 5], o[n + 6] = p * wa + 1, ya * wa - 1, pb * wb + 1, yb * wb + 1
  o[n + 7], o[n + 8], o[n + 9], o[n + 10] = pc * wc - 1, yc * wc - 1, pd * wd - 1, yd * wd + 1
  o[n + 11], o[n + 12], o[n + 13] = u, v, part
end
-- All of them. The layers of one place lie alike, so where is reckoned once for them all.
-- Each call into the game costs: it is told only what has changed.
local bends = 0                              -- places: by t.id: { its squares; n: how many numbers, far, bend: when }
local function Bend()
  -- 1.5: a third fewer pieces than with 1, lines near the eye askew by 5 points in the mean, not 3 (0.7.6)
  cut = 1.5 * max(.15, TEXELS / space.levels[level].r * scale / eye * .5) -- close up tiles are large: else there would be thousands of pieces
  K = ST / eye
  SK, CK, SY, CY = S * K, C * K, S * CT, C * CT
  EDGE, SKEW = K / cut, K / 14
  bends = bends + 1
  wider = slid and ROOM or 0
  if slid then
    BX, BY, BA = X, Y, aim
    Hang(true)
  end
  for _, t in pairs(live) do
    local at = places[t.id]
    if not at then at = {} places[t.id] = at end
    if at.bend ~= bends then
      local began = watch and debugprofilestop()
      local side = t.side
      local a, b = (t.gx * side - X) * scale, (Y - t.gy * side) * scale
      at.bend, at.far, used, out = bends, 1, 0, at
      if ST > 0 then                         -- far away the map goes out before it ends, in steps too small to see
        local h = side * scale / 2
        local far = max(0, min(1, (reach - math.sqrt((a + h) * (a + h) + (b - h) * (b - h))) / (reach * .4)))
        at.far = math.floor(far * 32 + .5) / 32
      end
      if at.far > 0 then Lay(not t.file, 0, 0, 1, a * C + b * S, b * C - a * S, side * scale, 0) end
      at.n = used
      if began then watch.sums = watch.sums + debugprofilestop() - began end
    end
    if at.far ~= (t.far or 1) then
      t.far = at.far
      if t.far > 0 then Tint(t) end          -- else it is not drawn at all
    end
    local pieces, count, grid = t.pieces, -1, t.grid -- count: the tile itself is 0
    local Offset = t.SetVertexOffset         -- found once, not four times a square
    for i = 0, at.n - 13, 13 do
      if not grid or grid[at[i + 1]] then
        local o = t
        count = count + 1
        if count > 0 then
          if not pieces then pieces = {} t.pieces = pieces end
          o = pieces[count]
          if not o then
            o = New()
            o.sea = t.sea
            o.ofLayer, o.ofKind, o.ofPlace, o.file, o.gx, o.gy, o.bent = t.ofLayer, t.ofKind, t.ofPlace, t.file, t.gx, t.gy, true
            Dress(o)
            pieces[count] = o
            Tint(t)
          end
        end
        local which = at[i + 2]
        if o.which ~= which then             -- another part of the tile, or new
          o.which = which
          if t.file then
            local r, u, v, part = t.rim, at[i + 11], at[i + 12], at[i + 13]
            local wide = 1 - 2 * r
            o:SetTexCoord(r + u * wide, r + (u + part) * wide, r + v * wide, r + (v + part) * wide)
          elseif t.sea then
            local c, u, v, part = t.sea, at[i + 11], at[i + 12], at[i + 13]
            local across, down = c[2] - c[1], c[4] - c[3]
            o:SetTexCoord(c[1] + u * across, c[1] + (u + part) * across, c[3] + v * down, c[3] + (v + part) * down)
          else o:SetTexCoord(0, 1, 0, 1) end
          if not o.hung then                 -- it hangs in the middle for good, 2 points large; its corners alone are moved
            o.hung = true
            o:SetSize(2, 2)
            o:SetPoint("CENTER", canvas, "CENTER")
          end
        end
        Offset(o, 1, at[i + 3], at[i + 4])
        Offset(o, 2, at[i + 5], at[i + 6])
        Offset(o, 3, at[i + 7], at[i + 8])
        Offset(o, 4, at[i + 9], at[i + 10])
        if not o.on then o.on = true o:Show() end
      end
    end
    if count < 0 and t.on then t.on = false t:Hide() end
    if pieces then
      for i = max(count, 0) + 1, #pieces do
        local o = pieces[i]
        if o.on then o.on = false o:Hide() end
      end
    end
  end
end

-- Names and icons -------------------------------------------------------------
-- All of this map's are made ready once; those that would lie on another are not shown.
local texts, icons, marks = {}, {}, {}       -- made; and those of this map: { region, x, y, "name" or "icon", w, h, aside, up }
local SIZE, ICON = { 17, 14, 12 }, 28
local marksAt = { 0, 0, 0 }                  -- where they were made ready, and how far from there they hold
local inCity = false                         -- the character
local function Marks()
  for _, r in ipairs(texts) do r:Hide() end
  for _, r in ipairs(icons) do r:Hide() end
  marks = {}
  local far = max(reach, halfW, halfH) / scale -- only those not far away: a continent has thousands
  marksAt = { X, Y, far * .2 }
  far = far * 1.2 + 40
  local function In(i) return math.abs(i.x - X) < far and math.abs(i.y - Y) < far end
  if ns.db.icons and scale > .25 then
    local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
    local few = ns.db.few and not inCity and place == "out" and not space.dungeon
    local n = 0
    for _, kind in ipairs(ns.kinds) do
      if ns.db.kinds[kind.key] and (not few or FEW[kind.key]) then
        for _, i in ipairs(space.icons[kind.key] or {}) do
          if In(i) and i.s:find(side, 1, true) and ns.Taught(i) then
            n = n + 1
            local t = icons[n]
            if not t then
              t = canvas:CreateTexture(nil, "ARTWORK")
              if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) t:SetTexelSnappingBias(0) end -- as the tiles: no leaps
              icons[n] = t
            end
            ns.Picture(t, i.k, ICON)
            marks[n] = { t, i.x, i.y, "icon", ICON - 4, ICON - 4, 0, 0, of = i, on = i.on }
          end
        end
      end
    end
    -- those that lie on each other step aside a little
    for _ = 1, 12 do
      for i = 1, n do
        local a = marks[i]
        for k = i + 1, n do
          local b = marks[k]
          local dx, dy = (b[2] - a[2]) * scale + b[7] - a[7], (a[3] - b[3]) * scale + b[8] - a[8]
          if math.abs(dx) < ICON and math.abs(dy) < ICON then
            local r = math.sqrt(dx * dx + dy * dy)
            if r < .5 then dx, dy, r = 1, 0, 1 end
            if r < ICON then
              local push = (ICON - r) / 2 / r
              a[7], a[8], b[7], b[8] = a[7] - dx * push, a[8] - dy * push, b[7] + dx * push, b[8] + dy * push
            end
          end
        end
      end
      for i = 1, n do                        -- never far from the place
        local m = marks[i]
        local r = math.sqrt(m[7] * m[7] + m[8] * m[8])
        if r > ICON then m[7], m[8] = m[7] * ICON / r, m[8] * ICON / r end
      end
    end
  end
  if ns.db.names then
    local n = 0
    for _, i in ipairs(space.names) do       -- the most important come first
      if In(i) and (i.k == 1 or scale > (i.k == 2 and .2 or .45)) then
        n = n + 1
        local t = texts[n]
        if not t then
          t = canvas:CreateFontString(nil, "OVERLAY")
          texts[n] = t
        end
        t:SetFont(STANDARD_TEXT_FONT, SIZE[i.k] or 12, "OUTLINE")
        t:SetText(i.n)
        marks[#marks + 1] = { t, i.x, i.y, "name", Num(t:GetStringWidth()) or #i.n * 7, 15, 0, 0, of = i, on = i.on, up = i.up }
      end
    end
  end
  for _, m in ipairs(marks) do m[1]:ClearAllPoints() end
end

-- Which of them there is room for. One that is shown needs a little less, so that it does not blink as the map turns.
local taken, UPS = {}, { 0, 0, -22, 22 }     -- the room taken: x, y, width, height of each; where a name may go: as it was, then these
local function Room()
  local n = 0
  for _, m in ipairs(marks) do
    local x, y = See(m[2], m[3])
    local was = m.on
    m.on = false
    if x and (not bent or math.abs(x) < halfW * 1.2 and math.abs(y) < halfH * 1.2) then
      x, y = x + m[7], y + m[8]
      local gap, w, h = was and -3 or 1, m[5], m[6]
      for i = 1, m[4] == "name" and 4 or 1 do
        local up = i == 1 and m[4] == "name" and (m.up or 0) or i == 1 and 0 or UPS[i]
        local free = true
        for o = 1, n, 4 do
          if math.abs(x - taken[o]) < (w + taken[o + 2]) / 2 + gap and math.abs(y + up - taken[o + 1]) < (h + taken[o + 3]) / 2 + gap then free = false break end
        end
        if free then
          taken[n + 1], taken[n + 2], taken[n + 3], taken[n + 4] = x, y + up, w, h
          n = n + 4
          m.on, m.up = true, up
          break
        end
      end
    end
    if not m.on then m[1]:Hide() end
    m.of.on, m.of.up = m.on, m.up            -- for when they are made ready anew
  end
end

-- Puts them in their places. They take no mask: they go out towards the edge one by one.
local function Put(all)
  for _, m in ipairs(marks) do
    if m.on then
      local x, y, w = See(m[2], m[3])
      if x then
        -- a leaning map: each where it is seen now. Else they ride on the pins, and are put there only when told to
        if bent and not slid then
          if m[4] == "icon" then m[1]:SetPoint("CENTER", pins, "CENTER", x + m[7], y + m[8])
          else
            -- The game draws letters on whole pixels. Left to it, a name whose place wavers about the middle between two
            -- leaps to and fro: so it is moved here, and only when it is a whole pixel off.
            local a, b, sx, sy = (x + m[7]) * perPoint, (y + m[8] + (m.up or 0)) * perPoint, m.sx, m.sy
            if not sx or math.abs(a - sx) >= 1 or math.abs(b - sy) >= 1 then
              sx, sy = math.floor(a + .5), math.floor(b + .5)
              m.sx, m.sy = sx, sy
              m[1]:SetPoint("CENTER", pins, "CENTER", (sx + .25) / perPoint, (sy + .25) / perPoint) -- a quarter: see below
            end
          end
        elseif all then
          local a, b = (m[2] - OX) * scale, (OY - m[3]) * scale
          -- A name's middle is a quarter of a pixel off a whole one. On a whole one, a name with an odd number of pixels
          -- across would have its edge just between two, and the game would put it now here, now there.
          local off = m[4] == "name" and .25 / perPoint or 0
          m[1]:SetPoint("CENTER", pins, "CENTER", Whole(a * C + b * S + m[7]) + off, Whole(b * C - a * S + m[8] + (m.up or 0)) + off)
        end
        local a, b = x / halfW, y / halfH
        local far = ST > 0 and math.min(1, (reach / eye * ST + 1 - w) * 1.5) or 1
        m[1]:SetAlpha(ns.db[m[4] .. "Alpha"] * math.max(0, math.min(1, far, (.95 - math.sqrt(a * a + b * b)) / .2)))
        m[1]:Show()
      else m[1]:Hide() end
    end
  end
end
local function Paint()                       -- their colours; the game's own pictures keep theirs
  local n, i = ns.db.nameColor, ns.db.iconSet == "line" and ns.db.iconColor or { 1, 1, 1 }
  for _, m in ipairs(marks) do
    if m[4] == "name" then m[1]:SetTextColor(n[1], n[2], n[3]) else m[1]:SetVertexColor(i[1], i[2], i[3]) end
  end
  local c = ns.db.arrowColor
  arrow:SetVertexColor(c[1], c[2], c[3])
  arrow:SetAlpha(ns.db.arrowAlpha)
  ns.goals:SetAlpha(ns.db.goalAlpha)
end

-- The whole -------------------------------------------------------------------
local tilesAt                                -- the place the tiles were last looked through for
function ns.Refresh()                        -- a choice changed
  if not (space and ns.db) then return end
  local p = ns.db[place]
  local tall = Num(select(2, GetPhysicalScreenSize())) or 1080
  local pixels = p.zoom * tall / TALL        -- a yard
  scale = pixels * 768 / tall / UIParent:GetEffectiveScale()
  perPoint = pixels / scale
  OX, OY = X, Y
  local best, miss = 1, math.huge
  for i, l in ipairs(space.levels) do        -- the largest tiles of a land are for a leaning map alone
    local d = math.abs(math.log(pixels / l.r))
    if d < miss and l.r > .2 then best, miss = i, d end
  end
  -- leaning, each square costs: tiles twice as large make a third fewer of them, the lines a little softer
  level = ns.db.lie ~= "flat" and not ns.db.fine and math.min(best + 1, #space.levels) or best
  local w, h = UIParent:GetWidth(), UIParent:GetHeight()
  view:SetSize(w * ns.db.size, h * ns.db.size)
  view:ClearAllPoints()
  view:SetPoint("CENTER", 0, ns.db.lie == "camera" and 0 or h * ns.db.shift)
  halfW, halfH = w * ns.db.size / 2, h * ns.db.size / 2
  bent = ns.db.turn or ns.db.lie ~= "flat"
  slid = bent and ns.db.lie == "flat"
  Angles()
  Point()
  dim:SetAlpha(p.dim)
  dim:SetShown(p.dim > 0)
  FreeAll()
  places = {}
  Tiles()
  tilesAt = { X, Y, aim, CT }
  Hang(true)
  if bent then Bend() end
  Marks()
  Room()
  Paint()                                    -- before Put: a colour sets the alpha too
  Put(true)
  ns.laid = ns.laid + 1
  ns.LookAgain()
end
function ns.Retint()                         -- only a strength or a colour did
  if not space then return end
  for _, t in pairs(live) do Tint(t) end
  dim:SetAlpha(ns.db[place].dim)
end
function ns.Remark()                         -- the same for names, icons, goals and the arrow
  if not space then return end
  Paint()
  Put()
end

-- The map for where the character is: its key, or nil where there is none.
local mapId
local function Where(u, v, world)
  local function In(s) return s and u >= s.u and v >= s.v and u < s.u + s.w and v < s.v + s.h end
  local city = world == 0 and ROOFED[mapId]
  if city and In(ns.spaces[city]) then return city end
  local land = LANDS[world]
  return land and In(ns.spaces[land]) and land or nil
end
function ns.Place() return place or "out" end

-- In a dungeon: the storey the character is on. z: the height of the feet, if it is known.
local function Storey(D, u, v, z)
  local best, least, ground, any
  for _, s in ipairs(D) do
    local x, y = u - s.u, v - s.v
    if x >= 0 and y >= 0 and x < s.w and y < s.h then
      if not s.floor then ground = s
      else
        any = any or s
        if s == space then any = s end
        local cx, cy = math.floor(x / 8), math.floor(y / 8)
        local off
        for dy = -1, 1 do
          local row = s.floor.rows[cy + dy + 1]
          for dx = -1, 1 do                  -- a letter is a height; "!" is no floor; a neighbour counts for less
            local b = row and cx + dx >= 0 and row:byte(cx + dx + 1)
            if b and b > 34 then
              local h = s.floor.low + s.floor.step * (b > 92 and b - 36 or b - 35)
              local o = (z and math.abs(h - z) or 0) + (dx ~= 0 and 1 or 0) + (dy ~= 0 and 1 or 0)
              off = off and min(off, o) or o
            end
          end
        end
        if off then
          if s == space then off = off - 1.5 end -- does not leap to and fro on the stairs
          if not least or off < least then best, least = s, off end
        end
      end
    end
  end
  if ground and (not best or least > 5) then return ground end
  return best or any
end
local function Dungeon()                     -- the storeys of the instance the character is in
  local id = Num((select(8, GetInstanceInfo())))
  return id and ns.dungeons[id], id
end
local hint = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
hint:SetPoint("TOP", UIParent, "TOP", 0, -140)
hint:SetText("Overlay map: looking for your place. Lower the camera and look around slowly.")
hint:Hide()
local searched = 0

-- /fom cpu: what the addon does in ten seconds of play, and how long it takes.
local parts = { "camera", "tiles", "leaning", "names", "goals" }
local function Timed(name, f)
  return function(...)
    if not watch then return f(...) end
    local t = debugprofilestop()
    local a, b, c = f(...)
    local w = watch[name]
    t = debugprofilestop() - t
    w[1], w[2], w[3] = w[1] + t, w[2] + 1, max(w[3], t)
    return a, b, c
  end
end
Tiles, Bend = Timed("tiles", Tiles), Timed("leaning", Bend)
Marks, Room, Put = Timed("names", Marks), Timed("names", Room), Timed("names", Put)
ns.Camera.Step = Timed("camera", ns.Camera.Step)
function ns.Watch()
  watch = { time = 0, frames = 0, moves = ns.Camera.moves, sums = 0 }
  for _, name in ipairs(parts) do watch[name] = { 0, 0, 0 } end
  print("|cffffd100Overlay map:|r measuring for ten seconds: walk and turn as usual.")
end
local function Watched(elapsed)
  watch.time, watch.frames = watch.time + elapsed, watch.frames + 1
  if watch.time < 10 then return end
  local w, squares = watch, 0
  watch = nil
  for _, t in pairs(live) do
    if t.on then squares = squares + 1 end
    for _, o in ipairs(t.pieces or {}) do if o.on then squares = squares + 1 end end
  end
  print(("|cffffd100Overlay map:|r %.0f fps, zoom %.2g, %s%s, %d squares, marker moved %.1f times a second"):format(
    w.frames / w.time, ns.db[ns.Place()].zoom, ns.db.lie, ns.db.fine and " with finer tiles" or "", squares, (ns.Camera.moves - w.moves) / w.time))
  for _, name in ipairs(parts) do
    local p = w[name]
    print(("   %s: %.1f%%, %.0f times a second, longest %.1f ms"):format(name, p[1] / w.time / 10, p[2] / w.time, p[3]))
  end
  print(("   of leaning: %.1f%% finding where the squares are, %.1f%% telling the game"):format(w.sums / w.time / 10, (w.leaning[1] - w.sums) / w.time / 10))
  local wide, tall = GetPhysicalScreenSize()   -- names are put on whole pixels: if they tremble, these numbers tell why
  local x, y = view:GetCenter()
  print(("   screen %s x %s, UI scale %.4f, a point is %.4f pixels, the middle of the map at pixel %.2f, %.2f"):format(
    tostring(Num(wide)), tostring(Num(tall)), UIParent:GetEffectiveScale(), perPoint, (Num(x) or 0) * perPoint, (Num(y) or 0) * perPoint))
end

local driver = CreateFrame("Frame")
local sinceMap, sinceFade, sinceBend = 1, 0, 1
-- A leaning map is laid anew only when it would else lie off the ground by a pixel somewhere in the view:
-- walking with a still camera that is half as often as turning it.
-- (Lua 5.1 lets a function use 60 names from outside, and the driver below is near that: so these are apart.)
local lastX, lastY, lastFacing, lastAim, lastCT, lastBase, lastST
local function Lag()                         -- by how many pixels it lies off now, at most
  if not lastX then return math.huge end
  local dx, dy, turn, spin = X - lastX, Y - lastY, math.abs(aim - lastAim), math.abs(facing - lastFacing)
  if turn > math.pi then turn = 2 * math.pi - turn end
  if spin > math.pi then spin = 2 * math.pi - spin end
  local k = ST / eye
  local nearest = 1 - (halfH + base) / (CT + halfH * k) * k -- at the lower edge of the view the ground is seen so much larger
  local off = math.sqrt(dx * dx + dy * dy) * scale / max(nearest, .3)
    + (turn + math.abs(CT - lastCT) + math.abs(ST - lastST)) * math.sqrt(halfW * halfW + halfH * halfH)
    + math.abs(base - lastBase) + (ns.db.lie == "camera" and spin * 30 or 0) -- the arrow turns alone
  return off * perPoint
end
-- The flat map that turns: whether to move it whole will do, and then it is moved. may: whether it may be laid anew now.
local function Slid(may)
  if not slid then return false end
  local turn = math.abs(aim - BA)
  if turn > math.pi then turn = 2 * math.pi - turn end
  local a, b = (BX - X) * scale, (Y - BY) * scale
  if a * a + b * b > ROOM * ROOM * .8 or may and turn * math.sqrt(halfW * halfW + halfH * halfH) * perPoint >= 1 then return false end
  C, S = math.cos(BA), math.sin(BA)          -- as they were laid: a turn waits for its time, and the names with it
  Hang()
  lastAim = BA                               -- and is not forgotten
  return true
end
local function Laid() lastX, lastY, lastFacing, lastAim, lastCT, lastBase, lastST = X, Y, facing, aim, CT, base, ST ns.laid = ns.laid + 1 end
-- At rest: the character and the camera have not moved for a second. Then the whole is looked at five times a second only.
local REST, GLANCE = 1, .2
local quiet, skipped = 0, 0                  -- seconds without a move; since the last look
local wasNorth, wasWest, wasFacing, wasZoom
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("DISPLAY_SIZE_CHANGED")
driver:RegisterEvent("UI_SCALE_CHANGED")
driver:RegisterEvent("ZONE_CHANGED_NEW_AREA")
driver:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" then
    if name ~= addon then return end
    ns.Load()
    ns.spaces["if"].roof, ns.spaces.uc.roof = true, true
    for _, D in pairs(ns.dungeons) do
      for _, s in ipairs(D) do ns.spaces[s.key], s.dungeon = s, true end
      local s = D[1]
      D.middle = { MID - s.v - s.h / 2, MID - s.u - s.w / 2, s.floor and s.floor.low + 10 or 50 }
    end
    for key, s in pairs(ns.spaces) do
      s.key = key
      local by = {}                          -- the icons by their kind
      for _, i in ipairs(s.icons) do by[i.k] = by[i.k] or {} table.insert(by[i.k], i) end
      s.icons = by
      for n, l in ipairs(s.levels) do l.name, l.n = ("%g"):format(l.r), n end
    end
    ns.Button()
  elseif event == "ZONE_CHANGED_NEW_AREA" then sinceMap = 1
  else ns.Refresh() end
end)
local function Frame(elapsed)
  if watch then Watched(elapsed) end
  if not ns.db.shown then
    if view:IsShown() then view:Hide() end
    hint:Hide()
    ns.Locate.Rest()
    ns.Camera.Rest()
    return
  end
  local north, west, _, world = UnitPosition("player")
  north, west, world = Num(north), Num(west), Num(world)
  local now, near = Num(GetPlayerFacing()), Num(GetCameraZoom())
  if north and west and north == wasNorth and west == wasWest and now == wasFacing and near == wasZoom
    and not IsMouseButtonDown("LeftButton") and not IsMouseButtonDown("RightButton")
    and (ns.db.lie ~= "camera" or ns.Camera.Idle()) then quiet = quiet + elapsed else quiet = 0 end
  wasNorth, wasWest, wasFacing, wasZoom = north, west, now, near
  skipped = skipped + elapsed
  if quiet > REST and skipped < GLANCE then return end
  elapsed, skipped = skipped, 0
  sinceMap, sinceFade = sinceMap + elapsed, sinceFade + elapsed
  if sinceMap > .5 then
    sinceMap = 0
    mapId = Num(C_Map.GetBestMapForUnit("player"))
  end
  local D, key, z
  if north and west then
    D = ns.dungeons[world]                   -- some battlegrounds may tell it
    ns.Locate.Rest()
  else
    D = Dungeon()
    if D then
      north = ns.Locate.Step(elapsed, D.middle)
      west, z = ns.Locate.west, ns.Locate.z
    else ns.Locate.Rest() end
  end
  searched = D and not north and searched + elapsed or 0
  if (searched > 4) ~= hint:IsShown() then hint:SetShown(searched > 4) end
  if D then
    local s = north and Storey(D, MID - west, MID - north, z)
    key = s and s.key
  elseif north and west then key = Where(MID - west, MID - north, world) end
  ns.nowhere = not key and not D
  if not key then
    if view:IsShown() then view:Hide() end
    if not D then ns.Camera.Rest() end
    return
  end
  local s = ns.spaces[key]
  X, Y = MID - west - s.u, MID - north - s.v
  if D and not now then now = ns.Locate.way or ns.Locate.yaw end -- there it is not told either: the way it walks
  facing = now or facing
  if D then
    if ns.db.lie == "camera" then ns.Camera.Take(ns.Locate.yaw or facing, ns.Locate.pitch) end
  elseif ns.db.lie == "camera" then ns.Camera.Step(elapsed, north, west, facing) else ns.Camera.Rest() end
  local city = CITIES[mapId] or false
  if s ~= space or city ~= inCity then
    inCity = city
    space, place = s, s.roof and "inn" or "out"
    ns.Refresh()
    if ns.PlaceChanged then ns.PlaceChanged() end
  end
  if not view:IsShown() then view:Show() end
  arrow:SetShown(now ~= nil)
  sinceBend = sinceBend + elapsed
  -- a leaning map is laid anew only so often: it is much work, at 144 frames a second too much
  if ns.db.lie ~= "flat" and sinceBend < 1 / ns.db.often - elapsed / 2 then return end
  Angles()
  local step, turned = TEXELS / space.levels[level].r * .1, math.abs(aim - tilesAt[3])
  if turned > math.pi then turned = 2 * math.pi - turned end
  if bent then
    if Lag() < 1 then return end           -- the marker's trembling is no move either
    quiet = 0                                -- if it was the camera moving by itself
  else Hang() end
  Point()
  Laid()
  local anew = math.abs(X - tilesAt[1]) > step or math.abs(Y - tilesAt[2]) > step or (bent and (turned > TURNED * .8 or math.abs(CT - tilesAt[4]) > .015))
  if anew then
    tilesAt[1], tilesAt[2], tilesAt[3], tilesAt[4] = X, Y, aim, CT
    Tiles()
  end
  local laid = bent and (anew or not Slid(sinceBend >= 1 / ns.db.often - elapsed / 2))
  if laid then
    sinceBend = 0
    Bend()
  end
  if math.abs(X - marksAt[1]) > marksAt[3] or math.abs(Y - marksAt[2]) > marksAt[3] then
    if (slid or not bent) and max(math.abs(X - OX), math.abs(Y - OY)) > 3000 then return ns.Refresh() end
    Marks()
    Room()
    Paint()
    Put(true)
  end
  local again = sinceFade > (bent and .25 or .1)
  if again then
    sinceFade = 0
    if bent then Room() end
  end
  if slid then                               -- they ride with the map: put anew when it was laid anew, or one made room
    if laid or again then Put(true) end
  elseif bent or again then Put() end
end
local Goals = Timed("goals", function(elapsed) ns.Goals(elapsed) end)
driver:SetScript("OnUpdate", function(_, elapsed)
  if not ns.db then return end
  Frame(elapsed)
  Goals(elapsed)
end)

-- For the keys, the slash command and the window ---------------------------------
function ns.SetZoom(place_, z)
  ns.db[place_].zoom = math.max(ZOOM_MIN, math.min(ZOOM_MAX, z))
  if place_ == place then ns.Refresh() end
end
ns.zoomRange = { ZOOM_MIN, ZOOM_MAX }
function ForeverOverlayMap_Toggle()
  ns.db.shown = not ns.db.shown
  if ns.Changed then ns.Changed() end
end
function ForeverOverlayMap_Zoom(way)
  local p = ns.Place()
  ns.SetZoom(p, ns.db[p].zoom * ZOOM_STEP ^ way)
  if ns.Changed then ns.Changed() end
end
function ForeverOverlayMap_Turn()
  ns.db.turn = not ns.db.turn
  ns.Refresh()
  if ns.Changed then ns.Changed() end
end
function ns.Lie(how)                         -- "flat", "fixed" or "camera"
  ns.db.lie = how
  ns.db.shift = how == "fixed" and -.08 or 0
  if how == "fixed" then ns.db.turn = true end
  ns.Refresh()
  if ns.Changed then ns.Changed() end
end
function ForeverOverlayMap_NextStyle()
  ns.UseStyle((ns.db.style or 0) % #ns.styles + 1)
  ns.Refresh()
  print("|cffffd100Overlay map:|r " .. ns.styles[ns.db.style].name)
  if ns.Changed then ns.Changed() end
end
