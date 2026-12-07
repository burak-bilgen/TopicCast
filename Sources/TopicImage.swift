import Foundation
import UIKit
import ImagePlayground

/// Generates a calm illustration for a topic with Apple's on-device Image Playground, and caches it.
/// Returns nil when image generation is not available (unsupported device, simulator, app in background);
/// the UI then falls back to a drifting color aurora.
enum TopicImage {
    static func generate(scene: String, key: String) async -> UIImage? {
        let url = cacheURL(for: key)
        if let data = try? Data(contentsOf: url), let cached = UIImage(data: data) {
            return cached
        }
        do {
            let creator = try await ImageCreator()
            let style: ImagePlaygroundStyle = creator.availableStyles.contains(.illustration)
                ? .illustration
                : (creator.availableStyles.first ?? .illustration)
            for try await created in creator.images(for: [.text(scene)], style: style, limit: 1) {
                let image = UIImage(cgImage: created.cgImage)
                if let data = image.jpegData(compressionQuality: 0.85) {
                    try? data.write(to: url, options: .atomic)
                }
                return image
            }
        } catch {
            print("TopicImage unavailable: \(error)")
        }
        return nil
    }

    private static func cacheURL(for key: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("topic-images", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("\(stableHash(key)).jpg")
    }
}
