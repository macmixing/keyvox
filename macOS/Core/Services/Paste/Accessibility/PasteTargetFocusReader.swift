import Cocoa

/// What a paste is about to reach, as far as accessibility can tell.
struct PasteTargetFocus {
    enum Kind {
        /// A text element whose own content shows whether text arrived.
        case text(PasteMenuFallbackVerificationSnapshot)
        /// A hidden field without any text. It only passes text on to content the app draws itself.
        case emptyField(PasteMenuFallbackVerificationSnapshot)
        /// A page that has visible text fields but reports only itself as focused.
        case page(fields: [PasteMenuFallbackVerificationSnapshot])
        /// Something without readable text, such as an editor that draws its own.
        case surface
    }

    let kind: Kind
    /// How often the app reads the clipboard when the focused content takes a paste.
    let clipboardReadsPerPaste: Int

    /// Text that can be read back already shows whether a paste arrived.
    var clipboardReadsNeeded: Int {
        if case .text = kind { return 1 }
        return clipboardReadsPerPaste
    }

    var needsEveryRead: Bool { clipboardReadsNeeded > 1 }
}

protocol PasteTargetFocusReading {
    func currentFocus(processID: pid_t) -> PasteTargetFocus?
}

final class PasteTargetFocusReader: PasteTargetFocusReading {
    private static let textRoles: Set<String> = [
        "AXTextField", "AXSearchField", "AXTextArea", "AXTextView", "AXComboBox", numberFieldRole
    ]
    private static let numberFieldRole = "AXIncrementor"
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
            let passesTextOn = current.isEmpty && !canShowText(element) && !isReadOnlyCodeEditor(element)
            return passesTextOn ? .emptyField(current) : .text(current)
        }
        // Firefox reports the page while one of its fields has the keyboard if the field was
        // focused before accessibility started.
        if role == "AXWebArea", !isChromium {
            let fields = textFields(in: element).filter(canShowText)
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

    private func canShowText(_ field: AXUIElement) -> Bool {
        guard let fieldFrame = frame(of: field) else { return true }
        let window = attribute(kAXWindowAttribute, of: field)
            .flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? unsafeBitCast($0, to: AXUIElement.self) : nil }
        return PasteFieldVisibility.canShowText(fieldFrame: fieldFrame, windowFrame: window.flatMap(frame))
    }

    private func frame(of element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = attribute(kAXPositionAttribute, of: element), CFGetTypeID(position) == AXValueGetTypeID(),
              let extent = attribute(kAXSizeAttribute, of: element), CFGetTypeID(extent) == AXValueGetTypeID(),
              AXValueGetValue(unsafeBitCast(position, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeBitCast(extent, to: AXValue.self), .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private func snapshot(of element: AXUIElement) -> PasteMenuFallbackVerificationSnapshot {
        let value = axInspector.valueStringForMenuVerification(element: element) ?? numberFieldText(of: element)
        return PasteMenuFallbackVerificationSnapshot(
            element: element,
            selectedRange: axInspector.selectedRange(for: element),
            valueLength: value.map { ($0 as NSString).length },
            valueText: value
        )
    }

    /// A number field can report only its number and show what was really entered as a text inside it.
    private func numberFieldText(of element: AXUIElement) -> String? {
        guard axInspector.roleString(for: element) == Self.numberFieldRole else { return nil }
        return children(of: element).compactMap { axInspector.valueStringForMenuVerification(element: $0) }.joined()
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
