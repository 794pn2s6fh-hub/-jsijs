// SPDX-License-Identifier: GPL-3.0-only
// watchOS SwiftUI presentation layer. The operation models below are copied
// from Facet; they are not routed to an iPhone and keep their original paths.

import SwiftUI
import UniformTypeIdentifiers

// MARK: - AirDrop

struct AirDropWatchView: View {
    @StateObject private var model = AirDropModel()

    private var mode: String {
        switch model.currentDiscoverable {
        case "Everyone": return "Everyone"
        case "Contacts Only": return "Contacts Only"
        case "Off": return "Receiving Off"
        case "": return "Default"
        default: return model.currentDiscoverable
        }
    }

    var body: some View {
        List {
            Section("Status") {
                LabeledContent("Mode", value: mode)
                LabeledContent("Unlimited", value: model.diskUnlimited ? "On" : "Off")
                LabeledContent("Backup", value: model.hasBackup ? "Saved" : "None")
            }
            Section("Settings") {
                Toggle("Remove 10-minute limit", isOn: $model.unlimitedEveryone)
                if model.unlimitedEveryone {
                    Toggle("Set Everyone now", isOn: $model.setEveryoneNow)
                }
            }
            Section {
                Button("Apply") { Task { await model.apply() } }
                    .disabled(model.busy || !model.isDirty)
                Button("Restore original", role: .destructive) { Task { await model.restoreOriginal() } }
                    .disabled(model.busy || !model.hasBackup)
            }
            MechanismLogRows(lines: model.log)
        }
        .navigationTitle("AirDrop")
        .task { await model.load() }
        .facetAlert(message: $model.alertMessage)
    }
}

// MARK: - Watch pairing

struct WatchPairingWatchView: View {
    @StateObject private var model = WatchPairingModel()

    var body: some View {
        List {
            Section("Current NanoRegistry values") {
                LabeledContent("Maximum", value: model.activeMaxVersion.map(String.init) ?? "Default")
                LabeledContent("Minimum", value: model.activeMinVersion.map(String.init) ?? "Default")
                LabeledContent("Backup", value: model.hasBackup ? "Saved" : "None")
            }
            Section("Compatibility") {
                Toggle("Unlock newer watchOS", isOn: $model.unlockNewerWatchOS)
                if model.unlockNewerWatchOS {
                    Stepper("Maximum: \(model.maxVersion)", value: $model.maxVersion, in: 28...99)
                }
                Toggle("Unlock legacy watches", isOn: $model.unlockLegacyWatches)
            }
            Section {
                Button("Apply") { Task { await model.apply() } }
                    .disabled(model.busy || !model.isDirty)
                Button("Restore original", role: .destructive) { Task { await model.restoreOriginal() } }
                    .disabled(model.busy || !model.hasBackup)
            }
            MechanismLogRows(lines: model.log)
        }
        .navigationTitle("Watch Pairing")
        .task { await model.load() }
        .facetAlert(message: $model.alertMessage)
    }
}

// MARK: - Liquid Glass

struct LiquidGlassWatchView: View {
    @StateObject private var model = LiquidGlassModel()

    private func binding(for key: String) -> Binding<Bool> {
        Binding(get: { model.toggles[key] ?? false }, set: { model.toggles[key] = $0 })
    }

    var body: some View {
        List {
            Section("Specular") {
                ForEach(LiquidGlassCatalog.specularSwitches) { item in
                    Toggle(L(item.titleKey), isOn: binding(for: item.key))
                }
                Toggle("Custom specular opacity", isOn: $model.customSpecularOpacity)
                if model.customSpecularOpacity {
                    Slider(value: $model.specularOpacity, in: 0...1, step: 0.01)
                    Text(model.specularOpacity.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Section("Surfaces") {
                ForEach(LiquidGlassCatalog.surfaceSwitches) { item in
                    Toggle(L(item.titleKey), isOn: binding(for: item.key))
                }
                Toggle("Custom border opacity", isOn: $model.customBorderOpacity)
                if model.customBorderOpacity {
                    Slider(value: $model.borderOpacity, in: 0...1, step: 0.01)
                    Text(model.borderOpacity.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Section("App behavior") {
                ForEach(LiquidGlassCatalog.appSwitches) { item in
                    Toggle(L(item.titleKey), isOn: binding(for: item.key))
                }
            }
            Section {
                Button("Apply") { Task { await model.apply() } }
                    .disabled(model.busy || !model.isDirty)
                Button("Restore defaults", role: .destructive) { Task { await model.restoreOriginal() } }
                    .disabled(model.busy || !model.hasBackup)
            }
            MechanismLogRows(lines: model.log)
        }
        .navigationTitle("Liquid Glass")
        .task { await model.load() }
        .facetAlert(message: $model.alertMessage)
    }
}

// MARK: - System tweaks

struct SystemTweaksWatchView: View {
    @StateObject private var model = SpringBoardModel()
    @State private var selectedGroup = "Status Bar"

    private var groups: [String] { SBCatalog.availableGroups }
    private var tweaks: [SBTweak] { SBCatalog.tweaks(in: selectedGroup) }

    private func binding(for key: String) -> Binding<Bool> {
        Binding(get: { model.state[key] ?? false }, set: { model.state[key] = $0 })
    }

    var body: some View {
        List {
            Section("Group") {
                Picker("Group", selection: $selectedGroup) {
                    ForEach(groups, id: \.self) { Text(L($0)).tag($0) }
                }
            }
            Section(selectedGroup) {
                ForEach(tweaks) { tweak in
                    Toggle(isOn: binding(for: tweak.key)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L(tweak.titleKey))
                            Text(L(tweak.detailKey)).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                Button("Apply all changes") { Task { await model.apply() } }
                    .disabled(model.busy || !model.dirty)
                Button("Restore original", role: .destructive) {
                    Task { await model.restoreOriginal() }
                }
                .disabled(model.busy || !model.hasBackup)
            }
            MechanismLogRows(lines: model.log)
        }
        .navigationTitle("System Tweaks")
        .task {
            await model.load()
            if !groups.contains(selectedGroup) { selectedGroup = groups.first ?? "" }
        }
        .facetAlert(message: $model.alertMessage)
    }
}

// MARK: - Status Bar

struct StatusBarWatchView: View {
    @StateObject private var model = StatusBarModel()

    var body: some View {
        List {
            Section("Carrier") {
                Toggle("Override carrier", isOn: $model.config.carrierOn)
                if model.config.carrierOn {
                    TextField("Carrier name", text: $model.config.carrier)
                }
                Toggle("Second SIM", isOn: $model.config.secondaryCarrierOn)
                if model.config.secondaryCarrierOn {
                    TextField("Second carrier", text: $model.config.secondaryCarrier)
                }
            }
            Section("Time and battery") {
                Toggle("Override time", isOn: $model.config.timeOn)
                if model.config.timeOn { TextField("Time text", text: $model.config.time) }
                Toggle("Override battery", isOn: $model.config.batteryOn)
                if model.config.batteryOn {
                    Stepper("Battery: \(model.config.battery)%", value: $model.config.battery, in: 0...100)
                }
            }
            Section("Signals") {
                Toggle("Cellular bars", isOn: $model.config.gsmOn)
                if model.config.gsmOn {
                    Stepper("Bars: \(model.config.gsmBars)", value: $model.config.gsmBars, in: 0...4)
                }
                Toggle("Wi-Fi bars", isOn: $model.config.wifiOn)
                if model.config.wifiOn {
                    Stepper("Bars: \(model.config.wifiBars)", value: $model.config.wifiBars, in: 0...3)
                }
            }
            Section("Visibility") {
                Toggle("Hide VPN", isOn: $model.config.hideVPN)
                Toggle("Hide location", isOn: $model.config.hideLocation)
                Toggle("Hide Bluetooth", isOn: $model.config.hideBluetooth)
            }
            Section {
                Button("Apply") { Task { await model.apply() } }
                    .disabled(model.busy || !model.canApply)
                Button("Restore original", role: .destructive) { Task { await model.restoreOriginal() } }
                    .disabled(model.busy || !model.hasBackup)
                Button("Diagnostics") { Task { await model.runDiagnostics() } }
                    .disabled(model.busy)
            }
            if !model.diagnostics.isEmpty {
                Section("Diagnostics") {
                    Text(model.diagnostics).font(.system(size: 10, design: .monospaced))
                }
            }
            MechanismLogRows(lines: model.log)
        }
        .navigationTitle("Status Bar")
        .facetAlert(message: $model.alertMessage)
    }
}

// MARK: - Call tones

struct CallTonesWatchView: View {
    @StateObject private var model = ToneModel()

    private var silenceBinding: Binding<Bool> {
        Binding(
            get: { model.silenced ?? false },
            set: { value in
                guard value != model.silenced else { return }
                Task { value ? await model.silence() : await model.restore() }
            }
        )
    }

    var body: some View {
        List {
            Section("Status") {
                LabeledContent("Tone files", value: model.silenced == true ? "Silenced" : (model.silenced == false ? "Original" : "Unknown"))
                LabeledContent("Locked", value: model.locked == true ? "Yes" : "No")
                LabeledContent("Backup", value: model.hasBackup ? "Saved" : "None")
            }
            Section {
                Toggle("Silence recording tones", isOn: silenceBinding)
                    .disabled(model.busy || model.locked == true || model.silenced == nil)
                Toggle("Lock tone files", isOn: Binding(
                    get: { model.locked ?? false },
                    set: { value in Task { await model.setLocked(value) } }
                ))
                .disabled(model.busy)
                Button("Restore original tones", role: .destructive) { Task { await model.restore() } }
                    .disabled(model.busy || !model.hasBackup || model.locked != false)
            }
            MechanismLogRows(lines: model.log)
        }
        .navigationTitle("Recording Tones")
        .task { await model.refresh() }
        .facetAlert(message: $model.alertMessage)
    }
}

// MARK: - App Badges

struct BadgesWatchView: View {
    @StateObject private var model = BadgeModel()
    @State private var edits: [String: String] = [:]

    private var activeItems: [AppBadgeItem] {
        model.items.filter { !$0.badge.isEmpty }.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        List {
            Section {
                LabeledContent("Apps with badges", value: "\(activeItems.count)")
                Button("Refresh list") { Task { await model.load(force: true) } }
                    .disabled(model.busy)
                Button("Clear all", role: .destructive) { Task { await model.clearAll() } }
                    .disabled(model.busy || activeItems.isEmpty)
                Button("Restore backup") { Task { await model.restoreBackup() } }
                    .disabled(model.busy || !model.hasBackup)
            }
            Section("Active badges") {
                if activeItems.isEmpty {
                    Text(model.loaded ? "No active badges" : "Loading…")
                        .foregroundStyle(.secondary)
                }
                ForEach(activeItems) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.displayName).lineLimit(1)
                            Spacer()
                            Text(item.badge).font(.headline.monospacedDigit())
                        }
                        Text(item.bundleID).font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary)
                        HStack {
                            TextField("New count", text: editBinding(for: item))
                            Button("Set") {
                                Task { await model.setBadge(edits[item.bundleID] ?? item.badge, for: item.bundleID) }
                            }
                            .disabled(model.busy || (edits[item.bundleID] ?? "").isEmpty)
                            Button("Clear", role: .destructive) {
                                Task { await model.setBadge("0", for: item.bundleID) }
                            }
                            .disabled(model.busy)
                        }
                    }
                }
            }
            MechanismLogRows(lines: model.log)
        }
        .navigationTitle("App Badges")
        .task { await model.load() }
        .facetAlert(message: $model.alertMessage)
    }

    private func editBinding(for item: AppBadgeItem) -> Binding<String> {
        Binding(
            get: { edits[item.bundleID] ?? item.badge },
            set: { newValue in
                // watchOS does not expose keyboardType(.numberPad); keep the value numeric here.
                edits[item.bundleID] = String(newValue.filter(\.isNumber).prefix(6))
            }
        )
    }
}

// MARK: - Passcode theme

struct PasscodeThemeWatchView: View {
    @State private var status = "Not scanned"
    @State private var busy = false
    @State private var hasBackup = false
    @State private var alertMessage: String?
    @State private var diagnostics = ""
    @State private var showImporter = false

    var body: some View {
        List {
            Section("TelephonyUI caches") {
                Text(status).font(.footnote)
                Text("Targets: TelephonyUI-8 / -9 / -10").font(.caption2).foregroundStyle(.secondary)
                Button("Scan cache") { Task { await inspect() } }
                    .disabled(busy)
            }
            Section {
                Button("Import ZIP / .passthm") { alertMessage = "Archive file picker is unavailable on watchOS." }
                    .disabled(true)
                Button("Restore original artwork", role: .destructive) { Task { await restore() } }
                    .disabled(busy || !hasBackup)
            }
            if !diagnostics.isEmpty {
                Section("Details") {
                    Text(diagnostics).font(.system(size: 9, design: .monospaced))
                }
            }
        }
        .navigationTitle("Passcode Theme")
        .task { await inspect() }
        .facetFileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.zip, UTType(filenameExtension: "passthm") ?? .data],
                      allowsMultipleSelection: false) { result in
            Task { await importTheme(result) }
        }
        .facetAlert(message: $alertMessage)
    }

    @MainActor
    private func inspect() async {
        busy = true
        defer { busy = false }
        do {
            let snapshot = try await Task.detached { try KeypadThemeStore.shared.inspect() }.value
            hasBackup = snapshot.hasBackup
            status = "\(snapshot.setCount) image set(s) · \(snapshot.targetCount) file(s)"
            diagnostics = snapshot.issues.isEmpty ? snapshot.directories.joined(separator: "\n") : snapshot.issues.joined(separator: "\n")
        } catch {
            status = "Scan failed"
            diagnostics = error.localizedDescription
        }
    }

    @MainActor
    private func importTheme(_ result: Result<[URL], Error>) async {
        guard case .success(let urls) = result, let url = urls.first else {
            if case .failure(let error) = result { alertMessage = error.localizedDescription }
            return
        }
        busy = true
        defer { busy = false }
        do {
            let digits = try await Task.detached(priority: .userInitiated) {
                try ThemeImages.importDigits(from: url)
            }.value
            let report = try await Task.detached(priority: .userInitiated) {
                try KeypadThemeStore.shared.apply(digits: digits)
            }.value
            diagnostics = "Applied \(report.fileCount) file(s)\n" + report.directories.joined(separator: "\n")
            alertMessage = "Passcode artwork was written and verified."
            await inspect()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    @MainActor
    private func restore() async {
        busy = true
        defer { busy = false }
        do {
            let report = try await Task.detached(priority: .userInitiated) {
                try KeypadThemeStore.shared.restore()
            }.value
            diagnostics = "Restored \(report.fileCount) file(s)\n" + report.skippedPaths.joined(separator: "\n")
            alertMessage = "Original passcode artwork restored."
            await inspect()
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}

// MARK: - Shared presentation helpers

private struct MechanismLogRows: View {
    let lines: [String]
    var body: some View {
        if !lines.isEmpty {
            Section("Last operation") {
                ForEach(Array(lines.suffix(8).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.system(size: 9, design: .monospaced))
                }
            }
        }
    }
}

private struct FacetOptionalAlert: ViewModifier {
    @Binding var message: String?
    func body(content: Content) -> some View {
        content.alert(Brand.name, isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK", role: .cancel) { message = nil }
        } message: {
            Text(message ?? "")
        }
    }
}

private extension View {
    func facetAlert(message: Binding<String?>) -> some View {
        modifier(FacetOptionalAlert(message: message))
    }
}
