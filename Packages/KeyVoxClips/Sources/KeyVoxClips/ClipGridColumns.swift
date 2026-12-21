/// How many columns a Clips drawer lays its clips out in: two where the screen the drawer is on is
/// wide enough for a clip half a drawer wide to keep its text readable in every Clips drawer, and
/// one otherwise. Every drawer on the same screen goes by the same width, so a clip sits in the
/// same place in all of them.
public enum ClipGridColumns {
    /// The narrowest screen, in points, on which every Clips drawer shows two columns.
    public static let minimumTwoColumnWidth: Double = 375

    public static func count(forScreenWidth width: Double) -> Int {
        width >= minimumTwoColumnWidth ? 2 : 1
    }
}
