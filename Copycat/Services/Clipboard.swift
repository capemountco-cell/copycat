import UIKit
import UniformTypeIdentifiers

/// What was found on the system clipboard.
enum ClipboardContent: Equatable {
    case text(String)
    case link(URL)
    case image(Data)
}

enum Clipboard {
    /// Reads the current clipboard: image first, then URL, then text.
    static func read() -> ClipboardContent? {
        let pb = UIPasteboard.general
        if pb.hasImages, let image = pb.image, let data = image.jpegData(compressionQuality: 0.9) {
            return .image(data)
        }
        if pb.hasURLs, let url = pb.url {
            return .link(url)
        }
        if pb.hasStrings, let string = pb.string, !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let url = ContentClassifier.url(from: string) { return .link(url) }
            return .text(string)
        }
        return nil
    }

    /// Puts a clip on the clipboard.
    static func copy(_ clip: Clip, images: ImageStore) {
        let pb = UIPasteboard.general
        switch clip.kind {
        case .image:
            if let file = clip.imageFilename, let data = images.data(for: file), let image = UIImage(data: data) {
                pb.image = image
            }
        case .link:
            if let url = ContentClassifier.url(from: clip.content) {
                pb.setItems([[UTType.url.identifier: url, UTType.plainText.identifier: clip.content]])
            } else {
                pb.string = clip.content
            }
        case .text:
            pb.string = clip.content
        }
    }
}

extension ClipboardContent {
    /// Turns clipboard content into a draft clip ready for the editor.
    func makeDraft(images: ImageStore) -> Clip? {
        switch self {
        case .text(let string):
            return Clip(title: "", content: string, kind: .text)
        case .link(let url):
            return Clip(title: "", content: url.absoluteString, kind: .link)
        case .image(let data):
            guard let file = try? images.save(data) else { return nil }
            return Clip(title: "", content: "", kind: .image, imageFilename: file)
        }
    }
}
