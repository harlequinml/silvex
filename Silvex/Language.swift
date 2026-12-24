// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// The language of the launcher's own text. The code, the engine and its messages stay in English, and
/// text is translated only when it is drawn, so no setting, file or check depends on the language.
enum Language: String, CaseIterable {
    case english = "en", chinese = "zh-Hans", russian = "ru", arabic = "ar", french = "fr", hindi = "hi"
    /// As its own speakers write it, so that they find it in any language.
    var name: String { ["English","简体中文","Русский","العربية","Français","हिन्दी"][index] }
    var englishName: String { ["English","Chinese","Russian","Arabic","French","Hindi"][index] }
    var index: Int { Self.allCases.firstIndex(of:self)! }
    var locale: Locale { Locale(identifier:rawValue) }
    /// Dates follow the Mac in English, as before.
    var dates: Locale { self == .english ? .autoupdatingCurrent : locale }
    var rightToLeft: Bool { self == .arabic }

    static let key = "Language"
    static var saved: Language { UserDefaults.standard.string(forKey:key).flatMap(Language.init) ?? .english }
    static var current = Language.english
}

/// Reads Assets/Languages.txt: an English text, then its translations in the order of `Language`.
/// {1} stands for anything, and is translated too if it can be. {a} is a name or a path, and never is.
struct Phrases {
    private struct Pattern { let words:Int; let regex:NSRegularExpression; let marks:[String]; let lines:[String] }
    private(set) var exact = [String:[String]]()
    private var patterns = [Pattern]()
    static let marks = try! NSRegularExpression(pattern:"\\{([0-9a-z])\\}")
    static let shared: Phrases = {
        let file = Bundle.main.url(forResource:"Languages",withExtension:"txt",subdirectory:"Assets")
        return Phrases(file.flatMap { try? String(contentsOf:$0,encoding:.utf8) } ?? "")
    }()
    static func found(in text:String) -> [String] {
        marks.matches(in:text,range:NSRange(text.startIndex...,in:text)).map { String(text[Range($0.range(at:1),in:text)!]) }
    }
    init(_ text:String) {
        for block in text.components(separatedBy:"\n\n") {
            var lines = block.split(separator:"\n").filter { !$0.hasPrefix("#") }.map { $0.replacingOccurrences(of:"\\n",with:"\n") }
            guard lines.count == Language.allCases.count else { continue }
            // "11 GB" and "40 FPS" read left to right inside Arabic too.
            let arabic = Language.arabic.index
            lines[arabic] = lines[arabic].replacingOccurrences(of:#"((?:\d+|\{\w\}) ?(?:GB|FPS|MB|x|%))(?![A-Za-z])"#,with:"\u{2066}$1\u{2069}",options:.regularExpression)
            let marks = Self.found(in:lines[0])
            if marks.isEmpty { exact[lines[0]] = lines; continue }
            var pattern = NSRegularExpression.escapedPattern(for:lines[0])
            for mark in marks { pattern = pattern.replacingOccurrences(of:"\\{\(mark)\\}",with:"(.+?)") }
            guard let regex = try? NSRegularExpression(pattern:"^\(pattern)$",options:.dotMatchesLineSeparators) else { continue }
            patterns.append(Pattern(words:lines[0].count - marks.count*3,regex:regex,marks:marks,lines:lines))
        }
        // The most exact pattern wins.
        patterns.sort { $0.words > $1.words }
    }
    func translate(_ text:String,to language:Language,depth:Int = 0) -> String? {
        if let lines = exact[text] { return lines[language.index] }
        guard depth < 3, text.contains(where:\.isLetter) else { return nil }
        // "Compiling shaders · 40% · 12 left" is three short texts.
        let parts = text.components(separatedBy:" · ")
        if parts.count > 1 { return parts.map { Self.kept(translate($0,to:language,depth:depth+1) ?? $0,language) }.joined(separator:" · ") }
        let whole = NSRange(text.startIndex...,in:text)
        for pattern in patterns {
            guard let match = pattern.regex.firstMatch(in:text,range:whole) else { continue }
            var result = pattern.lines[language.index]
            for (i,mark) in pattern.marks.enumerated() {
                guard let range = Range(match.range(at:i+1),in:text) else { continue }
                let part = String(text[range])
                let value = mark.first!.isNumber ? translate(part,to:language,depth:depth+1) ?? part : part
                result = result.replacingOccurrences(of:"{\(mark)}",with:Self.kept(value,language))
            }
            return result
        }
        return nil
    }
    /// Numbers, sizes and names keep their own direction inside Arabic text.
    static func kept(_ text:String,_ language:Language) -> String {
        guard language.rightToLeft, !text.unicodeScalars.contains(where:{ (0x600...0x6FF).contains($0.value) }) else { return text }
        return "\u{2066}\(text)\u{2069}"
    }
}

private var drawn = [String:String]()
private var drawnIn = Language.english

/// The text in the player's language. Text without a translation stays in English.
func tr(_ text:String) -> String {
    let language = Language.current
    guard language != .english, !text.isEmpty else { return text }
    if drawnIn != language || drawn.count > 3000 { drawn = [:]; drawnIn = language }
    if let known = drawn[text] { return known }
    let result = Phrases.kept(Phrases.shared.translate(text,to:language) ?? text,language)
    drawn[text] = result
    return result
}

extension Game {
    /// A name the player typed is never translated.
    var shownTitle: String { homeTitle == "Your game" ? tr(homeTitle) : homeTitle }
}

extension Text {
    init(tr text:String) { self.init(verbatim:tr(text)) }
}
