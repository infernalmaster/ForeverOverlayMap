-- The layers of the map, the ready looks, and what is saved of the player's choices.
local _, ns = ...

-- key, name, colour; k: how strong its line is beside the others', f: its fill beside the others' (none: it has no fill)
ns.layers = {
  out = {
    { key = "rock", name = "Cliffs in cities", color = { .78, .70, .60 }, k = .6 },
    { key = "road", name = "Roads", color = { 1, .80, .43 }, k = 1, f = .9 },
    { key = "water", name = "Water", color = { .38, .75, 1 }, k = 1, f = 1 },
    { key = "house", name = "Houses", color = { 1, 1, 1 }, k = 1, f = 1.05 },
  },
  inn = {
    { key = "other", name = "Other floors", color = { .59, .69, .78 }, k = .6, off = true },
    { key = "step", name = "Steps and ledges", color = { .75, .71, .65 }, k = .6 },
    { key = "floor", name = "Floor and walls", color = { .92, .88, .78 }, k = 1, f = .9 },
    { key = "lava", name = "Lava", color = { 1, .55, .24 }, k = 1, f = 1 },
    { key = "water", name = "Water", color = { .38, .75, 1 }, k = 1, f = 1 },
    { key = "slime", name = "Slime", color = { .59, .86, .24 }, k = 1, f = 1 },
  },
}

-- what there are icons of, the most important first: of two in one place the first is seen
ns.kinds = {
  { key = "flight", name = "Flight master" }, { key = "inn", name = "Innkeeper" }, { key = "bank", name = "Bank" },
  { key = "auction", name = "Auction house" }, { key = "mail", name = "Mailbox" }, { key = "stable", name = "Stable" },
  { key = "repair", name = "Repair" }, { key = "tram", name = "Tram" }, { key = "dungeon", name = "Dungeon" },
  { key = "boss", name = "Boss" }, { key = "boat", name = "Boat" }, { key = "zeppelin", name = "Zeppelin" }, { key = "portal", name = "Portal" }, { key = "lift", name = "Lift" }, { key = "class", name = "Class trainer" },
  { key = "profession", name = "Professions" }, { key = "vendor", name = "Vendor" },
  { key = "food", name = "Food and drink" }, { key = "reagent", name = "Reagents" },
}

-- line, fill: strength, 0 to 1 (a pair: outdoors, indoors); white: how much white is in the lines, pale: in the fills;
-- dim: the game darkened under the map; only: the one layer that is filled
ns.styles = {
  { name = "Whitish", line = .85, fill = { .11, .20 }, white = .7 },
  { name = "Whitish, softer lines", line = .55, fill = { .11, .20 }, white = .7 },
  { name = "Colour", line = .85, fill = { .11, .20 } },
  { name = "Colour, softer lines", line = .50, fill = { .11, .20 } },
  { name = "Lines only", line = .85, fill = 0 },
  { name = "Filled", line = .85, fill = .34, dim = .16 },
  { name = "Soft fill", line = .85, fill = .20 },
  { name = "Faint fill", line = .85, fill = .11 },
  { name = "Pale fill", line = .85, fill = .20, pale = .6 },
  { name = "Water only", line = .85, fill = .14, pale = .25, only = { water = true, lava = true, slime = true } },
}

local function Mix(c, white) return { c[1] + (1 - c[1]) * white, c[2] + (1 - c[2]) * white, c[3] + (1 - c[3]) * white } end

-- Writes a look into the choices of both places. Zoom, names and icons are not part of a look.
function ns.UseStyle(i)
  local s = ns.styles[i]
  if not s then return end
  for n, place in ipairs({ "out", "inn" }) do
    local p = ns.db[place]
    p.line, p.dim = s.line, s.dim or 0
    p.fill = type(s.fill) == "table" and s.fill[n] or s.fill
    for _, l in ipairs(ns.layers[place]) do
      p.layers[l.key] = {
        line = not l.off, fill = l.f ~= nil and (not s.only or s.only[l.key] == true),
        lineColor = Mix(l.color, s.white or 0), fillColor = Mix(l.color, s.pale or 0),
      }
    end
  end
  ns.db.style = i
end

function ns.Load()
  local db = type(ForeverOverlayMapDB) == "table" and ForeverOverlayMapDB or {}
  ForeverOverlayMapDB, ns.db = db, db
  if db.version ~= 1 then
    for k in pairs(db) do db[k] = nil end
    db.version, db.shown, db.names, db.icons, db.size = 1, true, true, true, 1
    db.out = { zoom = 2.4, layers = {} }
    db.inn = { zoom = 3.3, layers = {} }
    -- the author's choice (0.6.1): a faint map
    for i, s in ipairs(ns.styles) do if s.name == "Pale fill" then ns.UseStyle(i) end end
    for _, p in ipairs({ db.out, db.inn }) do p.line, p.fill = .2, .06 end
    db.inn.layers.other.line = true
    db.nameAlpha, db.iconAlpha, db.style = .5, .5, nil
  end
  local lava = db.inn.layers.lava            -- 0.7.12: water and slime were in one layer with it: shown as it is, as pale as it is
  for _, l in ipairs(ns.layers.inn) do
    if lava and (l.key == "water" or l.key == "slime") and not db.inn.layers[l.key] then
      local function Like(c) return Mix(l.color, math.max(0, math.min(1, (c[3] - .24) / .76))) end -- .24: the blue of lava
      db.inn.layers[l.key] = { line = lava.line, fill = lava.fill, lineColor = Like(lava.lineColor), fillColor = Like(lava.fillColor) }
    end
  end
  for place, list in pairs(ns.layers) do     -- layers that came later: as in the first style
    for _, l in ipairs(list) do
      db[place].layers[l.key] = db[place].layers[l.key] or { line = not l.off, fill = l.f ~= nil, lineColor = Mix(l.color, .7), fillColor = Mix(l.color, 0) }
    end
  end
  -- came with 0.2: added to what was saved before
  db.nameAlpha, db.iconAlpha = db.nameAlpha or .95, db.iconAlpha or .95
  -- 0.3
  db.iconSet = db.iconSet or "game"          -- or "line"
  db.arrowAlpha, db.arrowColor = db.arrowAlpha or .8, db.arrowColor or { 1, 1, 1 }
  db.tilt, db.shift = db.tilt or 0, db.shift or 0 -- degrees; part of the screen's height, up
  if db.turn == nil then db.turn = false end
  -- 0.5: how the map lies: "flat", "fixed" (leaning by db.tilt) or "camera"
  db.lie = db.lie or (db.tilt > 0 and "fixed" or "flat")
  db.height = db.height or 0                 -- 0.5.1: by the camera, the character over the middle, part of the screen
  if db.tilt < 10 then db.tilt = 60 end
  db.button = db.button or { shown = true, at = 200 } -- 0.7.2: the icon at the minimap, degrees round it
  db.often = db.often or 30                  -- 0.7.3: how often a leaning map is laid anew, times a second
  if db.fine == nil then db.fine = false end -- 0.7.8: a leaning map of tiles as small as a flat one's
  if db.few == nil then db.few = true end    -- 0.7.5: out of the cities only the icons of FEW, see Map.lua
  db.kinds = db.kinds or {}
  for _, k in ipairs(ns.kinds) do if db.kinds[k.key] == nil then db.kinds[k.key] = not k.off end end
  db.nameColor, db.iconColor = db.nameColor or { 1, .89, .59 }, db.iconColor or { 1, 1, 1 }
end

function ns.Reset()                          -- everything as on the first day; only whether the map is shown and the icon stay
  local shown, button = ns.db.shown, ns.db.button
  ns.db.version = nil
  ns.Load()
  ns.db.shown, ns.db.button = shown, button
end
