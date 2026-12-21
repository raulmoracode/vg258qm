// Lists online displays and every mode CoreGraphics reports for each one.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

int main(void) {
    @autoreleasepool {
        CGDirectDisplayID displays[16];
        uint32_t count = 0;
        CGGetOnlineDisplayList(16, displays, &count);
        for (uint32_t i = 0; i < count; i++) {
            CGDirectDisplayID d = displays[i];
            CGDisplayModeRef current = CGDisplayCopyDisplayMode(d);
            printf("Display %u: vendor=0x%x model=0x%x serial=%u builtin=%d main=%d current=%zux%zu@%.2f\n",
                   d, CGDisplayVendorNumber(d), CGDisplayModelNumber(d), CGDisplaySerialNumber(d),
                   CGDisplayIsBuiltin(d), CGDisplayIsMain(d),
                   current ? CGDisplayModeGetWidth(current) : (size_t)0,
                   current ? CGDisplayModeGetHeight(current) : (size_t)0,
                   current ? CGDisplayModeGetRefreshRate(current) : 0.0);
            if (current) CFRelease(current);

            CFArrayRef modes = CGDisplayCopyAllDisplayModes(d, NULL);
            if (modes) {
                CFIndex n = CFArrayGetCount(modes);
                for (CFIndex j = 0; j < n; j++) {
                    CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, j);
                    CFStringRef enc = CGDisplayModeCopyPixelEncoding(m);
                    printf("  %zux%zu (pixels %zux%zu) @ %.2f Hz enc=%s%s\n",
                           CGDisplayModeGetWidth(m), CGDisplayModeGetHeight(m),
                           CGDisplayModeGetPixelWidth(m), CGDisplayModeGetPixelHeight(m),
                           CGDisplayModeGetRefreshRate(m),
                           enc ? [(__bridge NSString *)enc UTF8String] : "?",
                           (CGDisplayModeGetIOFlags(m) & kDisplayModeSafeFlag) ? "" : " unsafe");
                    if (enc) CFRelease(enc);
                }
                CFRelease(modes);
            }
        }
    }
    return 0;
}
