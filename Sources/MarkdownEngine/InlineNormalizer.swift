import Foundation

/// Cleans up inline runs before serialization.
///
/// Converters append leaf nodes one at a time, each wrapped in whatever formatting was
/// active (so `<b>a</b><b>b</b>` arrives as two separate `.strong` nodes). The normalizer
/// merges adjacent siblings with identical formatting, moves whitespace from the inside
/// edge of a container to the outside (CommonMark forbids `** bold**`), collapses
/// whitespace runs, and trims the ends of the paragraph.
enum InlineNormalizer {
    /// Normalizes a complete paragraph: everything in `normalizeInner` plus edge trimming.
    static func normalize(_ inlines: [Inline]) -> [Inline] {
        var result = normalizeInner(inlines)
        result = trimEdges(result)
        result = dropEmpty(result)
        return result
    }

    /// Normalizes the children of a container without trimming its edges; the parent hoists them.
    static func normalizeInner(_ inlines: [Inline]) -> [Inline] {
        var result = inlines.map(normalizeDeep)
        result = mergeAdjacent(result)
        result = hoistEdges(result)
        result = mergeAdjacent(result)
        result = collapseWhitespace(result)
        result = dropEmpty(result)
        return result
    }

    /// Splits a run on two or more consecutive hard breaks, which readers perceive as a paragraph break.
    static func splitParagraphs(_ inlines: [Inline]) -> [[Inline]] {
        var paragraphs: [[Inline]] = []
        var current: [Inline] = []
        var pending: [Inline] = []

        for inline in inlines {
            switch inline {
            case .lineBreak:
                pending.append(inline)
            case .text(let text) where text.allSatisfy(\.isWhitespace):
                pending.append(inline)
            default:
                let breaks = pending.filter { $0 == .lineBreak }.count
                if breaks >= 2 {
                    if !current.isEmpty { paragraphs.append(current) }
                    current = []
                } else {
                    current.append(contentsOf: pending)
                }
                pending = []
                current.append(inline)
            }
        }
        current.append(contentsOf: pending)
        if !current.isEmpty { paragraphs.append(current) }
        return paragraphs
    }

    /// Collapses any run of whitespace (including non-breaking spaces) to a single space.
    static func collapse(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        var pendingSpace = false
        for character in text {
            if character.isWhitespace {
                pendingSpace = true
            } else {
                if pendingSpace {
                    out.append(" ")
                    pendingSpace = false
                }
                out.append(character)
            }
        }
        if pendingSpace { out.append(" ") }
        return out
    }

    // MARK: - Steps

    private static func normalizeDeep(_ inline: Inline) -> Inline {
        switch inline {
        case .emphasis(let children): return .emphasis(normalizeInner(children))
        case .strong(let children): return .strong(normalizeInner(children))
        case .strikethrough(let children): return .strikethrough(normalizeInner(children))
        case .link(let destination, let title, let children):
            return .link(destination: destination, title: title, normalizeInner(children))
        default: return inline
        }
    }

    static func mergeAdjacent(_ inlines: [Inline]) -> [Inline] {
        var out: [Inline] = []
        for inline in inlines {
            if let last = out.last, let merged = merge(last, inline) {
                out[out.count - 1] = merged
            } else {
                out.append(inline)
            }
        }
        return out
    }

    private static func merge(_ a: Inline, _ b: Inline) -> Inline? {
        switch (a, b) {
        case (.text(let x), .text(let y)):
            return .text(x + y)
        case (.emphasis(let x), .emphasis(let y)):
            return .emphasis(mergeAdjacent(x + y))
        case (.strong(let x), .strong(let y)):
            return .strong(mergeAdjacent(x + y))
        case (.strikethrough(let x), .strikethrough(let y)):
            return .strikethrough(mergeAdjacent(x + y))
        case (.link(let d1, let t1, let x), .link(let d2, let t2, let y)) where d1 == d2 && t1 == t2:
            return .link(destination: d1, title: t1, mergeAdjacent(x + y))
        default:
            return nil
        }
    }

    private static func container(_ inline: Inline) -> (children: [Inline], rebuild: ([Inline]) -> Inline)? {
        switch inline {
        case .emphasis(let children): return (children, { .emphasis($0) })
        case .strong(let children): return (children, { .strong($0) })
        case .strikethrough(let children): return (children, { .strikethrough($0) })
        case .link(let destination, let title, let children):
            return (children, { .link(destination: destination, title: title, $0) })
        default: return nil
        }
    }

    /// Moves whitespace and hard breaks that sit at the edges of a container outside of it.
    private static func hoistEdges(_ inlines: [Inline]) -> [Inline] {
        var out: [Inline] = []
        for inline in inlines {
            guard let (children, rebuild) = container(inline) else {
                out.append(inline)
                continue
            }
            var inner = children
            var before: [Inline] = []
            var after: [Inline] = []

            leading: while let first = inner.first {
                switch first {
                case .lineBreak:
                    before.append(first)
                    inner.removeFirst()
                case .text(let text):
                    let lead = text.prefix(while: \.isWhitespace)
                    if lead.isEmpty { break leading }
                    before.append(.text(String(lead)))
                    let rest = String(text.dropFirst(lead.count))
                    if rest.isEmpty {
                        inner.removeFirst()
                    } else {
                        inner[0] = .text(rest)
                        break leading
                    }
                default:
                    break leading
                }
            }

            trailing: while let last = inner.last {
                switch last {
                case .lineBreak:
                    after.insert(last, at: 0)
                    inner.removeLast()
                case .text(let text):
                    let trail = trailingWhitespace(of: text)
                    if trail.isEmpty { break trailing }
                    after.insert(.text(String(trail)), at: 0)
                    let rest = String(text.dropLast(trail.count))
                    if rest.isEmpty {
                        inner.removeLast()
                    } else {
                        inner[inner.count - 1] = .text(rest)
                        break trailing
                    }
                default:
                    break trailing
                }
            }

            out.append(contentsOf: before)
            if !inner.isEmpty { out.append(rebuild(inner)) }
            out.append(contentsOf: after)
        }
        return out
    }

    private static func collapseWhitespace(_ inlines: [Inline]) -> [Inline] {
        var out = inlines.map { inline -> Inline in
            if case .text(let text) = inline { return .text(collapse(text)) }
            return inline
        }
        for index in out.indices {
            guard case .lineBreak = out[index] else { continue }
            if index > 0, case .text(let text) = out[index - 1] {
                out[index - 1] = .text(String(text.dropLast(trailingWhitespace(of: text).count)))
            }
            if index + 1 < out.count, case .text(let text) = out[index + 1] {
                out[index + 1] = .text(String(text.drop(while: \.isWhitespace)))
            }
        }
        return out
    }

    private static func trimEdges(_ inlines: [Inline]) -> [Inline] {
        var out = inlines
        leading: while let first = out.first {
            switch first {
            case .lineBreak:
                out.removeFirst()
            case .text(let text):
                let trimmed = String(text.drop(while: \.isWhitespace))
                if trimmed.isEmpty {
                    out.removeFirst()
                } else {
                    out[0] = .text(trimmed)
                    break leading
                }
            default:
                break leading
            }
        }
        trailing: while let last = out.last {
            switch last {
            case .lineBreak:
                out.removeLast()
            case .text(let text):
                let trimmed = String(text.dropLast(trailingWhitespace(of: text).count))
                if trimmed.isEmpty {
                    out.removeLast()
                } else {
                    out[out.count - 1] = .text(trimmed)
                    break trailing
                }
            default:
                break trailing
            }
        }
        return out
    }

    private static func dropEmpty(_ inlines: [Inline]) -> [Inline] {
        inlines.compactMap { inline -> Inline? in
            switch inline {
            case .text(let text):
                return text.isEmpty ? nil : inline
            case .code(let code):
                return code.isEmpty ? nil : inline
            case .image(let source, _, _):
                return source.isEmpty ? nil : inline
            case .emphasis(let children):
                let kept = dropEmpty(children)
                return kept.isEmpty ? nil : .emphasis(kept)
            case .strong(let children):
                let kept = dropEmpty(children)
                return kept.isEmpty ? nil : .strong(kept)
            case .strikethrough(let children):
                let kept = dropEmpty(children)
                return kept.isEmpty ? nil : .strikethrough(kept)
            case .link(let destination, let title, let children):
                let kept = dropEmpty(children)
                return kept.isEmpty ? nil : .link(destination: destination, title: title, kept)
            case .lineBreak:
                return inline
            }
        }
    }

    private static func trailingWhitespace(of text: String) -> Substring {
        var end = text.endIndex
        while end > text.startIndex, text[text.index(before: end)].isWhitespace {
            end = text.index(before: end)
        }
        return text[end...]
    }
}
