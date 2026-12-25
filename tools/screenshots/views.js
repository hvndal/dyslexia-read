// Apple's creative assets for each language, from the same screenshots and words as carousel.js. The App Store shows them
// from iOS 27: https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications
//   assets/header/<locale>.png   3840 x 1646: the header of the product page. Must be a PNG.
//   assets/search/<locale>.jpg   3840 x 2560: the search result. Without it the App Store shows the first three screenshots.
//   assets/universal/<locale>.png  5244 x 2950: one picture that can be used for both, and where Apple features apps. Must be a PNG.
// Upload by hand: App Store Connect > the app > Asset Library > + > Upload Creative Assets.
//
//   node tools/screenshots/views.js --shots DIR [--locale de,fr] [--out assets] [--safe]
//   --safe draws Apple's safe area on the pictures, to check them. Never upload those.
const fs = require('fs'), path = require('path'), os = require('os')
const { chromium } = require('playwright')

const ROOT = path.resolve(__dirname, '../..'), RES = ROOT + '/DyslexiaRead/Resources'
const arg = (name, or) => { const i = process.argv.indexOf('--' + name); return i > 0 ? process.argv[i + 1] : or }
const LOCALES = 'en es fr fr-CA de it pt-BR pt-PT nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi'.split(' ')
const safe = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;')
const url = f => 'file://' + f
const FONTS = `@font-face{font-family:Title;src:url("${url(__dirname + '/fonts/LiterataTitle.ttf')}")}
@font-face{font-family:Text;src:url("${url(RES + '/Fonts/AtkinsonHyperlegible-Regular.ttf')}")}*{box-sizing:border-box}`
const cream = '#FBF8F0', ink = '#1F1F1F', teal = '#045D69', rust = '#8C3B2A', peach = '#F8DED3'

function find(dir, scene) {
  const f = fs.readdirSync(dir).find(f => new RegExp(`^(\\d+-)?${scene}\\.png$`).test(f))
  if (!f) throw new Error(`${dir}: no ${scene}`)
  return url(`${dir}/${f}`)
}

// All numbers are half of Apple's pixels. `safe` is the area that is never cut off: x, y, width, height.
const KINDS = {
  header: { w: 1920, h: 823, safe: [548.5, 246.5, 823, 330.5], title: 64, text: 25, words: 450, phones: [[1030, 196, .76], [1412, 300, .6]], line: 640, type: 'png' },
  search: { w: 1920, h: 1280, safe: [418, 382.5, 1084, 515], title: 104, text: 38, words: 610, phones: [[1064, 330, .98], [1540, 470, .76]], line: 1010, type: 'jpeg' },
  // The safe area is narrow: words above, the phone under them, two more phones at the sides that may be cut off.
  universal: { w: 2622, h: 1475, safe: [960.5, 330, 701, 481], title: 92, text: 32, words: 701, wordsHigh: 236, middle: true, phones: [[1021, 590, 1.32], [1676, 800, 1.1], [462, 800, 1.1]], line: 650, tangle: 640, type: 'png' }
}

function picture(kind, locale, dir) {
  const { w, h, safe: [sx, sy, sw, sh], title, text, words: width, wordsHigh, middle, phones, line, tangle: room } = KINDS[kind]
  const words = fs.readFileSync(`${ROOT}/appstore/final/${locale}/screenshot_captions.txt`, 'utf8').split('\n')
  const phone = (scene, [x, y, k]) => `<div class="phone" style="left:${x}px;top:${y}px;width:${440 * k}px;height:${956 * k}px;border-radius:${46 * k}px"><img src="${find(dir, scene)}" style="border-radius:${44 * k}px"></div>`
  const edge = room || sx - 88, bend = `C${edge + 70},${h * .34} ${edge - 50},${h * .66} ${edge + 20},${h}`
  const k = edge / 520, at = (x, y) => `${(x * k).toFixed(1)},${(line + (y - 316) * k * 1.1).toFixed(1)}`
  const tangle = `M${at(70, 300)} C${at(150, 190)} ${at(300, 200)} ${at(330, 275)} C${at(355, 345)} ${at(210, 390)} ${at(160, 320)} C${at(120, 255)} ${at(260, 205)} ${at(370, 235)} C${at(450, 262)} ${at(380, 370)} ${at(270, 362)} C${at(190, 352)} ${at(230, 262)} ${at(330, 270)} C${at(420, 285)} ${at(440, 316)} ${at(500, 316)} L${w},${line}`
  return `<!doctype html><meta charset="utf8"><style>${FONTS}
body{margin:0;width:${w}px;height:${h}px;position:relative;overflow:hidden;background:${teal};font-family:Text}
svg{position:absolute;inset:0}
.words{position:absolute;left:${sx}px;top:${sy}px;width:${width}px;height:${wordsHigh || sh}px;z-index:3;color:${cream};display:flex;flex-direction:column;justify-content:center${middle ? ';text-align:center' : ''}}
h1{font:400 ${title}px/1.06 Title;letter-spacing:-.013em;margin:0;text-wrap:balance}p{font:400 ${text}px/1.35 Text;margin:${text * .7}px 0 0;text-wrap:balance}
.phone{position:absolute;background:${ink};z-index:2;box-shadow:0 0 0 7px ${ink},0 0 0 8px #57534b,0 22px 54px rgba(10,20,20,.4)}.phone img{width:100%;height:100%;display:block}
.safe{position:absolute;left:${sx}px;top:${sy}px;width:${sw}px;height:${sh}px;outline:3px dashed #ff2d92;z-index:9}
</style><body>
<svg viewBox="0 0 ${w} ${h}" width="${w}" height="${h}" fill="none"><path d="M0,0 H${edge} ${bend} H0 Z" fill="${peach}"/>
<defs><clipPath id="l"><path d="M0,0 H${edge} ${bend} H0 Z"/></clipPath><clipPath id="r"><path d="M${edge},0 ${bend} H${w} V0 Z"/></clipPath></defs>
${[['l', rust], ['r', cream]].map(([c, s]) => `<path clip-path="url(#${c})" stroke="${s}" stroke-width="${{ header: 10, search: 13, universal: 15 }[kind]}" stroke-linecap="round" d="${tangle}"/>`).join('')}</svg>
<div class="words"><h1>${safe(words[2])}</h1><p>${safe(words[3])}</p></div>
${phones[2] ? phone('listening', phones[2]) : ''}${phone('gallery', phones[1])}${phone('reading', phones[0])}
${process.argv.includes('--safe') ? '<div class="safe"></div>' : ''}</body>`
}

async function main() {
  const shots = path.resolve(arg('shots', 'shots')), locales = arg('locale', '') ? arg('locale').split(',') : LOCALES
  const browser = await chromium.launch(), tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'lagom-views-'))
  const out = path.resolve(arg('out', ROOT + '/assets'))
  for (const l of locales) for (const kind of Object.keys(KINDS)) {
    const { w, h, type } = KINDS[kind], to = `${out}/${kind}/${l}.${type === 'png' ? 'png' : 'jpg'}`
    fs.writeFileSync(tmp + '/v.html', picture(kind, l, `${shots}/${l}/iphone`))
    const p = await browser.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: 2 })
    await p.goto('file://' + tmp + '/v.html')
    await p.evaluate(() => document.fonts.ready)
    // Long words get smaller until they fit the safe area.
    const fits = await p.evaluate(() => {
      const el = document.querySelector('.words'), t = el.querySelector('h1'), p = el.querySelector('p')
      const tall = () => p.getBoundingClientRect().bottom - t.getBoundingClientRect().top > el.clientHeight || t.scrollWidth > el.clientWidth || p.scrollWidth > el.clientWidth
      const start = parseFloat(getComputedStyle(t).fontSize)
      let size = start
      while (size > start * .55 && tall()) t.style.fontSize = --size + 'px'
      return !tall()
    })
    if (!fits) { console.error(`${to}: the words do not fit`); process.exitCode = 1 }
    fs.mkdirSync(path.dirname(to), { recursive: true })
    await p.screenshot({ path: to, type, ...(type === 'jpeg' ? { quality: 92 } : {}) })
    await p.close()
  }
  await browser.close()
  fs.rmSync(tmp, { recursive: true })
  console.log(`${locales.length} pictures each: header, search and universal`)
}
main().catch(e => { console.error(e.message); process.exit(1) })
