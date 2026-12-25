// The App Store pictures: one long picture, cut into ten. One line runs through all of them, and phones, papers and
// covers cross the cuts, so the pictures belong together when people swipe.
//
//   node tools/screenshots/carousel.js --shots shots                      every language, iPhone and iPad -> assets/store
//   node tools/screenshots/carousel.js --shots shots --locale de,fr --device iphone
//   node tools/screenshots/carousel.js --shots DIR --flat --locale en     DIR holds <scene>.png for one language
//   node tools/screenshots/carousel.js --check [--locale de]              only: do the captions fit? (no screenshots needed)
//   ... --jpeg --medium                                                   also the medium iPhone, in iphone-medium
//   ... --jpeg                                                            .jpg files, much smaller than .png
//   ... --strip FILE.png                                                  also the whole strip as one small picture
//
// Screenshots: <shots>/<locale>/<iphone|ipad>/NN-<scene>.png, made by shoot.sh. Captions: appstore/final/<locale>/
// screenshot_captions.txt, two lines for each picture: the title, then the line under it. Needs Playwright.
const fs = require('fs'), path = require('path'), os = require('os')
const { chromium } = require('playwright')

const ROOT = path.resolve(__dirname, '../..')
const FONTS = ROOT + '/DyslexiaRead/Resources/Fonts', BOOKS = ROOT + '/DyslexiaRead/Resources/Books'
const has = name => process.argv.includes('--' + name)
const arg = (name, or) => { const i = process.argv.indexOf('--' + name); return i > 0 ? process.argv[i + 1] : or }
const LOCALES = 'en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi'.split(' ')
const COUNT = 10

const cream = '#FBF8F0', ink = '#1F1F1F', brown = '#6B4423', teal = '#045D69', indigo = '#425198', plum = '#652152',
  green = '#315E39', rust = '#8C3B2A'
// One entry for each picture: the ground, the colour of the line on it, the colour of the words.
const FRAMES = [
  { name: '01-crowded-page', bg: '#F8DED3', line: rust, ink },
  { name: '02-now-calm', bg: teal, line: cream, ink: cream },
  { name: '03-listen', bg: indigo, line: cream, ink: cream },
  { name: '04-pdf', bg: '#F3E2C9', line: brown, ink },
  { name: '05-pages-or-scroll', bg: '#CFE7E6', line: teal, ink },
  { name: '06-picture-books', bg: green, line: cream, ink: cream },
  { name: '07-study', bg: plum, line: cream, ink: cream },
  { name: '08-compare', bg: '#F8DED3', line: rust, ink },
  { name: '09-soft-at-night', bg: '#26304A', line: '#C4CDEB', ink: '#EDE9E0' },
  { name: '10-yours-alone', bg: cream, line: teal, ink },
]

// Everything is drawn in points. An iPhone picture is 440 x 956 points at 3x, an iPad picture 1032 x 1376 at 2x.
// `lineY` is the height of the line, `cap.bottom` the lowest point the words may reach (`cap.deep` in picture 4, where the
// line hangs lower on the iPhone, so the title there may have three lines). `tick` is the check mark at the end.
const DEVICES = {
  iphone: {
    w: 440, h: 956, scale: 3, lineY: 284, stroke: 9, sway: 1, rise: 1, tick: [42, 38],
    cap: { x: 34, top: 56, width: 376, title: 61, text: 21, gap: 14, bottom: 262, deep: 336 },
    screen: { w: 440, h: 956, radius: 44, bezel: 7 },
    sheet: [20, 322, 436, 660, -5], sheetType: 1,
    screens: [['reading', 478, 324, .84], ['listening', 918, 324, .84], ['report', 1356, 360, .80], ['reading', 1790, 330, .62],
      ['scroll', 1996, 398, .63], ['gallery', 2300, 330, .62], ['study', 2690, 326, .83], ['compare', 3118, 360, .80],
      ['dark', 3560, 324, .84], ['library', 3998, 384, .80]],
    covers: [[2560, 352, 122, 160, 5], [2552, 540, 122, 160, -5], [2562, 728, 122, 160, 6]],
    slips: [['212', 1716, 430, 9], ['© 2019 Acta Lorem', 1690, 560, -7], ['ISSN 0000-0000', 1734, 700, 11], ['Vol. 14, no. 3', 1700, 850, -10]],
    slipType: 14, moon: [3850, 136, 86],
  },
  ipad: {
    w: 1032, h: 1376, scale: 2, lineY: 356, stroke: 14, sway: 1.7, rise: 1.7, tick: [28, 50],
    cap: { x: 72, top: 78, width: 888, title: 92, text: 32, gap: 16, bottom: 306, deep: 306 },
    screen: { w: 1032, h: 1376, radius: 26, bezel: 14 },
    sheet: [70, 420, 960, 1040, -4], sheetType: 1.9,
    screens: [['reading', 1178, 420, .72], ['listening', 2210, 420, .72], ['report', 3228, 420, .72], ['reading', 4186, 420, .52],
      ['scroll', 4660, 620, .53], ['gallery', 5296, 420, .64], ['study', 6350, 420, .72], ['compare', 7370, 420, .72],
      ['dark', 8402, 420, .72], ['library', 9434, 444, .72]],
    covers: [[6010, 430, 236, 310, 5], [5996, 760, 236, 310, -5], [6014, 1086, 236, 310, 6]],
    slips: [['212', 4040, 500, 9], ['© 2019 Acta Lorem', 3930, 720, -7], ['ISSN 0000-0000', 4010, 940, 11], ['Vol. 14, no. 3', 3950, 1180, -10]],
    slipType: 24, moon: [9110, 120, 150],
  },
}
const COVERS = ['the-pied-piper/cover.webp', 'maria-and-the-butterflies/cover.webp', 'down-in-the-deep-sea/cover.webp']
const MOON = 'the-night-sky/moon-eclipse.webp'

// How far each border between two colours wanders from the cut, from top to bottom.
const BORDERS = [[0, 0, 0, 0], [-6, 70, -60, 40], [8, -60, 90, -30], [-6, 60, -90, 50], [4, -70, 60, -60], [-4, 80, -50, 30],
  [6, -60, 100, -20], [-6, 60, -60, 60], [4, -80, 60, -40], [-4, 70, -70, 30], [0, 0, 0, 0]]
const LOREM = 'Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum. Sed ut perspiciatis unde omnis iste natus error sit voluptatem accusantium doloremque laudantium, totam rem aperiam, eaque ipsa quae ab illo inventore veritatis et quasi architecto beatae vitae dicta sunt explicabo. '

/** A smooth line through a list of points. */
function through(p, k) {
  const f = v => v.toFixed(1)
  let d = `M${p[0].map(f)}`
  for (let i = 0; i < p.length - 1; i++) {
    const a = p[i - 1] || p[i], b = p[i], c = p[i + 1], e = p[i + 2] || c
    d += ` C${f(b[0] + (c[0] - a[0]) * k / 3)},${f(b[1] + (c[1] - a[1]) * k / 3)} ${f(c[0] - (e[0] - b[0]) * k / 3)},${f(c[1] - (e[1] - b[1]) * k / 3)} ${f(c[0])},${f(c[1])}`
  }
  return d
}

/** The line, drawn once for the iPhone (440 points a picture, line at 284) and stretched for the iPad. */
function thread(D) {
  const X = x => x * D.w / 440, Y = y => D.lineY + (y - 284) * D.rise, P = ([x, y]) => [X(x), Y(y)], y0 = 284
  const tangle = [[52, 640], [96, 520], [196, 452], [318, 500], [352, 610], [262, 700], [136, 690], [84, 590], [150, 492], [286, 476],
    [384, 560], [372, 700], [258, 790], [134, 772], [92, 676], [168, 570], [300, 566], [356, 660], [286, 752], [180, 742], [150, 640],
    [226, 540], [346, 480], [404, 380], [432, 310], [470, y0]]
  const calm = [[470, y0], [620, y0], [760, y0], [906, y0]]
  const voice = []
  for (let k = 0; k <= 34; k++) {
    const env = Math.sin(Math.PI * k / 34), beat = [.35, .9, .55, 1, .4, .75, 1, .5][k % 8]
    voice.push([926 + k * 10.4, y0 + (k % 2 ? -1 : 1) * 19 * env * beat])
  }
  const fall = [[1296, y0], [1316, y0 + 4], [1338, y0 + 42], [1370, y0 + 57], [1450, y0 + 57], [1600, y0 + 56], [1700, y0 + 50],
    [1790, y0 + 10], [1880, y0], [2040, y0], [2150, y0 + 18], [2230, y0 + 34], [2310, y0 + 12], [2420, y0], [2560, y0], [2650, y0 + 4],
    [2740, y0], [2900, y0]]
  // The iPad words end higher and its screens start at one height, so there the line stays level where the phone's dips.
  const flat = D.w > 600 ? p => [p[0], y0 + (p[1] - y0) * .2] : p => p
  const r = 25 * D.sway, cx = X(2962), y = D.lineY
  const clock = ` L${cx},${y} A${r},${r} 0 1 0 ${cx - .1},${y} L${X(3098)},${y}`
  const two = s => `M${X(3098)},${y} C${X(3150)},${y} ${X(3150)},${y + s * 17 * D.sway} ${X(3200)},${y + s * 17 * D.sway} L${X(3400)},${y + s * 17 * D.sway} C${X(3450)},${y + s * 17 * D.sway} ${X(3450)},${y} ${X(3502)},${y}`
  const q = D.sway, hx = X(4252), [low, tip] = D.tick
  const end = through([[3502, y0], [3600, y0], [3720, y0 - 6], [3840, y0 + 5], [3960, y0], [4080, y0 - 2], [4190, y0]].map(P), .8)
    + ` C${hx - 26 * q},${y} ${hx - 16 * q},${y + 4 * q} ${hx},${y + 20 * q} L${hx + 22 * q},${y + low * q} L${hx + 84 * q},${y - tip * q}`
  return {
    tangle: through(tangle.map(P), .58),
    rest: [through([...calm, ...voice, ...fall.map(flat)].map(P), .62) + clock, two(-1), two(1), end],
  }
}

/** The shape of one coloured ground. */
function ground(D, i) {
  const border = n => {
    const x = D.w * n, b = BORDERS[n].map(v => x + v * D.sway)
    return [[b[0], 0], [b[1], D.h / 3], [b[2], D.h * 2 / 3], [b[3], D.h]]
  }
  const l = border(i), r = border(i + 1)
  return `M${l[0]} C${l[1]} ${l[2]} ${l[3]} L${r[3]} C${r[2]} ${r[1]} ${r[0]} Z`
}

const data = file => `data:image/${path.extname(file).slice(1).replace('jpg', 'jpeg')};base64,${fs.readFileSync(file).toString('base64')}`
const safe = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;')
/** Each sentence of a title starts on its own line: "Open a PDF." / "Skip the clutter." */
const sentences = s => safe(s).split(/(?<=[.!?…]) /).map(t => `<span>${t}</span>`).join(' ')

function captions(locale) {
  const file = `${ROOT}/appstore/final/${locale}/screenshot_captions.txt`
  const lines = fs.readFileSync(arg('captions', file), 'utf8').replace(/\r/g, '').replace(/\n$/, '').split('\n')
  if (lines.length !== 2 * COUNT) throw new Error(`${file}: ${lines.length} lines, need ${2 * COUNT}`)
  return Array.from({ length: COUNT }, (_, i) => ({ title: lines[2 * i], text: lines[2 * i + 1] }))
}

function page(D, words, shot) {
  const width = D.w * COUNT, C = D.cap, T = thread(D), S = D.screen
  const box = (x, y, w, h, turn = 0) => `left:${x}px;top:${y}px;width:${w}px;height:${h}px;transform:rotate(${turn}deg)`
  const svg = (cls, inner) => `<svg class="${cls}" width="${width}" height="${D.h}" viewBox="0 0 ${width} ${D.h}">${inner}</svg>`
  const lineStyle = `fill="none" stroke-width="${D.stroke}" stroke-linecap="round" stroke-linejoin="round"`
  const s = D.sheetType, [mx, my, md] = D.moon
  return `<!doctype html><meta charset="utf8"><style>
@font-face{font-family:Title;src:url("file://${__dirname}/fonts/LiterataTitle.ttf")}
@font-face{font-family:Text;src:url("file://${FONTS}/AtkinsonHyperlegible-Regular.ttf")}
*{box-sizing:border-box}
body{margin:0;width:${width}px;height:${D.h}px;position:relative;overflow:hidden;background:${cream};font-family:Text}
svg{position:absolute;inset:0}.back{z-index:1}.front{z-index:4}
.cap{position:absolute;top:${C.top}px;width:${C.width}px;z-index:9}
.cap h2{font:400 ${C.title}px/1.04 Title;letter-spacing:-.013em;margin:0 0 ${C.gap}px;text-wrap:balance}
.cap h2 span{display:block;text-wrap:balance}
.cap p{font:400 ${C.text}px/1.34 Text;margin:0;max-width:${Math.round(C.width * .95)}px;text-wrap:balance}
.screen{position:absolute;background:${ink};box-shadow:0 0 0 1px #6b665c inset,0 0 0 ${S.bezel}px ${ink},0 0 0 ${S.bezel + 1}px #57534b,0 26px 60px rgba(20,16,10,.34)}
.screen img{width:100%;height:100%;display:block}
.cover{position:absolute;object-fit:cover;border-radius:${12 * D.sway}px;box-shadow:0 14px 34px rgba(20,16,10,.32);z-index:6}
.sheet{position:absolute;background:#fff;z-index:3;padding:${18 * s}px ${20 * s}px;box-shadow:0 18px 50px rgba(60,20,10,.28);font-family:"Liberation Serif",Times,serif;color:#111;overflow:hidden}
.sheet header{display:flex;justify-content:space-between;font-size:${7.5 * s}px;border-bottom:.5px solid #333;padding-bottom:3px;margin-bottom:${8 * s}px}
.sheet h4{font-size:${14 * s}px;line-height:1.05;margin:0 0 ${7 * s}px;text-align:center}
.sheet p{columns:2;column-gap:${10 * s}px;font-size:${8.6 * s}px;line-height:1.08;text-align:justify;margin:0}
.sheet footer{position:absolute;left:${20 * s}px;right:${20 * s}px;bottom:0;background:#fff;border-top:.5px solid #333;font-size:${6.6 * s}px;padding:3px 0 ${12 * s}px}
.slip{position:absolute;background:#fff;color:#4F4A41;font:${D.slipType}px "Liberation Serif",Times,serif;padding:.5em .93em;z-index:7;box-shadow:0 6px 18px rgba(60,40,10,.22);white-space:nowrap;border-radius:2px}
.moon{position:absolute;border-radius:50%;z-index:3;box-shadow:0 0 40px rgba(240,200,150,.25);background-size:${md * 1.64}px auto;background-position:${-md * .267}px ${-md * .512}px}
</style><body>
${svg('back', `<defs>${FRAMES.map((f, i) => `<clipPath id="g${i}"><path d="${ground(D, i)}"/></clipPath>`).join('')}</defs>
${FRAMES.map((f, i) => `<path d="${ground(D, i)}" fill="${f.bg}"/>`).join('')}
${FRAMES.map((f, i) => `<g clip-path="url(#g${i})" stroke="${f.line}" ${lineStyle}>${T.rest.map(d => `<path d="${d}"/>`).join('')}</g>`).join('')}`)}
${words.map((c, i) => `<div class="cap" data-i="${i}" style="left:${D.w * i + C.x}px;color:${FRAMES[i].ink}"><h2>${sentences(c.title)}</h2><p>${safe(c.text)}</p></div>`).join('\n')}
<div class="sheet" style="${box(...D.sheet)}"><header><span>ACTA LOREM IPSUM, VOL. 14, NO. 3 (2019)</span><span>212</span></header>
<h4>De consectetur adipiscing elit: tempor incididunt ut labore</h4><p>${LOREM.repeat(9)}</p>
<footer>¹ Ibid., pp. 88–91.  ² Cf. supra, n. 14.  © 2019 Acta Lorem. ISSN 0000-0000. Omnia iura reservata.</footer></div>
${svg('front', `<g ${lineStyle}><path clip-path="url(#g0)" stroke="${FRAMES[0].line}" d="${T.tangle}"/><path clip-path="url(#g1)" stroke="${FRAMES[1].line}" d="${T.tangle}"/></g>`)}
${shot ? D.screens.map(([scene, x, y, k]) => `<div class="screen" style="${box(x, y, S.w * k, S.h * k)};border-radius:${(S.radius + 2) * k}px;z-index:5"><img src="${data(shot(scene))}" style="border-radius:${S.radius * k}px"></div>`).join('') : ''}
${shot ? D.covers.map((c, i) => `<img class="cover" src="${data(`${BOOKS}/${COVERS[i]}`)}" style="${box(...c)}">`).join('') : ''}
${D.slips.map(([t, x, y, turn]) => `<div class="slip" style="left:${x}px;top:${y}px;transform:rotate(${turn}deg)">${t}</div>`).join('')}
<div class="moon" style="${box(mx, my, md, md)}${shot ? `;background-image:url(${data(`${BOOKS}/${MOON}`)})` : ''}"></div>
</body>`
}

/** Where the ring of picture 7 is, with its stroke (see `clock` in `thread`). */
const ringOf = D => ({ left: 2962 * D.w / 440 - 25 * D.sway - D.stroke, top: D.lineY - 50 * D.sway - D.stroke })

/** Runs in the page. Makes long titles smaller until every caption fits; gives back the ones that do not. */
function fit({ title, text, gap, bottom, deep, lineY, stroke, ring }) {
  const moon = document.querySelector('.moon')
  const caps = [...document.querySelectorAll('.cap')].map(el => {
    const h = el.querySelector('h2'), p = el.querySelector('p'), i = +el.dataset.i
    if (i === 8) p.style.maxWidth = moon.offsetLeft - el.offsetLeft - gap + 'px'   // the line under the title ends before the moon
    return { el, h, p, i, limit: i === 3 ? deep : bottom, most: i === 3 ? 3 : 2 }
  })
  // In picture 7 the line makes a ring. Words that reach down to it must end before it.
  const hitsRing = c => {
    if (c.i !== 6) return false
    const words = document.createRange()
    words.selectNodeContents(c.p)
    return [...words.getClientRects()].some(r => r.bottom > ring.top - 6 && r.right > ring.left - 10)
  }
  const lines = (n, size, k) => Math.round(n.offsetHeight / (size * k))
  const ok = (c, size) => c.h.scrollWidth <= c.h.clientWidth && lines(c.h, size, 1.04) <= c.most
    && c.el.offsetTop + c.el.offsetHeight <= c.limit && !hitsRing(c)
  const set = (c, size, small) => { c.h.style.fontSize = size + 'px'; c.p.style.fontSize = small + 'px' }
  const sizes = caps.map(c => {
    if (c.i === 6) {      // the longest words may need the width before the ring
      set(c, title, text)
      if (hitsRing(c)) c.p.style.maxWidth = ring.left - 20 - c.el.offsetLeft + 'px'
    }
    for (const small of [text, text * .95, text * .9]) {
      for (let size = title; size >= title * .62; size--) { set(c, size, small); if (ok(c, size)) return size }
    }
    return 0
  })
  // One size for the titles looks calmest. Only a title with a very long word is smaller than the rest.
  const common = Math.min(...sizes.filter(v => v >= title * .8), title)
  caps.forEach((c, i) => { if (sizes[i] > common) c.h.style.fontSize = common + 'px' })
  // The moon moves down until it touches no word.
  const words = document.createRange()
  words.selectNodeContents(caps[8].el)
  const touches = () => [...words.getClientRects()].some(r => {
    const m = moon.getBoundingClientRect()
    return r.right > m.left - 6 && r.left < m.right + 6 && r.bottom > m.top - 4 && r.top < m.bottom + 4 && r.width < caps[8].el.offsetWidth
  })
  while (touches() && moon.offsetTop + moon.offsetHeight < lineY - stroke * 1.5) moon.style.top = moon.offsetTop + 2 + 'px'
  return caps.filter((c, i) => !sizes[i]).map(c => c.i + 1)
}

async function main() {
  const locales = arg('locale', '') ? arg('locale').split(',') : LOCALES
  const devices = arg('device', '') ? arg('device').split(',') : Object.keys(DEVICES)
  const out = arg('out', ROOT + '/assets/store'), shots = arg('shots', ''), check = has('check')
  if (!shots && !check) throw new Error('--shots DIR is missing (or use --check)')
  const jpeg = has('jpeg'), missing = [], problems = [], browser = await chromium.launch()
  let made = 0
  for (const locale of locales) for (const device of devices) {
    const D = DEVICES[device], dir = has('flat') ? shots : `${shots}/${locale}/${device}`
    let shot = null
    if (!check) {
      const files = fs.existsSync(dir) ? fs.readdirSync(dir) : []
      const find = scene => files.find(f => new RegExp(`^(\\d+-)?${scene}\\.png$`).test(f))
      const gone = [...new Set(D.screens.map(s => s[0]))].filter(s => !find(s))
      if (gone.length) { missing.push(`${dir}: ${gone.join(', ')}`); continue }
      shot = scene => `${dir}/${find(scene)}`
    }
    const html = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'lagom-store-')), 'page.html')
    fs.writeFileSync(html, page(D, captions(locale), shot))
    const p = await browser.newPage({ viewport: { width: D.w * COUNT, height: D.h }, deviceScaleFactor: check ? 1 : D.scale })
    await p.goto('file://' + html)
    await p.evaluate(() => document.fonts.ready)
    const bad = await p.evaluate(fit, { ...D.cap, lineY: D.lineY, stroke: D.stroke, ring: ringOf(D) })
    if (bad.length) problems.push(`${locale} ${device}: the words do not fit in picture ${bad.join(', ')}`)
    if (!check) {
      const to = `${out}/${locale}/${device}`
      fs.mkdirSync(to, { recursive: true })
      // Only this tool's own kind of file is taken away, so no old picture is uploaded beside the new ones.
      for (const f of fs.readdirSync(to)) if (/^\d\d-[a-z0-9-]+\.(png|jpg)$/.test(f)) fs.unlinkSync(`${to}/${f}`)
      for (let i = 0; i < COUNT; i++) {
        await p.screenshot({ path: `${to}/${FRAMES[i].name}.${jpeg ? 'jpg' : 'png'}`, ...(jpeg ? { type: 'jpeg', quality: 92 } : {}), clip: { x: D.w * i, y: 0, width: D.w, height: D.h } })
        made++
      }
      // The medium iPhone (1206 x 2622) has the same shape, so it gets the same pictures, smaller.
      if (device === 'iphone' && jpeg && has('medium')) {
        const small = `${out}/${locale}/iphone-medium`, m = await browser.newPage({ viewport: { width: 1206, height: 2622 } })
        fs.mkdirSync(small, { recursive: true })
        for (const f of fs.readdirSync(small)) if (/^\d\d-[a-z0-9-]+\.(png|jpg)$/.test(f)) fs.unlinkSync(`${small}/${f}`)
        for (const { name } of FRAMES) {
          fs.writeFileSync(html + '.m.html', `<body style="margin:0"><img src="file://${path.resolve(to)}/${name}.jpg" style="display:block;width:1206px;height:2622px">`)
          await m.goto('file://' + html + '.m.html')
          await m.screenshot({ path: `${small}/${name}.jpg`, type: 'jpeg', quality: 90 })
          made++
        }
        await m.close()
      }
    }
    if (arg('strip', '')) {
      const small = await browser.newPage({ viewport: { width: D.w * COUNT, height: D.h }, deviceScaleFactor: 1 })
      await small.goto('file://' + html)
      await small.evaluate(() => document.fonts.ready)
      await small.evaluate(fit, { ...D.cap, lineY: D.lineY, stroke: D.stroke, ring: ringOf(D) })
      await small.screenshot({ path: arg('strip').replace(/(\.png)?$/, `${locales.length * devices.length > 1 ? `-${locale}-${device}` : ''}.png`) })
      await small.close()
    }
    await p.close()
    fs.rmSync(path.dirname(html), { recursive: true })
  }
  await browser.close()
  if (!check) console.log(`${made} pictures in ${out}`)
  for (const m of missing) console.error('No screenshot in ' + m)
  for (const m of problems) console.error(m)
  if (missing.length || problems.length) process.exit(1)
  if (check) console.log('All captions fit.')
}
main().catch(e => { console.error(e.message); process.exit(1) })
