const { chromium } = require('playwright');
const fs = require('fs');
// Preview drawings of the app's screens, for the website. NOT screenshots: never upload them to the App Store.
// Run from the repository root: node tools/screenshots/mockups.js
const path = require('path'), os = require('os'), { execFileSync } = require('child_process');
const ROOT = path.resolve(__dirname, '../..'), OUT = ROOT + '/site/img', F = ROOT + '/DyslexiaRead/Resources/Fonts/';
const frame = path.join(os.tmpdir(), 'lagom-intro-frame.png');
execFileSync('ffmpeg', ['-loglevel', 'error', '-y', '-ss', '7', '-i', ROOT + '/DyslexiaRead/Resources/intro.mp4', '-frames:v', '1', frame]);
const b64 = p => fs.readFileSync(p).toString('base64');
const font = (n, f, w) => `@font-face{font-family:${n};font-weight:${w};src:url(data:font/ttf;base64,${b64(F + f)})}`;
const css = font('At','AtkinsonHyperlegible-Regular.ttf',400) + font('At','AtkinsonHyperlegible-Bold.ttf',700) + font('Li','Literata-Regular.ttf',400) + `
*{box-sizing:border-box;margin:0;padding:0}body{width:390px;height:844px;background:#FBF8F0;color:#1F1F1F;font:17px/1.4 At;position:relative;overflow:hidden}
main{padding:54px 24px}h1{font:34px/1.2 Li;margin:16px 0}h2{font:22px Li;margin:22px 0 4px}.m{color:#4F4A41;font-size:15px}
.q{color:#6B4423;text-decoration:underline;font-size:15px}.row{display:flex;justify-content:space-between;align-items:center}
.line{border-top:1px solid #b9b0a0;padding:13px 0}.btn{display:block;text-align:center;border-radius:10px;padding:14px;font-weight:700;background:#6B4423;color:#FBF8F0}
.sec{display:inline-block;border:1px solid #6B4423;border-radius:10px;padding:10px 18px;font-weight:700;margin-top:10px}
.foot{position:absolute;left:24px;right:24px;bottom:34px}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:18px 16px;margin-top:8px}.cv{aspect-ratio:4/5;border-radius:10px;border:1px solid #b9b0a0;background:#eee8da;display:flex;align-items:center;justify-content:center;text-align:center;font:19px Li;padding:10px}
.tick{height:2px;background:#d8d1c2;margin-top:6px}.tick i{display:block;height:2px;background:#6B4423}
.stamp{position:absolute;top:12px;left:0;right:0;text-align:center;font:700 12px At;letter-spacing:2px;color:#a3341f}`;
const book = (t, p, bg) => `<div><div class="cv"${bg ? ` style="background:${bg};color:#fff"` : ''}>${t}</div><b style="font-size:15px;display:block;margin-top:8px">${t}</b><span class="m">${p ? p + '% read' : 'Not started'}</span><div class="tick"><i style="width:${p}%"></i></div></div>`;
const screens = {
 'onboarding': `<div class="row" style="justify-content:flex-end"><span class="q">Skip</span></div><h1>Reading, made calmer</h1>
  <img src="data:image/png;base64,${b64(frame)}" style="display:block;margin:0 auto;height:360px;border-radius:20px;border:1px solid #b9b0a0">
  <p style="margin:12px 0 4px">A soft bar keeps your place.</p><span class="q">Pause video</span><p class="m" style="margin-top:14px">A reading-comfort app. Not a medical device.</p>
  <div class="foot"><span class="btn">Next</span></div>`,
 'library': `<div class="row"><h1>Library</h1><span class="q">Settings</span></div><span class="sec" style="margin:0">+&nbsp; Add a text</span>
  <div style="text-align:right;margin-top:18px"><span class="q">Edit</span></div>
  <div class="grid">${book('Alice in Wonderland', 35, '#35506b')}${book('Welcome guide', 0)}${book('My notes', 80)}${book('A book with its own cover', 12, '#7a3b33')}</div>`,
 'voice': `<div class="row"><span class="q">Done</span></div><h2>Listening</h2><p class="m">Hear your text read aloud while you follow along.</p>
  <div class="line row" style="margin-top:14px"><div><b>Voice</b><div class="m">Natural voice 1</div></div><span style="font:700 13px At">⌄ Change</span></div>
  <h2 style="font-size:19px">Natural voice</h2><p class="m">A free computer-made voice that sounds less robotic. It runs on your phone, so your text never leaves it.</p>
  ${[1,2,3,4].map(n => `<div class="line row" style="margin-top:${n==1?10:0}px">${n==1?'<b>Natural voice 1</b><span class="m">✓ Selected</span>':'Natural voice '+n}</div>`).join('')}
  <p class="m line">The highlighted word is estimated with this voice. Languages it cannot speak use the iPhone voice.</p>
  <p class="q" style="margin:4px 0 14px">Use the iPhone voice</p><p class="q">Remove the download</p><span class="sec">Hear a sample</span>`,
 'questions': `<div class="row"><span class="q">Back</span><span class="q">Skip</span></div><h1>What makes reading hard for you?</h1>
  <p class="m">Pick any that fit, or none. You can change everything later.</p><div style="margin-top:24px">
  <div class="line"><b>● I lose my place between lines</b></div><div class="line">○ Bright pages tire my eyes</div><div class="line">○ Long words are hard to take in</div><div class="line">○ Numbers are hard to read</div></div>
  <div class="foot"><span class="btn">Next</span></div>`,
 'reader': `<div class="row"><span class="q">Library</span><span class="q">Settings</span></div>
  <p class="m" style="margin-top:18px">Alice in Wonderland</p>
  <p style="font-size:22px;line-height:2;letter-spacing:.06em;margin-top:40px">Alice was beginning to get very tired of <span style="background:#E9DFC6">sitting by her sister on</span> the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading.</p>
  <div class="foot"><span class="btn">Listen</span></div>`,
 'word': `<div class="row"><span class="q">Library</span><span class="q">Settings</span></div>
  <p class="m" style="margin-top:18px">Alice in Wonderland</p>
  <p style="font-size:22px;line-height:2;letter-spacing:.06em;margin-top:40px;opacity:.45">... it had no pictures or <b>conversations</b> in it.</p>
  <div class="foot" style="background:#F3EEE2;border:1px solid #b9b0a0;border-radius:16px;padding:22px;text-align:center"><p style="font:34px Li;margin-bottom:18px">con·ver·sa·tions</p><span class="btn">Say it again</span><p style="margin-top:14px"><span class="q">Look up</span></p><p style="margin-top:12px"><span class="q">Close</span></p></div>`,
 'plain': `<div class="row"><span class="q">Library</span><span class="q">Settings</span></div>
  <p style="font:19px/1.5 sans-serif;margin-top:40px">Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading, but it had no pictures or conversations in it. So she was considering in her own mind whether the pleasure of making a daisy-chain would be worth the trouble of getting up and picking the daisies.</p>`,
};
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 });
  for (const [name, html] of Object.entries(screens)) {
    await p.setContent(`<style>${css}</style><div class="stamp">PREVIEW DRAWING</div><main>${html}</main>`);
    await p.evaluate(() => document.fonts.ready);
    await p.screenshot({ path: `${OUT}/${name}.png` });
  }
  // The story: the screens in order, each saying what it is for.
  const steps = [['onboarding', 'Meet Lagom', 'A calm start, no rush'], ['questions', 'Say what is hard', 'The page sets itself up'],
    ['library', 'Pick a book', 'Your texts on one shelf'], ['reader', 'Keep your place', 'Roomy lines and a soft bar'],
    ['word', 'Stuck on a word?', 'Hold it to hear it in parts'], ['voice', 'Or listen', 'A natural voice, on your phone']];
  await p.setViewportSize({ width: 960, height: 1400 });
  await p.setContent(`<style>${font('At','AtkinsonHyperlegible-Regular.ttf',400)}${font('At','AtkinsonHyperlegible-Bold.ttf',700)}${font('Li','Literata-Regular.ttf',400)}
    *{margin:0;box-sizing:border-box}body{width:960px;background:#F3EEE2;color:#1F1F1F;font:17px At;display:grid;grid-template-columns:repeat(3,1fr);gap:40px 24px;padding:32px}
    div{text-align:center}b{display:block;font:24px Li}span{display:block;color:#4F4A41;margin:4px 0 14px}img{width:100%;border-radius:28px;border:1px solid #b9b0a0;display:block}
    i{display:inline-block;width:30px;height:30px;line-height:30px;border-radius:15px;background:#6B4423;color:#FBF8F0;font:700 16px/30px At;margin-bottom:8px}</style>`
    + steps.map(([n, t, c], i) => `<div><i>${i + 1}</i><b>${t}</b><span>${c}</span><img src="data:image/png;base64,${b64(`${OUT}/${n}.png`)}"></div>`).join(''));
  await p.evaluate(() => document.fonts.ready);
  await p.screenshot({ path: `${OUT}/story.png`, fullPage: true });
  await b.close();
})();
