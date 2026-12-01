import Foundation

// Summary turns a feed's description, summary, or content into a few plain sentences.
public enum Summary {
    // maxSentences is how many sentences a summary keeps.
    public static let maxSentences = 3
    // maxLength is how many characters a summary keeps, so one run-on sentence cannot fill the pane.
    public static let maxLength = 400

    // tails are the links feeds add after the summary itself, each with what takes its place.
    static let tails = [
        ("continue reading...", ""), ("continue reading…", ""), ("read more", ""), (" […]", "…"), (" [...]", "…"),
    ]

    // make returns a summary from a feed's raw text, or nil when nothing is left once the markup is gone, or when
    // what is left only repeats the title, as Google News descriptions do.
    public static func make(_ raw: String, title: String) -> String? {
        var text = plain(raw).replacingOccurrences(
            of: "\\s*The post .* appeared first on .*$", with: "", options: .regularExpression)
        for (tail, replacement) in tails where text.lowercased().hasSuffix(tail) {
            text = String(text.dropLast(tail.count)).trimmingCharacters(in: .whitespaces) + replacement
        }
        guard !text.isEmpty else {
            return nil
        }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .anchored]
        if !title.isEmpty, text.range(of: title, options: options) != nil {
            return nil
        }
        return cap(text)
    }

    // blocks are the tags that break a line, so a space takes their place. Other tags vanish, so a word set in bold
    // or a link keeps its punctuation.
    static let blocks = "br|p|div|li|ul|ol|h[1-6]|tr|td|th|blockquote|section|article|figure|figcaption|table|hr"

    // plain removes scripts, styles, tags, and character references from markup, and collapses whitespace.
    public static func plain(_ markup: String) -> String {
        var text = markup.replacingOccurrences(
            of: "(?s)<(script|style)[^>]*>.*?</\\1>", with: " ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(
            of: "</?(\(blocks))\\b[^>]*>", with: " ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
        return FeedParser.clean(decode(text))
    }

    // named maps the named character references feeds use to their characters.
    static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "hellip": "…", "mdash": "—",
        "ndash": "–", "lsquo": "\u{2018}", "rsquo": "\u{2019}", "ldquo": "\u{201C}", "rdquo": "\u{201D}",
        "laquo": "«", "raquo": "»", "middot": "·", "bull": "•", "copy": "©", "reg": "®", "trade": "™",
        "eacute": "é", "egrave": "è", "aacute": "á", "agrave": "à", "iacute": "í", "oacute": "ó", "uacute": "ú",
        "ntilde": "ñ", "ouml": "ö", "uuml": "ü", "auml": "ä", "ccedil": "ç", "deg": "°", "pound": "£",
        "euro": "€",
    ]

    // decode replaces named and numeric character references with their characters, and leaves any it does not
    // know as written.
    static func decode(_ text: String) -> String {
        guard text.contains("&") else {
            return text
        }
        var out = ""
        var rest = Substring(text)
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            let after = rest[rest.index(after: amp)...]
            if let semi = after.prefix(10).firstIndex(of: ";"), let char = character(String(after[..<semi])) {
                out += char
                rest = after[after.index(after: semi)...]
            } else {
                out += "&"
                rest = after
            }
        }
        return out + rest
    }

    // character returns the text for one reference's name, such as "amp", "#8217", or "#x2019".
    private static func character(_ name: String) -> String? {
        guard name.hasPrefix("#") else {
            return named[name]
        }
        let digits = name.dropFirst()
        let value =
            digits.first == "x" || digits.first == "X" ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
        return value.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
    }

    // cap keeps the first few sentences, then cuts at a word under the length limit with an ellipsis. A period
    // after a known abbreviation or a single initial ends no sentence.
    public static func cap(_ text: String) -> String {
        let words = text.split(separator: " ")
        var kept: [Substring] = []
        var sentences = 0
        for (index, word) in words.enumerated() {
            kept.append(word)
            if ends(word), index < words.count - 1, words[index + 1].first?.isLowercase != true {
                sentences += 1
                if sentences == maxSentences {
                    break
                }
            }
        }
        let joined = kept.joined(separator: " ")
        guard joined.count > maxLength else {
            return joined
        }
        var cut = String(joined.prefix(maxLength))
        if let space = cut.lastIndex(of: " ") {
            cut = String(cut[..<space])
        }
        return cut.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) + "…"
    }

    // ends reports whether a word closes a sentence: it ends in a period, question mark, or exclamation mark, before
    // any closing quote or bracket, and is not an abbreviation or an initial.
    static func ends(_ word: Substring) -> Bool {
        let bare = word.trimmingCharacters(in: CharacterSet(charactersIn: "\"'\u{201D}\u{2019})]"))
        guard let last = bare.last, ".?!".contains(last) else {
            return false
        }
        guard last == "." else {
            return true
        }
        let stem = bare.dropLast().trimmingCharacters(in: .punctuationCharacters)
        if stem.count <= 1 || stem.contains(".") || Coverage.abbreviations.contains(stem.lowercased()) {
            return false
        }
        return true
    }
}
