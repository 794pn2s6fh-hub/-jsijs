// SPDX-License-Identifier: GPL-3.0-only
//
//  LiquidGlassTool.swift
//  Pure-hotd0g Liquid Glass customization via .GlobalPreferences.plist
//  (verified in iOS 27.0–27.3 SpringBoardFoundation, UIKitCore, and SwiftUICore).
//

import SwiftUI

struct LiquidGlassSwitch: Identifiable {
    let key: String
    let companionKeys: [String]
    let titleKey: String
    let detailKey: String
    var warningKey: String? = nil

    var id: String { key }
}

enum LiquidGlassCatalog {
    static let specularSwitches: [LiquidGlassSwitch] = [
        .init(key: "SBDisableDockSpecular", companionKeys: [],
              titleKey: "Remove Dock rim highlight only",
              detailKey: "Strips the bright specular border on the Home Screen Dock while keeping its translucent Liquid Glass refraction."),
        .init(key: "SBDisableFolderSpecular", companionKeys: [],
              titleKey: "Remove folder rim highlight only",
              detailKey: "Strips the specular highlight rim on Home Screen folders while keeping glass blur."),
        .init(key: "SBDisableWidgetSpecular", companionKeys: [],
              titleKey: "Remove widget rim highlight only",
              detailKey: "Strips the specular highlight rim around Home Screen widgets."),
        .init(key: "SBDisableSpecularEverywhere",
              companionKeys: ["SBDisableSpecularEverywhereUsingLSSAssertion"],
              titleKey: "Remove specular highlights everywhere",
              detailKey: "Suppresses Liquid Glass specular shine rims across all SpringBoard surfaces."),
        .init(key: "SBExcludeAllClearGlassShadows", companionKeys: [],
              titleKey: "Remove clear glass drop shadows",
              detailKey: "Removes the dark drop shadows behind clear Liquid Glass elements."),
    ]

    static let surfaceSwitches: [LiquidGlassSwitch] = [
        .init(key: "SBDisableGlassDock", companionKeys: [],
              titleKey: "Disable Liquid Glass Dock",
              detailKey: "Reverts the Home Screen Dock from Liquid Glass back to the classic frosted blur bar."),
        .init(key: "SBUseFlatIconsEverywhere", companionKeys: [],
              titleKey: "Flat Home Screen icons",
              detailKey: "Disables layered glass sheen on app icons across the Home Screen."),
        .init(key: "SBDisallowGlassLockScreen", companionKeys: [],
              titleKey: "Disable glass on Lock Screen",
              detailKey: "Turns off Liquid Glass styling across Lock Screen controls."),
        .init(key: "UISolariumForceFallback", companionKeys: ["SolariumForceFallback"],
              titleKey: "Frosted gray fallback material",
              detailKey: "Replaces refractive Liquid Glass surfaces with a solid translucent gray fallback."),
        .init(key: "com.apple.SwiftUI.DisableSolarium", companionKeys: [],
              titleKey: "Disable SwiftUI Liquid Glass globally",
              detailKey: "Reverts SwiftUI controls toward the iOS 18 non-glass appearance.",
              warningKey: "On iOS 27+, disabling Solarium globally can cause layout glitches in Control Center."),
    ]

    static let appSwitches: [LiquidGlassSwitch] = [
        .init(key: "com.apple.SwiftUI.IgnoreSolariumLinkedOnCheck", companionKeys: [],
              titleKey: "Force Liquid Glass on older apps",
              detailKey: "Skips the SDK linked-on check so apps built with older Xcode SDKs still get Liquid Glass bars and controls."),
        .init(key: "com.apple.SwiftUI.IgnoreSolariumOptOut", companionKeys: [],
              titleKey: "Override developer Liquid Glass opt-out",
              detailKey: "Forces Liquid Glass even in apps whose developers explicitly opted out via Info.plist."),
        .init(key: "com.apple.SwiftUI.IgnoreSolariumHardwareCheck", companionKeys: [],
              titleKey: "Ignore Liquid Glass hardware check",
              detailKey: "Bypasses device capability gating for SwiftUI Liquid Glass rendering."),
    ]

    static var allSwitches: [LiquidGlassSwitch] {
        specularSwitches + surfaceSwitches + appSwitches
    }
}

@MainActor
final class LiquidGlassModel: ObservableObject {
    nonisolated static let specularOpacityKey = "UISolariumFloatingContentViewSpecularHighlightOpacity"
    nonisolated static let borderOpacityKey = "UISolariumFloatingContentViewUnfocusedBorderOpacity"

    @Published var toggles: [String: Bool] = [:]
    @Published var customSpecularOpacity = false
    @Published var specularOpacity: Double = 0.10
    @Published var customBorderOpacity = false
    @Published var borderOpacity: Double = 0.05

    @Published var hasBackup = false
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?
    @Published var suggestRespring = false

    private var baselineToggles: [String: Bool] = [:]
    private var baselineCustomSpec = false
    private var baselineSpec: Double = 0.10
    private var baselineCustomBorder = false
    private var baselineBorder: Double = 0.05

    var isDirty: Bool {
        toggles != baselineToggles
            || customSpecularOpacity != baselineCustomSpec
            || (customSpecularOpacity && abs(specularOpacity - baselineSpec) > 0.001)
            || customBorderOpacity != baselineCustomBorder
            || (customBorderOpacity && abs(borderOpacity - baselineBorder) > 0.001)
    }

    func load() async {
        let store = PlistStore.shared
        let snap = await Task.detached { () -> ([String: Bool], Bool, Double, Bool, Double, Bool) in
            let dict = store.dictionary(for: .globalPreferences)
            var map: [String: Bool] = [:]
            for item in LiquidGlassCatalog.allSwitches {
                map[item.key] = (dict[item.key] as? NSNumber)?.boolValue == true
            }
            let specNum = dict[Self.specularOpacityKey] as? NSNumber
            let borderNum = dict[Self.borderOpacityKey] as? NSNumber
            let bak = store.hasBackup(.globalPreferences)
            return (
                map,
                specNum != nil,
                specNum?.doubleValue ?? 0.10,
                borderNum != nil,
                borderNum?.doubleValue ?? 0.05,
                bak
            )
        }.value

        toggles = snap.0
        baselineToggles = snap.0
        customSpecularOpacity = snap.1
        baselineCustomSpec = snap.1
        specularOpacity = snap.2
        baselineSpec = snap.2
        customBorderOpacity = snap.3
        baselineCustomBorder = snap.3
        borderOpacity = snap.4
        baselineBorder = snap.4
        hasBackup = snap.5
    }

    func apply() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Applying changes…")
        log = []
        let collector = LineCollector(tag: "liquidglass")
        let desiredToggles = toggles
        let baseToggles = baselineToggles
        let wantSpec = customSpecularOpacity
        let specVal = (specularOpacity * 100).rounded() / 100
        let wantBorder = customBorderOpacity
        let borderVal = (borderOpacity * 100).rounded() / 100
        let baseSpecOn = baselineCustomSpec
        let baseSpecVal = baselineSpec
        let baseBorderOn = baselineCustomBorder
        let baseBorderVal = baselineBorder
        let store = PlistStore.shared
        let alsoWriteSpringBoard = SBCatalog.springboardDomainWritable

        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var globalChanges: [String: Any?] = [:]
                var sbChanges: [String: Any?] = [:]

                for item in LiquidGlassCatalog.allSwitches where desiredToggles[item.key] != baseToggles[item.key] {
                    let isOn = desiredToggles[item.key] == true
                    let val: Any? = isOn ? true : nil
                    globalChanges.updateValue(val, forKey: item.key)
                    for extra in item.companionKeys {
                        globalChanges.updateValue(val, forKey: extra)
                    }
                    if alsoWriteSpringBoard && item.key.hasPrefix("SB") {
                        sbChanges.updateValue(val, forKey: item.key)
                        for extra in item.companionKeys where extra.hasPrefix("SB") {
                            sbChanges.updateValue(val, forKey: extra)
                        }
                    }
                }

                if wantSpec != baseSpecOn || (wantSpec && abs(specVal - baseSpecVal) > 0.001) {
                    globalChanges.updateValue(wantSpec ? specVal : nil, forKey: Self.specularOpacityKey)
                }
                if wantBorder != baseBorderOn || (wantBorder && abs(borderVal - baseBorderVal) > 0.001) {
                    globalChanges.updateValue(wantBorder ? borderVal : nil, forKey: Self.borderOpacityKey)
                }

                if !globalChanges.isEmpty {
                    _ = try store.write(.globalPreferences, changes: globalChanges, log: { collector.add($0) })
                }
                if !sbChanges.isEmpty {
                    _ = try store.write(.springboard, changes: sbChanges, log: { collector.add($0) })
                } else if !globalChanges.isEmpty {
                    store.flushPreferencesDaemon(for: .springboard)
                }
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
            suggestRespring = true
            alertMessage = L("Liquid Glass settings written. Refresh SpringBoard to apply Home Screen & Dock changes (reopen other apps to refresh their controls).")
        case .failure(let error):
            suggestRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func restoreOriginal() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring…")
        log = []
        let collector = LineCollector(tag: "liquidglass")
        let store = PlistStore.shared
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var reset: [String: Any?] = [:]
                for item in LiquidGlassCatalog.allSwitches {
                    reset.updateValue(nil, forKey: item.key)
                    for extra in item.companionKeys {
                        reset.updateValue(nil, forKey: extra)
                    }
                }
                reset.updateValue(nil, forKey: Self.specularOpacityKey)
                reset.updateValue(nil, forKey: Self.borderOpacityKey)
                _ = try store.write(.globalPreferences, changes: reset, log: { collector.add($0) })
                if SBCatalog.springboardDomainWritable {
                    let sbReset = reset.filter { $0.key.hasPrefix("SB") }
                    if !sbReset.isEmpty {
                        _ = try? store.write(.springboard, changes: sbReset, log: { collector.add($0) })
                    }
                } else {
                    store.flushPreferencesDaemon(for: .springboard)
                }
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
            suggestRespring = true
            alertMessage = L("Liquid Glass settings restored to defaults. Refresh SpringBoard to apply.")
        case .failure(let error):
            suggestRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }
}
