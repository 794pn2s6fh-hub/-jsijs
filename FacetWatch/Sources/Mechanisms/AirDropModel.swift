// SPDX-License-Identifier: GPL-3.0-only
//
//  AirDropTool.swift
//  Removes the 10-minute "Everyone" timeout on AirDrop across all regions
//  (including CN / GreenTea devices) by setting OverrideTimeLimitEveryoneMode
//  in com.apple.sharingd.plist (_SFDeviceTimeLimitEveryoneMode in Sharing).
//

import SwiftUI

@MainActor
final class AirDropModel: ObservableObject {
    nonisolated static let overrideKey = "OverrideTimeLimitEveryoneMode"
    nonisolated static let discoverableKey = "DiscoverableMode"

    @Published var unlimitedEveryone = false
    @Published var setEveryoneNow = false
    @Published var currentDiscoverable = ""
    @Published var diskUnlimited = false
    @Published var hasBackup = false
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?

    private var baselineUnlimited = false
    private var baselineSetEveryone = false

    var isDirty: Bool {
        unlimitedEveryone != baselineUnlimited || (unlimitedEveryone && setEveryoneNow != baselineSetEveryone)
    }

    func load() async {
        let store = PlistStore.shared
        let snap = await Task.detached { () -> (Bool, String, Bool) in
            let dict = store.dictionary(for: .sharingd)
            let unlim = (dict[Self.overrideKey] as? NSNumber)?.boolValue == true
            let mode = (dict[Self.discoverableKey] as? String) ?? ""
            let bak = store.hasBackup(.sharingd)
            return (unlim, mode, bak)
        }.value
        diskUnlimited = snap.0
        unlimitedEveryone = snap.0
        baselineUnlimited = snap.0
        currentDiscoverable = snap.1
        setEveryoneNow = (snap.1 == "Everyone")
        baselineSetEveryone = setEveryoneNow
        hasBackup = snap.2
    }

    func apply() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Applying changes…")
        log = []
        let collector = LineCollector(tag: "airdrop")
        let wantUnlimited = unlimitedEveryone
        let wantEveryoneMode = unlimitedEveryone && setEveryoneNow
        let prevEveryoneMode = baselineSetEveryone
        let store = PlistStore.shared

        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var changes: [String: Any?] = [:]
                if wantUnlimited {
                    changes.updateValue(true, forKey: Self.overrideKey)
                    if wantEveryoneMode {
                        changes.updateValue("Everyone", forKey: Self.discoverableKey)
                    }
                } else {
                    changes.updateValue(nil, forKey: Self.overrideKey)
                    if prevEveryoneMode && !wantEveryoneMode {
                        // Leave user's current DiscoverableMode untouched when turning off override
                    }
                }
                _ = try store.write(.sharingd, changes: changes, log: { collector.add($0) })
                return .success(())
            } catch {
                collector.add("[Err] \(error.localizedDescription)")
                return .failure(error)
            }
        }.value

        busy = false
        log = collector.snapshot
        await load()
        switch result {
        case .success:
            alertMessage = L("AirDrop settings applied and active immediately — no reboot or respring is needed.")
        case .failure(let error):
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func restoreOriginal() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring…")
        log = []
        let collector = LineCollector(tag: "airdrop")
        let store = PlistStore.shared
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                _ = try store.restore(.sharingd, log: { collector.add($0) })
                return .success(())
            } catch {
                collector.add("[Err] \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        await load()
        switch result {
        case .success:
            alertMessage = L("Original AirDrop settings restored and active immediately.")
        case .failure(let error):
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }
}
