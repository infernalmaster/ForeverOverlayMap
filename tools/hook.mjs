import { registerHooks } from 'node:module'
registerHooks({ resolve(s, c, n) { if (/^\.\.?\//.test(s) && !/\.(ts|mjs|js|json)$/.test(s)) { try { return n(s + '.ts', c) } catch { return n(s + '/index.ts', c) } } return n(s, c) } })
