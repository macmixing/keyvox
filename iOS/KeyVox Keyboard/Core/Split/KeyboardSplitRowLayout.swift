import UIKit

extension KeyboardLayoutGeometry {
    /// Lays out one row of a page that may split, joined or split, from where its plan puts its
    /// keys (`KeyboardSplitRowPlan`): every key at its width, the empty space before, between, and
    /// after the keys, and each second copy of a key the split shows twice, which is no part of
    /// the row's stack and sits on the key it copies until the keyboard splits.
    final class SplitRowLayout {
        private let plan: KeyboardSplitRowPlan
        private weak var rowStack: UIStackView?
        private let keyViews: [KeyboardKeyView]
        private var widthConstraints: [NSLayoutConstraint] = []
        private var duplicates: [Duplicate] = []

        private struct Duplicate {
            let keyIndex: Int
            let leadingConstraint: NSLayoutConstraint
            let widthConstraint: NSLayoutConstraint
        }

        /// The second copies of the row's keys, left to right.
        private(set) var duplicateKeyViews: [KeyboardKeyView] = []

        init(plan: KeyboardSplitRowPlan, rowStack: UIStackView) {
            self.plan = plan
            self.rowStack = rowStack
            keyViews = rowStack.arrangedSubviews.compactMap { $0 as? KeyboardKeyView }
            rowStack.distribution = .fill
            // The bottom row sits at the keyboard's bottom edge; margins that took in the safe
            // area there would shorten its keys.
            rowStack.insetsLayoutMarginsFromSafeArea = false
            rowStack.isLayoutMarginsRelativeArrangement = true
            // The widths follow the grid's width only once the grid lays out, so they give way
            // until then, as on a page that never splits (`RowLayout`).
            widthConstraints = keyViews.map { keyView in
                let constraint = keyView.widthAnchor.constraint(equalToConstant: 0)
                constraint.priority = .required - 1
                return constraint
            }
        }

        /// Which of the row's keys show in both halves while split.
        var duplicatedKeyIndices: [Int] {
            plan.duplicatedKeyIndices.filter(keyViews.indices.contains)
        }

        /// The key at `keyIndex`, which `duplicate` copies.
        func keyView(at keyIndex: Int) -> KeyboardKeyView {
            keyViews[keyIndex]
        }

        /// Takes `duplicate` as the second copy of the key at `keyIndex`, as tall as the row.
        func addDuplicate(_ duplicate: KeyboardKeyView, ofKeyAt keyIndex: Int) {
            guard let rowStack else { return }
            rowStack.addSubview(duplicate)
            let leading = duplicate.leadingAnchor.constraint(equalTo: rowStack.leadingAnchor)
            let width = duplicate.widthAnchor.constraint(equalToConstant: 0)
            NSLayoutConstraint.activate([
                leading,
                width,
                duplicate.topAnchor.constraint(equalTo: rowStack.topAnchor),
                duplicate.bottomAnchor.constraint(equalTo: rowStack.bottomAnchor),
            ])
            duplicates.append(Duplicate(keyIndex: keyIndex, leadingConstraint: leading, widthConstraint: width))
            duplicateKeyViews.append(duplicate)
        }

        /// Places the row's keys across a grid `gridWidth` wide.
        func update(isSplit: Bool, gridWidth: CGFloat, isLandscape: Bool) {
            guard let rowStack,
                  let spans = plan.spans(isSplit: isSplit, gridWidth: gridWidth, isLandscape: isLandscape),
                  spans.keys.count == keyViews.count,
                  let first = spans.keys.first,
                  let last = spans.keys.last else { return }

            let margins = NSDirectionalEdgeInsets(
                top: 0,
                leading: first.x,
                bottom: 0,
                trailing: max(gridWidth - last.maxX, 0)
            )
            if rowStack.directionalLayoutMargins != margins {
                rowStack.directionalLayoutMargins = margins
            }
            for (index, keyView) in keyViews.enumerated() {
                let span = spans.keys[index]
                if widthConstraints[index].constant != span.width {
                    widthConstraints[index].constant = span.width
                }
                guard index + 1 < spans.keys.count else { continue }
                let spacing = spans.keys[index + 1].x - span.maxX
                if rowStack.customSpacing(after: keyView) != spacing {
                    rowStack.setCustomSpacing(spacing, after: keyView)
                }
            }
            NSLayoutConstraint.activate(widthConstraints.filter { $0.isActive == false })

            for duplicate in duplicates {
                guard let span = spans.duplicates.first(where: { $0.keyIndex == duplicate.keyIndex })?.span else {
                    continue
                }
                if duplicate.leadingConstraint.constant != span.x {
                    duplicate.leadingConstraint.constant = span.x
                }
                if duplicate.widthConstraint.constant != span.width {
                    duplicate.widthConstraint.constant = span.width
                }
            }
        }
    }
}
