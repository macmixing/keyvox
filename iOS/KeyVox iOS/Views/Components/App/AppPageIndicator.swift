import Foundation
import SwiftUI

struct AppPageIndicator: View {
    enum NavigationDirection {
        case previous
        case next
    }

    private static let dotSize: CGFloat = 7
    private static let dotSpacing: CGFloat = 8
    private static let dotTapHeight: CGFloat = 28

    let pageCount: Int
    let selectedIndex: Int
    var onNavigate: ((NavigationDirection) -> Void)?
    /// When set, tapping a dot jumps straight to its page.
    var onSelectPage: ((Int) -> Void)?

    init(
        pageCount: Int,
        selectedIndex: Int,
        onNavigate: ((NavigationDirection) -> Void)? = nil,
        onSelectPage: ((Int) -> Void)? = nil
    ) {
        self.pageCount = pageCount
        self.selectedIndex = selectedIndex
        self.onNavigate = onNavigate
        self.onSelectPage = onSelectPage
    }

    var body: some View {
        if let onSelectPage {
            selectableIndicators(onSelectPage)
        } else if let onNavigate {
            indicators
                .frame(maxWidth: .infinity)
                .overlay {
                    GeometryReader { geometry in
                        Color.clear
                            .contentShape(Rectangle())
                            .gesture(
                                SpatialTapGesture()
                                    .onEnded { value in
                                        let direction: NavigationDirection = value.location.x < geometry.size.width / 2
                                            ? .previous
                                            : .next
                                        onNavigate(direction)
                                    }
                            )
                    }
                }
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment:
                        onNavigate(.next)
                    case .decrement:
                        onNavigate(.previous)
                    @unknown default:
                        break
                    }
                }
        } else {
            indicators
        }
    }

    private var indicators: some View {
        HStack(spacing: Self.dotSpacing) {
            ForEach(0..<pageCount, id: \.self) { index in
                dot(at: index)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    /// Each dot answers taps across its share of the row, so the dots look as they do elsewhere.
    private func selectableIndicators(_ onSelectPage: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<pageCount, id: \.self) { index in
                dot(at: index)
                    .frame(width: Self.dotSize + Self.dotSpacing, height: Self.dotTapHeight)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onSelectPage(index)
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment where selectedIndex + 1 < pageCount:
                onSelectPage(selectedIndex + 1)
            case .decrement where selectedIndex > 0:
                onSelectPage(selectedIndex - 1)
            default:
                break
            }
        }
    }

    private func dot(at index: Int) -> some View {
        Circle()
            .fill(index == selectedIndex ? Color.yellow : Color.white.opacity(0.24))
            .frame(width: Self.dotSize, height: Self.dotSize)
    }

    private var accessibilityLabel: String {
        String(localized: "Page \(selectedIndex + 1) of \(pageCount)", comment: "VoiceOver label for the page dots. The first number is the current page and the second is the total number of pages.")
    }
}
