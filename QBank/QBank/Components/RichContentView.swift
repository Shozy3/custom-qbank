import SwiftUI
import LaTeXSwiftUI

/// Renders question/explanation content as native SwiftUI text.
/// Strips HTML, then renders LaTeX math (e.g. $\frac{a}{b}$) using MathJax
/// when math delimiters are detected; falls back to plain Text otherwise.
struct RichContentView: View {
    let content: String

    private var plainText: String { Self.plainTextFromHTML(content) }

    /// Returns true when the stripped text likely contains LaTeX math.
    private var containsMath: Bool {
        let t = plainText
        return t.contains("$")
            || t.contains("\\(")
            || t.contains("\\[")
            || t.contains("\\frac")
            || t.contains("\\sqrt")
            || t.contains("\\sum")
            || t.contains("\\int")
            || t.contains("\\alpha")
            || t.contains("\\beta")
            || t.contains("\\theta")
            || t.contains("\\infty")
    }

    var body: some View {
        if containsMath {
            LaTeX(plainText)
                .parsingMode(.onlyEquations)
                .errorMode(.original)
                .font(QB.Typography.body)
                .foregroundColor(QB.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(plainText)
                .font(QB.Typography.body)
                .foregroundColor(QB.Colors.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - HTML → Plain Text

    /// Strip HTML tags and decode common HTML entities to produce plain text.
    static func plainTextFromHTML(_ html: String) -> String {
        var text = html

        // 1. Replace block-level tags with newlines
        let blockTags = ["div", "p", "br", "tr", "li", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote"]
        for tag in blockTags {
            text = text.replacingOccurrences(
                of: "<\(tag)[^>]*>",
                with: "\n",
                options: [.regularExpression, .caseInsensitive]
            )
            text = text.replacingOccurrences(
                of: "</\(tag)>",
                with: "\n",
                options: [.regularExpression, .caseInsensitive]
            )
        }

        // 2. Remove all remaining HTML tags
        text = text.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )

        // 3. Decode HTML entities
        let entities: [(String, String)] = [
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&nbsp;", " "),
            ("&#x2F;", "/"),
            ("&#47;", "/"),
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }

        // 4. Decode numeric HTML entities (&#NNN;)
        if let regex = try? NSRegularExpression(pattern: "&#(\\d+);", options: []) {
            let range = NSRange(text.startIndex..., in: text)
            let results = regex.matches(in: text, options: [], range: range)
            for match in results.reversed() {
                if let codeRange = Range(match.range(at: 1), in: text),
                   let code = UInt32(text[codeRange]),
                   let scalar = Unicode.Scalar(code) {
                    let fullRange = Range(match.range, in: text)!
                    text.replaceSubrange(fullRange, with: String(scalar))
                }
            }
        }

        // 5. Collapse multiple newlines and trim
        text = text.replacingOccurrences(
            of: "\\n{3,}",
            with: "\n\n",
            options: .regularExpression
        )
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        return text
    }
}
