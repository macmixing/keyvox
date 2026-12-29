import Foundation
import XCTest
@testable import KeyVoxLinguistics

final class WordNetLexicalDatabaseTests: XCTestCase {
    func testLoadsOnlySingleTokenLexicalMembership() throws {
        let noun = String(UnicodeScalar(0x03B1)!)
        let verb = String(UnicodeScalar(0x03B2)!)
        let adjective = String(UnicodeScalar(0x03B3)!)
        let adverb = String(UnicodeScalar(0x03B4)!)
        let directory = try makeDatabase(
            noun: noun + " 1 0 1 0 0\n" + noun + "_" + verb + " 1 0 1 0 0\n",
            verb: verb + " 1 0 1 0 0\n",
            adjective: adjective + " 1 0 1 0 0\n",
            adverb: adverb + " 1 0 1 0 0\n"
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let database = try WordNetLexicalDatabase(directory: directory)
        XCTAssertEqual(database.roles(for: noun.uppercased()), [.noun])
        XCTAssertEqual(database.roles(for: verb), [.verb])
        XCTAssertEqual(database.roles(for: adjective), [.adjective])
        XCTAssertEqual(database.roles(for: adverb), [.adverb])
        XCTAssertEqual(database.roles(for: noun + "_" + verb), [])
    }

    func testResolverUsesLexicalEvidenceOnlyForUnknownModelWords() throws {
        let noun = String(UnicodeScalar(0x03B1)!)
        let directory = try makeDatabase(noun: noun + " 1 0 1 0 0\n")
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = try WordNetLexicalDatabase(directory: directory)

        XCTAssertEqual(
            WordNetLexicalRoleResolver.role(
                for: noun,
                predictedTag: "VB",
                at: 0,
                tags: ["VB"],
                allowsLexicalOverride: true,
                database: database
            ),
            .noun
        )
        XCTAssertEqual(
            WordNetLexicalRoleResolver.role(
                for: noun,
                predictedTag: "VB",
                at: 0,
                tags: ["VB"],
                allowsLexicalOverride: false,
                database: database
            ),
            .verb
        )
    }

    func testFindsBaseFormsInTheRoleOfTheWord() throws {
        let entry = " 1 0 1 0 0\n"
        let directory = try makeDatabase(
            noun: ["saw", "box", "story"].map { $0 + entry }.joined(),
            verb: ["pay", "see", "value", "saw"].map { $0 + entry }.joined()
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let regular = try WordNetLexicalDatabase(directory: directory)
        XCTAssertEqual(regular.baseForm(of: "Valued", as: .verb), "value")
        XCTAssertEqual(regular.baseForm(of: "boxes", as: .noun), "box")
        XCTAssertEqual(regular.baseForm(of: "stories", as: .noun), "story")
        XCTAssertNil(regular.baseForm(of: "paid", as: .verb))
        XCTAssertNil(regular.baseForm(of: "valued", as: .noun))

        try "paid pay\nsaw see\n".write(
            to: directory.appendingPathComponent("verb.exc"), atomically: true, encoding: .utf8
        )
        let irregular = try WordNetLexicalDatabase(directory: directory)
        XCTAssertEqual(irregular.baseForm(of: "paid", as: .verb), "pay")
        XCTAssertEqual(irregular.baseForm(of: "saw", as: .verb), "see")
        XCTAssertEqual(irregular.baseForm(of: "saw", as: .noun), "saw")
    }

    func testMissingIndexFailsClosed() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertThrowsError(try WordNetLexicalDatabase(directory: directory))
    }

    private func makeDatabase(
        noun: String = "",
        verb: String = "",
        adjective: String = "",
        adverb: String = ""
    ) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try noun.write(to: directory.appendingPathComponent("index.noun"), atomically: true, encoding: .utf8)
        try verb.write(to: directory.appendingPathComponent("index.verb"), atomically: true, encoding: .utf8)
        try adjective.write(to: directory.appendingPathComponent("index.adj"), atomically: true, encoding: .utf8)
        try adverb.write(to: directory.appendingPathComponent("index.adv"), atomically: true, encoding: .utf8)
        return directory
    }
}
