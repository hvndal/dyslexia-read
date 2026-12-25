import json
import unittest

from helpers import make_project
import extract as ex

VIEW = '''
import SwiftUI
struct Row: View {
    let count: Int
    var progress: Double
    let title: String
    var body: some View {
        VStack {
            Text("Plain")
            Text(verbatim: "Skipped verbatim")
            Text("\\(count) words")
            Text("\\(count)% read")
            Text("Open \\(title)")
            Text("About \\(progress) of it")
            Button("Save") { save() }
            Label("Selected", systemImage: "checkmark")
            Toggle("Show a guide", isOn: $on)
            Section("Spacing") { }
            TextField("Title", text: $t, prompt: Text("Title (optional)"))
            Text("x").accessibilityLabel("Back to library").accessibilityHint("Goes back")
            Text("y").accessibilityValue(Text("On"))
            Text(isOn ? "Yes" : "No")
            Text("One" + "Two")
        }
    }
    func msg() -> String { String(localized: "Could not save.") }
    var spoken: LocalizedStringKey { count == 0 ? "None here" : "\\(count) here" }
    func note(_ text: LocalizedStringKey, label: LocalizedStringKey) {}
    func go() { note("Positional", label: "Labelled") }
    let id = "system"
    func f() -> LocalizedStringKey { id == "system" ? LocalizedStringKey("Device default") : LocalizedStringKey(name) }
    private static let features: [LocalizedStringKey] = [
        "Array item one",
        "Array item two",
    ]
    let plainList: [String] = ["Not a key in a String array"]
}
'''


class ExtractTests(unittest.TestCase):
    def build(self, files=None, overrides=None):
        root, app, core = make_project(files or {"Views/Row.swift": VIEW})
        src, problems = ex.build_source(app, core, root, overrides or {})
        return root, app, core, src, problems

    def test_keys_and_skips(self):
        _, _, _, src, problems = self.build()
        self.assertEqual(problems, [])
        for k in ["Plain", "%lld words", "%lld%% read", "Open %@", "About %lf of it", "Save", "Selected",
                  "Show a guide", "Spacing", "Title", "Title (optional)", "Back to library", "Goes back", "On",
                  "Yes", "No", "Could not save.", "None here", "%lld here", "Positional", "Labelled",
                  "Device default", "One", "Array item one", "Array item two"]:
            self.assertIn(k, src, k)
        self.assertNotIn("Two", src)  # second operand of a concatenation is not a key (reported as a violation)
        self.assertNotIn("Skipped verbatim", src)
        self.assertNotIn("checkmark", src)
        self.assertNotIn("system", src)
        self.assertNotIn("Not a key in a String array", src)

    def test_unlabelled_init_of_an_own_view(self):
        _, _, _, src, problems = self.build({"App/Kit.swift": '''
struct BigButton: View {
    let title: Text
    init(_ title: LocalizedStringKey, symbol: String? = nil) { self.title = Text(title) }
    init(_ title: Text, symbol: String? = nil) { self.title = title }
}
struct Page: View {
    var body: some View {
        BigButton("Start reading", symbol: "book")
        BigButton(isOn ? "Pause" : "Go on")
        BigButton(Text(verbatim: "9:41"))
    }
}
'''})
        self.assertEqual(problems, [])
        self.assertEqual(sorted(src), ["Go on", "Pause", "Start reading"])

    def test_plural_marking(self):
        _, _, _, src, _ = self.build()
        self.assertTrue(src["%lld words"]["plural"])
        self.assertEqual(src["%lld words"]["en"], {"one": "%lld word", "other": "%lld words"})
        self.assertTrue(src["%lld%% read"]["plural"])
        self.assertFalse(src["%lld here"]["plural"])
        self.assertFalse(src["Open %@"]["plural"])

    def test_unresolved_interpolation_needs_override(self):
        files = {"A.swift": 'struct A { func f() -> some View { Text("\\(mystery) things") } }'}
        _, _, _, src, problems = self.build(files)
        self.assertTrue(any("mystery" in p for p in problems))
        _, _, _, src, problems = self.build(files, {"interpolations": {"mystery": "%lld"}})
        self.assertEqual(problems, [])
        self.assertIn("%lld things", src)

    def test_format_style_interpolation_is_string(self):
        files = {"A.swift": 'struct A { func f() -> some View { '
                            'Text("Pace \\(mystery, format: .number.precision(.fractionLength(1...2))) now") } }'}
        _, _, _, src, problems = self.build(files)
        self.assertEqual(problems, [])
        self.assertIn("Pace %@ now", src)

    def test_qualified_member_type(self):
        files = {"A.swift": 'enum Step { static let narrow = 30 }\nenum Other { static let narrow = Preset() }\n'
                            'struct A { func f() -> some View { Text("N \\(Step.narrow)") } }'}
        _, _, _, src, problems = self.build(files)
        self.assertEqual(problems, [])
        self.assertIn("N %lld", src)

    def test_explicit_keys_need_english(self):
        files = {"App/Localized.swift": 'struct A { var k: LocalizedStringKey { LocalizedStringKey("calibration.englishNote") } }'}
        _, _, _, src, problems = self.build(files)
        self.assertTrue(any("calibration.englishNote" in p for p in problems))
        files = {"App/Localized.swift": 'func catalogString(_ k: String, fallback: String) {}\n'
                                        'let a = catalogString("calibration.englishNote", fallback: "Passages are in English.")\n'
                                        'struct A { var k: LocalizedStringKey { LocalizedStringKey("calibration.englishNote") } }'}
        _, _, _, src, problems = self.build(files)
        self.assertEqual(problems, [])
        self.assertTrue(src["calibration.englishNote"]["explicit"])
        self.assertEqual(src["calibration.englishNote"]["en"], "Passages are in English.")

    def test_unknown_dynamic_key_pattern_is_reported(self):
        files = {"App/Localized.swift": 'struct A { var k: LocalizedStringKey { LocalizedStringKey("gizmo.\\(id).name") } }'}
        _, _, _, _, problems = self.build(files)
        self.assertTrue(any("gizmo" in p for p in problems))

    def test_check_detects_both_directions(self):
        root, app, core, src, _ = self.build({"A.swift": 'struct A { var b: some View { Text("Hello") } }'})
        saved = root / "source.json"
        saved.write_text(ex.dumps(src), encoding="utf-8")
        self.assertEqual(ex.check(saved, app_dir=app, core_dir=core, root=root, overrides={}), [])
        (app / "A.swift").write_text('struct A { var b: some View { Text("Hello again") } }', encoding="utf-8")
        errs = ex.check(saved, app_dir=app, core_dir=core, root=root, overrides={})
        self.assertTrue(any("missing from source.json" in e and "Hello again" in e for e in errs))
        self.assertTrue(any("not in code" in e and "'Hello'" in e for e in errs))

    def test_multi_placeholder_plural_is_positional(self):
        files = {"A.swift": 'struct A { let n: Int\n var b: some View { Text("\\(n) words, \\(n)% read") } }'}
        _, _, _, src, _ = self.build(files)
        self.assertEqual(src["%lld words, %lld%% read"]["en"]["other"], "%1$lld words, %2$lld%% read")


class RealProjectTests(unittest.TestCase):
    def test_source_json_matches_code(self):
        errs = ex.check()
        self.assertEqual(errs, [], "\n".join(errs))

    def test_explicit_keys_from_drcore(self):
        src = json.loads(ex.SOURCE_JSON.read_text(encoding="utf-8"))
        for k in ["theme.cream.name", "theme.warmDark.blurb", "preset.narrow.name", "ruler.lightbox.label",
                  "ruler.off.blurb", "calibration.caveat", "calibration.englishNote"]:
            self.assertTrue(src[k]["explicit"], k)


if __name__ == "__main__":
    unittest.main()
