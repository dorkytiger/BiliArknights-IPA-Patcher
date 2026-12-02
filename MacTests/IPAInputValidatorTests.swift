import XCTest

@testable import ArknightsPatcher

final class IPAInputValidatorTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("IPAInputValidatorTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func makeFile(name: String, bytes: Int) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data(repeating: 0x00, count: bytes).write(to: url)
        return url
    }

    func testAcceptsSmallIPA() throws {
        let url = try makeFile(name: "sample.ipa", bytes: 8)
        XCTAssertNoThrow(try IPAInputValidator.validate(url))
    }

    func testRejectsWrongExtension() throws {
        let url = try makeFile(name: "sample.zip", bytes: 8)
        XCTAssertThrowsError(try IPAInputValidator.validate(url)) { error in
            XCTAssertEqual(error as? IPAInputError, .notAnIPA(pathExtension: "zip"))
        }
    }

    func testRejectsEmptyFile() throws {
        let url = try makeFile(name: "empty.ipa", bytes: 0)
        XCTAssertThrowsError(try IPAInputValidator.validate(url)) { error in
            XCTAssertEqual(error as? IPAInputError, .emptyFile)
        }
    }

    func testRejectsMissingFile() {
        let url = directory.appendingPathComponent("absent.ipa")
        XCTAssertThrowsError(try IPAInputValidator.validate(url)) { error in
            XCTAssertEqual(error as? IPAInputError, .missingFile)
        }
    }

    func testRejectsDirectoryWithIPAName() throws {
        let url = directory.appendingPathComponent("folder.ipa", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        XCTAssertThrowsError(try IPAInputValidator.validate(url)) { error in
            XCTAssertEqual(error as? IPAInputError, .notRegularFile)
        }
    }

    func testErrorMessagesAreLocalized() {
        XCTAssertFalse(IPAInputError.notAnIPA(pathExtension: "").localizedDescription.isEmpty)
        XCTAssertTrue(IPAInputError.notAnIPA(pathExtension: "").localizedDescription.contains("无扩展名"))
    }
}
