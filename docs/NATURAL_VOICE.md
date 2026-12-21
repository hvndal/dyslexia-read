# Natural voice (Supertonic 3)

Optional, free, on-device read-aloud voice. Nothing is downloaded until the person taps **Download voice**.

- Model: `Supertone/supertonic-3` on Hugging Face, pinned to revision `724fb5abbf5502583fb520898d45929e62f02c0b`.
  Every file is checked against a SHA-256 in `NaturalVoice.files`.
- Licence: BigScience OpenRAIL-M. **Before release:** section 4(a) requires the use restrictions in Attachment A to
  be an enforceable part of the app's terms, so add them to a custom EULA in App Store Connect. The voice is
  labelled "computer-made" in Settings (restriction (e)).
- The publisher has archived its code, so consider hosting a copy of the files (the licence allows it with the
  licence and notices attached).
- Untested on a device: speed, memory use and heat. Phones with about 3.5 GB of memory or less are not offered it.
- Text preparation is checked against the official 1.3.1 processor (`NaturalVoiceGolden.swift`).
- Word highlighting is estimated inside each sentence group; the model gives no word times.
