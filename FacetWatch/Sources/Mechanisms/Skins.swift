// SPDX-License-Identifier: GPL-3.0-only
// watchOS CoreGraphics implementation of Facet's card-art renderer.
// Dimensions, aspect-fill crop, PNG/PDF formats and card filename plan match the iOS implementation.

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

#if canImport(CoreFoundation)
import CoreFoundation
#endif

enum Skins {
    static let cardSize = CGSize(width: 1536, height: 969)

    static func pngImage(from image: CGImage, size: CGSize) -> CGImage? {
        guard image.width > 0, image.height > 0, size.width > 0, size.height > 0 else { return image }
        let width = max(1, Int(size.width.rounded()))
        let height = max(1, Int(size.height.rounded()))
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
            return nil
        }
        context.interpolationQuality = .high
        let scale = max(size.width / CGFloat(image.width), size.height / CGFloat(image.height))
        let drawSize = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        let origin = CGPoint(x: (size.width - drawSize.width) / 2, y: (size.height - drawSize.height) / 2)
        context.draw(image, in: CGRect(origin: origin, size: drawSize))
        return context.makeImage()
    }

    static func png(from image: CGImage, size: CGSize) -> Data? {
        guard let rendered = pngImage(from: image, size: size) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, rendered, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    static func pdf(from image: CGImage, size: CGSize = cardSize) -> Data {
        let out = NSMutableData()
        var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: out as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        context.beginPDFPage(nil)
        context.interpolationQuality = .high
        context.draw(image, in: box)
        context.endPDFPage()
        context.closePDF()
        return out as Data
    }

    static func image(fromArt data: Data) -> CGImage? {
        if let source = CGImageSourceCreateWithData(data as CFData, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) {
            return image
        }
        guard let provider = CGDataProvider(data: data as CFData),
              let document = CGPDFDocument(provider), let page = document.page(at: 1) else { return nil }
        let rect = page.getBoxRect(.mediaBox)
        guard rect.width > 0, rect.height > 0 else { return nil }
        let width = max(1, Int(rect.width.rounded()))
        let height = max(1, Int(rect.height.rounded()))
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.drawPDFPage(page)
        return context.makeImage()
    }

    static func thumbnail(fromImage image: CGImage, maxDimension: CGFloat = 480) -> Data? {
        let longest = CGFloat(max(image.width, image.height))
        let scale = min(1, maxDimension / longest)
        let size = CGSize(width: max(1, floor(CGFloat(image.width) * scale)),
                          height: max(1, floor(CGFloat(image.height) * scale)))
        return png(from: image, size: size)
    }
}
