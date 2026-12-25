# Research basis

This app targets adults with developmental dyslexia and/or Visual Snow Syndrome (VSS).
The two groups share symptoms (line skipping, fast fatigue) but have different mechanisms,
so every feature is tagged with which group it serves and how strong the evidence is.

**Source.** The owner supplied a long evidence brief (June 2026). Its S/A/B/C/F tier list
arrived empty, so the tiers below are **rebuilt from the brief's synthesis table and
failure-mode sections**. Nothing here is invented beyond that.

**Independent check (2026-12-03).** A paper search confirmed these exist as cited:
Niklaus, Cai, Bylinskii & Wallace, *Digital Reading Rulers*, CHI 2023; Palmén, Gilbert &
Crossland, *How bold can we be? The impact of adjusting font grade on readability in light
and dark polarities*, CHI 2023; Termuende, Larson & Nacenta, *The Impact of Visual
Segmentation on Lexical Word Recognition*, IEEE VIS 2025. The other cited studies were
**not** independently re-verified. Treat effect sizes as the brief's reporting.

> **Correction to the brief.** It says no peer-reviewed trial isolated font-grade (GRAD)
> offsets. Palmén et al. (CHI 2023) did study font grade in light and dark polarity. We read
> only the abstract-level snippet, not the results. So: the *grade* lever has a real
> evidence base; the *VSS-specific* claim (negative GRAD suppresses afterimages) is still
> unvalidated. The app applies a mild grade reduction in soft-dark only, as a heuristic.

> **Honest limits.** Almost no controlled reading trials exist in diagnosed adult VSS.
> VSS-motivated choices (zero motion, soft-dark, gentle lightbox, static grain) rest on
> psychophysics and clinical reasoning. This app makes **no medical claims** and is not a
> treatment.

## Tiers (what we build)

### S: core, built in v1
| Feature | Serves | Evidence | Rule in the app |
|---|---|---|---|
| Narrow columns, 35-55 characters per line (cpl) | dyslexia + VSS | Schneps 2013 (27% faster, regressions 19% to 9%); Dyson & Haselgrove 2001 | Default about 45. "Narrow" preset 25-35. Never below 25. |
| Coupled letter / word / line spacing | dyslexia + VSS | Zorzi 2012; Marinus 2016; word-spacing study (N=128) | Word spacing grows at least 3.5x as fast as letter spacing. Line height 1.5-1.7. |
| Zero-animation tap-to-flip pagination | VSS critical, dyslexia helps low working memory | Sanchez & Wiley 2009; motion psychophysics | Page flip is instant, no transitions anywhere in the app. Pages stay the default. Since 1.2 a reader may choose **Scroll** instead: the text then moves only under the finger. When the voice or a line step leaves the screen it jumps once, without gliding. |
| Matte positive polarity (cream) | both | Piepenbrock 2013/2014 | Default `#F3EDE2` / `#1F1F1F`. Never `#FFF` or `#000`. |
| Soft-dark theme | VSS (photophobia) | Mechanistic; contrast-gain reasoning | `#202020`-`#262626` background, `#CCCCCC`-`#DCDCDC` text, about 9-12:1. |
| Stepped reading ruler: Grey Bar (default), Shade, Underline | both | Niklaus 2023 (Grey Bar +19 WPM, d=0.27) | Moves by tap or key only. Never follows the pointer. |
| Text-to-speech with soft word highlight | dyslexia strong, VSS moderate | Wood 2018 meta-analysis (ES 0.35) | Highlight is a steady tint, never flashing. Fallback timer when the voice sends no word events. |

### A: differentiators, built in v1
- **Gentle Lightbox** (dims outside the active band). Preferred by readers, slightly slower
  (Niklaus 2023), breaks the roughly 3 cycles-per-degree line grating (Wilkins). Dimming is
  **capped so dimmed text stays at 4.5:1 or better**, so the active line never becomes a
  bright slit.
- **"Find your fastest font" calibration.** Individual adults read up to 35% faster in their
  personally fastest standard font, and preference does not predict speed (Wallace 2022, N=352).
  The timed test compares the four fonts of 1.0, and the reader's own font when that is another one.
  The list has 14 fonts since 1.2 (docs/FONTS.md).
- **"Which page is easier?"** (since 1.2): two pages side by side or one after the other, the reader keeps the easier one, no score.
  It measures comfort, not ability, and says so.
- **Presets** (Balanced, Light-sensitive, Narrow focus) so a first run needs one tap.

- **Study timer** (since 1.2): read, then a break, in rounds the reader can change. In one study of 87 students over one day, breaks at
  set times went with less tiredness and more concentration than breaks taken whenever, with the same amount of work done
  ([Biwer 2023](https://doi.org/10.1111/bjep.12593)). Over 22 samples, short breaks lifted energy a little and did not reliably raise
  performance ([Albulescu 2022](https://doi.org/10.1371/journal.pone.0272460)). So: no score, no streak, no promise. Reading is never
  blocked when a break is due.
- **Quiet sounds** (since 1.2): silence is the start. In 13 small studies white and pink noise helped children and young adults with ADHD
  or strong attention problems a little in laboratory tests, and made the same kind of tests a little harder for people without
  ([Nigg 2024](https://doi.org/10.1016/j.jaac.2023.12.014)). It found no study of brown noise. We know of no reading study of the nature
  sounds. The app says "some people like it", never "it helps with ADHD". Found through PubMed.

### B: opt-in "Lab" toggles
- **Margin guide**: a faint left-gutter rule to help return sweeps (Slattery & Vasilev 2019:
  landing 0.54 characters closer, no speed gain). Expect comfort, not speed.
- **Static micro-grain**, 2-5% opacity, frozen. Labeled experimental. No concurrent-reading
  trial exists (Montoya 2023 measured post-adaptation relief only). **Dynamic noise is not built.**

### Deferred (possible later)
- Visual-syntactic cascading text (Walker 2005; small, mixed RCT gains).
- Whisper-quiet reading-position anchors beyond the margin guide.
- Short-wavelength tint presets (clinical VSS evidence; dyslexia overlay evidence is weak).

### F: excluded on purpose
| Excluded | Why |
|---|---|
| Single-word flashing (RSVP) as a default | Lower literal comprehension, higher load, blink suppression (Benedetto 2015); 3-7 Hz at one spot can feed VSS palinopsia. |
| Alternating line shading in prose ("zebra") | Reinforces the 3 cpd stripe pattern. No supporting trial. |
| Peripheral / horizontal blur | Removes parafoveal preview; slows reading (Paterson 2012). |
| Drifting / marquee text | Slower for typical readers; triggers nystagmus and vertigo in VSS. |
| Animated page turns, fades, slides | Reintroduces full-field motion and ghosting. |
| Dynamic noise or flicker overlays | Inside the aversive 3-70 Hz band; rebound reported (Montoya 2023). |
| Pointer-following ruler | Continuous motion across the page. |
| Bold first words, per-letter b/d highlighting | No benefit shown; adds high-frequency speckle. |
| Bionic Reading, rainbow gradients | No reliable benefit (Azzarello 2026). |
| "Dyslexia fonts" sold as a fix | No reliable benefit once spacing is matched (Marinus 2016). OpenDyslexic is in the font list since 1.2 because some people like it, with that said beside it. |
| Colored overlays marketed as a dyslexia fix | Reviews find no reliable non-placebo effect. |

## Known evidence gaps
- No eye-tracking trial compares Grey Bar / Lightbox / Shade / Underline in diagnosed adults.
- No concurrent-reading trial of grain overlays; settings of 2-5% come from community reports.
- No RCT of tap-to-flip versus scrolling inside a VSS cohort.
- Lexend and Atkinson Hyperlegible have no independent peer-reviewed reading-speed trials.
  They are included as candidates for per-user calibration, not as proven.

## How this maps to tests
Each S/A rule above has an automated check (see `tests/` and `e2e/`): contrast bounds per
theme, spacing coupling, lightbox dim cap, characters per line measured in a real browser,
zero computed transition and animation durations, no page scroll, and ruler moving only on
key or tap events.

## Addendum: second brief (compound reading load)

Added 2026-12-03. The app is now a general reading-comfort app, not a medical product. The first half of
this file records the original research and still explains the design; in app copy the conditions it names
are replaced by "many people", "sensitive eyes" and "tired eyes". Summarised from the owner's second brief in
our own words. As before, effect sizes are the brief's reporting and were not all independently re-checked.
Evidence labels: **Strong**, **Moderate**, **Experimental**, **Not built**.

### What the second brief supports

| Topic | Finding | Evidence | In the app |
|---|---|---|---|
| Letter spacing | Zorzi 2012: about 2.5 pt of extra letter spacing roughly doubled accuracy and gave more than 20 percent speed in dyslexic children. Adults gain little, and too much slows skilled readers. Word gaps must grow with letter gaps. | Strong for children with reading difficulty; Moderate for adults | Spacing is adjustable, word gap always grows faster than letter gap. |
| Narrow columns | Schneps 2013: shorter lines were faster with fewer regressions. | Strong | About 45 characters by default; 35 to 45 when tired. |
| Listening with text | Wood 2018 meta-analysis: reading while hearing the text helps comprehension, d = 0.35 (small to moderate). | Moderate | Read-along listening with a steady highlight. |
| Page colour | Piepenbrock 2013: dark text on a light page beat light on dark. Matte cream is gentler than pure white, soft charcoal than pure black. | Moderate | Cream and oat pages; soft dark pages; never pure white or black. |
| Rulers and masks | Niklaus 2023: the Grey Bar added about 19 words a minute. | Moderate | Grey bar is the default guide; it only moves one line at a time. |
| Flicker and bias lighting | Wilkins's work on flicker and stripe patterns supports avoiding both. Industry claims for bias lighting behind a screen are weaker. | Experimental | No flicker, no moving noise. We make no bias-light claim. |
| Break habits | The 20-20-20 habit is recommended widely, but the support is observational. | Experimental | A calm, optional tired-eyes reminder that suggests listening. It never interrupts. |

### What the second brief does not support (not built)

| Topic | Finding | Decision |
|---|---|---|
| Colour tints | Strong results for visual snow appear only in small clinical series. There is no reliable benefit for dyslexia. | **Not built.** No tints or overlays. |
| Mindfulness, eye-movement therapy | Clinical interventions. | Out of scope for a reading app. |
| Typefaces | Spacing matters more than letter shape. Atkinson Hyperlegible and Lexend have no independent trials. | Offered as candidates for personal calibration only. |
| Personality-type material (MBTI/INFJ) | Not validated science. | Excluded. |

Prevalence note. Visual snow affects about 2 percent of people. No study shows it is more common in
dyslexia. The app does not target either condition and says so nowhere in its copy.

### Numeric specifications the brief suggests

| Property | Suggested | Contract today (DRCore) |
|---|---|---|
| Letter spacing | +0.12 to +0.20 em | 0.02 to 0.12 em |
| Line height | 1.5 to 1.8 | 1.5 to 1.7 |
| Paragraph gap | at least 2 x font size | about 0.8 line |
| Text size | 16 to 20 px | 16 to 30 pt |
| Characters per line | 45 to 60; 35 to 45 when tired | 25 to 55, default 45 |
| Alignment | left aligned, no hyphenation | left aligned |
| Styles | avoid italics and all caps | no italics or caps in the reader |

Recommended range changes (for the DRCore owner): letter spacing `0.02...0.20` (the brief's +0.12 to +0.20
is the useful band, so keep the default near 0.08); line height `1.5...1.8`; paragraph gap raised to 1.0 line
in the reader, with a settable maximum of 2 x font size; characters per line `25...60` with the tired
preset at 35. Word spacing must keep growing at least 3.5 x the letter gap across the wider range.

## Addendum: literature check, 2026-12-21

A targeted search (PubMed and Consensus, abstracts only), not a systematic review.

| Question | What the search found | What it changes |
|---|---|---|
| Tints for visual snow | A 10-person uncontrolled, unblinded pilot found short-term subjective relief ([Pansell and Ciuffreda 2026](https://doi.org/10.3390/jcm15228977)). The authors say efficacy is not established. A 2026 review calls tinted lenses promising but needing controlled studies ([Huang et al.](https://doi.org/10.1007/s00415-026-14137-w)). | Comfort filter stays labelled experimental, and is now free. |
| Coloured overlays for reading | A review of 54 data sets does not endorse them ([Griffiths et al. 2016](https://consensus.app/papers/details/w:ea789df8-de9d-48bd-8d14-570087d95e0c/)). A review of controlled trials finds benefit possible for visual stress, not for dyslexia itself ([Evans et al. 2016](https://consensus.app/papers/details/w:ba0d4a06-3148-421c-9767-1875e8dc0404/)). | No overlay is sold as a fix. |
| Typography and audio for dyslexia | Eye-tracking review: no consistent comprehension gain for adults; letter spacing shortens fixations ([Chatzipanagiotidis et al. 2026](https://consensus.app/papers/details/w:e4c53d2e-955f-437a-86b2-0b69343d4fc8/)). | Spacing and audio stay optional. No outcome claims. |
| Adults with dyscalculia | Difficulty with time, money and measures in daily life ([Vigna et al. 2022](https://consensus.app/papers/details/w:7ab802d4-abcf-4b92-bb94-d21df851e176/)); reading numbers on financial documents ([Lavest et al. 2025](https://consensus.app/papers/details/w:df96b5ec-3486-4958-8073-846c584873db/)). | Press and hold a number: digit groups and words. No study has tested this feature. |

Not built yet, worth considering: money and time helpers (change, durations, "in how long"), and a number line or
magnitude comparison for prices. These need testing with people who have dyscalculia first.
