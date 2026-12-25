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
  // The colours of the areas in the app (AppArea.swift): listening is blue, the word card is warm brown.
  const blue = ['#425198', '#DDE1F5'], brown = ['#6B4423', '#F3E2C9'];
  // The picture of the first page: a quiet evening by the water, in plain shapes.
  const picture = (x, y, w, h, alpha) => {
    g.save();
    g.globalAlpha = alpha;
    g.beginPath(); g.roundRect(x, y, w, h, 18); g.clip();
    g.fillStyle = '#F2D9B8'; g.fillRect(x, y, w, h);
    g.fillStyle = '#E8B98A'; g.beginPath(); g.arc(x + w * 0.68, y + h * 0.42, h * 0.17, 0, 7); g.fill();
    g.fillStyle = '#A9B7A1'; g.beginPath(); g.moveTo(x, y + h * 0.62); g.quadraticCurveTo(x + w * 0.24, y + h * 0.18, x + w * 0.52, y + h * 0.62); g.quadraticCurveTo(x + w * 0.78, y + h * 0.36, x + w, y + h * 0.55); g.lineTo(x + w, y + h); g.lineTo(x, y + h); g.fill();
    g.fillStyle = '#7FA3A6'; g.fillRect(x, y + h * 0.66, w, h * 0.34);
    g.fillStyle = '#F2D9B8'; for (const [a, b, c] of [[0.6, 0.73, 0.16], [0.63, 0.81, 0.11], [0.58, 0.89, 0.2]]) { g.beginPath(); g.roundRect(x + w * a, y + h * b, w * c, 7, 4); g.fill(); }
    g.fillStyle = '#4F6B57'; g.beginPath(); g.moveTo(x, y + h * 0.7); g.quadraticCurveTo(x + w * 0.2, y + h * 0.72, x + w * 0.34, y + h); g.lineTo(x, y + h); g.fill();
    g.restore();
  };
  const illustrated = roomy.slice(4);

  const scenes = [
    s => { // crowded page becomes a calm one
      const k = ease((s - 1.8) / 1.6);
      bg(cream[0]); words(dense, cream[1], 1 - k); picture(90, 96, 540, 290, k); words(illustrated, cream[1], k);
    },
    s => { // the bar keeps the place, one line at a time
      bg(cream[0]); bar(Math.min(5, Math.floor(s / 0.9))); words(roomy, cream[1], 1);
    },
    s => { // listening: a steady mark on each word, and the blue listening strip
      bg(cream[0]); words(roomy.slice(0, 7), cream[1], 1);
      const all = roomy.slice(0, 7).flat(), w = all[Math.min(all.length - 1, Math.floor(s / 0.55))];
      box(w[0] - 10, w[1] - 12, w[2] + 20, w[3] + 24, '#B5793F', 0.4, 12);
      box(60, 730, 600, 112, blue[1], 1, 56);
      box(76, 746, 80, 80, blue[0], 1, 40);
      box(103, 768, 9, 36, '#FFFFFF', 1, 4); box(120, 768, 9, 36, '#FFFFFF', 1, 4);
      box(186, 780, 330, 12, blue[0], 0.25, 6); box(186, 780, 40 + s * 22, 12, blue[0], 0.9, 6);
      g.strokeStyle = blue[0]; g.lineWidth = 6; g.lineCap = 'round'; g.fillStyle = blue[0];
      g.beginPath(); g.moveTo(556, 779); g.lineTo(571, 779); g.lineTo(590, 762); g.lineTo(590, 810); g.lineTo(571, 793); g.lineTo(556, 793); g.fill();
      for (const r of [18, 32]) { g.beginPath(); g.arc(595, 786, r, -0.8, 0.8); g.stroke(); }
    },
    s => { // press a number: groups and "words"
      bg(cream[0]); words(roomy, cream[1], 1);
      const k = ease((s - 1.4) / 0.9);
      const n = roomy[3][2]; box(n[0] - 10, n[1] - 12, n[2] + 20, n[3] + 24, '#B5793F', 0.4 * ease((s - 0.5) / 0.6), 12);
      g.globalAlpha = k;
      box(80, 470, 560, 260, brown[1], k, 28);
      g.globalAlpha = k; g.fillStyle = brown[0]; g.textAlign = 'center';
      g.font = '92px Atk'; g.fillText('12 500', 360, 590);
      let x = 150;
      for (const w of [96, 72, 130, 62]) { box(x, 646, w, 24, cream[1], 0.6 * k); x += w + 20; }
      g.globalAlpha = 1;
    },
    s => { // soft dark when light is too much
      const k = ease((s - 1.0) / 2.0);
      bg(cream[0]); picture(90, 96, 540, 290, 1); words(illustrated, cream[1], 1);
      g.globalAlpha = k; bg(dark[0]); g.globalAlpha = 1;
      // On a dark page the picture is a little dimmer, as in the app.
      picture(90, 96, 540, 290, k * 0.8); words(illustrated, dark[1], k);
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
