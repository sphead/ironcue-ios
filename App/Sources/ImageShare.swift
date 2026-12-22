import SwiftUI
import UIKit
import RepWiseCore

/// Shares a picture through the iOS share sheet as a real photo (JPEG data with a file name), which Instagram,
/// Facebook, WhatsApp and Messages all accept. SwiftUI's ShareLink with an Image plus a message made Instagram show
/// "Content currently unavailable", so the caption goes only to apps that take text, never to Instagram or Facebook.
enum ImageShare {
    @MainActor static func present(_ image: UIImage, caption: String) {
        guard let top = topController() else { return }
        let photo = PhotoItem(image: image)
        let vc = UIActivityViewController(activityItems: [photo, CaptionItem(text: caption)], applicationActivities: nil)
        vc.popoverPresentationController?.sourceView = top.view
        vc.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 1, height: 1)
        top.present(vc, animated: true)
    }

    /// The moving share card. No caption: Instagram rejects a video with text attached.
    @MainActor static func present(video: URL) {
        guard let top = topController() else { return }
        let vc = UIActivityViewController(activityItems: [video], applicationActivities: nil)
        vc.popoverPresentationController?.sourceView = top.view
        vc.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 1, height: 1)
        top.present(vc, animated: true)
    }

    @MainActor private static func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

/// The picture, as a JPEG file in the temporary folder (some apps only take files, not in-memory images).
private final class PhotoItem: NSObject, UIActivityItemSource {
    let image: UIImage
    let url: URL?
    init(image: UIImage) {
        self.image = image
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("Ironcue.jpg")
        if let data = image.jpegData(compressionQuality: 0.92), (try? data.write(to: u, options: .atomic)) != nil { url = u } else { url = nil }
    }
    func activityViewControllerPlaceholderItem(_ c: UIActivityViewController) -> Any { image }
    func activityViewController(_ c: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        // Instagram, Photos and copying want the image itself; other apps get a named JPEG file.
        let id = type?.rawValue.lowercased() ?? ""
        if id.contains("instagram") || id.contains("facebook") || type == .saveToCameraRoll || type == .copyToPasteboard { return image }
        return url ?? image
    }
    func activityViewController(_ c: UIActivityViewController, dataTypeIdentifierForActivityType type: UIActivity.ActivityType?) -> String { "public.jpeg" }
}

/// The caption, left out for Instagram and Facebook (they reject a picture with text attached).
private final class CaptionItem: NSObject, UIActivityItemSource {
    let text: String
    init(text: String) { self.text = text }
    func activityViewControllerPlaceholderItem(_ c: UIActivityViewController) -> Any { text }
    func activityViewController(_ c: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        let id = type?.rawValue.lowercased() ?? ""
        if id.contains("instagram") || id.contains("facebook") || type == .saveToCameraRoll { return nil }
        return text
    }
}
