// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

@main
struct FacetWatchApp: App {
    init() {
        Hotd0g.consumeSavedTokens()
        Hotd0g.installLogger()
        logFacet("[app] Facet Watch \(Brand.version) · watchOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
    }

    var body: some Scene {
        WindowGroup {
            FacetWatchRootView()
        }
    }
}
