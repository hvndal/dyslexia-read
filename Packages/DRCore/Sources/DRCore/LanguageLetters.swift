import Foundation

/// The letters beyond A to Z that each interface language needs. Generated from the "letters" tier of
/// tools/fonts/coverage.py. Languages without an entry (en, id, ms) need none.
public enum LanguageLetters {
    /// The required letters for a BCP 47 code such as "fr-CA", or "" when none are needed or the language is unknown.
    public static func required(for language: String) -> String {
        table[ReaderFont.primaryLanguage(language)] ?? ""
    }

    static let table: [String: String] = [
        "es": "ÁÉÍÑÓÚÜáéíñóúü",
        "fr": "ÀÂÆÇÈÉÊËÎÏÔÙÛÜàâæçèéêëîïôùûüÿŒœŸ",
        "de": "ÄÖÜßäöü",
        "it": "ÀÈÉÌÒÙàèéìòù",
        "pt": "ÀÁÂÃÇÉÊÍÓÔÕÚàáâãçéêíóôõú",
        "nl": "ÁÄÉËÍÏÓÖÚÜáäéëíïóöúü",
        "sv": "ÀÄÅÉÖàäåéö",
        "da": "ÅÆØåæø",
        "nb": "ÀÅÆÉÒÓÔØàåæéòóôø",
        "fi": "ÄÅÖäåöŠšŽž",
        "pl": "ÓóĄąĆćĘęŁłŃńŚśŹźŻż",
        "cs": "ÁÉÍÓÚÝáéíóúýČčĎďĚěŇňŘřŠšŤťŮůŽž",
        "sk": "ÁÄÉÍÓÔÚÝáäéíóôúýČčĎďĹĺĽľŇňŔŕŠšŤťŽž",
        "hu": "ÁÉÍÓÖÚÜáéíóöúüŐőŰű",
        "ro": "ÂÎâîĂăȘșȚț",
        "hr": "ĆćČčĐđŠšŽž",
        "ca": "·ÀÇÈÉÍÏÒÓÚÜàçèéíïòóúü",
        "tr": "ÇÖÜçöüĞğİıŞş",
        "vi": "ÀÁÂÃÈÉÊÌÍÒÓÔÕÙÚÝàáâãèéêìíòóôõùúýĂăĐđĨĩŨũƠơƯưẠạẢảẤấẦầẨẩẪẫẬậẮắẰằẲẳẴẵẶặẸẹẺẻẼẽẾếỀềỂểỄễỆệỈỉỊịỌọỎỏỐốỒồỔổỖỗỘộỚớỜờỞởỠỡỢợỤụỦủỨứỪừỬửỮữỰựỲỳỴỵỶỷỸỹ",
        "et": "ÄÕÖÜäõöüŠšŽž",
        "lv": "ĀāČčĒēĢģĪīĶķĻļŅņŠšŪūŽž",
        "lt": "ĄąČčĖėĘęĮįŠšŪūŲųŽž",
    ]
}
