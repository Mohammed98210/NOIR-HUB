import SwiftUI

#if !os(tvOS)

private struct SavedStremioAddon: Codable, Identifiable, Hashable {
    var id: String { manifestURL }
    var name: String
    var manifestURL: String
    var description: String? = nil
    var logo: String? = nil
    var background: String? = nil
}

struct StremioAddonsSettingsView: View {
    @AppStorage("NOIRStremioAddons.v1") private var savedAddonsRaw = "[]"
    @State private var manifestURL = ""
    @State private var addons: [SavedStremioAddon] = []
    @State private var isAdding = false
    @State private var errorMessage: String?
    @State private var successMessage: String?
    @State private var editingAddon: SavedStremioAddon?

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Add-on manifest URL", text: $manifestURL)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        #endif
                    Button {
                        Task { await addAddon() }
                    } label: {
                        if isAdding {
                            ProgressView()
                        } else {
                            Image(systemName: "plus.circle.fill")
                        }
                    }
                    .disabled(isAdding || manifestURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Add Stremio add-on")
                }
            } header: {
                Text("Add Stremio Add-on")
            } footer: {
                Text("Paste the add-on manifest URL. NOIR-HUB checks the manifest before saving it.")
            }

            Section {
                Text("Each installed add-on is a separate content source. Browse its catalogs to find movies and series.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Add-on Sources")
            }

            Section("Installed Add-ons") {
                if addons.isEmpty {
                    ContentUnavailableView("No Add-ons", systemImage: "puzzlepiece.extension", description: Text("Add a Stremio-compatible add-on URL above."))
                } else {
                    ForEach(addons) { addon in
                        HStack(spacing: 10) {
                            NavigationLink {
                                StremioAddonCatalogView(addon: addon)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 10) {
                                        if let artwork = addon.logo ?? addon.background, let imageURL = URL(string: artwork) {
                                            AsyncImage(url: imageURL) { image in
                                                image.resizable().scaledToFit()
                                            } placeholder: {
                                                Image(systemName: "puzzlepiece.extension").foregroundStyle(.secondary)
                                            }
                                            .frame(width: 42, height: 42)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                        } else {
                                            Image(systemName: "puzzlepiece.extension")
                                                .font(.title2)
                                                .frame(width: 42, height: 42)
                                        }
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(addon.name)
                                            if let description = addon.description, !description.isEmpty {
                                                Text(description).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                            }
                                        }
                                    }
                                    Text(addon.manifestURL)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            Spacer(minLength: 4)
                            Button {
                                editingAddon = addon
                            } label: {
                                Image(systemName: "slider.horizontal.3")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Edit add-on \(addon.name)")
                        }
                    }
                    .onDelete(perform: deleteAddons)
                }
            }

            if let successMessage {
                Section {
                    Label(successMessage, systemImage: "checkmark.circle")
                        .foregroundStyle(.green)
                }
            }
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Stremio Add-ons")
        .onAppear(perform: loadAddons)
        .sheet(item: $editingAddon) { addon in
            StremioAddonEditSheet(addon: addon) { updated in
                guard let index = addons.firstIndex(where: { $0.manifestURL == addon.manifestURL }) else { return }
                addons[index] = updated
                persistAddons()
            }
        }
    }

    private func loadAddons() {
        guard let data = savedAddonsRaw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([SavedStremioAddon].self, from: data) else {
            addons = []
            return
        }
        addons = decoded
    }

    @MainActor
    private func addAddon() async {
        isAdding = true
        errorMessage = nil
        successMessage = nil
        defer { isAdding = false }

        let raw = manifestURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              ["https", "http"].contains(scheme),
              url.host != nil else {
            errorMessage = "Enter a valid HTTP or HTTPS manifest URL."
            return
        }

        do {
            let client = try StremioAddonClient(manifestURL: url)
            let manifest = try await client.fetchManifest()
            guard !addons.contains(where: { $0.manifestURL == url.absoluteString }) else {
                errorMessage = "This add-on is already installed."
                return
            }
            addons.append(SavedStremioAddon(name: manifest.name, manifestURL: url.absoluteString, description: manifest.description, logo: manifest.logo, background: manifest.background))
            if let data = try? JSONEncoder().encode(addons),
               let encoded = String(data: data, encoding: .utf8) {
                savedAddonsRaw = encoded
                manifestURL = ""
                successMessage = "\(manifest.name) added."
            } else {
                addons.removeLast()
                errorMessage = "Could not save this add-on."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteAddons(at offsets: IndexSet) {
        addons.remove(atOffsets: offsets)
        persistAddons()
    }

    private func persistAddons() {
        if let data = try? JSONEncoder().encode(addons),
           let encoded = String(data: data, encoding: .utf8) {
            savedAddonsRaw = encoded
        }
    }
}

private struct StremioAddonEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    let addon: SavedStremioAddon
    let onSave: (SavedStremioAddon) -> Void
    @State private var name: String
    @State private var manifestURL: String
    @State private var isChecking = false
    @State private var errorMessage: String?

    init(addon: SavedStremioAddon, onSave: @escaping (SavedStremioAddon) -> Void) {
        self.addon = addon
        self.onSave = onSave
        _name = State(initialValue: addon.name)
        _manifestURL = State(initialValue: addon.manifestURL)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Add-on Details") {
                    TextField("Add-on name", text: $name)
                    TextField("Manifest URL", text: $manifestURL)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        #endif
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("Edit Stremio Add-on")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChecking ? "Checking…" : "Save") {
                        Task { await validateAndSave() }
                    }
                    .disabled(isChecking || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    @MainActor
    private func validateAndSave() async {
        isChecking = true
        errorMessage = nil
        defer { isChecking = false }
        guard let url = URL(string: manifestURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              ["https", "http"].contains(scheme),
              url.host != nil else {
            errorMessage = "Enter a valid HTTP or HTTPS manifest URL."
            return
        }
        do {
            let client = try StremioAddonClient(manifestURL: url)
            let manifest = try await client.fetchManifest()
            let updated = SavedStremioAddon(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? manifest.name : name.trimmingCharacters(in: .whitespacesAndNewlines),
                manifestURL: url.absoluteString,
                description: manifest.description,
                logo: manifest.logo,
                background: manifest.background
            )
            onSave(updated)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct StremioAddonCatalogView: View {
    let addon: SavedStremioAddon
    @State private var catalogs: [StremioAddonCatalog] = []
    @State private var selectedCatalog: StremioAddonCatalog?
    @State private var metas: [StremioMeta] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            if catalogs.isEmpty && !isLoading {
                ContentUnavailableView("No Catalogs", systemImage: "square.grid.2x2", description: Text("This add-on does not expose any catalogs."))
            } else {
                Section("Catalogs") {
                    ForEach(catalogs) { catalog in
                        Button {
                            Task { await loadCatalog(catalog) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(catalog.name)
                                    Text(catalog.type.capitalized)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selectedCatalog?.id == catalog.id && selectedCatalog?.type == catalog.type {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                if isLoading {
                    ProgressView()
                }
                if !metas.isEmpty {
                    Section(selectedCatalog?.name ?? "Titles") {
                        ForEach(metas) { meta in
                            NavigationLink {
                                StremioMetaStreamsView(addon: addon, meta: meta)
                            } label: {
                                HStack(spacing: 12) {
                                    AsyncImage(url: URL(string: meta.poster ?? "")) { image in
                                        image.resizable().scaledToFill()
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: 6).fill(.quaternary)
                                            .overlay { Image(systemName: "film").foregroundStyle(.secondary) }
                                    }
                                    .frame(width: 54, height: 78)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(meta.name)
                                        if let year = meta.releaseInfo {
                                            Text(year).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.red) }
            }
        }
        .navigationTitle(addon.name)
        .task { await loadManifest() }
    }

    @MainActor
    private func loadManifest() async {
        do {
            guard let url = URL(string: addon.manifestURL) else {
                errorMessage = "The saved add-on URL is invalid."
                return
            }
            let client = try StremioAddonClient(manifestURL: url)
            catalogs = try await client.fetchManifest().catalogs ?? []
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func loadCatalog(_ catalog: StremioAddonCatalog) async {
        guard let url = URL(string: addon.manifestURL) else { return }
        isLoading = true
        errorMessage = nil
        selectedCatalog = catalog
        defer { isLoading = false }
        do {
            let client = try StremioAddonClient(manifestURL: url)
            metas = try await client.fetchCatalog(type: catalog.type, id: catalog.id)
        } catch {
            metas = []
            errorMessage = error.localizedDescription
        }
    }
}

private struct StremioStreamChoice: Identifiable {
    let addon: SavedStremioAddon
    let stream: StremioStream
    var id: String { "\(addon.id)|\(stream.id)" }
}

private struct StremioMetaStreamsView: View {
    let addon: SavedStremioAddon
    let meta: StremioMeta
    @AppStorage("NOIRStremioAddons.v1") private var savedAddonsRaw = "[]"
    @State private var streams: [StremioStreamChoice] = []
    @State private var subtitles: [StremioSubtitle] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedMedia: PlayableMedia?
    @State private var selectedVideo: StremioVideo?

    var body: some View {
        List {
            Section {
                if let poster = meta.poster, let url = URL(string: poster) {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFit()
                    } placeholder: {
                        ProgressView()
                    }
                    .frame(maxHeight: 210)
                    .frame(maxWidth: .infinity)
                }
                Text(meta.name).font(.headline)
                if let description = meta.description {
                    Text(description).foregroundStyle(.secondary)
                }
            }
            if let videos = meta.videos, !videos.isEmpty {
                Section("Episodes") {
                    ForEach(videos) { video in
                        Button {
                            selectedVideo = video
                            Task { await loadStreams(type: meta.type, id: video.id) }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(video.title ?? episodeLabel(video))
                                    .font(.body.weight(.semibold))
                                if let overview = video.overview {
                                    Text(overview).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Section("Choose a stream") {
                if isLoading {
                    ProgressView()
                } else if streams.isEmpty {
                    ContentUnavailableView("No Streams", systemImage: "play.slash", description: Text("None of your installed add-ons returned playable streams for this title."))
                } else {
                    ForEach(streams) { choice in
                        let stream = choice.stream
                        if let url = stream.url {
                            Button {
                                selectedMedia = PlayableMedia(
                                    id: "stremio-\(choice.addon.id)-\(meta.id)-\(stream.id)",
                                    url: url,
                                    title: selectedVideo?.title ?? meta.name,
                                    subtitle: selectedVideo?.released ?? meta.releaseInfo,
                                    posterURL: URL(string: selectedVideo?.thumbnail ?? meta.poster ?? ""),
                                    kind: .vod,
                                    startTime: 0,
                                    contentRef: selectedVideo.map { .episode($0.id) } ?? .movie(meta.id),
                                    httpHeaders: stream.behaviorHints?.proxyHeaders?.request,
                                    stremioSubtitles: subtitles
                                )
                            } label: {
                                StremioStreamChoiceRow(stream: stream, addonName: choice.addon.name)
                            }
                            .buttonStyle(.plain)
                        } else if let external = stream.externalUrl {
                            Link(destination: external) {
                                StremioStreamChoiceRow(stream: stream, addonName: choice.addon.name)
                            }
                        } else {
                            StremioStreamChoiceRow(stream: stream, addonName: choice.addon.name)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Streams")
        .task { await loadStreams() }
        .fullScreenCover(item: $selectedMedia) { media in
            FullScreenPlayerView(media: media)
        }
    }

    @MainActor
    private func episodeLabel(_ video: StremioVideo) -> String {
        if let season = video.season, let episode = video.episode {
            return "S\(season) · E\(episode)"
        }
        return meta.name
    }

    private func loadStreams() async {
        guard meta.videos?.isEmpty != false else { return }
        await loadStreams(type: meta.type, id: meta.id)
    }

    @MainActor
    private func loadStreams(type: String, id: String) async {
        guard let url = URL(string: addon.manifestURL) else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let installed = (try? JSONDecoder().decode([SavedStremioAddon].self, from: Data(savedAddonsRaw.utf8))) ?? [addon]
        let sources = installed.isEmpty ? [addon] : installed
        var collectedStreams: [StremioStreamChoice] = []
        var collectedSubtitles: [StremioSubtitle] = []
        var failures: [String] = []

        for source in sources {
            guard let sourceURL = URL(string: source.manifestURL),
                  let client = try? StremioAddonClient(manifestURL: sourceURL) else { continue }
            do {
                let manifest = try await client.fetchManifest()
                if manifest.supports(resource: "stream", type: type) {
                    do {
                        let sourceStreams = try await client.fetchStreams(type: type, id: id)
                        collectedStreams.append(contentsOf: sourceStreams.map { StremioStreamChoice(addon: source, stream: $0) })
                    } catch {
                        failures.append(source.name)
                    }
                }
                if manifest.supports(resource: "subtitles", type: type),
                   let sourceSubtitles = try? await client.fetchSubtitles(type: type, id: id) {
                    collectedSubtitles.append(contentsOf: sourceSubtitles)
                }
            } catch {
                failures.append(source.name)
            }
        }

        streams = collectedStreams
        var seenSubtitleKeys = Set<String>()
        subtitles = collectedSubtitles.filter { subtitle in
            seenSubtitleKeys.insert("\(subtitle.lang.lowercased())|\(subtitle.url.absoluteString)").inserted
        }
        if streams.isEmpty {
            errorMessage = failures.isEmpty
                ? "No add-ons returned streams for this title."
                : "No streams were returned. Some add-ons could not be reached: \(failures.joined(separator: ", "))."
        }
    }
}

private struct StremioStreamChoiceRow: View {
    let stream: StremioStream
    var addonName: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(stream.resolutionLabel ?? "—")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .frame(minWidth: 48)
                .padding(.vertical, 5)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.secondary, lineWidth: 1))
            VStack(alignment: .leading, spacing: 5) {
                Text(stream.displayName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                if let addonName {
                    Text(addonName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let provider = stream.name, provider != stream.displayName, !provider.isEmpty {
                    Text(provider)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                if !stream.technicalTags.isEmpty {
                    Text(stream.technicalTags.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let description = stream.description, !description.isEmpty {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                if stream.url != nil {
                    Label("Play in NOIR-HUB", systemImage: "play.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.tint)
                } else if stream.externalUrl != nil {
                    Label("Open external link", systemImage: "arrow.up.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if stream.infoHash != nil {
                    Label("Torrent source · requires a compatible Debrid resolver", systemImage: "magnet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Label("Not a direct URL stream", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
    }
}

#endif
