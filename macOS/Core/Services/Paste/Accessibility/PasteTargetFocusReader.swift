import Cocoa

/// What a paste is about to reach, as far as accessibility can tell.
struct PasteTargetFocus {
    enum Kind {
        /// A text element whose own content shows whether text arrived.
        case text(PasteMenuFallbackVerificationSnapshot)
        /// A field without any text. It may be about to receive some, or only pass it on to content
        /// the app draws itself.
        case emptyField(PasteMenuFallbackVerificationSnapshot)
        /// A page that has text fields but reports only itself as focused.
        case page(fields: [PasteMenuFallbackVerificationSnapshot])
        /// Something without readable text, such as an editor that draws its own.
        case surface
    }

    let kind: Kind
    /// How often the app reads the clipboard when the focused content takes a paste.
    let clipboardReadsPerPaste: Int

    /// Text that can be read back already shows whether a paste arrived.
    var needsEveryRead: Bool {
        guard clipboardReadsPerPaste > 1 else { return false }
        if case .text = kind { return false }
        return true
    }
}

protocol PasteTargetFocusReading {
    func currentFocus(processID: pid_t) -> PasteTargetFocus?
}

final class PasteTargetFocusReader: PasteTargetFocusReading {
    private static let textRoles: Set<String> = [
        "AXTextField", "AXSearchField", "AXTextArea", "AXTextView", "AXComboBox"
    ]
    private static let maxPageDepth = 40
    private static let maxPageElements = 2_000
    private static let maxCodeEditorDistance = 6

    private let axInspector: PasteAXInspecting
    private let hasElectronFramework: (pid_t) -> Bool

    init(
        axInspector: PasteAXInspecting,
        hasElectronFramework: @escaping (pid_t) -> Bool = PasteMenuFallbackCoordinator.hasElectronFramework(processID:)
    ) {
        self.axInspector = axInspector
        self.hasElectronFramework = hasElectronFramework
    }

    func currentFocus(processID: pid_t) -> PasteTargetFocus? {
        guard let element = axInspector.focusedUIElement() else { return nil }
        let isChromium = attributeNames(of: element).contains("ChromeAXNodeId")
        // Chromium browsers read the clipboard once themselves on every paste, before the page can.
        let readsPerPaste = isChromium && !hasElectronFramework(processID) ? 2 : 1
        return PasteTargetFocus(
            kind: kind(of: element, isChromium: isChromium),
            clipboardReadsPerPaste: readsPerPaste
        )
    }

    private func kind(of element: AXUIElement, isChromium: Bool) -> PasteTargetFocus.Kind {
        let role = axInspector.roleString(for: element)
        if role.map(Self.textRoles.contains) == true {
            let current = snapshot(of: element)
            return current.isEmpty && !isReadOnlyCodeEditor(element) ? .emptyField(current) : .text(current)
        }
        // Firefox reports the page while one of its fields has the keyboard if the field was
        // focused before accessibility started.
        if role == "AXWebArea", !isChromium {
            let fields = textFields(in: element)
            if !fields.isEmpty { return .page(fields: fields.map(snapshot)) }
        }
        return .surface
    }

    /// A code editor hands its field the text of the file, but can leave it empty for a while after
    /// accessibility starts. Completions are only offered where text can be entered.
    private func isReadOnlyCodeEditor(_ element: AXUIElement) -> Bool {
        guard !attributeNames(of: element).contains("AXAutocompleteValue") else { return false }

        var ancestor = element
        for _ in 0..<Self.maxCodeEditorDistance {
            guard let parent = attribute(kAXParentAttribute, of: ancestor),
                  CFGetTypeID(parent) == AXUIElementGetTypeID() else { return false }
            ancestor = unsafeBitCast(parent, to: AXUIElement.self)
            if attribute(kAXSubroleAttribute, of: ancestor) as? String == "AXCodeStyleGroup" { return true }
        }
        return false
    }

    private func textFields(in page: AXUIElement) -> [AXUIElement] {
        var fields: [AXUIElement] = []
        PasteAXTreeWalk(maxDepth: Self.maxPageDepth, maxNodes: Self.maxPageElements)
            .visit(from: [page], children: children(of:)) { element in
                guard axInspector.roleString(for: element).map(Self.textRoles.contains) == true else { return .descend }
                fields.append(element)
                return .skipChildren
            }
        return fields
    }

    private func snapshot(of element: AXUIElement) -> PasteMenuFallbackVerificationSnapshot {
        PasteMenuFallbackVerificationSnapshot(
            element: element,
            selectedRange: axInspector.selectedRange(for: element),
            valueLength: axInspector.valueLengthForMenuVerification(element: element),
            valueText: axInspector.valueStringForMenuVerification(element: element)
        )
    }

    private func attributeNames(of element: AXUIElement) -> [String] {
        var names: CFArray?
        guard AXUIElementCopyAttributeNames(element, &names) == .success else { return [] }
        return names as? [String] ?? []
    }

    private func children(of element: AXUIElement) -> [AXUIElement] {
        attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
    }

    private func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}
