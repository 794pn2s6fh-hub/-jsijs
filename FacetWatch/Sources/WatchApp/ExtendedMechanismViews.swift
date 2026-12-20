// SPDX-License-Identifier: GPL-3.0-only
// Additional Facet modules carried directly to the standalone watchOS target.

import SwiftUI
import UniformTypeIdentifiers
import ImageIO

// MARK: - CarPlay Wallpaper

struct CarPlayWallpaperWatchView: View {
    @State private var items: [CarPlayWallpaperItem] = []
    @State private var selected: CarPlayWallpaperItem?
    @State private var loading = false
    @State private var channelOrder = CPBitmapTemplate.ChannelOrder.bgra.rawValue
    @State private var status = "Not scanned"
    @State private var details = ""
    @State private var alertMessage: String?
    @State private var pickerPresented = false

    var body: some View {
        List {
            Section("Cache") {
                LabeledContent("Slots", value: "\(items.count)")
                LabeledContent("Backups", value: "\(CarPlayWallpaperStore.backedUpCount)")
                Picker("Channel order", selection: $channelOrder) {
                    Text("BGRA").tag(CPBitmapTemplate.ChannelOrder.bgra.rawValue)
                    Text("RGBA").tag(CPBitmapTemplate.ChannelOrder.rgba.rawValue)
                }
                Button("Scan CarPlay cache") { Task { await scan() } }
                    .disabled(loading)
                Text(status).font(.caption2).foregroundStyle(.secondary)
            }
            Section("Wallpaper slots") {
                if items.isEmpty {
                    Text("No slots loaded").foregroundStyle(.secondary)
                }
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.appearance == .dark ? "Dark" : (item.appearance == .light ? "Light" : "Unknown"))
                            .font(.headline)
                        Text(item.fileName).font(.system(size: 9, design: .monospaced)).lineLimit(2)
                        Text(ByteCountFormatter.string(fromByteCount: Int64(item.bytes), countStyle: .file))
                            .font(.caption2).foregroundStyle(.secondary)
                        Button("Choose image and apply") { alertMessage = "Image file picker is unavailable on watchOS." }
                        .disabled(true)
                        if CarPlayWallpaperStore.hasBackup(item.fileName) {
                            Button("Restore this slot", role: .destructive) { Task { await restore(item) } }
                                .disabled(loading)
                        }
                    }
                }
            }
            Section {
                Button("Restore all wallpapers", role: .destructive) { Task { await restoreAll() } }
                    .disabled(loading || !CarPlayWallpaperStore.hasAnyBackup)
            }
            if !details.isEmpty {
                Section("Diagnostics") { Text(details).font(.system(size: 9, design: .monospaced)) }
            }
        }
        .navigationTitle("CarPlay")
        .task { await scan() }
        .facetFileImporter(isPresented: $pickerPresented, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
            Task { await importImage(result) }
        }
        .alert(Brand.name, isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: { Text(alertMessage ?? "") }
    }

    @MainActor private func scan() async {
        loading = true
        defer { loading = false }
        do {
            items = try await Task.detached(priority: .userInitiated) {
                try CarPlayWallpaperStore.list { logFacet("[carplay] \($0)") }
            }.value
            status = "Scanned \(items.count) slot(s)"
        } catch {
            status = "Scan failed"
            details = error.localizedDescription
        }
    }

    @MainActor private func importImage(_ result: Result<[URL], Error>) async {
        guard case .success(let urls) = result, let url = urls.first, let target = selected else {
            if case .failure(let error) = result { alertMessage = error.localizedDescription }
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        loading = true
        defer { loading = false }
        do {
            let data = try Data(contentsOf: url)
            let order = CPBitmapTemplate.ChannelOrder(rawValue: channelOrder) ?? .bgra
            let message = try await Task.detached(priority: .userInitiated) {
                try CarPlayWallpaperStore.apply(imageData: data, to: target, order: order) {
                    logFacet("[carplay] \($0)")
                }
                return "Applied to \(target.fileName)"
            }.value
            alertMessage = message
            await scan()
        } catch { alertMessage = error.localizedDescription }
        selected = nil
    }

    @MainActor private func restore(_ item: CarPlayWallpaperItem) async {
        loading = true
        defer { loading = false }
        do {
            try await Task.detached(priority: .userInitiated) {
                try CarPlayWallpaperStore.restore(item) { logFacet("[carplay] \($0)") }
            }.value
            alertMessage = "Restored \(item.fileName)"
            await scan()
        } catch { alertMessage = error.localizedDescription }
    }

    @MainActor private func restoreAll() async {
        loading = true
        defer { loading = false }
        do {
            let count = try await Task.detached(priority: .userInitiated) {
                try CarPlayWallpaperStore.restoreAll { logFacet("[carplay] \($0)") }
            }.value
            alertMessage = "Restored \(count) wallpaper(s)"
            await scan()
        } catch { alertMessage = error.localizedDescription }
    }
}

// MARK: - Custom App Icons

struct IconThemeWatchView: View {
    @StateObject private var model = IconThemeModel()
    @State private var bundleID = ""
    @State private var title = ""
    @State private var iconPNG: Data?
    @State private var hideOriginal = true
    @State private var restoreLayout = true
    @State private var importerPresented = false

    var body: some View {
        List {
            Section("Import") {
                Button(iconPNG == nil ? "Choose PNG icon" : "Replace PNG icon") { model.alertMessage = "Image file picker is unavailable on watchOS." }
                    .disabled(true)
                TextField("Bundle ID", text: $bundleID)
                TextField("Display name", text: $title)
                Toggle("Hide original icon", isOn: $hideOriginal)
                Button("Apply custom icon") {
                    guard let iconPNG else { return }
                    Task { await model.apply(bundleID: bundleID, title: title, iconPNG: iconPNG, hideOriginal: hideOriginal) }
                }
                .disabled(model.busy || iconPNG == nil || bundleID.isEmpty || title.isEmpty)
                if !model.homeApps.isEmpty {
                    Text("Detected apps: \(model.homeApps.count)").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Section("Themed icons") {
                if model.records.isEmpty { Text("No custom icons").foregroundStyle(.secondary) }
                ForEach(model.records) { record in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(record.title).font(.headline)
                        Text(record.bundleID).font(.system(size: 9, design: .monospaced)).lineLimit(2)
                        Button("Restore this icon", role: .destructive) { Task { await model.restore(record) } }
                            .disabled(model.busy)
                    }
                }
                Toggle("Restore original Home Screen layout", isOn: $restoreLayout)
                Button("Restore all custom icons", role: .destructive) { Task { await model.restoreAll(originalLayout: restoreLayout) } }
                    .disabled(model.busy || (model.records.isEmpty && !model.hasLayoutBackup))
            }
            if !model.log.isEmpty {
                Section("Last operation") { ForEach(model.log.suffix(8), id: \.self) { Text($0).font(.system(size: 9, design: .monospaced)) } }
            }
        }
        .navigationTitle("Custom Icons")
        .task { await model.refreshApps() }
        .facetFileImporter(isPresented: $importerPresented, allowedContentTypes: [.png], allowsMultipleSelection: false) { result in
            do {
                let url = try result.get().first
                guard let url else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                      let png = Skins.png(from: image, size: CGSize(width: 512, height: 512)) else {
                    throw IconThemeError.invalidInput("Cannot decode PNG")
                }
                iconPNG = png
                let base = url.deletingPathExtension().lastPathComponent
                if IconLayout.validBundleID(base) { bundleID = base }
                if title.isEmpty { title = IconThemeStore.friendlyName(for: bundleID) }
            } catch { model.alertMessage = error.localizedDescription }
        }
        .alert(Brand.name, isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil; model.offerRespring = false } })) {
            Button("OK", role: .cancel) { model.alertMessage = nil; model.offerRespring = false }
        } message: { Text(model.alertMessage ?? "") }
    }
}

// MARK: - Wallet Card Face

struct WalletCardWatchView: View {
    @State private var cards: [WalletCard] = []
    @State private var backups: [BackupEntry] = []
    @State private var selectedCard: WalletCard?
    @State private var importerPresented = false
    @State private var loading = false
    @State private var diagnostics = ""
    @State private var alertMessage: String?

    var body: some View {
        List {
            Section("Wallet passes") {
                LabeledContent("Cards", value: "\(cards.count)")
                Button("Scan Wallet cards") { Task { await scan() } }
                    .disabled(loading)
                if cards.isEmpty { Text("No cards loaded").foregroundStyle(.secondary) }
                ForEach(cards) { card in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.displayName).font(.headline)
                        Text(card.subtitle.isEmpty ? card.id : card.subtitle)
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        Text("Hash: \(card.artworkHash.prefix(16))").font(.system(size: 9, design: .monospaced))
                        Button("Choose card face") {
                            alertMessage = "Image file picker is unavailable on watchOS."
                        }
                        .disabled(true)
                    }
                }
            }
            Section("Backups") {
                LabeledContent("Saved", value: "\(backups.count)")
                ForEach(backups) { backup in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(backup.cardName).font(.headline)
                        Text(backup.createdAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2).foregroundStyle(.secondary)
                        Text("\(backup.fileCount) files · \(backup.direction)")
                            .font(.caption2).foregroundStyle(.secondary)
                        Button("Restore this backup", role: .destructive) { Task { await restore(backup) } }
                            .disabled(loading)
                    }
                }
            }
            Section("Access diagnostics") {
                Button("Run diagnostics") { Task { await diagnose() } }.disabled(loading)
                if !diagnostics.isEmpty { Text(diagnostics).font(.system(size: 9, design: .monospaced)) }
            }
        }
        .navigationTitle("Wallet Face")
        .task { await scan() }
        .facetFileImporter(isPresented: $importerPresented, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
            Task { await applyImage(result) }
        }
        .alert(Brand.name, isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: { Text(alertMessage ?? "") }
    }

    @MainActor private func scan() async {
        loading = true
        defer { loading = false }
        do {
            cards = try await Task.detached(priority: .userInitiated) { try CardStore.shared.scan() }.value
            backups = await Task.detached(priority: .utility) { CardStore.shared.backups() }.value
        } catch { alertMessage = error.localizedDescription }
    }

    @MainActor private func applyImage(_ result: Result<[URL], Error>) async {
        guard case .success(let urls) = result, let url = urls.first, let card = selectedCard else {
            if case .failure(let error) = result { alertMessage = error.localizedDescription }
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        loading = true
        defer { loading = false }
        do {
            let data = try Data(contentsOf: url)
            let result = try await Task.detached(priority: .userInitiated) {
                try CardStore.shared.apply(pngData: data, to: card) { logFacet("[wallet] \($0)") }
            }.value
            alertMessage = "Applied \(result.written) file(s). Hash: \(result.artworkHash.prefix(16))"
            cards = try await Task.detached { try CardStore.shared.scan() }.value
            backups = await Task.detached { CardStore.shared.backups() }.value
        } catch { alertMessage = error.localizedDescription }
        selectedCard = nil
    }

    @MainActor private func restore(_ backup: BackupEntry) async {
        loading = true
        defer { loading = false }
        do {
            let count = try await Task.detached(priority: .userInitiated) {
                try CardStore.shared.restore(backupID: backup.id) { logFacet("[wallet] \($0)") }
            }.value
            alertMessage = "Restored \(count) file(s)"
            await scan()
        } catch { alertMessage = error.localizedDescription }
    }

    @MainActor private func diagnose() async {
        loading = true
        defer { loading = false }
        diagnostics = await Task.detached(priority: .userInitiated) { CardStore.shared.diagnostics() }.value
    }
}

// MARK: - AI Home Organizer

struct HomeOrganizerWatchView: View {
    @StateObject private var model = HomeOrganizerModel()
    @State private var prompt = ""
    @State private var snapshotName = "Watch snapshot"
    @State private var showAPI = false

    var body: some View {
        List {
            Section("Home Screen") {
                LabeledContent("Pages", value: "\(model.pages.count)")
                LabeledContent("Selected", value: "\(model.selectedPages.count)")
                Button("Rescan pages") { Task { await model.load(force: true) } }
                    .disabled(model.busy)
                ForEach(model.pages) { page in
                    Toggle(isOn: pageBinding(page.index)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Page \(page.index + 1)")
                            Text("\(page.totalApps) apps · \(page.folderCount) folders · \(page.widgetCount) widgets")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Quick actions") {
                Button("Sort A → Z") { Task { await model.prepareQuickActionPreview(.sort) } }
                    .disabled(model.busy || model.selectedPages.isEmpty)
                Button("Sort Z → A") { Task { await model.prepareQuickActionPreview(.sort, descending: true) } }
                    .disabled(model.busy || model.selectedPages.isEmpty)
                Button("Dissolve folders") { Task { await model.prepareQuickActionPreview(.dissolve) } }
                    .disabled(model.busy || model.selectedPages.isEmpty)
                if let plan = model.previewingPlan {
                    Text(plan.summaryText).font(.footnote)
                    Button("Apply preview") { Task { await model.applyPlan(plan) } }
                        .disabled(model.busy)
                    Button("Discard preview", role: .cancel) { model.previewingPlan = nil }
                }
            }
            Section("AI organizer") {
                TextField("Describe how to organize", text: $prompt)
                Button("Send to AI") {
                    let text = prompt
                    prompt = ""
                    Task { await model.sendPrompt(text) }
                }
                .disabled(model.busy || model.isGenerating || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("API settings") { showAPI = true }
                ForEach(model.messages.suffix(6)) { message in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(message.isUser ? "You" : "Facet AI").font(.caption2).foregroundStyle(.secondary)
                        Text(message.text).font(.footnote)
                        if let plan = message.plan {
                            Text(plan.summaryText).font(.caption2)
                            Button("Preview AI plan") { model.previewingPlan = plan }
                        }
                    }
                }
                if model.isGenerating {
                    ProgressView("Thinking…")
                    Button("Stop generation", role: .destructive) { model.stopGenerating() }
                }
            }
            Section("Snapshots") {
                TextField("Snapshot name", text: $snapshotName)
                Button("Save snapshot") { Task { await model.saveSnapshot(name: snapshotName) } }
                    .disabled(model.busy || snapshotName.isEmpty)
                ForEach(model.snapshots) { snap in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(snap.name).font(.headline)
                        Text("\(snap.pageCount) pages · \(snap.appCount) apps")
                            .font(.caption2).foregroundStyle(.secondary)
                        Button("Restore snapshot", role: .destructive) { Task { await model.restoreSnapshot(snap) } }
                            .disabled(model.busy)
                    }
                }
                Button("Restore original layout", role: .destructive) { Task { await model.restoreOriginal() } }
                    .disabled(model.busy || !model.hasOriginalBackup)
            }
            if !model.log.isEmpty {
                Section("Last operation") { ForEach(model.log.suffix(6), id: \.self) { Text($0).font(.system(size: 9, design: .monospaced)) } }
            }
        }
        .navigationTitle("Home Organizer")
        .task { await model.load() }
        .sheet(isPresented: $showAPI) { apiSettings }
        .alert(Brand.name, isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })) {
            Button("OK", role: .cancel) { model.alertMessage = nil }
        } message: { Text(model.alertMessage ?? "") }
    }

    private func pageBinding(_ index: Int) -> Binding<Bool> {
        Binding(get: { model.selectedPages.contains(index) }, set: { value in
            if value { model.selectedPages.insert(index) } else { model.selectedPages.remove(index) }
        })
    }

    private var apiSettings: some View {
        NavigationStack {
            Form {
                TextField("Base URL", text: $model.apiConfig.baseURL)
                SecureField("API key", text: $model.apiConfig.apiKey)
                TextField("Model", text: $model.apiConfig.model)
                TextField("Style prompt", text: $model.apiConfig.stylePrompt)
                Stepper("Timeout: \(model.apiConfig.timeoutSeconds)s", value: $model.apiConfig.timeoutSeconds, in: 5...600, step: 5)
                Toggle("Stream response", isOn: $model.apiConfig.streamEnabled)
                Button("Save API settings") { model.saveAPIConfig(); showAPI = false }
            }
            .navigationTitle("AI settings")
        }
    }
}

// MARK: - Settings transfer

struct SettingsTransferWatchView: View {
    @StateObject private var status = StatusBarModel()
    @StateObject private var springboard = SpringBoardModel()
    @State private var pending: PortableSettings?
    @State private var message: String?
    @State private var reading = false

    var body: some View {
        List {
            Section("Portable settings") {
                Button("Export settings JSON") { exportDraft() }
                    .disabled(reading || springboard.busy || status.busy || !springboard.loaded)
                Button("Import settings JSON") { message = "JSON file importing is not available in this watchOS build." }
                    .disabled(true)
                Text("File-based import/export is unavailable in watchOS. The settings encoding and decoding mechanisms remain in the shared code.")
                    .font(.caption2).foregroundStyle(.secondary)
                if reading || !springboard.loaded { ProgressView() }
            }
            if let pending {
                Section("Preview") {
                    LabeledContent("Status presets", value: "\(pending.presets.count)")
                    ForEach(StatusBarConfig.items, id: \.0) { title, key in
                        if pending.status[keyPath: key] { Text(title) }
                    }
                    ForEach(SBCatalog.availableTweaks) { tweak in
                        if let value = pending.preferences[tweak.key] {
                            Label(L(tweak.titleKey), systemImage: value ? "checkmark.circle" : "minus.circle")
                        }
                    }
                    Button("Load settings") { load(pending) }
                        .disabled(springboard.busy || status.busy || reading)
                    Button("Cancel", role: .cancel) { self.pending = nil }
                }
            }
            if let message { Text(message).font(.footnote) }
            Section {
                Text("Imported settings replace editable drafts only. Open Status Bar or System Tweaks and tap Apply to write changes.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Transfer Settings")
        .task { await springboard.load() }
        .alert(Brand.name, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }

    private func exportDraft() {
        do {
            let draft = PortableSettings(version: 1, status: status.config,
                                         presets: status.presets, preferences: springboard.state)
            let data = try JSONEncoder().encode(draft)
            guard data.count <= PortableSettings.byteLimit else { throw CocoaError(.fileReadTooLarge) }
            let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let url = directory.appendingPathComponent("Facet-settings.json")
            try data.write(to: url, options: .atomic)
            message = "Export saved: \(url.lastPathComponent) in the app Documents folder."
        } catch { message = error.localizedDescription }
    }

    private func load(_ settings: PortableSettings) {
        do {
            try status.replacePresets(settings.presets)
            status.config = settings.status
            springboard.state.merge(settings.preferences) { _, imported in imported }
            pending = nil
            message = "Drafts loaded. Review Status Bar and System Tweaks, then tap Apply in each tool."
        } catch { message = error.localizedDescription }
    }
}

