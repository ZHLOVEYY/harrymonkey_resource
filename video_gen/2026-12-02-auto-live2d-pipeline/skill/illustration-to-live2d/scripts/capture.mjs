// node capture.mjs <url> <seconds> <out_dir> [WxH]
// Frame-exact capture of a page that exposes window.renderAt(t): one JPEG per frame at 30 fps into
// <out_dir>/frames/%05d.jpg, so the video clock and the audio clock share the same origin.
import { createRequire } from 'node:module'
import { join } from 'node:path'
import { mkdirSync } from 'node:fs'
const require = createRequire(process.env.NODE_PATH ? join(process.env.NODE_PATH, 'x.js') : import.meta.url)
const { chromium } = require('playwright-core')

const [url, secs = '10', out = '.', res = '1920x1080', times = ''] = process.argv.slice(2)
const [width, height] = res.split('x').map(Number)
const FPS = 30
const frames = join(out, 'frames')
mkdirSync(frames, { recursive: true })

const browser = await chromium.launch({ channel: 'chrome', headless: true, args: ['--enable-webgl', '--ignore-gpu-blocklist'] })
const ctx = await browser.newContext({ viewport: { width, height }, deviceScaleFactor: 1 })
const page = await ctx.newPage()
page.on('pageerror', e => console.log(`page error: ${e.message}`))
page.on('console', m => { if (m.type() === 'error') console.log(`console error: ${m.text()}`) })
await page.goto(url, { waitUntil: 'load' })
await page.waitForFunction(() => window.ready === true, null, { timeout: 60000 })
const list = times ? times.split(',').map(Number) : null
const n = list ? list.length : Math.round(Number(secs) * FPS)
const t0 = Date.now()
for (let i = 0; i < n; i++) {
  await page.evaluate(t => window.renderAt(t), list ? list[i] : i / FPS)
  await page.screenshot({ path: join(frames, `${String(i).padStart(5, '0')}.jpg`), type: 'jpeg', quality: 95, clip: { x: 0, y: 0, width, height } })
  if (i % 150 === 0) console.log(`frame ${i}/${n}  ${((Date.now() - t0) / 1000).toFixed(1)}s`)
}
const info = await page.evaluate(() => { const gl = document.getElementById('gl').getContext('webgl2'); const e = gl.getExtension('WEBGL_debug_renderer_info'); return e ? gl.getParameter(e.UNMASKED_RENDERER_WEBGL) : 'n/a' })
console.log(`captured ${n} frames in ${((Date.now() - t0) / 1000).toFixed(1)}s  renderer: ${info}`)
await browser.close()
