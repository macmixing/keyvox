import SwiftUI
import UIKit

/// A gallery tile's button name, which never breaks inside a word: on one line when it fits the
/// tile, otherwise broken only after its hyphens, one part to a line. When the widest line still
/// does not fit, every line shrinks by the same amount until it does.
struct KeyboardToolbarGalleryTileName: View {
    private static let fontSize: CGFloat = 12
    private static let variant = AppTypography.Variant.light

    let name: String

    /// The font size Dynamic Type turns the name's size into, which the lines are measured at.
    @ScaledMetric(relativeTo: .body) private var scaledFontSize = Self.fontSize
    @State private var width: CGFloat = 0

    var body: some View {
        let fitting = fit(in: width)
        VStack(spacing: 0) {
            ForEach(Array(fitting.lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .lineLimit(1)
                    // Absorbs rounding between measuring a line and drawing it.
                    .minimumScaleFactor(0.9)
            }
        }
        .font(.appFont(Self.fontSize * fitting.scale, variant: Self.variant))
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// The lines the name is drawn on and how much they shrink to fit `width`.
    private func fit(in width: CGFloat) -> (lines: [String], scale: CGFloat) {
        let parts = Self.hyphenatedParts(of: name)
        guard width > 0 else { return ([name], 1) }
        let lines = parts.count > 1 && measuredWidth(of: name) > width ? parts : [name]
        let widest = lines.map(measuredWidth(of:)).max() ?? 0
        return (lines, widest > width ? width / widest : 1)
    }

    private func measuredWidth(of text: String) -> CGFloat {
        let font = AppTypography.resolvedFontName(for: scaledFontSize, variant: Self.variant)
            .flatMap { UIFont(name: $0, size: scaledFontSize) }
            ?? .systemFont(ofSize: scaledFontSize, weight: .light)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    /// The name split after each dash character, each part keeping its dash.
    private static func hyphenatedParts(of name: String) -> [String] {
        var parts: [String] = []
        var current = ""
        for character in name {
            current.append(character)
            if character.unicodeScalars.contains(where: \.properties.isDash) {
                parts.append(current)
                current = ""
            }
        }
        if current.isEmpty == false {
            parts.append(current)
        }
        return parts.count > 1 ? parts : [name]
    }
}
