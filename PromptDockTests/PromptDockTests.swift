import XCTest
@testable import PromptDock

final class PromptDockTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PromptDockTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
    }

    func testStarterLibraryIsValid() throws {
        let library = PromptLibrary.starterLibrary(now: Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(library.schemaVersion, PromptLibrary.currentSchemaVersion)
        XCTAssertEqual(library.categories.count, 3)
        XCTAssertEqual(library.prompts.count, 3)
        XCTAssertNoThrow(try library.validate())
    }

    func testJSONRoundTripPreservesLibrary() throws {
        let persistence = LibraryPersistence(baseDirectory: temporaryDirectory)
        let source = PromptLibrary.starterLibrary(now: Date(timeIntervalSince1970: 1_700_000_000))

        try persistence.save(source, creatingBackup: false)
        let loaded = try persistence.loadOrCreate()

        XCTAssertNil(loaded.recoveryMessage)
        XCTAssertEqual(loaded.library, source)
    }

    func testInvalidCategoryReferenceIsRejected() throws {
        var library = PromptLibrary.starterLibrary()
        library.prompts[0].categoryID = UUID()

        XCTAssertThrowsError(try library.validate()) { error in
            guard case PromptLibraryValidationError.invalidCategoryReference = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testDeletingCategoryMovesPromptsToUncategorized() throws {
        let persistence = LibraryPersistence(baseDirectory: temporaryDirectory)
        let store = PromptStore(persistence: persistence)
        let category = try XCTUnwrap(store.library.categories.first)
        XCTAssertTrue(store.library.prompts.contains { $0.categoryID == category.id })

        store.deleteCategory(id: category.id)

        XCTAssertFalse(store.library.categories.contains { $0.id == category.id })
        XCTAssertFalse(store.library.prompts.contains { $0.categoryID == category.id })
        XCTAssertTrue(store.library.prompts.contains { $0.categoryID == nil })
    }

    func testCorruptLibraryIsPreservedAndStarterLibraryRestored() throws {
        let persistence = LibraryPersistence(baseDirectory: temporaryDirectory)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        try Data("not-json".utf8).write(to: persistence.libraryURL)

        let result = try persistence.loadOrCreate()

        XCTAssertNotNil(result.recoveryMessage)
        XCTAssertEqual(result.library.prompts.count, 3)
        let preserved = try FileManager.default.contentsOfDirectory(
            at: temporaryDirectory,
            includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent.hasPrefix("prompt-library.corrupt-") }
        XCTAssertEqual(preserved.count, 1)
    }

    func testAutomaticBackupsAreLimitedToFive() throws {
        let persistence = LibraryPersistence(baseDirectory: temporaryDirectory)
        var library = PromptLibrary.starterLibrary()
        try persistence.save(library, creatingBackup: false)

        for index in 0..<9 {
            library.prompts[0].title = "测试 \(index)"
            library.prompts[0].updatedAt = Date(timeIntervalSince1970: TimeInterval(index))
            try persistence.save(library)
        }

        let backups = try FileManager.default.contentsOfDirectory(
            at: persistence.backupsDirectory,
            includingPropertiesForKeys: nil
        )
        XCTAssertEqual(backups.count, LibraryPersistence.maximumBackupCount)
    }

    func testDuplicatePromptIDsAreRejected() throws {
        var library = PromptLibrary.starterLibrary()
        var duplicate = try XCTUnwrap(library.prompts.first)
        duplicate.title = "不同标题"
        library.prompts.append(duplicate)

        XCTAssertThrowsError(try library.validate()) { error in
            XCTAssertEqual(error as? PromptLibraryValidationError, .duplicatePromptID)
        }
    }
}
