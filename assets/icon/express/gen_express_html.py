#!/usr/bin/env python3
"""Builds concept-sheet.html: a one-slide, self-contained HTML (inline SVG, system fonts) that is
exported to Adobe Express with the export_html_to_express tool.
Slide = the shipped icon in its three appearances (light, dark, tinted) at 300 px on a light-grey slide (so the faint inner border of the light icon shows). The new icon.svg has no transforms, so shapes are inlined as they are with
the CSS classes turned into presentation attributes (the Express importer ignores <style>).
Palettes come from render.cjs so the sheet cannot drift from the shipped PNGs.
"""
import re, json, pathlib
HERE = pathlib.Path(__file__).resolve().parent
ICON = HERE.parent
cjs = (ICON / 'render.cjs').read_text()
def pal(name):
    body = re.search(r'const %s\s*=\s*(\{.*\});' % name, cjs).group(1)
    return json.loads(re.sub(r"(\w+):", r'"\1":', body).replace("'", '"'))
LIGHT, DARK = pal('LIGHT'), pal('DARK')
def gray(h):
    if not h.startswith('#'): return h   # 'none' stays 'none'
    n = int(h[1:], 16); y = round(0.2126 * (n >> 16 & 255) + 0.7152 * (n >> 8 & 255) + 0.0722 * (n & 255))
    return '#%02X%02X%02X' % (y, y, y)
TINT = {k: {p: gray(v) for p, v in d.items()} for k, d in DARK.items()}

def inline(svgfile, p, size, radius=True):
    s = (ICON / svgfile).read_text()
    s = re.sub(r'<\?xml[^>]*\?>|<!--.*?-->|<title>.*?</title>|<style>.*?</style>', '', s, flags=re.S)
    inner = re.search(r'<svg[^>]*>(.*)</svg>', s, re.S).group(1)
    def attrs(m):
        tag, cls = m.group(1), m.group(2)
        a = ' '.join(f'{k}="{v}"' for k, v in p[cls].items())
        if cls in ('ink', 'dim'):
            a += ' fill="none" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"'
        elif cls == 'edge':   # the faint inner border: 10 px, only drawn in the light appearance
            a += ' fill="none" stroke-width="10" stroke-linejoin="round"'
        return f'<{tag} {a}'
    inner = re.sub(r'<(rect|path) class="(\w+)"', attrs, inner)
    inner = re.sub(r'\s*<path stroke="none"[^>]*/>', '', inner)   # drop the border where it is off (dark, tinted)
    inner = inner.replace('<rect fill="%s" x="0"' % p['bg']['fill'], '<rect fill="%s" rx="229" x="0"' % p['bg']['fill'])
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 1024 1024">'
            f'{inner}</svg>')

def tile(svgfile, p, size, label=None):
    lab = (f'<div style="font-size:22px;line-height:1.4;color:#4F4A41;margin-top:14px;">{label}</div>' if label else '')
    return f'<div style="width:{size}px;"><div style="width:{size}px;height:{size}px;">{inline(svgfile, p, size)}</div>{lab}</div>'

def at(x, y, html): return f'<div style="position:absolute;left:{x}px;top:{y}px;max-width:1100px;">{html}</div>'
FONT = 'font-family:Georgia, \'Times New Roman\', serif;'
SANS = 'font-family:Arial, Helvetica, sans-serif;'
html = f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="hz:slide-selector" content=".slide">
<title>Dyslexia Read app icon</title>
<style>html,body{{margin:0;padding:0;background:#F2F2F2;}} .slide{{display:block;}}</style>
</head><body>
<section class="slide" data-canvas-width="1600" data-canvas-height="900"
  style="width:1600px;height:900px;background:#F2F2F2;position:relative;overflow:hidden;">
  {at(96, 64, f'<div style="{FONT}font-size:56px;font-weight:700;line-height:1.2;color:#1F1F1F;">The app icon</div><div style="{SANS}font-size:26px;line-height:1.5;color:#4F4A41;margin-top:8px;">An open book in ink-brown line on cream white. One quiet band marks the line being read. A faint inner border keeps the pale tile visible on a light wallpaper.</div>')}
  {at(96, 250, tile('icon.svg', LIGHT, 300))}
  {at(96, 570, f'<div style="{SANS}font-size:22px;line-height:1.4;color:#4F4A41;">Light (default)</div>')}
  {at(456, 250, tile('icon.svg', DARK, 300))}
  {at(456, 570, f'<div style="{SANS}font-size:22px;line-height:1.4;color:#4F4A41;">Dark</div>')}
  {at(816, 250, tile('icon.svg', TINT, 300))}
  {at(816, 570, f'<div style="{SANS}font-size:22px;line-height:1.4;color:#4F4A41;">Tinted (neutral greys)</div>')}
</section>
</body></html>
'''
html = re.sub(r'>\s*\n\s*', '>', html)
html = re.sub(r'\n\s*\n', '\n', html)
(HERE / 'concept-sheet.html').write_text(html)
print('wrote concept-sheet.html', len(html), 'bytes')
