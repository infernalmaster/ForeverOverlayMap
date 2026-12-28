// What the configs of the atlas are made of: names and where they lie, flights, ships, portals, dungeon doors, bosses.
//   node --experimental-transform-types --import ./hook.mjs facts.mjs <clone>/app <out> [instances with ground ...]   -> <out>/facts.json and <out>/areas/<world>.i32
// areas: the game's number of the area of each cell of 33.33 yards, 1024 x 1024 over the square of the world.
import { mkdirSync, writeFileSync } from 'node:fs'
import { R, OUT, B, MID, c, read, T, chunk, world, buildings, roomsOf, services, transit, interiors, maps } from './game.mjs'
import { bosses, missing, wings, entries } from './bosses.mjs'
const P = await import(`${R}/src/shared/places.ts`), at = (x, y, z) => ({ x, y, ...(z === undefined ? {} : { z }), u: +(MID - y).toFixed(1), v: +(MID - x).toFixed(1) })
const units = (p) => { const u = p.x * B / 4, v = p.y * B / 4; return { x: +(MID - v).toFixed(1), y: +(MID - u).toFixed(1), u: +u.toFixed(1), v: +v.toFixed(1) } }
const table = T(interiors.MAP_FILE), areaRows = T(P.AREA_TABLE_FILE).rows, area = new Map(areaRows.map((r) => [r.id, r.text(1)]))
const list = maps(), rows = new Map(); for (const r of T(1355528).rows) { const k = r.parent ?? r.int(2); rows.set(k, [...(rows.get(k) ?? []), r]) }
mkdirSync(`${OUT}/areas`, { recursive: true }); const rooms = {}, ids = [0, 1, 2991, ...process.argv.slice(4).map(Number)]
for (const id of ids) { const W = world.WORLDS.find((w) => w.continent === id), wdt = c.read(W ? W.file : interiors.dungeonWorldFile(table, id)), G = new Int32Array(1024 * 1024)
  for (const [b, f] of world.terrainFiles(wdt)) { const t = read(f); if (!t) continue; for (let p = 0; p + 8 <= t.length;) { const n = t.readUInt32LE(p + 4); if (t.toString('latin1', p, p + 4) === 'KNCM') { const x = t.readUInt32LE(p + 12), y = t.readUInt32LE(p + 16); G[((b >> 6) * 16 + y) * 1024 + (b % 64) * 16 + x] = t.readUInt32LE(p + 8 + 0x34) } p += 8 + n } }
  writeFileSync(`${OUT}/areas/${id}.i32`, Buffer.from(G.buffer))
  const out = []; for (const s of buildings.standing(wdt, read)) { const q = roomsOf(s.file), named = rows.get(q.wmo); if (!named) continue; const by = new Map(), co = Math.cos(s.turn), si = Math.sin(s.turn)
    for (const r of q.rooms) { const w = named.find((e) => e.int(4) === r.area), text = w && (w.text(0) || area.get(w.int(13))); if (!text) continue
      const e = by.get(text) ?? { n: 0, u: 0, v: 0, z: 1e9 }; let any = 0
      for (let t = 0; t + 2 < r.tris.length; t += 3) { const [i, j, k] = [r.tris[t] * 3, r.tris[t + 1] * 3, r.tris[t + 2] * 3], p = r.pos, a = Math.abs((p[j] - p[i]) * (p[k + 2] - p[i + 2]) - (p[k] - p[i]) * (p[j + 2] - p[i + 2])) / 2; if (!a) continue; const x = (p[i] + p[j] + p[k]) / 3 * s.scale, z = (p[i + 2] + p[j + 2] + p[k + 2]) / 3 * s.scale; e.n += a; any = 1; e.u += a * (x * co + z * si + s.x); e.v += a * (-x * si + z * co + s.z); e.z = Math.min(e.z, p[i + 1] * s.scale + s.y) }
      if (any) by.set(text, e) }
    for (const [name, e] of by) out.push({ name, u: +(e.u / e.n).toFixed(1), v: +(e.v / e.n).toFixed(1), z: +e.z.toFixed(1), area: Math.round(e.n / 2), of: by.size }) }
  rooms[id] = out }
const tr = services.travel(table, T(services.TAXI_NODES_FILE), T(services.TAXI_PATH_FILE), list, T(services.TAXI_PATH_NODE_FILE), T(P.AREA_TABLE_FILE))
const named = new Map(services.VESSELS.map((v) => [v.path, v])), spot = (a) => ({ world: a[0], ...at(a[1], a[2], a[3]) })
const line = (l) => { const v = named.get(l.path); return { path: l.path, kind: l.kind, side: v?.side ?? l.side ?? 'AH', period_ms: l.period, stops: l.stops.map((s, i) => ({ name: s.name ?? null, ...spot(s.at), arrive_ms: s.arrive, depart_ms: s.depart })) } }
const lines = transit.LINES.map(line); for (const l of lines) { const v = named.get(l.path), t = tr.vessels.find((e) => e.path === l.path); if (!v) continue   // which name is which stop: the nearest of the travel table's
  for (const s of l.stops) { const near = t?.stops.filter((e) => e.continent === s.world).sort((a, b) => Math.hypot(units(a).u - s.u, units(a).v - s.v) - Math.hypot(units(b).u - s.u, units(b).v - s.v))[0]; s.name = near?.name ?? null } if (t) l.way = t.way.map((w) => ({ world: w.continent, points: w.points.map(([x, y]) => { const q = units({ x, y }); return [q.x, q.y] }) })) }
writeFileSync(`${OUT}/facts.json`, JSON.stringify({ maps: list, area: areaRows.map((r) => [r.id, r.text(1), r.int(3)]), rooms, places: P.places(T(P.AREA_POI_FILE), T(P.WORLD_MAP_OVERLAY_FILE), T(P.UI_MAP_X_MAP_ART_FILE), T(P.AREA_TABLE_FILE), list).map((p) => ({ name: p.name, kind: p.kind, world: p.continent, ...units(p) })),
  flight_masters: tr.nodes.map((n) => ({ id: n.id, name: n.name, side: n.side, world: n.continent, ...units(n) })), flights: tr.routes.map(([a, b]) => [tr.nodes[a].id, tr.nodes[b].id]), lines,
  portals: transit.PORTALS.map((p) => ({ kind: p.kind, name: p.name, from: spot(p.from), to: spot(p.to) })), doors: tr.doors.map((d) => ({ names: d.names, maps: d.maps ?? [], raid: !!d.raid, wing: d.wing ?? null, entrance: d.entrance ?? null, world: d.continent, ...units(d) })),
  bosses: [...bosses], missing: [...missing], wings, entries: [...entries.values()].map(({ id, name, kind }) => ({ id, name, kind })) }))
console.log('rooms', Object.entries(rooms).map(([k, l]) => `${k}:${l.length}`).join(' '), '| nodes', tr.nodes.length, 'lines', lines.length, 'doors', tr.doors.length); console.log(lines.filter((l) => named.has(l.path)).map((l) => `${l.kind} ${l.side} ${l.stops.map((s) => s.name).join(' - ')}`).join('\n'), JSON.stringify(tr.nodes.slice(0, 3)))
