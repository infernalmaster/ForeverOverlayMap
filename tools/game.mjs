// What the atlas scripts share: the game's files with the keys the server already sent to this Mac, its tables, and what a tree is.
export const [R, OUT] = process.argv.slice(2)
const imp = (p) => import(`${R}/src/${p}.ts`)
export const [{ openClientFiles }, { readTable }, { gameMaps }, world, { blockHeights, SIDE }, { blockWater }, ground, buildings, props, services, transit, { navFrom }, interiors, keys] = await Promise.all(
  ['main/client-files', 'shared/wdc5', 'shared/maps', 'shared/world', 'shared/heights', 'shared/water', 'shared/ground', 'main/buildings', 'main/props-peek', 'shared/services', 'shared/transit', 'shared/nav-data', 'main/interiors', 'main/keys'].map(imp))
const GAME = '/Applications/World of Warcraft'
export const c = openClientFiles(GAME, keys.sentKeys(GAME))
export const read = (id) => { try { return c.read(id) } catch { return null } }        // what is still locked is not there
export const T = (id) => readTable(c.read(id, true), (key) => c.opens(key))                 // with the rows our keys open: the newest dungeons are among them
export const B = world.BLOCK_YARDS, MID = 32 * B                                         // yards: u = MID - y to the east, v = MID - x to the south
export const chunk = (b, tag) => { for (let at = 0; at + 8 <= b.length;) { const n = b.readUInt32LE(at + 4); if (b.toString('latin1', at, at + 4) === tag) return b.subarray(at + 8, at + 8 + n); at += 8 + n } }
// Firs and leafy trees, told by the outlines of the models (looked at one by one, 27 December 2026); the rest are no trees
const NOT = /bush|shrub|weed|log|fallen|stump|root|banner|barrier|bite|plant|rock|coral|teleport/i
const FIR = /pine|fir(?!e)|spruce|^IronForge(Snow)?Tree0?[123]?$|^IronForgeSnowTree|^WinterSmallTree|^AerieTree|^MullgoreTree0[12]|^DarkshoreTree0[12348]|^WinterTree0[1235]|^WinterMidTree|^WinterSpringTree03|^StoneTree0[267]|^AlteracTree0[1234 8]|^PlaguelandTree(02|05|08|10|11|13)|^AZR_Tree0[1234]|^HyjalTree0[35]|^TirisfallGladeCanopyTree0[27]|^TirisfalGladeTree|^LochModan[Tt]ree0[234679]|^GrizzlyHills_Tree/
const FIRS = new Set([7654262, 7654261, 7654259, 7543869, 7543870, 7543868]), LEAFY = new Set([7561408, 201800, 201801, 201802, 202973, 202974, 201806, 7654263, 7654370, 201905]), NEITHER = new Set([7703109, 7703110])
export const treeKind = (file, name, tall) => FIRS.has(file) ? 1 : LEAFY.has(file) ? 2 : NEITHER.has(file) ? 0 : !name ? (tall > 40 ? 2 : 0) : /ElwynnPine/.test(name) ? 1 : NOT.test(name) ? 0 : FIR.test(name) ? 1 : /tree/i.test(name) ? 2 : 0
const models = new Map()
export const model = (f) => { if (!models.has(f)) { const b = read(f), k = b && props.makeModel(b, read, () => null); let o = null
  if (k) { let at = 4 + k.body.readUInt32LE(0); at += (4 - at % 4) % 4; const parts = []
    for (const p of k.head.pieces) { const v = new Float32Array(new Uint8Array(k.body.subarray(at, at += p.points * 32)).buffer), i = new Uint16Array(new Uint8Array(k.body.subarray(at, at + p.indices * 2)).buffer); at += p.indices * 2; at += (4 - at % 4) % 4; if (p.blend === 0) parts.push({ v, i }) }
    const m = b.indexOf('MD20'), l = b.readUInt32LE(m + 8), n = b.readUInt32LE(m + 12), name = l > 1 ? b.toString('latin1', m + n, m + n + l - 1) : ''
    o = { ...k.head, name, kind: k.head.tree && k.head.tall >= 5 ? treeKind(f, name, k.head.tall) : 0, parts: k.head.tree ? [] : parts } } models.set(f, o) } return models.get(f) }
const rooms = new Map()
export const roomsOf = (f) => { if (!rooms.has(f)) { const b = read(f), hd = b && chunk(b, 'DHOM'), gf = b && chunk(b, 'DIFG'), rs = []; if (hd && gf) for (let i = 0; i < hd.readUInt32LE(4) && i * 4 < gf.length; i++) { const q = read(gf.readUInt32LE(i * 4)), r = q && buildings.roomOf(q); if (r) { r.area = chunk(q, 'PGOM').readInt32LE(56); r.index = i; rs.push(r) } } rooms.set(f, { rooms: rs, wmo: hd ? hd.readUInt32LE(32) : 0 }) } return rooms.get(f) }
// every place to stand of the route grid (Shortest Path Forever's, in the clone): u, v, height, kind, road 0-63, five floats each
export async function navNodes(id) {
  const { existsSync, readFileSync } = await import('node:fs'), f = `${R}/resources/nav/nav${id}.json`; if (!existsSync(f)) return null
  const { walker } = await imp('main/walk-peek'), nav = navFrom(readFileSync(f, 'utf8')); walker(nav); const C = nav.cells, cell = B / C, out = []
  for (let k = 0; k < nav.nx * nav.ny; k++) { const q = globalThis.__cluster(k); if (!q) continue; const nx = (nav.cx0 + Math.floor(k / nav.ny)) * B, wy = (nav.cy0 + k % nav.ny) * B
    for (let n = 0; n < q.val.length; n++) if (q.val[n]) { const lc = n < C * C ? n : q.cell[n]; out.push(MID - (wy + (lc % C + .5) * cell), MID - (nx + (Math.floor(lc / C) + .5) * cell), q.z[n], q.val[n], q.road[n]) } }
  return { cell, nodes: Float32Array.from(out) }
}
export const maps = () => gameMaps(T(1957206), T(1957219))
