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
          "resources": ["catalog", {"name": "meta", "types": ["movie", "series"]}, {"name": "stream", "types": ["movie"]}],
          "types": ["movie", "series"],
          "catalogs": [{"type": "movie", "id": "popular", "name": "Popular"}]
        }
        """.utf8)

        let manifest = try JSONDecoder().decode(StremioAddonManifest.self, from: data)
        #expect(manifest.name == "Example Add-on")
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
            {"name": "External", "externalUrl": "https://player.example/watch"}
          ]
        }
        """.utf8)

        let response = try JSONDecoder().decode(StremioStreamResponse.self, from: data)
        #expect(response.streams.count == 2)
        #expect(response.streams[0].url?.host == "media.example")
        #expect(response.streams[1].externalUrl?.host == "player.example")
    }
}
