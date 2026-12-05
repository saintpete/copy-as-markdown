import Foundation

/// Backslash-escapes text so that it round-trips through a Markdown renderer unchanged.
///
/// The goal is readable output, not maximal safety: underscores inside words are left
/// alone because CommonMark does not treat them as emphasis, and `&` is only escaped when
/// it looks like an HTML entity.
enum MarkdownEscaper {
    static func escapeText(_ text: String, inTable: Bool) -> String {
        let characters = Array(text)
        var out = ""
        out.reserveCapacity(characters.count + 8)

        for (index, character) in characters.enumerated() {
            let previous: Character? = index > 0 ? characters[index - 1] : nil
            let next: Character? = index + 1 < characters.count ? characters[index + 1] : nil

            switch character {
            case "\\", "*", "`", "[", "]":
                out.append("\\")
                out.append(character)
            case "_":
                if isWordCharacter(previous), isWordCharacter(next) {
                    out.append(character)
                } else {
                    out.append("\\_")
                }
            case "<":
                if let next, next.isLetter || next == "/" || next == "!" || next == "?" {
                    out.append("\\<")
                } else {
                    out.append(character)
                }
            case "&":
                out.append(looksLikeEntity(characters, from: index) ? "\\&" : "&")
            case "~":
                if previous == "~" || next == "~" {
                    out.append("\\~")
                } else {
                    out.append(character)
                }
            case "|" where inTable:
                out.append("\\|")
            default:
                out.append(character)
            }
        }
        return out
    }

    /// Escapes constructs that only have meaning at the start of a line:
    /// headings, block quotes, list markers, thematic breaks and setext underlines.
    static func escapeLineStarts(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { escapeLineStart(String($0)) }
            .joined(separator: "\n")
    }

    static func escapeLineStart(_ line: String) -> String {
        guard let first = line.first else { return line }

        func startsBlock(_ rest: Substring) -> Bool {
            rest.isEmpty || rest.first == " " || rest.first == "\t"
        }

        switch first {
        case "#":
            let hashes = line.prefix(while: { $0 == "#" })
            if hashes.count <= 6, startsBlock(line.dropFirst(hashes.count)) {
                return "\\" + line
            }
        case ">":
            return "\\" + line
        case "-", "+":
            if startsBlock(line.dropFirst()) { return "\\" + line }
            if first == "-", line.allSatisfy({ $0 == "-" || $0 == " " }) { return "\\" + line }
        case "=":
            if line.allSatisfy({ $0 == "=" || $0 == " " }) { return "\\" + line }
        default:
            if first.isASCII, first.isNumber {
                let digits = line.prefix(while: { $0.isASCII && $0.isNumber })
                let afterDigits = line.dropFirst(digits.count)
                if digits.count <= 9,
                   let punctuation = afterDigits.first,
                   punctuation == "." || punctuation == ")",
                   startsBlock(afterDigits.dropFirst()) {
                    return digits + "\\" + afterDigits
                }
            }
        }
        return line
    }

    private static func isWordCharacter(_ character: Character?) -> Bool {
        guard let character else { return false }
        return character.isLetter || character.isNumber
    }

    private static func looksLikeEntity(_ characters: [Character], from index: Int) -> Bool {
        var cursor = index + 1
        guard cursor < characters.count else { return false }
        if characters[cursor] == "#" { cursor += 1 }
        var length = 0
        while cursor < characters.count, characters[cursor].isLetter || characters[cursor].isNumber {
            cursor += 1
            length += 1
            if length > 32 { return false }
        }
        return length > 0 && cursor < characters.count && characters[cursor] == ";"
    }
}
