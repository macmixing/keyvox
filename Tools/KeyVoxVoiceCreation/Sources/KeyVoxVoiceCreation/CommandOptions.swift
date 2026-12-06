import Foundation

/// The command line split into positional arguments and `--name value` options.
struct CommandOptions {
    private(set) var positional: [String] = []
    private var values: [String: String] = [:]

    init(_ arguments: [String]) {
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            if argument.hasPrefix("--"), index + 1 < arguments.count {
                values[argument] = arguments[index + 1]
                index += 2
            } else {
                positional.append(argument)
                index += 1
            }
        }
    }

    func value(for name: String) -> String? {
        values[name]
    }

    func requiredValue(for name: String) throws -> String {
        guard let value = values[name] else {
            throw VoiceCreationError("Missing \(name).\n\n\(VoiceCreationCommand.usage)")
        }
        return value
    }

    func requiredPositional(_ index: Int, name: String) throws -> String {
        guard index < positional.count else {
            throw VoiceCreationError("Missing \(name).\n\n\(VoiceCreationCommand.usage)")
        }
        return positional[index]
    }
}
