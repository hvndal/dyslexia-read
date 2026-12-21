// Outputs of the official Supertonic 1.3.1 text processor, used as the reference for `NaturalVoiceText`.
let naturalVoiceGolden: [(lang: String, input: String, output: String)] = [
    ("en", "Hello , world !", "<en>Hello, world!</en>"),
    ("en", "It\u{2019}s \u{201C}fine\u{201D} \u{2014} see e.g., this [note] / that_one \u{1F600}", "<en>It's \u{22}fine\u{22} - see for example, this note that one.</en>"),
    ("es", "\u{BF}Qu\u{E9} hora es?  Las 9:15", "<es>\u{BF}Que\u{301} hora es? Las 9:15.</es>"),
    ("de", "\u{DC}ber f\u{FC}nf Stra\u{DF}en", "<de>U\u{308}ber fu\u{308}nf Stra\u{DF}en.</de>"),
    ("fr", "L'\u{E9}t\u{E9} \u{AB} d\u{E9}j\u{E0} \u{BB} fini\u{2026}", "<fr>L'e\u{301}te\u{301} \u{AB} de\u{301}ja\u{300} \u{BB} fini...</fr>"),
    ("vi", "Ti\u{1EBF}ng Vi\u{1EC7}t r\u{1EA5}t hay", "<vi>Tie\u{302}\u{301}ng Vie\u{323}\u{302}t ra\u{302}\u{301}t hay.</vi>"),
    ("pl", "Za\u{17C}\u{F3}\u{142}\u{107} g\u{119}\u{15B}l\u{105} ja\u{17A}\u{144}", "<pl>Zaz\u{307}o\u{301}\u{142}c\u{301} ge\u{328}s\u{301}la\u{328} jaz\u{301}n\u{301}.</pl>"),
    ("en", "a@b \u{2665} ''quoted''", "<en>a at b 'quoted'</en>"),
    ("tr", "\u{130}stanbul'da \u{131}\u{15F}\u{131}k", "<tr>I\u{307}stanbul'da \u{131}s\u{327}\u{131}k.</tr>"),
]
