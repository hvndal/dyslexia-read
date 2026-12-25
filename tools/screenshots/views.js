// Two more pictures for each language, from the same screenshots and words as carousel.js:
//   assets/header/<locale>.jpg   3000 x 1000: a wide header for the website and posts (the App Store has no place for one)
//   assets/search/<locale>.jpg   how the app looks in the App Store's search results: its first three pictures. To look at, not to upload.
//
//   node tools/screenshots/views.js --shots DIR [--locale de,fr]     after carousel.js has made assets/store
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

function header(locale, dir) {
  const words = fs.readFileSync(`${ROOT}/appstore/final/${locale}/screenshot_captions.txt`, 'utf8').split('\n')
  const phone = (scene, x, y, k) => `<div class="phone" style="left:${x}px;top:${y}px;width:${440 * k}px;height:${956 * k}px;border-radius:${46 * k}px"><img src="${find(dir, scene)}" style="border-radius:${44 * k}px"></div>`
  return `<!doctype html><meta charset="utf8"><style>${FONTS}
body{margin:0;width:1500px;height:500px;position:relative;overflow:hidden;background:${teal};font-family:Text}
svg{position:absolute;inset:0}.words{position:absolute;left:64px;top:44px;width:560px;z-index:3}
h1{font:400 52px/1.06 Title;letter-spacing:-.013em;margin:0;text-wrap:balance}.a{color:${ink};width:440px}.b{color:${cream}}
.two{position:absolute;left:590px;top:44px;width:350px;z-index:3}.two p{font:400 21px/1.35 Text;color:${cream};margin:14px 0 0;text-wrap:balance}
.brand{position:absolute;left:64px;bottom:40px;display:flex;align-items:center;gap:16px;z-index:3;font:400 34px Title;color:${ink}}
.brand img{width:64px;height:64px;border-radius:15px}
.phone{position:absolute;background:${ink};z-index:2;box-shadow:0 0 0 5px ${ink},0 0 0 6px #57534b,0 18px 44px rgba(10,20,20,.4)}.phone img{width:100%;height:100%;display:block}
</style><body>
<svg viewBox="0 0 1500 500" width="1500" height="500" fill="none"><path d="M0,0 H520 C590,170 470,330 540,500 H0 Z" fill="${peach}"/>
<defs><clipPath id="l"><path d="M0,0 H520 C590,170 470,330 540,500 H0 Z"/></clipPath><clipPath id="r"><path d="M520,0 C590,170 470,330 540,500 H1500 V0 Z"/></clipPath></defs>
${[['l', rust], ['r', cream]].map(([c, s]) => `<path clip-path="url(#${c})" stroke="${s}" stroke-width="7" stroke-linecap="round" d="M70,300 C150,190 300,200 330,275 C355,345 210,390 160,320 C120,255 260,205 370,235 C450,262 380,370 270,362 C190,352 230,262 330,270 C420,285 440,316 500,316 L1500,316"/>`).join('')}</svg>
<div class="words"><h1 class="a">${safe(words[0])}</h1></div>
<div class="two"><h1 class="b">${safe(words[2])}</h1><p>${safe(words[3])}</p></div>
<div class="brand"><img src="${url(ROOT + '/' + ICON)}">Lagom</div>
${phone('gallery', 1268, 96, .44)}${phone('reading', 972, 40, .6)}
</body>`
}

function search(locale) {
  const read = n => fs.readFileSync(`${ROOT}/appstore/final/${locale}/${n}.txt`, 'utf8').trim()
  const dir = `${ROOT}/assets/store/${locale}/iphone`
  const first = fs.readdirSync(dir).filter(f => /^0[123]-.*\.(jpg|png)$/.test(f)).sort()
  if (first.length !== 3) throw new Error(`${dir}: run carousel.js first`)
  return `<!doctype html><meta charset="utf8"><style>${FONTS}
body{margin:0;width:440px;height:432px;background:#fff;font-family:"Liberation Sans",Arial,sans-serif;padding:20px 18px}
.top{display:flex;gap:12px;align-items:center;margin-bottom:16px}.top img{width:62px;height:62px;border-radius:14px;border:.5px solid #ddd}
b{display:block;font-size:17px;color:#000}span{display:block;font-size:13.5px;color:#76767b;margin-top:3px}
.shots{display:flex;gap:8px}.shots img{width:129px;border-radius:13px;border:.5px solid #ddd}
</style><body><div class="top"><img src="${url(ROOT + '/' + ICON)}"><div><b>${safe(read('name'))}</b><span>${safe(read('subtitle'))}</span></div></div>
<div class="shots">${first.map(f => `<img src="${url(dir + '/' + f)}">`).join('')}</div></body>`
}

const ICON = 'DyslexiaRead/Resources/Assets.xcassets/AppIcon.appiconset/' + (fs.readdirSync(RES + '/Assets.xcassets/AppIcon.appiconset').filter(f => f.endsWith('.png') && !/dark|tint/i.test(f))[0])

async function main() {
  const shots = path.resolve(arg('shots', 'shots')), locales = arg('locale', '') ? arg('locale').split(',') : LOCALES
  const browser = await chromium.launch(), tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'lagom-views-'))
  const make = async (html, w, h, scale, to) => {
    fs.writeFileSync(tmp + '/v.html', html)
    const p = await browser.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: scale })
    await p.goto('file://' + tmp + '/v.html')
    await p.evaluate(() => document.fonts.ready)
    // Long words get smaller until every line fits its room.
    const fits = await p.evaluate(() => {
      const room = [['.a', 440, 116], ['.two', 350, 226]], bad = []
      for (const [sel, w, h] of room) {
        const el = document.querySelector(sel); if (!el) continue
        const t = el.matches('h1') ? el : el.querySelector('h1')
        let size = 52
        while (size > 26 && (t.scrollWidth > w || el.offsetHeight > h)) t.style.fontSize = --size + 'px'
        if (t.scrollWidth > w || el.offsetHeight > h) bad.push(sel)
      }
      return bad
    })
    if (fits.length) { console.error(`${to}: ${fits} does not fit`); process.exitCode = 1 }
    fs.mkdirSync(path.dirname(to), { recursive: true })
    await p.screenshot({ path: to, type: 'jpeg', quality: 92 })
    await p.close()
  }
  for (const l of locales) {
    await make(header(l, `${shots}/${l}/iphone`), 1500, 500, 2, `${ROOT}/assets/header/${l}.jpg`)
    await make(search(l), 440, 432, 3, `${ROOT}/assets/search/${l}.jpg`)
  }
  await browser.close()
  fs.rmSync(tmp, { recursive: true })
  console.log(`${locales.length} headers and ${locales.length} search views`)
}
main().catch(e => { console.error(e.message); process.exit(1) })
