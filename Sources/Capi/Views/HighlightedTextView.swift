import Foundation
import SwiftUI

/// Renders an item's title with proof-mark Burnt Orange Semibold illumination on matched character offsets.
struct HighlightedTextView: View {
    let text: String
    let matchedOffsets: IndexSet
    let palette: FlexokiPalette
    var fontSize: CGFloat = 13.5

    var body: some View {
        Text(attributedTitle)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    private var attributedTitle: AttributedString {
        var result = AttributedString()
        let chars = Array(text)
        let baseFont = Font.system(size: fontSize, weight: .medium)
        let matchFont = Font.system(size: fontSize, weight: .semibold)

        var idx = 0
        while idx < chars.count {
            let isMatched = matchedOffsets.contains(idx)
            var end = idx + 1
            while end < chars.count && matchedOffsets.contains(end) == isMatched {
                end += 1
            }
            var run = AttributedString(String(chars[idx..<end]))
            run.font = isMatched ? matchFont : baseFont
            run.foregroundColor = isMatched ? palette.accent : palette.textPrimary
            result.append(run)
            idx = end
        }
        return result
    }
}
