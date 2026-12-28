// Where the bosses and the doors of each dungeon and raid stand, from the three lists of the clone, the surest first:
// dungeon-pins and new-dungeon-pins (One for All), more-boss-pins (CMaNGOS and kills), dungeon-routes (Forever Dungeon Routes).
import { R, T, interiors } from './game.mjs'
const imp = (f) => import(`${R}/src/shared/${f}.ts`), [{ DUNGEON_PINS }, { NEW_DUNGEON_PINS }, { MORE_BOSS_PINS }, { PIN_HEIGHTS }, routes] = await Promise.all(['dungeon-pins', 'new-dungeon-pins', 'more-boss-pins', 'pin-heights', 'dungeon-routes'].map(imp))
export const entries = new Map([...interiors.mapEntries(T(interiors.MAP_FILE), T(interiors.ENCOUNTERS_FILE)).values()].map((e) => [e.id, e]))
export const wings = [...Object.values(DUNGEON_PINS), ...Object.values(NEW_DUNGEON_PINS)]
export const ROUTES = Object.values(Object.values(routes).find((v) => v && typeof v === 'object'))
const key = (s) => s.toLowerCase().replace(/^the |[^a-z ]/g, '').trim(), last = (s) => key(s).replace(/ /g, '')
export const same = (a, b) => last(a).includes(last(b)) || last(b).includes(last(a))
export const bosses = new Map(), put = (map, b) => { const l = bosses.get(map) ?? bosses.set(map, []).get(map); if (!l.some((o) => o.source !== b.source && same(o.name, b.name))) l.push(b) }
for (const w of wings) for (const [name, u, v] of w.bosses) put(w.map, { name, u, v, wing: w.name, source: 'One for All' })
for (const [map, name, u, v] of MORE_BOSS_PINS) put(map, { name, u, v, source: 'CMaNGOS / kills' })
for (const r of ROUTES) for (const s of r.stops) if (s[1]) put(r.map, { name: s[1], ...(s[0] === 'boss' ? {} : { [s[0]]: true }), u: s[2], v: s[3], routeLevel: s[4], source: 'Forever Dungeon Routes' })
for (const [map, l] of bosses) for (const b of l) { b.z = PIN_HEIGHTS[map]?.[b.name] ?? null; b.encounter = entries.get(map)?.bosses.some((e) => same(e, b.name)) ?? false }
export const missing = new Map([...entries.values()].map((e) => [e.id, e.bosses.filter((n) => !(bosses.get(e.id) ?? []).some((b) => same(b.name, n)))]).filter(([, l]) => l.length))
if (process.argv[4] === 'show') { for (const [m, l] of bosses) console.log(m, entries.get(m)?.name, l.length, l.filter((b) => b.source.startsWith('Forever')).map((b) => b.name).join('; ')); console.log('MISSING'); for (const [m, l] of missing) console.log(m, entries.get(m).name, l.join('; ')); console.log(new Set(ROUTES.flatMap((r) => r.stops.map((s) => s[0])))) }
