import XCTest
@testable import KeApp

@MainActor
final class MomentsDraftStoreTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MomentsDraftTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    func testDraftRestoresTextPhotosUploadedURLsAndEditingTextAfterRecreation() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = MomentsDraftStore(scope: "test1", rootDirectory: root)
        first.text = "还没发布的话"
        first.addPhotos([Data([1, 2, 3, 4]), Data([5, 6])])
        first.markUploaded(first.photos[0].id, url: "/uploads/draft.jpg")
        first.textDrafts = ["comment-701": "还没发送的评论", "edit-702": "编辑到一半"]

        let restored = MomentsDraftStore(scope: "test1", rootDirectory: root)
        XCTAssertEqual(restored.text, first.text)
        XCTAssertEqual(restored.photos.map(\.data), [Data([1, 2, 3, 4]), Data([5, 6])])
        XCTAssertEqual(restored.photos.map(\.uploadedURL), ["/uploads/draft.jpg", ""])
        XCTAssertFalse(restored.allPhotosUploaded)
        XCTAssertEqual(restored.textDrafts, first.textDrafts)
        XCTAssertNil(restored.persistenceError)

        restored.removePhoto(restored.photos[0].id)
        let removed = MomentsDraftStore(scope: "test1", rootDirectory: root)
        XCTAssertEqual(removed.photos.map(\.data), [Data([5, 6])])
        XCTAssertEqual(removed.photos.map(\.uploadedURL), [""])
    }

    func testDraftKeepsAtMostNinePhotos() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MomentsDraftStore(scope: "test1", rootDirectory: root)
        store.addPhotos((0..<7).map { Data([UInt8($0)]) })
        XCTAssertEqual(store.remainingPhotoSlots, 2)
        store.addPhotos((7..<12).map { Data([UInt8($0)]) })
        XCTAssertEqual(store.photos.count, MomentsDraftStore.maximumPhotos)
        XCTAssertEqual(store.photos.last?.data, Data([8]))
        XCTAssertEqual(MomentsDraftStore(scope: "test1", rootDirectory: root).photos.count, 9)
    }

    func testSinglePhotoDraftFromOlderVersionIsMigrated() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent("test1".utf8.map { String(format: "%02x", $0) }.joined())
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data([7, 7]).write(to: directory.appendingPathComponent("old.jpg"))
        try #"{"text":"旧草稿","uploadedImage":"/uploads/old.jpg","textDrafts":{},"photoFileName":"old.jpg"}"#
            .data(using: .utf8)!.write(to: directory.appendingPathComponent("draft.json"))
        let store = MomentsDraftStore(scope: "test1", rootDirectory: root)
        XCTAssertEqual(store.text, "旧草稿")
        XCTAssertEqual(store.photos.map(\.data), [Data([7, 7])])
        XCTAssertEqual(store.photos.map(\.uploadedURL), ["/uploads/old.jpg"])
    }

    func testConfirmedPublicationClearsPostAndPhotoButKeepsOtherUnsentComments() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MomentsDraftStore(scope: "test1", rootDirectory: root)
        store.text = "已发布"
        store.addPhotos([Data([1, 2, 3]), Data([4])])
        store.markUploaded(store.photos[0].id, url: "/uploads/published.jpg")
        store.textDrafts["comment-701"] = "继续留着"
        store.clearPost()

        let restored = MomentsDraftStore(scope: "test1", rootDirectory: root)
        XCTAssertTrue(restored.text.isEmpty)
        XCTAssertTrue(restored.photos.isEmpty)
        XCTAssertEqual(restored.textDrafts["comment-701"], "继续留着")
        restored.textDrafts["comment-701"] = nil
        XCTAssertTrue(MomentsDraftStore(scope: "test1", rootDirectory: root).textDrafts.isEmpty)
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])!
        let remainingFiles = files.compactMap { $0 as? URL }.filter {
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
        XCTAssertTrue(remainingFiles.isEmpty)
        // A crash during cleanup can leave a photo file; no manifest means no draft.
        let scopeDirectories = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        let scopeDirectory = try XCTUnwrap(scopeDirectories.first)
        try Data([9, 9]).write(to: scopeDirectory.appendingPathComponent("orphan.jpg"))
        XCTAssertTrue(MomentsDraftStore(scope: "test1", rootDirectory: root).photos.isEmpty)
    }

    func testScopesKeepIndependentDraftsIncludingSimilarPathLikeNames() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = MomentsDraftStore(scope: "test/1", rootDirectory: root)
        let second = MomentsDraftStore(scope: "test_1", rootDirectory: root)
        first.text = "第一条线路"
        first.addPhotos([Data([1])])
        second.text = "另一条线路"
        second.textDrafts["comment-1"] = "不同的评论"
        first.clearPost()

        let restoredFirst = MomentsDraftStore(scope: "test/1", rootDirectory: root)
        let restoredSecond = MomentsDraftStore(scope: "test_1", rootDirectory: root)
        XCTAssertTrue(restoredFirst.text.isEmpty)
        XCTAssertTrue(restoredFirst.photos.isEmpty)
        XCTAssertTrue(restoredFirst.textDrafts.isEmpty)
        XCTAssertEqual(restoredSecond.text, "另一条线路")
        XCTAssertEqual(restoredSecond.textDrafts["comment-1"], "不同的评论")
    }
}
