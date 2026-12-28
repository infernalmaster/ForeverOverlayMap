// The innkeepers, from QuestieDB (https://github.com/Questie/QuestieDB, the Forever package): the game's files do not say where NPCs stand.
//   node --experimental-transform-types --import ./hook.mjs inns.mjs <clone>/app <out> <QuestieDB_Forever.toc>   -> <out>/inns.json
import { readFileSync, writeFileSync } from 'node:fs'
import { R, OUT, MID, maps } from './game.mjs'
const q = await import(`${R}/src/main/questie.ts`), db = q.questieOf(readFileSync(process.argv[4], 'utf8')), zones = new Map(maps().reverse().map((m) => [m.area, m]))
const ids = new Map(db.ids.Npc.map((i) => [db.get('Npc', i, q.NPC.name), i])), out = []
for (const p of q.fixedPins(db).filter((p) => p.layers.includes('inn'))) { const m = zones.get(p.area); if (!m?.rect) { console.log('no map for', p.name, p.area); continue }
  const y = m.rect.maxY - p.x / 100 * (m.rect.maxY - m.rect.minY), x = m.rect.maxX - p.y / 100 * (m.rect.maxX - m.rect.minX)
  out.push({ npc: p.npc ?? ids.get(p.name), name: p.name, title: p.sub ?? null, side: p.side, zone: m.name, zone_x: p.x, zone_y: p.y, world: m.continent, x: +x.toFixed(1), y: +y.toFixed(1), u: +(MID - y).toFixed(1), v: +(MID - x).toFixed(1) }) }
writeFileSync(`${OUT}/inns.json`, JSON.stringify(out)); console.log(out.length, 'innkeepers, QuestieDB', db.version)
