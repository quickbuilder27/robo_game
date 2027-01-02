// Usage: node tools/preview/shoot.js <folder with node_modules/three and @fontsource/fredoka-one> <jobs.json>
// job: { json, out, width, height, query, scale }. Also reports text that does not fit its box.
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path')
const [lib, jobsFile] = process.argv.slice(2), jobs = JSON.parse(fs.readFileSync(jobsFile))
const server = http.createServer((q, a) => {
  const u = decodeURIComponent(q.url.split('?')[0])
  const f = u == '/' ? path.join(__dirname, 'render.html') : u == '/font.woff2' ? lib + '/node_modules/@fontsource/fredoka-one/files/fredoka-one-latin-400-normal.woff2'
    : u.startsWith('/three/') ? lib + '/node_modules/three/build/' + path.basename(u) : jobs.find(j => '/' + path.basename(j.json) == u)?.json
  if (!f || !fs.existsSync(f)) { a.writeHead(404); return a.end() }
  a.writeHead(200, { 'content-type': f.endsWith('.html') ? 'text/html' : f.endsWith('.js') ? 'text/javascript' : 'application/octet-stream' }); fs.createReadStream(f).pipe(a)
}).listen(0, async () => {
  const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] })
  for (const j of jobs) {
    const p = await b.newPage({ viewport: { width: j.width, height: j.height }, deviceScaleFactor: j.scale || 1 })
    p.on('pageerror', e => { console.log('PAGE ERROR', e.message); process.exit(1) })
    await p.goto(`http://localhost:${server.address().port}/?file=/${path.basename(j.json)}&${j.query || ''}`)
    await p.waitForFunction(() => document.title == 'ready', null, { timeout: 50000 })
    const bad = await p.evaluate(() => [...document.querySelectorAll('[data-text]')].filter(e => { const s = e.querySelector('span'); return s.offsetHeight > e.clientHeight + 3 || s.scrollWidth > e.clientWidth + 2 }).map(e => e.dataset.text))
    console.log(path.basename(j.out), bad.length ? 'TEXT TOO BIG: ' + JSON.stringify(bad) : 'text fits')
    await p.screenshot({ path: j.out }); await p.close()
  }
  await b.close(); server.close()
})
