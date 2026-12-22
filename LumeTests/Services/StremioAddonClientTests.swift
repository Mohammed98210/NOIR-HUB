import Foundation
@testable import Lume
import Testing

struct StremioAddonClientTests {
    @Test func `manifest decodes string and object resources`() throws {
        let data = Data("""
        {
          "id": "org.example.addon",
          "version": "1.0.0",
          "name": "Example Add-on",
          "description": "A sample catalog provider",
          "logo": "https://images.example/logo.png",
          "background": "https://images.example/background.jpg",
          "resources": ["catalog", {"name": "meta", "types": ["movie", "series"]}, {"name": "stream", "types": ["movie"]}],
          "types": ["movie", "series"],
          "catalogs": [{"type": "movie", "id": "popular", "name": "Popular"}]
        }
        """.utf8)

        let manifest = try JSONDecoder().decode(StremioAddonManifest.self, from: data)
        #expect(manifest.name == "Example Add-on")
        #expect(manifest.description == "A sample catalog provider")
        #expect(manifest.logo?.contains("logo.png") == true)
        #expect(manifest.background?.contains("background.jpg") == true)
        #expect(manifest.supports(resource: "catalog", type: "movie"))
        #expect(manifest.supports(resource: "meta", type: "series"))
        #expect(manifest.supports(resource: "stream", type: "movie"))
        #expect(!manifest.supports(resource: "stream", type: "series"))
    }

    @Test func `catalog metadata decodes poster and episode data`() throws {
        let data = Data("""
        {
          "metas": [{
            "id": "tt1234567",
            "type": "series",
            "name": "Example Series",
            "poster": "https://images.example/poster.jpg",
            "videos": [{"id": "tt1234567:1:1", "title": "Episode 1", "season": 1, "episode": 1}]
          }]
        }
        """.utf8)

        let response = try JSONDecoder().decode(StremioCatalogResponse.self, from: data)
        #expect(response.metas.count == 1)
        #expect(response.metas[0].poster?.contains("poster.jpg") == true)
        #expect(response.metas[0].videos?.first?.episode == 1)
    }

    @Test func `stream response decodes direct and external links`() throws {
        let data = Data("""
        {
          "streams": [
            {"name": "Direct", "url": "https://media.example/video.m3u8"},
            {"name": "External", "externalUrl": "https://player.example/watch"},
            {"name": "Movie 2160p HDR10 HEVC", "infoHash": "0123456789abcdef", "fileIdx": 2},
            {"name": "Protected stream", "url": "https://media.example/protected.m3u8", "behaviorHints": {"proxyHeaders": {"request": {"Authorization": "Bearer test-token", "User-Agent": "NOIR-Test"}}}}
          ]
        }
        """.utf8)

        let response = try JSONDecoder().decode(StremioStreamResponse.self, from: data)
        #expect(response.streams.count == 4)
        #expect(response.streams[0].url?.host == "media.example")
        #expect(response.streams[1].externalUrl?.host == "player.example")
        #expect(response.streams[2].resolutionLabel == "2160P")
        #expect(response.streams[2].technicalTags.contains("HDR10"))
        #expect(response.streams[2].technicalTags.contains("HEVC"))
        #expect(response.streams[2].infoHash == "0123456789abcdef")
        #expect(response.streams[3].behaviorHints?.proxyHeaders?.request?["Authorization"] == "Bearer test-token")
        #expect(response.streams[3].behaviorHints?.proxyHeaders?.request?["User-Agent"] == "NOIR-Test")
    }

    @Test func `subtitle response decodes external tracks`() throws {
        let data = Data("""
        {
          "subtitles": [
            {"id": "sub-1", "url": "https://subs.example/movie.srt", "lang": "ara", "subtype": "srt"}
          ]
        }
        """.utf8)

        let response = try JSONDecoder().decode(StremioSubtitleResponse.self, from: data)
        #expect(response.subtitles.count == 1)
        #expect(response.subtitles[0].lang == "ara")
        #expect(response.subtitles[0].url.pathExtension == "srt")
    }
}
