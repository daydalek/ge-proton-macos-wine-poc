/* SPDX-License-Identifier: LGPL-2.1-or-later */
/* Window-free state-machine regression. MetalFX is a controlled test double
 * here; Real-CUGAN uses the actual native library and official CPU model. */
#import "cocoa_upscaler.h"
#include <assert.h>
#include "wine_gdi_exclusions.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

@implementation WineSpatialScaler
+ (BOOL) enabled { return YES; }
- (CGImageRef) copyScaledImage:(CGImageRef)image width:(NSUInteger)width height:(NSUInteger)height
{
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef testBitmap = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
        kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    assert(testBitmap);
    CGContextDrawImage(testBitmap, CGRectMake(0, 0, width, height), image);
    CGImageRef result = CGBitmapContextCreateImage(testBitmap);
    CGContextRelease(testBitmap);
    return result;
}
@end

static double testClock = 10;
@interface ClockUpscaler : WineGDIUpscaler
@end
@implementation ClockUpscaler
- (NSTimeInterval) frameTime { return testClock; }
@end

static CGImageRef make_image(unsigned width, unsigned height, BOOL changed)
{
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef bitmap = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
        kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    assert(bitmap);
    unsigned char *pixels = CGBitmapContextGetData(bitmap);
    for (unsigned y = 0; y < height; ++y)
        for (unsigned x = 0; x < width; ++x)
        {
            unsigned char *p = pixels + (y * width + x) * 4;
            p[0] = 50; p[1] = 110; p[2] = 180; p[3] = 255;
        }
    if (changed) pixels[((size_t)width * height - 1) * 4] ^= 1;
    CGImageRef image = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap);
    return image;
}

/* Seed a visibly distinct completed neural image and keep the worker busy.
 * This tests presentation independently of model quality and inference time. */
@interface CompositeUpscaler : WineGDIUpscaler
- (void) seed:(CGImageRef)source width:(NSUInteger)width height:(NSUInteger)height;
@end
@implementation CompositeUpscaler
- (void) seed:(CGImageRef)source width:(NSUInteger)width height:(NSUInteger)height
{
    NSUInteger iw = CGImageGetWidth(source), ih = CGImageGetHeight(source);
    NSMutableData *pixels = [NSMutableData dataWithLength:iw * ih * 4];
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef bitmap = CGBitmapContextCreate(pixels.mutableBytes, iw, ih, 8, iw * 4, space,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGContextDrawImage(bitmap, CGRectMake(0, 0, iw, ih), source);
    resultInput = [pixels copy];
    CGContextRelease(bitmap);
    bitmap = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
        kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    unsigned char *bytes = CGBitmapContextGetData(bitmap);
    for (NSUInteger i = 0; i < width * height; ++i)
    { bytes[i*4] = 200; bytes[i*4+1] = 100; bytes[i*4+2] = 20; bytes[i*4+3] = 255; }
    result = CGBitmapContextCreateImage(bitmap);
    CGContextRelease(bitmap); CGColorSpaceRelease(space);
    resultWidth = iw; resultHeight = ih;
    resultOutputWidth = width; resultOutputHeight = height;
    inFlight = YES;
}
@end

@interface WineGDIRegionPicker : NSView
- (id)initWithImage:(CGImageRef)image profile:(NSString *)path;
- (NSRect)imageRect;
+ (BOOL)shouldOfferForImage:(CGImageRef)image profile:(NSString *)file;
- (void)save:(id)sender;
@end

static void test_region_picker(void)
{
    [NSApplication sharedApplication];
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *path = [directory stringByAppendingPathComponent:@"game.regions"];
    setenv("WINE_GDI_UPSCALER_EXCLUDE_PROFILE", path.fileSystemRepresentation, 1);
    setenv("WINE_GDI_UPSCALER_PICK", "testrequest", 1);
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1000,800)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    CGImageRef image = make_image(1280,720,NO);
    WineGDIRegionPicker *picker = [[WineGDIRegionPicker alloc] initWithImage:image profile:path];
    picker.frame = window.contentView.bounds; [window.contentView addSubview:picker];
    NSRect rect = [picker imageRect];
    NSPoint start = [picker convertPoint:NSMakePoint(rect.origin.x+rect.size.width*0.1,
        rect.origin.y+rect.size.height*0.6) toView:nil];
    NSPoint end = [picker convertPoint:NSMakePoint(rect.origin.x+rect.size.width*0.9,
        rect.origin.y+rect.size.height*0.9) toView:nil];
    NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:start modifierFlags:0
        timestamp:1 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1];
    NSEvent *up = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp location:end modifierFlags:0
        timestamp:2 windowNumber:window.windowNumber context:nil eventNumber:2 clickCount:1 pressure:0];
    [picker mouseDown:down]; [picker mouseUp:up];
    const char *preview = getenv("WGDI_PICKER_PREVIEW");
    if (preview) {
        NSBitmapImageRep *rep = [picker bitmapImageRepForCachingDisplayInRect:picker.bounds];
        [picker cacheDisplayInRect:picker.bounds toBitmapImageRep:rep];
        [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
            writeToFile:[NSString stringWithUTF8String:preview] atomically:YES];
    }
    [picker save:nil];
    assert([[NSFileManager defaultManager] fileExistsAtPath:path]);
    struct wgdi_exclusions mask;
    assert(wgdi_load_exclusions(&mask,1280,720) && mask.count==1);
    struct wgdi_exclusion original=mask.rects[0];
    assert(original.x>=127 && original.x<=129 && original.y>=431 && original.y<=433);
    assert(wgdi_load_exclusions(&mask,2560,1440) && mask.count==1);
    assert(abs((int)mask.rects[0].x-(int)original.x*2)<=1);
    assert(abs((int)mask.rects[0].height-(int)original.height*2)<=2);
    assert(![WineGDIRegionPicker shouldOfferForImage:image profile:path]);
    CGImageRef sameAspect = make_image(640,360,NO), changedAspect = make_image(640,480,NO);
    assert(![WineGDIRegionPicker shouldOfferForImage:sameAspect profile:path]);
    assert(![WineGDIRegionPicker shouldOfferForImage:changedAspect profile:path]);
    CGImageRelease(sameAspect); CGImageRelease(changedAspect);
    setenv("WINE_GDI_UPSCALER_PICK","newrequest",1);
    assert([WineGDIRegionPicker shouldOfferForImage:image profile:path]);
    setenv("WINE_GDI_UPSCALER_PICK","off",1);
    assert(wgdi_load_exclusions(&mask,1280,720) && !mask.count);
    [picker release]; [window release]; CGImageRelease(image);
    [[NSFileManager defaultManager] removeItemAtPath:directory error:NULL];
}

static void test_exclusion(void)
{
    CompositeUpscaler *upscaler = [[CompositeUpscaler alloc] init];
    CGImageRef first = make_image(256, 192, NO);
    [upscaler seed:first width:512 height:384];
    // Exact neural-cache hit must still apply the exclusion mask.
    CGImageRef masked = [upscaler copyScaledImage:first width:512 height:384 needsDisplay:nil];
    assert(masked);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef bitmap = CGBitmapContextCreate(NULL,512,384,8,512*4,space,
        kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    CGContextDrawImage(bitmap,CGRectMake(0,0,512,384),masked);
    const unsigned char *bytes=CGBitmapContextGetData(bitmap);
    assert(bytes[(8*512+8)*4] == 50);
    assert(bytes[(200*512+200)*4] == 200);
    CGImageRelease(masked); CGContextRelease(bitmap); CGColorSpaceRelease(space);
    CGImageRelease(first); [upscaler release];
}

static void test_composite(void)
{
    for (unsigned fractional = 0; fractional < 2; ++fractional)
    {
        unsigned width = 512 - fractional, height = 384 - fractional;
        CompositeUpscaler *upscaler = [[CompositeUpscaler alloc] init];
        CGImageRef first = make_image(256, 192, NO), changed = make_image(256, 192, YES);
        [upscaler seed:first width:width height:height];
        CGImageRef composite = [upscaler copyScaledImage:changed width:width height:height needsDisplay:nil];
        assert(composite);
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef bitmap = CGBitmapContextCreate(NULL, width, height, 8, width * 4, space,
            kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
        CGContextDrawImage(bitmap, CGRectMake(0, 0, width, height), composite);
        const unsigned char *bytes = CGBitmapContextGetData(bitmap);
        // A stable distant patch retains neural pixels during active inference.
        assert(bytes[(16 * width + 16) * 4] == 200);
        // Changed patch displays the current frame immediately.
        assert(bytes[((height - 1) * width + width - 1) * 4] < 60);
        assert(upscaler.neuralInferenceCount == 0);
        CGContextRelease(bitmap); CGColorSpaceRelease(space); CGImageRelease(composite);
        // Reverting to the completed source restores the complete neural result.
        composite = [upscaler copyScaledImage:first width:width height:height needsDisplay:nil];
        assert(composite); CGImageRelease(composite);
        CGImageRelease(first); CGImageRelease(changed); [upscaler release];
    }
}

static void wait_callbacks(NSUInteger *count, NSUInteger target)
{
    CFAbsoluteTime deadline = CFAbsoluteTimeGetCurrent() + 10;
    while (*count < target && CFAbsoluteTimeGetCurrent() < deadline)
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];
    assert(*count >= target);
}

static void test_fast_cache(void)
{
    WineGDIUpscaler *upscaler = [[WineGDIUpscaler alloc] init];
    CGImageRef first = make_image(24, 24, NO);
    CGImageRef changed = make_image(24, 24, YES);
    CGImageRef scaled = [upscaler copyScaledImage:first width:64 height:64 needsDisplay:nil];
    assert(scaled);
    CGImageRelease(scaled);
    for (unsigned i = 0; i < 100; ++i)
    {
        scaled = [upscaler copyScaledImage:first width:64 height:64 needsDisplay:nil];
        assert(scaled); CGImageRelease(scaled);
    }
    assert(upscaler.fastInferenceCount == 1 && upscaler.cacheHitCount == 100);
    scaled = [upscaler copyScaledImage:changed width:64 height:64 needsDisplay:nil];
    assert(scaled); CGImageRelease(scaled);
    assert(upscaler.fastInferenceCount == 2);
    CGImageRef shape = make_image(18, 32, NO);
    scaled = [upscaler copyScaledImage:shape width:64 height:64 needsDisplay:nil];
    assert(scaled); CGImageRelease(scaled);
    /* Identical byte count and output shape, different input geometry. */
    scaled = [upscaler copyScaledImage:first width:64 height:64 needsDisplay:nil];
    assert(scaled); CGImageRelease(scaled);
    assert(upscaler.fastInferenceCount == 4);
    assert(![upscaler copyScaledImage:first width:24 height:24 needsDisplay:nil]);
    CGImageRelease(first); CGImageRelease(changed); CGImageRelease(shape);
    [upscaler release];
}

static void test_neural_cache(void)
{
    WineGDIUpscaler *upscaler = [[WineGDIUpscaler alloc] init];
    __block NSUInteger callbacks = 0;
    void (^redraw)(void) = ^{ ++callbacks; };
    CGImageRef first = make_image(24, 24, NO), changed = make_image(24, 24, YES);
    assert(![upscaler copyScaledImage:first width:48 height:48 needsDisplay:redraw]);
    for (unsigned i = 0; i < 100; ++i)
        assert(![upscaler copyScaledImage:first width:48 height:48 needsDisplay:redraw]);
    assert(![upscaler copyScaledImage:changed width:48 height:48 needsDisplay:redraw]);
    assert(upscaler.neuralInferenceCount == 1);
    wait_callbacks(&callbacks, 1);
    /* Completed first-frame inference stays hidden for the changed frame. */
    assert(![upscaler copyScaledImage:changed width:48 height:48 needsDisplay:redraw]);
    assert(upscaler.neuralInferenceCount == 2);
    wait_callbacks(&callbacks, 2);
    for (unsigned i = 0; i < 100; ++i)
    {
        CGImageRef scaled = [upscaler copyScaledImage:changed width:48 height:48 needsDisplay:redraw];
        assert(scaled); CGImageRelease(scaled);
    }
    assert(upscaler.neuralInferenceCount == 2 && upscaler.cacheHitCount == 100);
    assert(![upscaler copyScaledImage:changed width:47 height:47 needsDisplay:redraw]);
    wait_callbacks(&callbacks, 3);
    CGImageRef resizedOutput = [upscaler copyScaledImage:changed width:47 height:47 needsDisplay:redraw];
    assert(resizedOutput && CGImageGetWidth(resizedOutput) == 47);
    CGImageRelease(resizedOutput);
    CGImageRef resized = make_image(23, 25, NO);
    assert(![upscaler copyScaledImage:resized width:46 height:50 needsDisplay:redraw]);
    wait_callbacks(&callbacks, 4);
    CGImageRef scaled = [upscaler copyScaledImage:resized width:46 height:50 needsDisplay:redraw];
    assert(scaled && CGImageGetWidth(scaled) == 46 && CGImageGetHeight(scaled) == 50);
    CGImageRelease(scaled);
    CGImageRelease(first); CGImageRelease(changed); CGImageRelease(resized);
    [upscaler release];
}

static void test_adaptive(void)
{
    ClockUpscaler *upscaler = [[ClockUpscaler alloc] init];
    __block NSUInteger callbacks = 0;
    CGImageRef first = make_image(24, 24, NO), changed = make_image(24, 24, YES);
    CGImageRef scaled = [upscaler copyScaledImage:first width:48 height:48 needsDisplay:nil];
    assert(scaled); CGImageRelease(scaled);
    assert(upscaler.neuralInferenceCount == 0 && upscaler.fastInferenceCount == 1);
    testClock = 10.3;
    scaled = [upscaler copyScaledImage:first width:48 height:48 needsDisplay:^{ ++callbacks; }];
    assert(scaled); CGImageRelease(scaled);
    assert(upscaler.neuralInferenceCount == 1);
    testClock = 10.31;
    scaled = [upscaler copyScaledImage:changed width:48 height:48 needsDisplay:nil];
    assert(scaled); CGImageRelease(scaled);
    assert(upscaler.fastInferenceCount == 2 && upscaler.neuralInferenceCount == 1);
    wait_callbacks(&callbacks, 1);
    testClock = 10.4;
    scaled = [upscaler copyScaledImage:changed width:48 height:48 needsDisplay:^{ ++callbacks; }];
    assert(scaled); CGImageRelease(scaled);
    assert(upscaler.neuralInferenceCount == 2);
    testClock = 10.6;
    scaled = [upscaler copyScaledImage:changed width:48 height:48 needsDisplay:^{ ++callbacks; }];
    assert(scaled); CGImageRelease(scaled);
    assert(upscaler.neuralInferenceCount == 2);
    wait_callbacks(&callbacks, 2);
    for (unsigned i = 0; i < 100; ++i)
    {
        scaled = [upscaler copyScaledImage:changed width:48 height:48 needsDisplay:nil];
        assert(scaled); CGImageRelease(scaled);
    }
    assert(upscaler.neuralInferenceCount == 2 && upscaler.fastInferenceCount == 2);
    CGImageRelease(first); CGImageRelease(changed);
    [upscaler release];

    /* A static GDI window still receives a timer-driven redraw when it stops
     * painting. This check uses the actual monotonic clock and main queue. */
    WineGDIUpscaler *timer = [[WineGDIUpscaler alloc] init];
    first = make_image(24, 24, NO);
    callbacks = 0;
    scaled = [timer copyScaledImage:first width:48 height:48 needsDisplay:^{ ++callbacks; }];
    assert(scaled); CGImageRelease(scaled);
    wait_callbacks(&callbacks, 1);
    scaled = [timer copyScaledImage:first width:48 height:48 needsDisplay:^{ ++callbacks; }];
    assert(scaled); CGImageRelease(scaled);
    assert(timer.neuralInferenceCount == 1);
    wait_callbacks(&callbacks, 2);
    scaled = [timer copyScaledImage:first width:48 height:48 needsDisplay:nil];
    assert(scaled); CGImageRelease(scaled);
    assert(timer.neuralInferenceCount == 1);
    CGImageRelease(first);
    [timer release];

    ClockUpscaler *animated = [[ClockUpscaler alloc] init];
    for (unsigned i = 0; i < 100; ++i)
    {
        testClock = 20 + i * 0.01;
        first = make_image(24, 24, i % 2);
        scaled = [animated copyScaledImage:first width:48 height:48 needsDisplay:nil];
        assert(scaled); CGImageRelease(scaled); CGImageRelease(first);
    }
    assert(animated.neuralInferenceCount == 0 && animated.fastInferenceCount == 100);
    [animated release];
}

static void test_missing_backend(BOOL adaptive)
{
    ClockUpscaler *upscaler = [[ClockUpscaler alloc] init];
    CGImageRef first = make_image(24, 24, NO);
    __block NSUInteger callbacks = 0;
    void (^firstRedraw)(void) = nil;
    if (!adaptive) firstRedraw = ^{ ++callbacks; };
    CGImageRef scaled = [upscaler copyScaledImage:first width:48 height:48 needsDisplay:firstRedraw];
    if (adaptive) { assert(scaled); CGImageRelease(scaled); testClock = 11; }
    else assert(!scaled);
    if (adaptive)
    {
        scaled = [upscaler copyScaledImage:first width:48 height:48 needsDisplay:^{ ++callbacks; }];
        assert(scaled); CGImageRelease(scaled);
        wait_callbacks(&callbacks, 1);
    }
    else
    {
        wait_callbacks(&callbacks, 1);
    }
    for (unsigned i = 0; i < 100; ++i)
    {
        scaled = [upscaler copyScaledImage:first width:48 height:48 needsDisplay:nil];
        if (adaptive) { assert(scaled); CGImageRelease(scaled); }
        else assert(!scaled);
    }
    assert(upscaler.neuralInferenceCount == 1);
    CGImageRelease(first);
    [upscaler release];
}

int main(int argc, const char **argv)
{
    @autoreleasepool
    {
        assert(argc == 2);
        if (!strcmp(argv[1], "disabled")) assert(![WineGDIUpscaler enabled]);
        else if (!strcmp(argv[1], "picker")) test_region_picker();
        else if (!strcmp(argv[1], "exclusion")) test_exclusion();
        else if (!strcmp(argv[1], "composite")) test_composite();
        else if (!strcmp(argv[1], "fast")) test_fast_cache();
        else if (!strcmp(argv[1], "neural")) test_neural_cache();
        else if (!strcmp(argv[1], "adaptive")) test_adaptive();
        else if (!strcmp(argv[1], "failure")) test_missing_backend(NO);
        else if (!strcmp(argv[1], "adaptive-failure")) test_missing_backend(YES);
        else assert(0);
        puts("PASS: GDI frame cache and presentation policy");
    }
}
