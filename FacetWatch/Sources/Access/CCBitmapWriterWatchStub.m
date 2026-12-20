// watchOS experimental stub for the iOS-private UIImage CPBitmap category.
// CarPlayWallpaperStore will fall back to its original CPBitmapTemplate renderer.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "CCBitmapWriter.h"

BOOL CCWriteCPBitmap(CGImageRef image, NSURL *path, NSError **error) {
    if (error) *error = [NSError errorWithDomain:@"CCBitmapWriter" code:3
        userInfo:@{NSLocalizedDescriptionKey: @"UIImage CPBitmap writer is not linked into the watchOS target."}];
    return NO;
}

CGImageRef CCCopyCPBitmapImage(NSURL *path, NSError **error) {
    if (error) *error = [NSError errorWithDomain:@"CCBitmapWriter" code:8
        userInfo:@{NSLocalizedDescriptionKey: @"UIImage CPBitmap reader is not linked into the watchOS target."}];
    return NULL;
}

BOOL CCBitmapWriterIsAvailable(void) { return NO; }
