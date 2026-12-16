import Foundation

enum AppLanguage {
    static func locale(for selection: String) -> Locale {
        switch selection {
        case "en":
            return Locale(identifier: "en")
        case "zh-Hans":
            return Locale(identifier: "zh-Hans")
        default:
            return Locale.current
        }
    }
}
