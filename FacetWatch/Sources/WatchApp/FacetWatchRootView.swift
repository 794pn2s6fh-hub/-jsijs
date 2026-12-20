// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct FacetWatchRootView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Wallet") {
                    NavigationLink {
                        WalletCardWatchView()
                    } label: {
                        ToolLabel(title: "Wallet Card Face", subtitle: "Pass artwork, cache and backups", symbol: "creditcard")
                    }
                }
                Section("System") {
                    NavigationLink {
                        AirDropWatchView()
                    } label: {
                        ToolLabel(title: "AirDrop", subtitle: "Everyone timeout", symbol: "dot.radiowaves.left.and.right")
                    }
                    NavigationLink {
                        WatchPairingWatchView()
                    } label: {
                        ToolLabel(title: "Watch Pairing", subtitle: "NanoRegistry limits", symbol: "applewatch.radiowaves.left.and.right")
                    }
                    NavigationLink {
                        LiquidGlassWatchView()
                    } label: {
                        ToolLabel(title: "Liquid Glass", subtitle: "System appearance keys", symbol: "drop.halffull")
                    }
                    NavigationLink {
                        CarPlayWallpaperWatchView()
                    } label: {
                        ToolLabel(title: "CarPlay Wallpaper", subtitle: "CPBitmap cache replacement", symbol: "car.fill")
                    }
                    NavigationLink {
                        PasscodeThemeWatchView()
                    } label: {
                        ToolLabel(title: "Passcode Theme", subtitle: "TelephonyUI artwork", symbol: "circle.grid.3x3.fill")
                    }
                    NavigationLink {
                        IconThemeWatchView()
                    } label: {
                        ToolLabel(title: "Custom App Icons", subtitle: "WebClips and IconState", symbol: "app.dashed")
                    }
                    NavigationLink {
                        HomeOrganizerWatchView()
                    } label: {
                        ToolLabel(title: "AI Home Organizer", subtitle: "Sort, group and snapshots", symbol: "sparkles")
                    }
                    NavigationLink {
                        SystemTweaksWatchView()
                    } label: {
                        ToolLabel(title: "System Tweaks", subtitle: "Preference switches and Camera", symbol: "slider.horizontal.3")
                    }
                    NavigationLink {
                        StatusBarWatchView()
                    } label: {
                        ToolLabel(title: "Status Bar", subtitle: "Overrides and restore", symbol: "cellularbars")
                    }
                    NavigationLink {
                        CallTonesWatchView()
                    } label: {
                        ToolLabel(title: "Recording Tones", subtitle: "Silence / restore / lock", symbol: "waveform")
                    }
                    NavigationLink {
                        BadgesWatchView()
                    } label: {
                        ToolLabel(title: "App Badges", subtitle: "FrontBoard database", symbol: "app.badge")
                    }
                }
                Section("Facet") {
                    NavigationLink {
                        SettingsTransferWatchView()
                    } label: {
                        ToolLabel(title: "Transfer Settings", subtitle: "Portable settings JSON", symbol: "arrow.left.arrow.right")
                    }
                    NavigationLink {
                        WatchSessionLogView()
                    } label: {
                        ToolLabel(title: "Session Log", subtitle: "Mechanism diagnostics", symbol: "terminal")
                    }
                    NavigationLink {
                        WatchAboutView()
                    } label: {
                        ToolLabel(title: "About", subtitle: "Build and target", symbol: "info.circle")
                    }
                }
            }
            .navigationTitle("Facet")
        }
        .tint(.red)
    }
}

private struct ToolLabel: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.body, weight: .medium))
                Text(subtitle).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct WatchSessionLogView: View {
    @ObservedObject private var log = FacetLog.shared
    var body: some View {
        ScrollView {
            Text(log.lines.isEmpty ? "No activity yet." : log.text)
                .font(.system(size: 10, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Session Log")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Clear") { log.clear() }
            }
        }
    }
}

private struct WatchAboutView: View {
    var body: some View {
        List {
            LabeledContent("Version", value: Brand.version)
            LabeledContent("Build", value: Brand.build)
            LabeledContent("Device family", value: "Apple Watch")
            LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "-")
            LabeledContent("OS", value: ProcessInfo.processInfo.operatingSystemVersionString)
            Section {
                Text("This is a watch-only experiment. The original Facet file paths, preference domains, database queries, write routines, backups, and validation logic are retained in the mechanism layer.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("About Facet")
    }
}
