// SPDX-License-Identifier: GPL-3.0-only
//
//  WatchPairingTool.swift
//  Unlocks cross-version Apple Watch pairing via com.apple.NanoRegistry.plist
//  (verified in iOS 27 NRPairingCompatibilityVersionInfo: reads from "mobile"
//  CFPreferences with no internal-build gate).
//

import SwiftUI

@MainActor
final class WatchPairingModel: ObservableObject {
    nonisolated static let maxVerKey = "maxPairingCompatibilityVersion"
    nonisolated static let minVerKey = "minPairingCompatibilityVersion"
    nonisolated static let minChipVerKey = "minPairingCompatibilityVersionWithChipID"
    nonisolated static let minQuickSwitchKey = "minQuickSwitchCompatibilityVersion"
    nonisolated static let eolChipIDsKey = "IOS_PAIRING_EOL_MIN_PAIRING_COMPATIBILITY_VERSION_CHIPIDS"

    @Published var unlockNewerWatchOS = false
    @Published var maxVersion: Int = 37
    @Published var unlockLegacyWatches = false

    @Published var activeMaxVersion: Int?
    @Published var activeMinVersion: Int?
    @Published var hasBackup = false
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?

    private var baselineNewer = false
    private var baselineMaxVer = 37
    private var baselineLegacy = false

    var isDirty: Bool {
        unlockNewerWatchOS != baselineNewer
            || (unlockNewerWatchOS && maxVersion != baselineMaxVer)
            || unlockLegacyWatches != baselineLegacy
    }

    func load() async {
        let store = PlistStore.shared
        let snap = await Task.detached { () -> (Int?, Int?, String?, Bool) in
            let dict = store.dictionary(for: .nanoRegistry)
            let maxV = (dict[Self.maxVerKey] as? NSNumber)?.intValue
            let minV = (dict[Self.minVerKey] as? NSNumber)?.intValue
            let chips = dict[Self.eolChipIDsKey] as? String
            let bak = store.hasBackup(.nanoRegistry)
            return (maxV, minV, chips, bak)
        }.value

        activeMaxVersion = snap.0
        activeMinVersion = snap.1
        hasBackup = snap.3

        let newerOn = (snap.0 ?? 0) > 27
        let legacyOn = (snap.1 == 1) || (snap.2 == "")
        unlockNewerWatchOS = newerOn
        maxVersion = newerOn ? (snap.0 ?? 37) : 37
        unlockLegacyWatches = legacyOn

        baselineNewer = unlockNewerWatchOS
        baselineMaxVer = maxVersion
        baselineLegacy = unlockLegacyWatches
    }

    func apply() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Applying changes…")
        log = []
        let collector = LineCollector(tag: "nanoregistry")
        let wantNewer = unlockNewerWatchOS
        let targetMax = maxVersion
        let wantLegacy = unlockLegacyWatches
        let store = PlistStore.shared

        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var changes: [String: Any?] = [:]
                if wantNewer {
                    changes.updateValue(targetMax, forKey: Self.maxVerKey)
                } else {
                    changes.updateValue(nil, forKey: Self.maxVerKey)
                }

                if wantLegacy {
                    changes.updateValue(1, forKey: Self.minVerKey)
                    changes.updateValue(1, forKey: Self.minChipVerKey)
                    changes.updateValue(1, forKey: Self.minQuickSwitchKey)
                    changes.updateValue("", forKey: Self.eolChipIDsKey)
                } else {
                    changes.updateValue(nil, forKey: Self.minVerKey)
                    changes.updateValue(nil, forKey: Self.minChipVerKey)
                    changes.updateValue(nil, forKey: Self.minQuickSwitchKey)
                    changes.updateValue(nil, forKey: Self.eolChipIDsKey)
                }
                _ = try store.write(.nanoRegistry, changes: changes, log: { collector.add($0) })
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
            alertMessage = L("Watch pairing compatibility updated. Force-quit and reopen the Watch app to pair; if nanoregistryd already cached the old table since boot, restart your iPhone once.")
        case .failure(let error):
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func restoreOriginal() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring…")
        log = []
        let collector = LineCollector(tag: "nanoregistry")
        let store = PlistStore.shared
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                _ = try store.restore(.nanoRegistry, log: { collector.add($0) })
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
            alertMessage = L("Original Watch pairing settings restored. Restart your iPhone if nanoregistryd still holds the previous compatibility table in memory.")
        case .failure(let error):
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }
}
