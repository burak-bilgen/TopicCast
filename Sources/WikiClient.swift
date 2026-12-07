import Foundation
import UIKit

/// One article as plain text, already split into sections.
struct WikiArticle {
    let title: String
    let url: URL
    let extract: String
}

enum WikiError: Error {
    case notFound
    case disambiguation
    case badResponse
}

/// Minimal client for the public MediaWiki API (no key, no account). Used to ground the narration in real
/// text instead of letting the small on-device model invent "facts".
///
/// Wikipedia text is CC BY-SA: the UI shows "Based on Wikipedia" and the article titles.
struct WikiClient {
    private let session: URLSession
    private let endpoint = URL(string: "https://en.wikipedia.org/w/api.php")!

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 25
        // Wikimedia asks automated clients to identify themselves; a generic app name is enough.
        config.httpAdditionalHeaders = ["User-Agent": "SleepNarrator/1.0 (on-device sleep narration prototype)"]
        session = URLSession(configuration: config)
    }

    /// Titles of pages matching a search phrase, best first.
    func search(_ query: String, limit: Int = 3) async throws -> [String] {
        let json = try await get([
            "action": "query", "list": "search", "srsearch": query,
            "srlimit": String(limit), "srnamespace": "0"
        ])
        guard let results = (json["query"] as? [String: Any])?["search"] as? [[String: Any]] else { return [] }
        return results.compactMap { $0["title"] as? String }
    }

    /// Articles related to `title` (MediaWiki's "more like this").
    func related(to title: String, limit: Int = 6) async throws -> [String] {
        try await search("morelike:\(title)", limit: limit)
    }

    /// Full plain-text article. Follows redirects. Throws `.notFound` / `.disambiguation` for unusable pages.
    func article(_ title: String) async throws -> WikiArticle {
        if let cached = Self.readCache(title) { return cached }

        let json = try await get([
            "action": "query", "prop": "extracts|pageprops", "explaintext": "1",
            "exsectionformat": "wiki", "redirects": "1", "ppprop": "disambiguation", "titles": title
        ])
        guard let pages = (json["query"] as? [String: Any])?["pages"] as? [[String: Any]],
              let page = pages.first else { throw WikiError.badResponse }
        if page["missing"] != nil { throw WikiError.notFound }
        if (page["pageprops"] as? [String: Any])?["disambiguation"] != nil { throw WikiError.disambiguation }
        guard let resolved = page["title"] as? String,
              let extract = page["extract"] as? String, !extract.isEmpty else { throw WikiError.notFound }

        let slug = resolved.replacingOccurrences(of: " ", with: "_")
        let url = URL(string: "https://en.wikipedia.org/wiki/\(slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug)")!
        let article = WikiArticle(title: resolved, url: url, extract: extract)
        Self.writeCache(article, requestedTitle: title)
        return article
    }

    // MARK: Networking

    fileprivate func get(_ items: [String: String]) async throws -> [String: Any] {
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = (items.merging(["format": "json", "formatversion": "2"]) { a, _ in a })
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        let (data, response) = try await session.data(from: components.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw WikiError.badResponse
        }
        return json
    }

    // MARK: Cache (so a replay or a flaky connection does not need the network again)

    private static var cacheDirectory: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("wiki-articles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func cacheURL(_ title: String) -> URL {
        cacheDirectory.appendingPathComponent("\(stableHash(title)).json")
    }

    private static func readCache(_ title: String) -> WikiArticle? {
        guard let data = try? Data(contentsOf: cacheURL(title)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let resolved = json["title"], let extract = json["extract"],
              let urlString = json["url"], let url = URL(string: urlString) else { return nil }
        return WikiArticle(title: resolved, url: url, extract: extract)
    }

    private static func writeCache(_ article: WikiArticle, requestedTitle: String) {
        let json = ["title": article.title, "extract": article.extract, "url": article.url.absoluteString]
        guard let data = try? JSONSerialization.data(withJSONObject: json) else { return }
        try? data.write(to: cacheURL(requestedTitle), options: .atomic)
    }
}

// MARK: - Lead photo (free licenses only)

struct WikiPhoto {
    let image: UIImage
    /// "Photo: Author · CC BY-SA 4.0 · Wikimedia Commons"
    let credit: String
}

extension WikiClient {
    /// The article's lead picture, only when it is a photo (jpg) under a free license that we can credit.
    func leadPhoto(for title: String) async -> WikiPhoto? {
        if let cached = Self.readPhotoCache(title) { return cached }
        do {
            let json = try await get(["action": "query", "prop": "pageimages", "piprop": "thumbnail|name",
                                      "pithumbsize": "1400", "redirects": "1", "titles": title])
            guard let page = ((json["query"] as? [String: Any])?["pages"] as? [[String: Any]])?.first,
                  let thumb = page["thumbnail"] as? [String: Any],
                  let source = thumb["source"] as? String, let url = URL(string: source),
                  let width = thumb["width"] as? Int, width >= 900,
                  let file = page["pageimage"] as? String,
                  Self.looksLikePhoto(file) else { return nil }

            let meta = try await get(["action": "query", "prop": "imageinfo", "iiprop": "extmetadata",
                                      "titles": "File:\(file)"])
            guard let info = (((meta["query"] as? [String: Any])?["pages"] as? [[String: Any]])?.first?["imageinfo"] as? [[String: Any]])?.first,
                  let ext = info["extmetadata"] as? [String: Any] else { return nil }
            func value(_ key: String) -> String? { (ext[key] as? [String: Any])?["value"] as? String }
            guard let license = value("LicenseShortName") else { return nil }
            let lower = license.lowercased()
            let free = lower.contains("public domain") || lower.hasPrefix("cc0") || lower.hasPrefix("pd")
                || (lower.hasPrefix("cc by") && !lower.contains("nc") && !lower.contains("nd"))
            guard free else { return nil }

            let artist = Self.plain(value("Artist") ?? "")
            let credit = artist.isEmpty ? "Photo: \(license) · Wikimedia Commons"
                                        : "Photo: \(artist.prefix(48)) · \(license) · Wikimedia Commons"

            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let image = UIImage(data: data) else { return nil }
            Self.writePhotoCache(title, data: data, credit: credit)
            return WikiPhoto(image: image, credit: credit)
        } catch {
            return nil
        }
    }

    /// jpg/png files that are not maps, flags, logos or diagrams.
    private static func looksLikePhoto(_ file: String) -> Bool {
        let lower = file.lowercased()
        guard ["jpg", "jpeg", "png"].contains((lower as NSString).pathExtension) else { return false }
        let blocked = ["map", "flag", "coat_of", "logo", "diagram", "locator", "emblem", "seal", "symbol", "icon", "chart", "plan_of"]
        return !blocked.contains { lower.contains($0) }
    }

    private static func plain(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func photoURL(_ title: String, _ ext: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("wiki-photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("\(stableHash(title)).\(ext)")
    }

    private static func readPhotoCache(_ title: String) -> WikiPhoto? {
        guard let data = try? Data(contentsOf: photoURL(title, "jpg")), let image = UIImage(data: data),
              let credit = try? String(contentsOf: photoURL(title, "txt"), encoding: .utf8) else { return nil }
        return WikiPhoto(image: image, credit: credit)
    }

    private static func writePhotoCache(_ title: String, data: Data, credit: String) {
        try? data.write(to: photoURL(title, "jpg"), options: .atomic)
        try? credit.write(to: photoURL(title, "txt"), atomically: true, encoding: .utf8)
    }
}
