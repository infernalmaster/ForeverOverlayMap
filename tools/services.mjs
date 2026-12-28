// Who serves where, for the addon's icons, from QuestieDB as inns.mjs does; mailboxes are its objects.
//   node ... --import ./hook.mjs services.mjs <clone>/app <out> <QuestieDB_Forever.toc>   -> <out>/services.json
import { readFileSync, writeFileSync } from 'node:fs'
import { R, OUT, MID, maps } from './game.mjs'
const q = await import(`${R}/src/main/questie.ts`), { iconOf } = await import(`${R}/src/shared/services.ts`)
const db = q.questieOf(readFileSync(process.argv[4], 'utf8')), zones = new Map(maps().reverse().map((m) => [m.area, m])), out = []
const put = (area, x, y, rest) => { const m = zones.get(area); if (!m?.rect || x < 0) return
  const wy = m.rect.maxY - x / 100 * (m.rect.maxY - m.rect.minY), wx = m.rect.maxX - y / 100 * (m.rect.maxX - m.rect.minX)
  out.push({ ...rest, zone: m.name, world: m.continent, u: +(MID - wy).toFixed(1), v: +(MID - wx).toFixed(1) }) }
for (const p of q.fixedPins(db)) if (!p.layers.some((l) => ['ore', 'herbs', 'fishing'].includes(l))) put(p.area, p.x, p.y, { icon: iconOf(p), layers: p.layers, name: p.name, title: p.sub ?? null, side: p.side, ...(p.trains && { trains: p.trains }) })
for (const i of db.ids.Object ?? []) if (/^mailbox$/i.test(db.get('Object', i, q.OBJECT.name) ?? '')) for (const [area, spots] of Object.entries(db.get('Object', i, q.OBJECT.spawns) ?? {})) for (const s of q.list(spots)) put(+area, q.at(s, 1), q.at(s, 2), { icon: 'mail', layers: ['mail'], name: 'Mailbox', title: null, side: 'AH' })
writeFileSync(`${OUT}/services.json`, JSON.stringify(out)); const n = {}; for (const o of out) if (['Ironforge', 'Dun Morogh'].includes(o.zone)) (n[o.zone] ??= {})[o.icon] = (n[o.zone][o.icon] ?? 0) + 1; console.log(out.length, n)
