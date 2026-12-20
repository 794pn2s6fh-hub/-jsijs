// SPDX-License-Identifier: GPL-3.0-only
// watchOS equivalent of Facet's PNG import pipeline (ImageIO/CoreGraphics only).
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct IconImport: Identifiable {
    let id: String
    var title: String
    let png: Data

    static func read(_ urls: [URL], titles: [String: String]) throws -> [IconImport] {
        var seen = Set<String>()
        var icons: [IconImport] = []
        for url in urls {
            try Task.checkCancellation()
            let id = url.deletingPathExtension().lastPathComponent
            guard IconLayout.validBundleID(id), seen.insert(id.lowercased()).inserted else {
                throw IconThemeError.invalidInput(L("Invalid or duplicate Bundle ID") + " · " + id)
            }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let type = CGImageSourceGetType(source) as String?, type == UTType.png.identifier,
                  let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 512,
                  ] as CFDictionary),
                  let png = Skins.png(from: cg, size: CGSize(width: 256, height: 256)) else {
                throw IconThemeError.invalidInput(L("Cannot read PNG") + " · " + url.lastPathComponent)
            }
            icons.append(IconImport(id: id, title: titles[id] ?? IconThemeStore.friendlyName(for: id), png: png))
        }
        return icons
    }
}
