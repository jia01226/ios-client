import Foundation
import Combine

/// One selected photo in an unsent post. `uploadedURL` is empty until the upload is confirmed.
struct MomentDraftPhoto: Identifiable, Equatable {
    let id: String
    let data: Data
    var uploadedURL = ""
}

/// Unsent words belong to the selected line and survive leaving the play tab.
/// Photos have separate files, referenced only by an atomically saved manifest.
@MainActor
final class MomentsDraftStore: ObservableObject {
    /// 12-24 她：朋友圈要像微信那样最多九张
    static let maximumPhotos = 9

    @Published var text: String { didSet { if text != oldValue && !updatingPost { saveMetadata() } } }
    @Published private(set) var photos: [MomentDraftPhoto]
    @Published var textDrafts: [String: String] { didSet { if textDrafts != oldValue { saveMetadata() } } }
    @Published private(set) var persistenceError: String?

    var remainingPhotoSlots: Int { max(0, Self.maximumPhotos - photos.count) }
    var allPhotosUploaded: Bool { photos.allSatisfy { !$0.uploadedURL.isEmpty } }

    private struct StoredPhoto: Codable {
        var file: String
        var uploaded = ""
    }
    private struct Metadata: Codable {
        var text = ""
        var textDrafts: [String: String] = [:]
        var photos: [StoredPhoto]?
        // Single-photo drafts written before 12-24.
        var uploadedImage: String?
        var photoFileName: String?
    }
    private let directory: URL
    private var metadataURL: URL { directory.appendingPathComponent("draft.json") }
    private var updatingPost = false
    private var metadataFailed = false
    private var imageFailed = false

    init(scope: String, rootDirectory: URL? = nil) {
        let root = rootDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MomentsDrafts", isDirectory: true)
        let key = scope.utf8.map { String(format: "%02x", $0) }.joined()
        let draftDirectory = root.appendingPathComponent(key.isEmpty ? "default" : key, isDirectory: true)
        directory = draftDirectory
        let metadataURL = draftDirectory.appendingPathComponent("draft.json")
        let metadata = (try? Data(contentsOf: metadataURL))
            .flatMap { try? JSONDecoder().decode(Metadata.self, from: $0) } ?? Metadata()
        let stored = metadata.photos
            ?? metadata.photoFileName.map { [StoredPhoto(file: $0, uploaded: metadata.uploadedImage ?? "")] } ?? []
        // Unreferenced images must never resurrect a cleared or already published draft.
        text = metadata.text
        photos = stored.prefix(Self.maximumPhotos).compactMap { item in
            guard item.file == URL(fileURLWithPath: item.file).lastPathComponent,
                  let data = try? Data(contentsOf: draftDirectory.appendingPathComponent(item.file)) else { return nil }
            return MomentDraftPhoto(id: item.file, data: data, uploadedURL: item.uploaded)
        }
        textDrafts = metadata.textDrafts
        if metadata.photos == nil && metadata.photoFileName != nil { saveMetadata() }
    }

    /// Appends up to the remaining slots. Each image file exists before the manifest refers to it.
    func addPhotos(_ items: [Data]) {
        var added: [MomentDraftPhoto] = []
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for data in items.prefix(remainingPhotoSlots) {
                let name = UUID().uuidString + ".jpg"
                try data.write(to: directory.appendingPathComponent(name), options: .atomic)
                added.append(MomentDraftPhoto(id: name, data: data))
            }
            imageFailed = false
        } catch { imageFailed = true }
        photos += added
        saveMetadata()
    }

    func removePhoto(_ id: String) {
        guard photos.contains(where: { $0.id == id }) else { return }
        photos.removeAll { $0.id == id }
        imageFailed = false
        if saveMetadata() { removeFile(id) }
    }

    func markUploaded(_ id: String, url: String) {
        guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
        photos[index].uploadedURL = url
        saveMetadata()
    }

    /// A confirmed publication clears its draft, preserving unfinished comments.
    func clearPost() {
        let oldPhotos = photos.map(\.id)
        updatingPost = true
        text = ""; photos = []
        updatingPost = false
        imageFailed = false
        if saveMetadata() { oldPhotos.forEach(removeFile) }
    }

    @discardableResult private func saveMetadata() -> Bool {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if text.isEmpty && textDrafts.isEmpty && photos.isEmpty {
                if FileManager.default.fileExists(atPath: metadataURL.path) {
                    try FileManager.default.removeItem(at: metadataURL)
                }
            } else {
                let metadata = Metadata(text: text, textDrafts: textDrafts,
                                        photos: photos.map { StoredPhoto(file: $0.id, uploaded: $0.uploadedURL) })
                try JSONEncoder().encode(metadata).write(to: metadataURL, options: .atomic)
            }
            metadataFailed = false
        } catch { metadataFailed = true }
        updateError()
        return !metadataFailed
    }

    private func removeFile(_ name: String) {
        guard !photos.contains(where: { $0.id == name }) else { return }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
    }

    private func updateError() {
        persistenceError = metadataFailed || imageFailed
            ? "草稿暂时没有存到本机，请先留在这一页。" : nil
    }
}
