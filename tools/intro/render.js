// Renders DyslexiaRead/Resources/intro.mp4: five slow scenes of 5 s, no words, so one file serves every language
// (the app draws the captions). Nothing flashes and nothing moves fast.
// Usage: node tools/intro/render.js   (needs playwright and ffmpeg)
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path');

const W = 720, H = 900, FPS = 15, SCENE = 5, TOTAL = 25;

function page() {
  const W = 720, H = 900;
  const c = document.getElementById('c'), g = c.getContext('2d');
  const cream = ['#F3EDE2', '#1F1F1F'], dark = ['#232323', '#D4D4D4'];
  let seed;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  // Lines of "words" (rounded bars). Same seed, same page.
  function layout(h, gap, pitch, left, right, top, bottom) {
    seed = 7;
    const lines = [];
    for (let y = top; y + h <= bottom; y += pitch) {
      const words = [];
      let x = left;
      for (;;) {
        const w = h * (1.4 + rnd() * 3.2);
        if (x + w > right) break;
        words.push([x, y, w, h]);
        x += w + gap;
      }
      lines.push(words);
    }
    return lines;
  }
  const dense = layout(11, 5, 19, 40, 680, 60, 850);
  const roomy = layout(26, 26, 78, 90, 630, 110, 800);
  const box = (x, y, w, h, color, alpha = 1, r = h / 2) => {
    g.globalAlpha = alpha; g.fillStyle = color; g.beginPath(); g.roundRect(x, y, w, h, r); g.fill(); g.globalAlpha = 1;
  };
  const words = (lines, color, alpha) => lines.flat().forEach(w => box(...w, color, alpha * 0.78));
  const bg = color => { g.fillStyle = color; g.fillRect(0, 0, W, H); };
  const ease = x => { x = Math.max(0, Math.min(1, x)); return x * x * (3 - 2 * x); };
  const bar = line => box(60, roomy[line][0][1] - 22, 600, 70, '#8C8577', 0.22, 10);

  const scenes = [
    s => { // crowded page becomes a calm one
      const k = ease((s - 1.8) / 1.6);
      bg(cream[0]); words(dense, cream[1], 1 - k); words(roomy, cream[1], k);
    },
    s => { // the bar keeps the place, one line at a time
      bg(cream[0]); bar(Math.min(5, Math.floor(s / 0.9))); words(roomy, cream[1], 1);
    },
    s => { // listening: a steady mark on each word
      bg(cream[0]); words(roomy, cream[1], 1);
      const all = roomy.flat(), w = all[Math.min(all.length - 1, Math.floor(s / 0.55))];
      box(w[0] - 10, w[1] - 12, w[2] + 20, w[3] + 24, '#B5793F', 0.4, 12);
      g.strokeStyle = '#6B4423'; g.lineWidth = 7; g.lineCap = 'round'; g.fillStyle = '#6B4423';
      g.beginPath(); g.moveTo(316, 846); g.lineTo(334, 846); g.lineTo(356, 826); g.lineTo(356, 882); g.lineTo(334, 862); g.lineTo(316, 862); g.fill();
      for (const r of [20, 36]) { g.beginPath(); g.arc(362, 854, r, -0.8, 0.8); g.stroke(); }
    },
    s => { // press a number: groups and "words"
      bg(cream[0]); words(roomy, cream[1], 1);
      const k = ease((s - 1.4) / 0.9);
      const n = roomy[3][2]; box(n[0] - 10, n[1] - 12, n[2] + 20, n[3] + 24, '#B5793F', 0.4 * ease((s - 0.5) / 0.6), 12);
      g.globalAlpha = k;
      box(80, 470, 560, 260, '#FBF8F1', k, 28);
      g.globalAlpha = k; g.fillStyle = cream[1]; g.textAlign = 'center';
      g.font = '92px Atk'; g.fillText('12 500', 360, 590);
      let x = 150;
      for (const w of [96, 72, 130, 62]) { box(x, 646, w, 24, cream[1], 0.6 * k); x += w + 20; }
      g.globalAlpha = 1;
    },
    s => { // soft dark when light is too much
      const k = ease((s - 1.0) / 2.0);
      bg(cream[0]); words(roomy, cream[1], 1);
      g.globalAlpha = k; bg(dark[0]); g.globalAlpha = 1;
      words(roomy, dark[1], k);
    },
  ];

  window.draw = t => {
    const i = Math.min(scenes.length - 1, Math.floor(t / 5)), s = t - i * 5;
    scenes[i](s);
    // A slow fade between scenes, through the page colour.
    const fade = i > 0 && s < 0.7 ? 1 - ease(s / 0.7) : i < scenes.length - 1 && s > 4.3 ? ease((s - 4.3) / 0.7) : 0;
    if (fade > 0) { g.globalAlpha = fade; bg(cream[0]); g.globalAlpha = 1; }
  };
}

(async () => {
  const root = path.resolve(__dirname, '../..');
  const font = fs.readFileSync(path.join(root, 'DyslexiaRead/Resources/Fonts/AtkinsonHyperlegible-Regular.ttf')).toString('base64');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'intro-'));
  const browser = await chromium.launch();
  const p = await browser.newPage({ viewport: { width: W, height: H } });
  await p.setContent(`<style>@font-face{font-family:Atk;src:url(data:font/ttf;base64,${font})}body{margin:0}</style><canvas id="c" width="${W}" height="${H}"></canvas>`);
  await p.evaluate(`(${page})()`);
  await p.evaluate(() => document.fonts.load('92px Atk'));
  for (let f = 0; f < TOTAL * FPS; f++) {
    await p.evaluate(t => window.draw(t), f / FPS);
    await p.screenshot({ path: path.join(dir, `${String(f).padStart(4, '0')}.png`) });
  }
  await browser.close();
  const out = path.join(root, 'DyslexiaRead/Resources/intro.mp4');
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(dir, '%04d.png'),
    '-c:v', 'libx264', '-profile:v', 'high', '-pix_fmt', 'yuv420p', '-crf', '26', '-movflags', '+faststart', out]);
  console.log(out, fs.statSync(out).size, 'bytes');
  fs.rmSync(dir, { recursive: true });
})();
