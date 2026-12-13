import AppIntents
import UIKit
import WidgetKit

/// Runs from a Home Screen widget button: puts the clip on the clipboard without opening the app.
struct CopyClipIntent: AppIntent {
    static var title: LocalizedStringResource = "Copy Clip"
    static var description = IntentDescription("Copies a saved Copycat clip to the clipboard.")
    static var isDiscoverable: Bool = false

    @Parameter(title: "Clip ID")
    var clipID: String

    init() {}

    init(clipID: UUID) {
        self.clipID = clipID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: clipID),
              let snapshot = try? FileLibraryStorage(directory: AppGroup.libraryDirectory).load(),
              let clip = snapshot.clips.first(where: { $0.id == id }) else {
            return .result()
        }
        let images = ImageStore(directory: AppGroup.imagesDirectory)
        await MainActor.run {
            Clipboard.copy(clip, images: images)
        }
        WidgetCopyLog.record(id)
        return .result()
    }
}
