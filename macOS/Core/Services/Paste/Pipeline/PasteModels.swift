import Foundation
import ApplicationServices

struct PasteAppIdentity {
    let bundleID: String?
    let pid: pid_t
}

struct PasteInsertionContext {
    let selectionLength: Int?
    let selectedText: String?
    let caretLocation: Int?
    let precedingText: String?
    let previousCharacter: Character?
    let followingCharacter: Character?
    let followingNonWhitespaceCharacter: Character?
    let followingText: String?
    let characterBeforePreviousCharacter: Character?
    let previousNonWhitespaceCharacter: Character?
    let characterBeforePreviousNonWhitespaceCharacter: Character?
    let isPreviousNonWhitespaceCharacterAtLineStart: Bool
    let isAfterNewline: Bool

    init(
        selectionLength: Int?,
        selectedText: String? = nil,
        caretLocation: Int?,
        precedingText: String? = nil,
        previousCharacter: Character?,
        followingCharacter: Character? = nil,
        followingNonWhitespaceCharacter: Character? = nil,
        followingText: String? = nil,
        characterBeforePreviousCharacter: Character? = nil,
        previousNonWhitespaceCharacter: Character? = nil,
        characterBeforePreviousNonWhitespaceCharacter: Character? = nil,
        isPreviousNonWhitespaceCharacterAtLineStart: Bool = false,
        isAfterNewline: Bool = false
    ) {
        self.selectionLength = selectionLength
        self.selectedText = selectedText
        self.caretLocation = caretLocation
        self.precedingText = precedingText
        self.previousCharacter = previousCharacter
        self.followingCharacter = followingCharacter
        self.followingNonWhitespaceCharacter = followingNonWhitespaceCharacter
        self.followingText = followingText
        self.characterBeforePreviousCharacter = characterBeforePreviousCharacter
        self.previousNonWhitespaceCharacter = previousNonWhitespaceCharacter
        self.characterBeforePreviousNonWhitespaceCharacter = characterBeforePreviousNonWhitespaceCharacter
        self.isPreviousNonWhitespaceCharacterAtLineStart = isPreviousNonWhitespaceCharacterAtLineStart
        self.isAfterNewline = isAfterNewline
    }
}

enum PasteAccessibilityInjectionOutcome {
    case verifiedSuccess
    case softSuccessNeedsFallback
    case failureNeedsFallback
}

struct PasteMenuFallbackTransport {
    let leadingSpacesToType: Int
    let textToPaste: String
    let trailingSpacesToType: Int
}

enum PasteMenuFallbackAttemptResult {
    case unavailable
    case actionSucceeded
    case actionErrored
}

enum PasteMenuFallbackCompletionEvidence: Equatable {
    case none
    case noClipboardPayload
    case confirmedMenuPasteObserved
    case expectedPayloadObserved
    case structuralInsertionObserved
    case textTakenByTarget
    case trustedWithoutVerification
}

enum PasteMenuFallbackVerificationOutcome: Equatable {
    case none
    case structuralInsertionObserved
    case expectedPayloadObserved
    case textTakenByTarget

    var didObserveInsertion: Bool {
        switch self {
        case .none:
            return false
        case .structuralInsertionObserved, .expectedPayloadObserved, .textTakenByTarget:
            return true
        }
    }

    var completionEvidence: PasteMenuFallbackCompletionEvidence {
        switch self {
        case .none:
            return .none
        case .structuralInsertionObserved:
            return .structuralInsertionObserved
        case .expectedPayloadObserved:
            return .expectedPayloadObserved
        case .textTakenByTarget:
            return .textTakenByTarget
        }
    }
}

struct PasteMenuFallbackVerificationContext {
    let snapshots: [PasteMenuFallbackVerificationSnapshot]
}

struct PasteMenuFallbackVerificationSnapshot {
    let element: AXUIElement
    let selectedRange: CFRange?
    let valueLength: Int?
    let valueText: String?

    init(
        element: AXUIElement,
        selectedRange: CFRange?,
        valueLength: Int?,
        valueText: String? = nil
    ) {
        self.element = element
        self.selectedRange = selectedRange
        self.valueLength = valueLength
        self.valueText = valueText
    }

    var hasVerificationSignal: Bool {
        selectedRange != nil || valueLength != nil || valueText != nil
    }

    var isEmpty: Bool {
        valueLength == 0 && valueText?.isEmpty != false
    }

    func hasSameState(as other: PasteMenuFallbackVerificationSnapshot) -> Bool {
        selectedRange?.location == other.selectedRange?.location
            && selectedRange?.length == other.selectedRange?.length
            && valueLength == other.valueLength
            && valueText == other.valueText
    }
}

struct PasteMenuFallbackUndoState {
    let title: String?
    let isEnabled: Bool?
}
