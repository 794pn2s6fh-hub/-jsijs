// SPDX-License-Identifier: GPL-3.0-only
// Minimal watchOS logging host for Facet's unchanged mechanism models.

import Foundation
import SwiftUI


@MainActor
final class FacetLog: ObservableObject {
    static let shared = FacetLog()
    @Published private(set) var lines: [String] = []
    private let capacity = 1200

    private init() {}

    func append(_ text: String) {
        let stamp = Self.formatter.string(from: .now)
        let line = "[\(stamp)] \(text)"
        lines.append(line)
        if lines.count > capacity {
            lines.removeFirst(lines.count - capacity)
        }
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    func clear() { lines.removeAll() }
    var text: String { lines.joined(separator: "\n") }
}

final class LineCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private let tag: String

    init(tag: String = "facet") { self.tag = tag }

    func add(_ line: String) {
        lock.lock()
        lines.append(line)
        lock.unlock()
        NSLog("[Facet] %@", line)
        logFacet("[\(tag)] \(line)")
    }

    var snapshot: [String] {
        lock.lock()
        defer { lock.unlock() }
        return lines
    }
}

/// Thread-safe entry point for synchronous mechanisms that may run off the main actor.
func logFacet(_ text: String) {
    Task { @MainActor in
        FacetLog.shared.append(text)
    }
}
