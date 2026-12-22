import SwiftUI

#if !os(tvOS)

private struct SavedStremioAddon: Codable, Identifiable, Hashable {
    var id: String { manifestURL }
    var name: String
    var manifestURL: String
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
                Text("Each installed add-on is a separate Stremio server. Add several servers and switch between them by opening the server you want to browse.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Stremio Servers")
            }

            Section("Installed Servers") {
                if addons.isEmpty {
                    ContentUnavailableView("No Add-ons", systemImage: "puzzlepiece.extension", description: Text("Add a Stremio-compatible add-on URL above."))
                } else {
                    ForEach(addons) { addon in
                        HStack(spacing: 10) {
                            NavigationLink {
                                StremioAddonCatalogView(addon: addon)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(addon.name)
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
                            .accessibilityLabel("Edit server \(addon.name)")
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
            addons.append(SavedStremioAddon(name: manifest.name, manifestURL: url.absoluteString))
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
                Section("Server Details") {
                    TextField("Server name", text: $name)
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
            .navigationTitle("Edit Stremio Server")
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
                manifestURL: url.absoluteString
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

private struct StremioMetaStreamsView: View {
    let addon: SavedStremioAddon
    @AppStorage("NOIRStremioAddons.v1") private var savedAddonsRaw = "[]"
    @State private var availableServers: [SavedStremioAddon] = []
    @State private var activeServerURL = ""
    @State private var streams: [StremioStream] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var activeServer: SavedStremioAddon {
        availableServers.first(where: { $0.manifestURL == activeServerURL }) ?? addon
    }

    var body: some View {
        List {
            Section("Stremio Server") {
                if availableServers.count > 1 {
                    Picker("Choose server", selection: $activeServerURL) {
                        ForEach(availableServers) { server in
                            Text(server.name).tag(server.manifestURL)
                        }
                    }
                    .onChange(of: activeServerURL) { _, _ in
                        Task { await loadStreams() }
                    }
                    Text("Switch between installed add-ons to get streams from a different server.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Label(activeServer.name, systemImage: "server.rack")
                    Text("Add more Stremio add-ons in Settings to switch between servers.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                Text(meta.name).font(.headline)
                if let description = meta.description {
                    Text(description).foregroundStyle(.secondary)
                }
            }
            Section("Available Streams") {
                if isLoading {
                    ProgressView()
                } else if streams.isEmpty {
                    ContentUnavailableView("No Streams", systemImage: "play.slash", description: Text("This server did not return a stream. Try another installed server."))
                } else {
                    ForEach(streams) { stream in
                        if let url = stream.url {
                            Link(destination: url) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(stream.name ?? stream.title ?? "Stream")
                                        Spacer()
                                        Image(systemName: "play.circle")
                                    }
                                    if let detail = stream.description {
                                        Text(detail).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Text(url.absoluteString).font(.caption2).foregroundStyle(.tertiary).lineLimit(2)
                                }
                            }
                        } else if let external = stream.externalUrl {
                            Link(stream.name ?? stream.title ?? "Open stream", destination: external)
                        } else {
                            VStack(alignment: .leading) {
                                Text(stream.name ?? stream.title ?? "Stream")
                                Text("This stream requires an external Stremio-compatible player.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Streams")
        .onAppear(perform: loadServers)
        .task { await loadStreams() }
    }

    private func loadServers() {
        if let data = savedAddonsRaw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([SavedStremioAddon].self, from: data) {
            availableServers = decoded
        }
        if availableServers.isEmpty {
            availableServers = [addon]
        }
        if !availableServers.contains(where: { $0.manifestURL == addon.manifestURL }) {
            availableServers.insert(addon, at: 0)
        }
        if activeServerURL.isEmpty {
            activeServerURL = addon.manifestURL
        }
    }

    @MainActor
    private func loadStreams() async {
        guard let url = URL(string: activeServer.manifestURL) else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let client = try StremioAddonClient(manifestURL: url)
            streams = try await client.fetchStreams(type: meta.type, id: meta.id)
            if streams.isEmpty && availableServers.count > 1 {
                errorMessage = "No streams from this server. Choose another server above."
            }
        } catch {
            streams = []
            errorMessage = error.localizedDescription
        }
    }
}
