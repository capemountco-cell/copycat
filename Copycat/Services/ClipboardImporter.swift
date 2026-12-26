import UIKit
import UniformTypeIdentifiers

struct ImportedClip {
    var kind: ClipKind
    var content: String
    var imageData: Data?
}

/// Reads what the person pasted (from PasteButton providers or the system pasteboard).
enum ClipboardImporter {
    static let maxImageSide: CGFloat = 2048

    static func load(from providers: [NSItemProvider]) async -> ImportedClip? {
        for provider in providers {
            if provider.canLoadObject(ofClass: UIImage.self), let image = await loadImage(provider),
               let data = compress(image) {
                return ImportedClip(kind: .image, content: "", imageData: data)
            }
            if provider.canLoadObject(ofClass: URL.self), let url = await loadURL(provider), !url.isFileURL {
                return ImportedClip(kind: .link, content: url.absoluteString, imageData: nil)
            }
            if provider.canLoadObject(ofClass: String.self), let text = await loadString(provider) {
                return imported(text: text)
            }
        }
        return nil
    }

    /// Reading the general pasteboard shows iOS's "Allow Paste" prompt.
    static func loadGeneralPasteboard() -> ImportedClip? {
        let board = UIPasteboard.general
        if board.hasImages, let image = board.image, let data = compress(image) {
            return ImportedClip(kind: .image, content: "", imageData: data)
        }
        if board.hasURLs, let url = board.url, !url.isFileURL {
            return ImportedClip(kind: .link, content: url.absoluteString, imageData: nil)
        }
        if board.hasStrings, let text = board.string {
            return imported(text: text)
        }
        return nil
    }

    static func imported(text: String) -> ImportedClip? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = ClipText.normalizedURL(trimmed) {
            return ImportedClip(kind: .link, content: url.absoluteString, imageData: nil)
        }
        return ImportedClip(kind: .text, content: text, imageData: nil)
    }

    /// What New clip → Quick saves: the typed line without stray spaces, as a link if it is one.
    static func quickClip(text: String) -> ImportedClip? {
        imported(text: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// What kind of thing is on the clipboard, without triggering the paste prompt.
    static func pendingKind() -> ClipKind? {
        let board = UIPasteboard.general
        if board.hasImages { return .image }
        if board.hasURLs { return .link }
        if board.hasStrings { return .text }
        return nil
    }

    static func compress(_ image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        var output = image
        if longest > maxImageSide {
            let scale = maxImageSide / longest
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            output = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
        }
        return output.jpegData(compressionQuality: 0.85)
    }

    private static func loadImage(_ provider: NSItemProvider) async -> UIImage? {
        await withCheckedContinuation { cont in
            _ = provider.loadObject(ofClass: UIImage.self) { object, _ in cont.resume(returning: object as? UIImage) }
        }
    }

    private static func loadURL(_ provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { cont in
            _ = provider.loadObject(ofClass: URL.self) { object, _ in cont.resume(returning: object) }
        }
    }

    private static func loadString(_ provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { cont in
            _ = provider.loadObject(ofClass: String.self) { object, _ in cont.resume(returning: object) }
        }
    }
}
