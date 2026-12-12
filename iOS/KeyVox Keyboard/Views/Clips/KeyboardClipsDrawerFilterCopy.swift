import Foundation

enum KeyboardClipsDrawerFilterCopy {
    static var show: String {
        String(localized: "Show Filters", comment: "VoiceOver action on a clip that opens the filters in the Clips drawer.")
    }

    static var colors: String {
        String(localized: "Filter by Color", comment: "VoiceOver label for switching the Clips filter bar to colors.")
    }

    static var shapes: String {
        String(localized: "Filter by Shape", comment: "VoiceOver label for switching the Clips filter bar to shapes.")
    }

    static var clear: String {
        String(localized: "Clear and Close Filters", comment: "VoiceOver label for removing both Clips filters and closing the filter bar.")
    }
}
