// The ground of a world cut in squares, one byte a pixel of 0.52 yards: what stands, what is wet, what is road, where one walks.
//   node --experimental-transform-types --import ./hook.mjs ground.mjs <clone>/app <out> <world: 0, 1, 2991 or an instance> [part of parts, as 0/5]
// Part "prep" goes first: it finds the road textures and lists the trees.
import { existsSync, mkdirSync, readFileSync, writeFileSync, renameSync } from 'node:fs'
import { OUT, B, MID, maps, c, read, T, world, blockHeights, SIDE, blockWater, ground, buildings, props, interiors, model, roomsOf, navNodes } from './game.mjs'
const ID = +process.argv[4], PART = process.argv[5] ?? 'prep', CORE = 4, P = 1024, HALF = P / 2, yd = B / P
const W = world.WORLDS.find((w) => w.continent === ID), wdt = c.read(W ? W.file : interiors.dungeonWorldFile(T(interiors.MAP_FILE), ID))
const tf = world.terrainFiles(wdt), gf = world.groundFiles(wdt), DIR = `${OUT}/w${ID}`; mkdirSync(DIR, { recursive: true })
const { MIX_SIDE, NONE, blockGround } = ground
const texAt = (g, x, y) => { const p = (y >> 6) * 16 + (x >> 6), q = (y * MIX_SIDE + x) * 4, a = g.mix[q], b = g.mix[q + 1], d = g.mix[q + 2]; let k = 0, m = 255 - a - b - d; if (g.layers[p * 4 + 1] !== NONE && a > m) { k = 1; m = a } if (g.layers[p * 4 + 2] !== NONE && b > m) { k = 2; m = b } if (g.layers[p * 4 + 3] !== NONE && d > m) k = 3; const l = g.layers[p * 4 + k]; return l === NONE ? 0 : g.textures[l] }
if (PART === 'prep') {
  const nav = await navNodes(ID), copies = props.copiesOf(wdt, read), trees = []
  for (const q of copies) { const k = model(q.file); if (k?.kind) { const s = Math.hypot(q.m[0], q.m[1], q.m[2]); if (k.tall * s >= 4) trees.push([+q.m[9].toFixed(1), +q.m[11].toFixed(1), +(k.tall * s).toFixed(1), k.kind]) } }
  const roads = {}, tally = new Map() // block -> texture -> [samples, of them on a road cell]
  if (nav) { writeFileSync(`${DIR}/nav.raw`, Buffer.from(nav.nodes.buffer)); const N = Math.round(64 * B / nav.cell), on = new Uint8Array(N * N)
    for (let i = 0; i < nav.nodes.length; i += 5) if (nav.nodes[i + 4] >= 21) on[Math.floor(nav.nodes[i + 1] / nav.cell) * N + Math.floor(nav.nodes[i] / nav.cell)] = 1
    for (const [b, f] of gf) { const t = read(f), g = t && blockGround(t); if (!g) continue; const m = new Map(), bx = b % 64, by = b >> 6
      for (let y = 2; y < 1024; y += 4) for (let x = 2; x < 1024; x += 4) { const t = texAt(g, x, y); if (!t) continue; let e = m.get(t); if (!e) m.set(t, e = [0, 0]); e[0]++; e[1] += on[Math.floor((by + y / 1024) * B / nav.cell) * N + Math.floor((bx + x / 1024) * B / nav.cell)] } tally.set(b, m) } }
  const known = new Map(existsSync(`${OUT}/roads.json`) ? JSON.parse(readFileSync(`${OUT}/roads.json`)) : [])
  if (nav) { for (const m of tally.values()) for (const [t, [n, k]] of m) { const e = known.get(t) ?? [0, 0]; known.set(t, [e[0] + n, e[1] + k]) } writeFileSync(`${OUT}/roads.json`, JSON.stringify([...known])) }
  for (const b of tf.keys()) { const s = new Map(); let road = [], thin = []                // told from the country round each block, seven blocks wide
    if (nav) { for (let y = -3; y <= 3; y++) for (let x = -3; x <= 3; x++) for (const [t, [n, k]] of tally.get(b + y * 64 + x) ?? []) { const e = s.get(t) ?? [0, 0]; s.set(t, [e[0] + n, e[1] + k]) }
      for (const [t, [n, k]] of s) if (n >= 30) (k / n > .5 ? road : k / n > .3 ? thin : []).push(t) }
    else for (const [t, [n, k]] of known) if (n >= 30 && k / n > .5) road.push(t)            // an instance has no route grid: the road textures of the continents
    roads[b] = [road, thin] }
  writeFileSync(`${DIR}/prep.json`, JSON.stringify({ nav: !!nav, cell: nav?.cell, blocks: [...tf.keys()], roads, trees })); console.log(ID, 'blocks', tf.size, 'trees', trees.length, 'firs', trees.filter((t) => t[3] === 1).length, 'nodes', (nav?.nodes.length ?? 0) / 5)
  process.exit()
}
const prep = JSON.parse(readFileSync(`${DIR}/prep.json`)), [part, parts] = PART.split('/').map(Number), only = process.argv[6]?.split(',').map(Number)
const bxs = prep.blocks.map((b) => b % 64), bys = prep.blocks.map((b) => b >> 6), ox = Math.min(...bxs), oy = Math.min(...bys), have = new Set(prep.blocks), cores = []
for (let y = oy; y <= Math.max(...bys); y += CORE) for (let x = ox; x <= Math.max(...bxs); x += CORE) { let any = 0; for (let j = 0; j < CORE; j++) for (let i = 0; i < CORE; i++) any += have.has((y + j) * 64 + x + i); if (any && (!only || only.some((b) => b % 64 >= x && b % 64 < x + CORE && (b >> 6) >= y && (b >> 6) < y + CORE))) cores.push([x, y]) }
const nav = prep.nav ? (() => { const b = readFileSync(`${DIR}/nav.raw`); return new Float32Array(b.buffer, b.byteOffset, b.length / 4) })() : null
const copies = props.copiesOf(wdt, read).filter((q) => { const k = model(q.file); return k && !k.tree }), stand0 = buildings.standing(wdt, read)
const S = (CORE + 1) * P, N = S * S, floats = (n) => new Float32Array(n)
const height = floats(N), top = floats(N), over = floats(N), lev = floats(N), sea = floats(N), flags = new Uint8Array(N), head = new Int32Array(N), wHead = new Int32Array(N)
const bag = (A, n) => ({ a: new A(n), n: 0, push(v) { if (this.n === this.a.length) { const b = new A(this.n * 2); b.set(this.a); this.a = b } this.a[this.n++] = v } })
const next = bag(Int32Array, 4e7), hitY = bag(Float32Array, 4e7), stand = bag(Uint8Array, 4e7), wNext = bag(Int32Array, 1e6), wLow = bag(Float32Array, 1e6), wHigh = bag(Float32Array, 1e6)
// Orgrimmar's huts are open to the sky by the game's own marks, so one walks in, and up onto the roofs, and they melt away: there a floor with a roof over it is a house. Not at the west gate, a way through.
const CITY = W && ID < 2 ? maps().filter((m) => [1453, 1454, 1456, 1457].includes(m.id) && m.continent === ID).map(({ rect: r }) => [MID - r.maxY, MID - r.maxX, MID - r.minY, MID - r.minX]) : [] // u, v of the open cities
const HUTS = ID === 1 && [21047, 14793, 22150, 15728]
const roofed = (o) => { for (let i = head[o]; i >= 0; i = next.a[i]) if (stand.a[i]) for (let j = head[o]; j >= 0; j = next.a[j]) { const d = hitY.a[j] - hitY.a[i]; if (d > 2.2 && d < 25) return true } return false }
const hit = (o, y, up) => { next.push(head[o]); head[o] = hitY.n; hitY.push(y); stand.push(up) }
const bil = (h, x, y) => { const i = Math.min(SIDE - 2, x | 0), j = Math.min(SIDE - 2, y | 0), u = x - i, v = y - j; return (h[j * SIDE + i] * (1 - u) + h[j * SIDE + i + 1] * u) * (1 - v) + (h[(j + 1) * SIDE + i] * (1 - u) + h[(j + 1) * SIDE + i + 1] * u) * v }
const wall = (A, B, C) => { const E = [[A, B, C], [B, C, A], [C, A, B]].sort((p, q) => Math.hypot(q[0][0] - q[1][0], q[0][2] - q[1][2]) - Math.hypot(p[0][0] - p[1][0], p[0][2] - p[1][2]))[0], [a, b, c] = E
  const dx = b[0] - a[0], dz = b[2] - a[2], L2 = dx * dx + dz * dz, n = Math.max(1, Math.ceil(Math.sqrt(L2) * 2)); if (L2 < 1e-6) return
  const tc = Math.min(1, Math.max(0, ((c[0] - a[0]) * dx + (c[2] - a[2]) * dz) / L2))
  for (let k = 0; k <= n; k++) { const t = k / n, y1 = a[1] + (b[1] - a[1]) * t, y2 = t <= tc ? (tc ? a[1] + (c[1] - a[1]) * t / tc : c[1]) : c[1] + (b[1] - c[1]) * (t - tc) / (1 - tc), x = Math.floor(a[0] + dx * t), z = Math.floor(a[2] + dz * t); if (x < 0 || z < 0 || x >= S || z >= S) continue
    const o = z * S + x; wNext.push(wHead[o]); wHead[o] = wLow.n; wLow.push(Math.min(y1, y2)); wHigh.push(Math.max(y1, y2)) } }
const tri = (A, B, C, f) => { const x0 = Math.max(0, Math.floor(Math.min(A[0], B[0], C[0]))), x1 = Math.min(S - 1, Math.ceil(Math.max(A[0], B[0], C[0]))), y0 = Math.max(0, Math.floor(Math.min(A[2], B[2], C[2]))), y1 = Math.min(S - 1, Math.ceil(Math.max(A[2], B[2], C[2])))
  const d = (B[2] - C[2]) * (A[0] - C[0]) + (C[0] - B[0]) * (A[2] - C[2]); if (Math.abs(d) < 1e-6) return
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) { const px = x + .5, py = y + .5, u = ((B[2] - C[2]) * (px - C[0]) + (C[0] - B[0]) * (py - C[2])) / d, v = ((C[2] - A[2]) * (px - C[0]) + (A[0] - C[0]) * (py - C[2])) / d; if (u < -.01 || v < -.01 || u + v > 1.01) continue; f(y * S + x, u * A[1] + v * B[1] + (1 - u - v) * C[1]) } }
for (const [n, [cx, cy]] of cores.entries()) {
  if (n % parts !== part) continue
  const file = `${DIR}/${cx}-${cy}.raw`; if (existsSync(file)) continue
  const t0 = Date.now(), X0 = cx * P - HALF, Y0 = cy * P - HALF; height.fill(NaN); top.fill(NaN); over.fill(NaN); lev.fill(NaN); sea.fill(NaN); flags.fill(0); head.fill(-1); wHead.fill(-1); for (const b of [next, hitY, stand, wNext, wLow, wHigh]) b.n = 0
  const grid = floats(((CORE + 1) * 128 + 1) ** 2).fill(NaN), GS = (CORE + 1) * 128 + 1
  for (let by = cy - 1; by <= cy + CORE; by++) for (let bx = cx - 1; bx <= cx + CORE; bx++) {
    const b = by * 64 + bx, ax = bx * P - X0, ay = by * P - Y0, adt = tf.has(b) && read(tf.get(b)), h = adt && blockHeights(adt, bx, by); if (!h) continue
    const wt = blockWater(adt, () => 1), g0 = gf.has(b) && read(gf.get(b)), g = g0 && blockGround(g0), [road, thin] = (prep.roads[b] ?? [[], []]).map((l) => new Set(l))
    for (let j = 0; j < SIDE; j++) for (let i = 0; i < SIDE; i++) { const gx = (bx - cx) * 128 + 64 + i, gy = (by - cy) * 128 + 64 + j; if (gx >= 0 && gy >= 0 && gx < GS && gy < GS) grid[gy * GS + gx] = h[j * SIDE + i] }
    for (let y = Math.max(0, -ay); y < P && ay + y < S; y++) for (let x = Math.max(0, -ax); x < P && ax + x < S; x++) {
      const o = (ay + y) * S + ax + x, gx = (x + .5) / 8, gy = (y + .5) / 8, hh = bil(h, gx, gy); if (ID === 2991 && !(hh > 50)) continue; height[o] = hh // the void under Zephras is no ground
      if (wt) { const i = gx | 0, j = gy | 0, i1 = Math.min(SIDE - 1, i + 1), j1 = Math.min(SIDE - 1, j + 1); let l = NaN, q; if ((q = wt.levels[j * SIDE + i]) === q) l = q; if ((q = wt.levels[j * SIDE + i1]) === q) l = q; if ((q = wt.levels[j1 * SIDE + i]) === q) l = q; if ((q = wt.levels[j1 * SIDE + i1]) === q) l = q; if (l > hh) sea[o] = l }
      if (g && (road.size || thin.size)) { const t = texAt(g, x, y); flags[o] |= road.has(t) ? 8 : thin.has(t) ? 16 : 0 } } }
  for (const s of stand0) { const bx = s.x / yd - X0, bz = s.z / yd - Y0; if (bx < -2600 || bz < -2600 || bx > S + 2600 || bz > S + 2600) continue
    const co = Math.cos(s.turn), si = Math.sin(s.turn), at = (p, i) => { const x = p[i * 3] * s.scale, y = p[i * 3 + 1] * s.scale, z = p[i * 3 + 2] * s.scale; return [(x * co + z * si + s.x) / yd - X0, y + s.y, (-x * si + z * co + s.z) / yd - Y0] }
    for (const r of roomsOf(s.file).rooms) { let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9; const pts = Array.from({ length: r.pos.length / 3 }, (_, i) => { const p = at(r.pos, i); x0 = Math.min(x0, p[0]); x1 = Math.max(x1, p[0]); y0 = Math.min(y0, p[2]); y1 = Math.max(y1, p[2]); return p }); if (x1 < 0 || y1 < 0 || x0 > S || y0 > S) continue
      for (const b of r.batches) for (let t = b.start; t + 2 < b.start + b.count && t + 2 < r.tris.length; t += 3) { const [a, e, f] = [r.tris[t], r.tris[t + 1], r.tris[t + 2]], A = pts[a], B = pts[e], C = pts[f]
        const u = [B[0] - A[0], (B[1] - A[1]) / yd, B[2] - A[2]], v = [C[0] - A[0], (C[1] - A[1]) / yd, C[2] - A[2]], m = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]], l = Math.hypot(...m)
        if (Math.abs(m[1]) < .3 * l) wall(A, B, C)
        const up = r.outdoor && Math.abs(m[1]) > .6 * l && r.normal[a * 3 + 1] + r.normal[e * 3 + 1] + r.normal[f * 3 + 1] > 0 ? 1 : 0
        tri(A, B, C, (o, y) => { if (!(top[o] >= y)) top[o] = y; hit(o, y, up) }) }
      if (r.liquid) { const q = Array.from({ length: r.liquid.pos.length / 3 }, (_, i) => at(r.liquid.pos, i)); for (let t = 0; t < r.liquid.tris.length; t += 3) tri(q[r.liquid.tris[t]], q[r.liquid.tris[t + 1]], q[r.liquid.tris[t + 2]], (o, y) => { if (!(lev[o] >= y)) lev[o] = y }) } } }
  for (const q of copies) { const x = q.m[9] / yd - X0, z = q.m[11] / yd - Y0; if (x < -200 || z < -200 || x > S + 200 || z > S + 200) continue; const M = q.m
    for (const p of model(q.file).parts) { const pt = (n) => { const X = p.v[n * 8], Y = p.v[n * 8 + 1], Z = p.v[n * 8 + 2]; return [(M[0] * X + M[3] * Y + M[6] * Z + M[9]) / yd - X0, M[1] * X + M[4] * Y + M[7] * Z + M[10], (M[2] * X + M[5] * Y + M[8] * Z + M[11]) / yd - Y0] }
      for (let t = 0; t < p.i.length; t += 3) { const A = pt(p.i[t]), B = pt(p.i[t + 1]), C = pt(p.i[t + 2]), k = Math.min(400, Math.ceil(Math.max(Math.hypot(A[0] - B[0], A[2] - B[2]), Math.hypot(A[0] - C[0], A[2] - C[2]), Math.hypot(B[0] - C[0], B[2] - C[2]), 1) * 1.5))
        for (let i = 0; i <= k; i++) for (let j = 0; j <= k - i; j++) { const u = i / k, v = j / k, w = 1 - u - v, X = Math.floor(A[0] * u + B[0] * v + C[0] * w), Z = Math.floor(A[2] * u + B[2] * v + C[2] * w); if (X < 0 || Z < 0 || X >= S || Z >= S) continue; const up = A[1] * u + B[1] * v + C[1] * w - height[Z * S + X]; if (up > .6 && up < 3) flags[Z * S + X] |= 64 } } } }
  for (let o = 0; o < N; o++) for (let i = head[o]; i >= 0; i = next.a[i]) if (hitY.a[i] > height[o] + .4 && !(over[o] <= hitY.a[i])) over[o] = hitY.a[i]
  for (let o = 0; o < N; o++) if (height[o] === height[o] && !(top[o] > height[o] + .4)) hit(o, height[o], 1)
  const seen = new Uint8Array(hitY.n), open = new Uint8Array(hitY.n), Y = hitY.a, nx = next.a, q = bag(Int32Array, N), at = bag(Int32Array, N)
  for (let o = 0; o < N; o++) for (let i = head[o]; i >= 0; i = nx[i]) { if (!stand.a[i]) continue; let ok = 1; for (let j = head[o]; j >= 0; j = nx[j]) { const d = Y[j] - Y[i]; if (d > .4 && d < 2.2) { ok = 0; break } } if (lev[o] > Y[i] + .5) ok = 0; for (let j = wHead[o]; ok && j >= 0; j = wNext.a[j]) if (wLow.a[j] < Y[i] + 2 && wHigh.a[j] > Y[i] + 1.4) ok = 0; open[i] = ok }
  const walk = new Int32Array(hitY.n), wide = [0]; let done = 0                             // which walk each floor was reached by, and how many floors that walk holds
  const seed = (o, i) => { if (seen[i] || !open[i]) return; seen[i] = 1; q.push(i); at.push(o); const id = wide.length, from = done
    for (; done < q.n; done++) { const o = at.a[done], y = Y[q.a[done]], x = o % S; walk[q.a[done]] = id; flags[o] |= 32; for (const p of [x ? o - 1 : -1, x < S - 1 ? o + 1 : -1, o - S, o + S]) if (p >= 0 && p < N) for (let i = head[p]; i >= 0; i = nx[i]) if (!seen[i] && open[i] && Math.abs(Y[i] - y) < 1.3) { seen[i] = 1; q.push(i); at.push(p) } }
    wide.push(done - from) }
  if (nav) for (let k = 0; k < nav.length; k += 5) { const x = Math.floor(nav[k] / yd - X0), z = Math.floor(nav[k + 1] / yd - Y0); if (x < 0 || z < 0 || x >= S || z >= S) continue; const o = z * S + x; for (let i = head[o]; i >= 0; i = nx[i]) if (Math.abs(Y[i] - nav[k + 2]) < 2.5) seed(o, i) }
  else for (let o = 0; o < N; o += 7) for (let i = head[o]; i >= 0; i = nx[i]) if (Y[i] === height[o]) seed(o, i)
  for (let o = 0; o < N; o++) { const h = height[o], none = h !== h, built = none ? top[o] === top[o] : top[o] > h + 1.5, canal = lev[o] === lev[o] && (none || lev[o] > h - .5) && !(top[o] - .5 > lev[o])
    flags[o] |= (built ? 1 : 0) | (built && over[o] > h + 60 ? 2 : 0) | (canal || (sea[o] === sea[o] && !(built && top[o] > sea[o] + .3)) ? 4 : 0) | (none ? 128 : 0) }
  // In a city, bare ground shut in by buildings that no walk from outside gets to is the hollow between back walls, not a yard: it is drawn as house. Elsewhere such yards are real (Stromgarde's), their gates being shut.
  const towns = CITY.filter((r) => r[0] < (X0 + S) * yd && r[2] > X0 * yd && r[1] < (Y0 + S) * yd && r[3] > Y0 * yd), inTown = (o) => { const u = (o % S + X0) * yd, v = ((o / S | 0) + Y0) * yd; return towns.some((r) => u >= r[0] && u <= r[2] && v >= r[1] && v <= r[3]) }
  if (towns.length) { const was = new Uint8Array(N), list = new Int32Array(N); for (let s = 0; s < N; s++) { if (was[s] || flags[s] & 5 || !inTown(s)) continue; let n = 1, shut = 1; list[0] = s; was[s] = 1
      for (let k = 0; k < n; k++) { const o = list[k], x = o % S; if (!x || x === S - 1 || o < S || o >= N - S) { shut = 0; continue } if (shut) for (let i = head[o]; i >= 0; i = nx[i]) if (walk[i] && wide[walk[i]] > 2e4) shut = 0
        for (const p of [o - 1, o + 1, o - S, o + S]) { if (flags[p] & 4) shut = 0; if (!was[p] && !(flags[p] & 5)) { was[p] = 1; list[n++] = p } } }
      if (shut) for (let k = 0; k < n; k++) flags[list[k]] = flags[list[k]] & 128 | 1 } }
  if (HUTS) for (let y = 0; y < S; y++) { const v = (y + Y0) * yd; if (v < HUTS[1] || v > HUTS[3]) continue; for (let x = 0; x < S; x++) { const u = (x + X0) * yd; if (u >= HUTS[0] && u <= HUTS[2] && flags[y * S + x] & 1 && roofed(y * S + x)) flags[y * S + x] &= ~32 } }
  writeFileSync(`${DIR}/${cx}-${cy}.h`, Buffer.from(grid.buffer)); writeFileSync(file + '~', flags); renameSync(file + '~', file)
  console.log(ID, `${cx}-${cy}`, `${n + 1}/${cores.length}`, ((Date.now() - t0) / 1000).toFixed(1) + 's')
}
