// Read-only probe: lists external DCPAVServiceProxy displays and the EDID
// each one currently exposes through the private IOAVService API.
#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>

typedef CFTypeRef IOAVServiceRef;
extern IOAVServiceRef IOAVServiceCreateWithService(CFAllocatorRef allocator, io_service_t service);
extern IOReturn IOAVServiceCopyEDID(IOAVServiceRef service, CFDataRef *edidData);

static void printEDID(CFDataRef data) {
    if (!data) {
        printf("  EDID: (null)\n");
        return;
    }
    CFIndex len = CFDataGetLength(data);
    const UInt8 *b = CFDataGetBytePtr(data);
    printf("  EDID: %ld bytes", (long)len);
    if (len >= 128) {
        unsigned vendor = ((unsigned)b[8] << 8) | b[9];
        unsigned product = ((unsigned)b[11] << 8) | b[10];
        printf(" vendor=0x%04x product=0x%04x name=%.13s", vendor, product, (const char *)&b[95]);
    }
    printf("\n  hex: ");
    for (CFIndex i = 0; i < len && i < 32; i++) printf("%02x", b[i]);
    printf("\n");
}

int main(void) {
    @autoreleasepool {
        io_iterator_t iterator = 0;
        kern_return_t kr = IOServiceGetMatchingServices(
            kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator);
        if (kr != KERN_SUCCESS) {
            fprintf(stderr, "Cannot find DCPAVServiceProxy services (kr=0x%x)\n", kr);
            return 1;
        }

        io_service_t service = 0;
        while ((service = IOIteratorNext(iterator)) != IO_OBJECT_NULL) {
            CFTypeRef location = IORegistryEntrySearchCFProperty(
                service, kIOServicePlane, CFSTR("Location"), kCFAllocatorDefault,
                kIORegistryIterateRecursively);
            char path[1024] = {0};
            IORegistryEntryGetPath(service, kIOServicePlane, path);
            NSString *loc = location ? (__bridge NSString *)location : nil;
            printf("Service: %s\n  Location=%s\n", path, loc ? [loc UTF8String] : "(null)");

            if (loc && [loc isEqualToString:@"External"]) {
                IOAVServiceRef av = IOAVServiceCreateWithService(kCFAllocatorDefault, service);
                if (!av) {
                    fprintf(stderr, "  Error: Cannot create IOAVService\n");
                } else {
                    CFDataRef edid = NULL;
                    IOReturn result = IOAVServiceCopyEDID(av, &edid);
                    printf("  IOAVServiceCopyEDID: 0x%x\n", result);
                    printEDID(edid);
                    if (edid) CFRelease(edid);
                    CFRelease(av);
                }
            }
            if (location) CFRelease(location);
            IOObjectRelease(service);
        }
        IOObjectRelease(iterator);
    }
    return 0;
}
