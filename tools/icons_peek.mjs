// The game's own pictures of services and points: to look at, and for icons.py to draw outlines after.
//   node ... --import ./hook.mjs icons_peek.mjs <clone>/app <out>   -> <out>/<name>.png, <out>/names.txt
import { writeFileSync, mkdirSync } from 'node:fs'
import { R, OUT, T, read } from './game.mjs'
const { decodeBlpCutout } = await import(`${R}/src/shared/blp.ts`), { encodePng } = await import(`${R}/src/main/png.ts`)
mkdirSync(OUT, { recursive: true })
const save = (n, w, h, p) => writeFileSync(`${OUT}/${n}.png`, encodePng(p, w, h, 4))
for (let i = 136451; i <= 136470; i++) { const b = read(i); if (b) try { const c = decodeBlpCutout(b); save(`track-${i}`, c.width, c.height, c.rgba) } catch (e) { console.log(i, e.message) } }
const file = new Map(T(897470).rows.map((r) => [r.id, r.int(1)])), got = new Map(), names = []
const want = process.argv[4] ? new RegExp(process.argv[4], 'i') : null
for (const r of T(897532).rows) { const n = r.text(0), [l, rt, t, b] = [5, 6, 7, 8].map((k) => r.int(k)); names.push(`${n}\t${rt - l}x${b - t}\t${file.get(r.int(2))}`)
  if (!want?.test(n)) continue
  const f = file.get(r.int(2)); if (!got.has(f)) { let c = null; try { c = decodeBlpCutout(read(f)) } catch {} got.set(f, c) }
  const c = got.get(f), w = rt - l, h = b - t; if (!c || w < 1 || h < 1) { console.log('unread', n); continue }
  const o = new Uint8Array(w * h * 4); for (let y = 0; y < h; y++) o.set(c.rgba.subarray(((t + y) * c.width + l) * 4, ((t + y) * c.width + rt) * 4), y * w * 4)
  save(`sheet-${n.replace(/[^\w-]/g, '_')}`, w, h, o) }
writeFileSync(`${OUT}/names.txt`, names.sort().join('\n'))
