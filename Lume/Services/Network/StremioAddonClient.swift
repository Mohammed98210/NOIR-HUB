//
//  StremioAddonClient.swift
//  Lume
//
//  Read-only Stremio add-on protocol client. This is the network foundation
//  used by the upcoming add-on library integration; it does not alter the
//  existing IPTV playlist pipeline.
//

import Foundation

nonisolated struct StremioAddonManifest: Decodable, Sendable {
    let id: String
    let version: String
    let name: String
    let description: String?
    let resources: [StremioAddonResource]
    let types: [String]
    let idPrefixes: [String]?
    let catalogs: [StremioAddonCatalog]?
    let logo: String?
    let background: String?

    enum CodingKeys: String, CodingKey {
        case id, version, name, description, resources, types, catalogs
        case idPrefixes = "idPrefixes"
        case logo, background
    }

    func supports(resource: String, type: String) -> Bool {
        let hasResource = resources.contains { item in
            item.name == resource && (item.types.isEmpty || item.types.contains(type))
        }
        return hasResource && (types.isEmpty || types.contains(type))
    }
}

nonisolated struct StremioAddonResource: Decodable, Sendable {
    let name: String
    let types: [String]

    init(from decoder: Decoder) throws {
        if let value = try? decoder.singleValueContainer().decode(String.self) {
            name = value
            types = []
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        types = try container.decodeIfPresent([String].self, forKey: .types) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case name, types
    }
}

nonisolated struct StremioAddonCatalog: Decodable, Sendable, Identifiable {
    let type: String
    let id: String
    let name: String
    let extra: [StremioAddonExtra]?

    var identity: String { "\(type):\(id)" }
}

nonisolated struct StremioAddonExtra: Decodable, Sendable {
    let name: String
    let isRequired: Bool?
    let options: [String]?

    enum CodingKeys: String, CodingKey {
        case name, options
        case isRequired = "isRequired"
    }
}

nonisolated struct StremioCatalogResponse: Decodable, Sendable {
    let metas: [StremioMeta]
}

nonisolated struct StremioMetaResponse: Decodable, Sendable {
    let meta: StremioMeta?
}

nonisolated struct StremioMeta: Decodable, Sendable, Identifiable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let background: String?
    let description: String?
    let releaseInfo: String?
    let imdbRating: String?
    let genres: [String]?
    let videos: [StremioVideo]?

    enum CodingKeys: String, CodingKey {
        case id, type, name, poster, background, description, genres, videos
        case releaseInfo = "releaseInfo"
        case imdbRating = "imdbRating"
    }
}

nonisolated struct StremioVideo: Decodable, Sendable, Identifiable {
    let id: String
    let title: String?
    let released: String?
    let season: Int?
    let episode: Int?
    let thumbnail: String?
    let overview: String?
}

nonisolated struct StremioStreamResponse: Decodable, Sendable {
    let streams: [StremioStream]
}

nonisolated struct StremioStream: Decodable, Sendable, Identifiable {
    let name: String?
    let title: String?
    let description: String?
    let url: URL?
    let externalUrl: URL?
    let infoHash: String?
    let fileIdx: Int?
    let behaviorHints: StremioStreamBehaviorHints?

    var id: String {
        if let url { return url.absoluteString }
        if let externalUrl { return externalUrl.absoluteString }
        if let infoHash { return infoHash + ":" + String(fileIdx ?? -1) }
        let label = [title, name, description].compactMap { $0 }.joined(separator: "|")
        return label.isEmpty ? "stream:" + String(fileIdx ?? 0) : label
    }

    var displayName: String {
        [title, name].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? "Stream"
    }

    private var technicalText: String {
        [name, title, description, behaviorHints?.filename, url?.absoluteString].compactMap { $0 }.joined(separator: " ").uppercased()
    }

    var resolutionLabel: String? {
        let text = technicalText
        if text.range(of: #"\b(4320|2160|1440|1080|720|576|480|360)P\b"#, options: .regularExpression) != nil {
            let match = text.range(of: #"\b(4320|2160|1440|1080|720|576|480|360)P\b"#, options: .regularExpression)!
            return String(text[match])
        }
        if text.contains("4K") || text.contains("UHD") { return "4K" }
        if text.contains("8K") { return "8K" }
        return nil
    }

    var technicalTags: [String] {
        let known = ["DOLBY VISION", "DV", "HDR10+", "HDR10", "HLG", "REMUX", "BLURAY", "BLU-RAY", "WEB-DL", "WEBDL", "WEBRIP", "HEVC", "H.265", "X265", "H.264", "X264", "AV1", "VP9", "TRUEHD", "DTS-HD", "DTS", "EAC3", "AC3", "AAC", "ATMOS"]
        return known.filter { technicalText.contains($0) }.reduce(into: [String]()) { result, tag in
            if !result.contains(tag) { result.append(tag) }
        }
    }

    var sourceLabel: String? {
        let candidate = [name, description].compactMap { $0 }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return candidate
    }

    enum CodingKeys: String, CodingKey {
        case name, title, description, url, infoHash, fileIdx, behaviorHints
        case externalUrl = "externalUrl"
    }
}

nonisolated struct StremioStreamBehaviorHints: Decodable, Sendable {
    let notWebReady: Bool?
    let bingeGroup: String?
    let filename: String?
    let proxyHeaders: StremioProxyHeaders?
}

nonisolated struct StremioProxyHeaders: Decodable, Sendable {
    let request: [String: String]?
}

nonisolated struct StremioSubtitleResponse: Decodable, Sendable {
    let subtitles: [StremioSubtitle]
}

nonisolated struct StremioSubtitle: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let url: URL
    let lang: String
    let subtype: String?
}

nonisolated enum StremioAddonError: LocalizedError {
    case invalidManifestURL
    case invalidResponse
    case serverError(Int)
    case unsupportedResource(String)
    case missingMetadata

    var errorDescription: String? {
        switch self {
        case .invalidManifestURL:
            "The Stremio add-on manifest URL is invalid."
        case .invalidResponse:
            "The Stremio add-on returned an invalid response."
        case let .serverError(code):
            "The Stremio add-on returned HTTP \(code)."
        case let .unsupportedResource(resource):
            "This Stremio add-on does not support \(resource)."
        case .missingMetadata:
            "The Stremio add-on did not return metadata for this title."
        }
    }
}

/// Stremio's standard manifest / catalog / metadata / stream endpoints.
nonisolated struct StremioAddonClient: Sendable {
    private let manifestURL: URL
    private let session: URLSession

    init(manifestURL: URL, session: URLSession = .shared) throws {
        guard let scheme = manifestURL.scheme?.lowercased(),
              ["https", "http"].contains(scheme),
              manifestURL.host != nil else {
            throw StremioAddonError.invalidManifestURL
        }
        self.manifestURL = manifestURL
        self.session = session
    }

    func fetchManifest() async throws -> StremioAddonManifest {
        try await get(manifestURL, as: StremioAddonManifest.self)
    }

    func fetchCatalog(
        type: String,
        id: String,
        skip: Int = 0,
        search: String? = nil
    ) async throws -> [StremioMeta] {
        let manifest = try await fetchManifest()
        guard manifest.supports(resource: "catalog", type: type) else {
            throw StremioAddonError.unsupportedResource("catalog")
        }
        guard var components = endpointComponents(["catalog", type, id + ".json"]) else {
            throw StremioAddonError.invalidManifestURL
        }
        var query = [URLQueryItem(name: "skip", value: String(max(0, skip)))]
        if let search, !search.isEmpty {
            query.append(URLQueryItem(name: "search", value: search))
        }
        components.queryItems = (components.queryItems ?? []) + query
        guard let url = components.url else { throw StremioAddonError.invalidManifestURL }
        return try await get(url, as: StremioCatalogResponse.self).metas
    }

    func fetchMetadata(type: String, id: String) async throws -> StremioMeta {
        let manifest = try await fetchManifest()
        guard manifest.supports(resource: "meta", type: type) else {
            throw StremioAddonError.unsupportedResource("meta")
        }
        guard let components = endpointComponents(["meta", type, id + ".json"]) else { throw StremioAddonError.invalidManifestURL }
        guard let url = components.url else { throw StremioAddonError.invalidManifestURL }
        guard let meta = try await get(url, as: StremioMetaResponse.self).meta else {
            throw StremioAddonError.missingMetadata
        }
        return meta
    }

    func fetchStreams(type: String, id: String) async throws -> [StremioStream] {
        let manifest = try await fetchManifest()
        guard manifest.supports(resource: "stream", type: type) else {
            throw StremioAddonError.unsupportedResource("stream")
        }
        guard let components = endpointComponents(["stream", type, id + ".json"]) else { throw StremioAddonError.invalidManifestURL }
        guard let url = components.url else { throw StremioAddonError.invalidManifestURL }
        return try await get(url, as: StremioStreamResponse.self).streams
    }

    func fetchSubtitles(type: String, id: String) async throws -> [StremioSubtitle] {
        let manifest = try await fetchManifest()
        guard manifest.supports(resource: "subtitles", type: type) else {
            throw StremioAddonError.unsupportedResource("subtitles")
        }
        guard let components = endpointComponents(["subtitles", type, id + ".json"]) else { throw StremioAddonError.invalidManifestURL }
        guard let url = components.url else { throw StremioAddonError.invalidManifestURL }
        return try await get(url, as: StremioSubtitleResponse.self).subtitles
    }

    private func endpointComponents(_ segments: [String]) -> URLComponents? {
        guard var components = URLComponents(url: manifestURL, resolvingAgainstBaseURL: false) else { return nil }
        var path = components.path
        if path.hasSuffix("/manifest.json") {
            path.removeLast("/manifest.json".count)
        } else if path.hasSuffix("/") {
            path.removeLast()
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let escaped = segments.map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0 }
        components.path = path + "/" + escaped.joined(separator: "/")
        return components
    }

    private func get<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("NOIR-HUB/1.0 StremioAddonClient", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw StremioAddonError.invalidResponse
        }
        guard (200 ... 299).contains(http.statusCode) else {
            throw StremioAddonError.serverError(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw StremioAddonError.invalidResponse
        }
    }
}
