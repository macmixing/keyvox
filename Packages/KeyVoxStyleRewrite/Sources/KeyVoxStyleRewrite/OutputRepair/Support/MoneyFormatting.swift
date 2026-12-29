enum MoneyFormatting {
    static func grouped(_ value: Int) -> String {
        let digits = String(value)
        var output = ""
        for (offset, character) in digits.reversed().enumerated() {
            if offset > 0, offset.isMultiple(of: 3) {
                output.insert(",", at: output.startIndex)
            }
            output.insert(character, at: output.startIndex)
        }
        return output
    }
}
