# Settings: every control and where it is

Version 1.1 had one long page with a hidden half ("More settings"). Version 1.2 has a menu, a search field and one short page per
topic. Nothing was taken away, no stored value changed its name or its limits. This list is the check for that: whoever moves a
control changes it here too.

## Controls of version 1.1

| Page | Control | Stored as |
|---|---|---|
| Comfort | Page color (six) | `themeId` |
| Comfort | Comfort filter, on or off | `comfortOn` |
| Comfort > Comfort filter | Tint, Tint strength, Dim the page, Fine grain, Grain strength, Gentle focus, Extra line spacing, Reset | `comfort` |
| Comfort | Screen dimmer | `dimmer` |
| Comfort | Paper grain (was "Static grain" under Labs, always free), Grain strength | `grain`, `grainOpacity` |
| Comfort | Liquid Glass bars | `glassChrome` |
| Text | Font, with "Find my fastest font" | `fontId` |
| Text | Text size | `sizePt` |
| Text | Spacing cards Compact, Open, Relaxed | `letterEm`, `lineHeight`, `paragraphSpacing` |
| Text | Letter spacing, space between lines, space between paragraphs | the same three |
| Text | Characters on a line, Narrow, Standard | `cpl` |
| Reading view | Reading guide | `ruler` |
| Reading view | Gentle focus dim | `lightboxDim` |
| Reading view | Margin guide | `marginGuide` |
| Reading view | Show where I left off | `recapEnabled` |
| Reading view | Start points (three) and Plain reader | several, `plainBackup` |
| Reading view > Labs | One word at a time (Plus), Pace, Bold word starts (Plus) | `labOneWord`, `oneWordWPM`, `labBoldStarts` |
| Listening > Voice | Voices, natural voice, "Use my own voice" (Plus) | `voiceId`, files in `Voice/` |
| Listening | Speaking speed (Plus above 1.25), Hear a sample | `ttsRate` |
| Listening | Highlight while listening | `highlightMode` |
| Listening | Sleep timer (Plus except Off) | `sleepTimerMinutes` |
| Study and sound | Tired-eyes reminder | `tiredNudgeMinutes` |
| Study and sound | Rest reminder | `restReminder` |
| Lagom Plus | Unlock, Restore purchase, what Plus includes | App Store |
| Help and research | What the research says | none |

## New in 1.2

| Page | Control | Stored as |
|---|---|---|
| Comfort | Colour of the areas | `areaColors` |
| Comfort | Softer pictures on dark pages | `softPictures` |
| Reading view | Pages or Scroll | `layout` |
| Reading view | Show pictures, Show the time left, Keep the screen on | `showPictures`, `showTimeLeft`, `keepAwake` |
| Listening | Say what a picture shows | `listenPictures` |
| Study and sound | Plan, sounds, volume, chime, finish the sentence first, notification | `lagom.study.v1` |

"More settings", "Fewer settings" and the second "Done" are gone, because every page is short.
