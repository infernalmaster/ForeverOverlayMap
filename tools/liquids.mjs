// Which liquid it is that lies in the rooms of cities and dungeons: water, lava or slime. For overlay_liquids.py.
//   node --experimental-transform-types --import ./hook.mjs liquids.mjs <clone>/app <out> <instance, or city1455 / city1458> ...
// Gives <out>/liquids.json: by place a list of { kind, type, name, y, tris: [u, v, u, v, u, v, ...] }, u and v as everywhere in yards, one entry a room.
import { mkdirSync, writeFileSync } from 'node:fs'
import { R, OUT, MID, c, read, T, chunk, interiors, buildings, roomsOf, maps } from './game.mjs'
const { LIQUID_TYPE_FILE, liquidOfName, LAVA, FEL } = await import(`${R}/src/shared/water.ts`)
const types = new Map(T(LIQUID_TYPE_FILE).rows.map((r) => [r.id, r.text(0)])), table = T(interiors.MAP_FILE), all = {}
// Type 15 of the old buildings says only that the squares tell it, each in its low two bits (Molten Core and Ragefire Chasm: 2, Scholomance: 0)
const told = (file, room) => { const q = read(chunk(read(file), 'DIFG').readUInt32LE(room * 4)), m = q.indexOf('QILM'), d = q.subarray(m + 8), nv = d.readUInt32LE(0) * d.readUInt32LE(4), nt = d.readUInt32LE(8) * d.readUInt32LE(12), n = [0, 0, 0, 0]
  for (let k = 0; k < nt; k++) { const v = d[30 + nv * 8 + k] & 15; if (v !== 15) n[v & 3]++ } return n.indexOf(Math.max(...n)) }
for (const arg of process.argv.slice(4)) {
  const city = /^city(\d+)/.exec(arg)?.[1]
  let wdt; try { wdt = c.read(city ? 775971 : interiors.dungeonWorldFile(table, +arg)) } catch { console.log(arg, 'locked'); continue }
  let set = buildings.standing(wdt, read)
  if (city) { const r = maps().find((m) => m.id === +city).rect, u = MID - (r.minY + r.maxY) / 2, v = MID - (r.minX + r.maxX) / 2; set = set.filter((s) => Math.hypot(s.x - u, s.z - v) < 500 && roomsOf(s.file).rooms.length > 20) }
  const out = all[arg] = [], say = {}
  for (const s of set) { const co = Math.cos(s.turn), si = Math.sin(s.turn)
    for (const r of roomsOf(s.file).rooms) { if (!r.liquid) continue
      const p = r.liquid.pos, at = (i) => { const x = p[i * 3] * s.scale, z = p[i * 3 + 2] * s.scale; return [+(x * co + z * si + s.x).toFixed(2), +(-x * si + z * co + s.z).toFixed(2)] }
      const name = types.get(r.liquid.type) ?? `type ${r.liquid.type}`, k = liquidOfName(name), kind = r.liquid.type === 15 ? ['water', 'water', 'lava', 'slime'][told(s.file, r.index)] : k === LAVA ? 'lava' : k === FEL ? 'slime' : 'water'
      out.push({ kind, type: r.liquid.type, name, y: +(p[1] * s.scale + s.y).toFixed(1), tris: r.liquid.tris.flatMap(at) }); say[`${name} (${r.liquid.type}) = ${kind}`] = (say[`${name} (${r.liquid.type}) = ${kind}`] ?? 0) + 1 } }
  console.log(arg, out.length, 'rooms with a liquid:', Object.entries(say).map(([k, n]) => `${n} x ${k}`).join('; ')) }
mkdirSync(OUT, { recursive: true }); writeFileSync(`${OUT}/liquids.json`, JSON.stringify(all))
