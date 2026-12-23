OLD DATA FROM RELEASED VERSIONS
===============================
What people really have on their phones, written by the code of each version. Never edit these files by hand.

  v0.1.0/   written by DRCore and app files at tag v0.1.0       (76a2dd7680aec89f19a199416e0068069e292cea)
  v1.0/     written by DRCore and app files at origin/main      (b75ead2c1072a44a5b6e25007fb098b108f2a590, MARKETING_VERSION 1.0)
  v1.1/     written by DRCore and app files at HEAD on 23 Dec 2026 (a5e2deb3e40cd39b5825cbdbcbd285f5c3ef3301, 1.1)

v0.1.0 and v1.0 are byte for byte the same, because Packages/DRCore/Sources is identical in both.

IN EACH FOLDER (same paths as in the app's containers)
  data/Library/Application Support/DyslexiaRead/Library/<UUID>.json   16 documents (v1.1 also has one <UUID>.cover)
  data/Library/Application Support/DyslexiaRead/pending-links.json    2 links still waiting to be fetched
  data/Library/Preferences/com.lagomreader.app.plist                  UserDefaults.standard, all 7 keys the app uses
  group/Inbox/<UUID>.json                                             1 shared text and 1 shared link, not opened yet
  group/Library/Preferences/group.com.lagomreader.app.plist           UserDefaults of the App Group, 2 keys
  settings/*.json                                                     the Data stored under dyslexia-read.settings.v1:
      first-run            what a new install saves after the welcome (relaxed spacing, onboarded)
      every-field-changed  every field away from its default (this one is also inside the .plist)
      dark-comfort         soft dark page, comfort filter on
      plain-reader-on      v1.1 only: "plain reader" on, the earlier look in plainBackup
      natural-voice        v1.1 only: voiceId "natural:F2"
  expected.json   what the data means: per document the title, place, word at the place, counts and a fingerprint of all words

THE 16 DOCUMENTS (ids 0A11CE00-0000-4000-8000-0000000000NN)
   1 eye movement sample, plain, place at "saccade,"      9 Arabic, Hebrew, Greek, Russian
   2 Alice sample, place 0                               10 zero-width characters, a long web address
   3 Welcome sample, Markdown                            11 EPUB import with title, copyright and ISBN lines
   4 Markdown with every mark the parser knows           12 PDF import with title, copyright, contents, running heads
   5 the same marks in a plain text file                 13 long text, 9,024 words, place 6,768 (past three 2,500-word windows)
   6 French: no-break spaces, decomposed accents         14 finished text (place = number of words)
   7 Polish, Vietnamese, Turkish, Czech                  15 shared text, one of the free three
   8 Japanese, Chinese, Thai, Korean without spaces      16 shared text waiting for Plus

HOW THEY WERE MADE (all on Linux, Swift 6.2, /opt/swift-tc/usr/bin)
  1. git worktree add --detach <dir>/wt-<label> <commit>            for the three commits above
  2. python3 -I sources/make_sources.py sources                     writes little-book.epub, little-book.pdf, pdf-pages.json
     (own short story; pdf-pages.json is the text of each page from `pdftotext -raw`)
  3. generator/make_gen.sh <label> <dir>/wt-<label> [V11]           makes a small package that depends by path on that
     worktree's Packages/DRCore and compiles that worktree's own Library/{PendingLinks,LinkFetchCore,LibraryImport,
     ZipReader,EPUBImport}.swift, App/PlusAccess.swift and Reader/{ReaderR4Logic,WordCardLogic,PageMath}.swift.
     V11 is passed for v1.1 only. make_gen.sh expects the generator's .swift files in a folder "gen-src" beside it.
  4. swift build --jobs 2                                           in that package
  5. SWIFT_DETERMINISTIC_HASHING=1 .build/debug/gen write sources v1.0     same for the other two
     (the variable only fixes the key order of the settings JSON; a second run gives the same bytes)
  6. .build/debug/gen verify v1.0                                   run with the 1.1 build on all three: 0 problems
     The 1.0 build on the v1.1 data: 1 difference, plainBackup is dropped (going back to 1.0 while "plain reader" is on
     loses the earlier look). Texts, places and all other settings are kept.

WHAT IS NOT REAL
  - Dates and ids are fixed values so that the files can be made again.
  - The page texts of document 12 come from pdftotext, because PDFKit exists only on Apple systems. PDFTextCleaner, the
    title rule and the store are the app's own code.
  - generator/Shim.swift replaces String(localized:) and, for v1.1, CoverImage.thumbnail (UIKit). The .cover file is
    therefore the picture from the EPUB, not the JPEG thumbnail a phone writes.
  - The bytes were written by Foundation on Linux. An iPhone writes the same keys and values; its key order and number
    formatting were not compared (check: copy one real container from a device with Xcode, Devices window).

HOW TO USE THEM
  Core:  copy v0.1.0, v1.0, v1.1 and this README.txt to Packages/DRCore/Tests/OldData/ and OldDataTests.swift to
         Packages/DRCore/Tests/DRCoreTests/. Keep OldData beside the target folder, not inside it, or SwiftPM warns about
         unhandled files. Checked against 1.1: 4 tests pass. Checked that they fail when ReadingLook gets a new required
         field, when Japanese text is split into words, and when copyright paragraphs are hidden while reading.
  Phone: copy data/ and group/ into the simulator's containers before the first start of the new version
         (xcrun simctl get_app_container booted com.lagomreader.app data; same with group.com.lagomreader.app).
         Not tried here, there is no Mac.
