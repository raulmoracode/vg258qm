// Runtime EDID override for Apple Silicon external displays.
//
// On Apple Silicon, file-based EDID override plists under /Library/Displays are
// ignored. This tool uses the private IOAVService API
// (IOAVServiceSetVirtualEDIDMode) to inject a custom EDID into the display's DCP
// service at runtime. The override is not persistent across reboots or cable
// reconnects; use the LaunchAgent scripts to reapply it automatically.
//
// Usage:
//   force_edid <edid.bin> [--dry-run]  apply EDID to displays with unreadable EDID
//   force_edid --reset [--dry-run]     restore the original EDID on external displays
//   force_edid --help                  show this help
#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>

typedef CFTypeRef IOAVServiceRef;
extern IOAVServiceRef IOAVServiceCreateWithService(CFAllocatorRef allocator, io_service_t service);
extern IOReturn IOAVServiceCopyEDID(IOAVServiceRef service, CFDataRef *edidData);
extern IOReturn IOAVServiceSetVirtualEDIDMode(IOAVServiceRef service, uint32_t mode, CFDataRef edidData);

static void printUsage(FILE *stream) {
    fprintf(stream,
            "Usage:\n"
            "  force_edid <edid.bin> [--dry-run]  apply EDID to external displays with unreadable or invalid EDID\n"
            "  force_edid --reset [--dry-run]     restore the original EDID on external displays\n"
            "  force_edid --help                  show this help\n");
}

static BOOL validEDID(CFDataRef data) {
    if (!data) return NO;
    CFIndex len = CFDataGetLength(data);
    if (len != 128 && len != 256) return NO;
    const UInt8 *b = CFDataGetBytePtr(data);
    unsigned vendor = ((unsigned)b[8] << 8) | b[9];
    unsigned product = ((unsigned)b[11] << 8) | b[10];
    if (vendor == 0 || product == 0) return NO;
    unsigned sum = 0;
    for (CFIndex i = 0; i < 128; i++) sum += b[i];
    if ((sum & 0xff) != 0) return NO;
    if (len == 256) {
        sum = 0;
        for (CFIndex i = 128; i < 256; i++) sum += b[i];
        if ((sum & 0xff) != 0) return NO;
    }
    return YES;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        BOOL reset = NO;
        BOOL dryRun = NO;
        NSString *edidPath = nil;

        for (int i = 1; i < argc; i++) {
            if (strcmp(argv[i], "--reset") == 0) {
                reset = YES;
            } else if (strcmp(argv[i], "--dry-run") == 0) {
                dryRun = YES;
            } else if (strcmp(argv[i], "--help") == 0 || strcmp(argv[i], "-h") == 0) {
                printUsage(stdout);
                return 0;
            } else if (argv[i][0] == '-') {
                fprintf(stderr, "Unknown option: %s\n", argv[i]);
                printUsage(stderr);
                return 2;
            } else if (edidPath) {
                fprintf(stderr, "Unexpected argument: %s\n", argv[i]);
                printUsage(stderr);
                return 2;
            } else {
                edidPath = [NSString stringWithUTF8String:argv[i]];
            }
        }

        NSData *edidData = nil;
        if (reset) {
            if (edidPath) {
                fprintf(stderr, "Usage error: --reset does not take an EDID file\n");
                printUsage(stderr);
                return 2;
            }
        } else {
            if (!edidPath) {
                printUsage(stderr);
                return 2;
            }
            edidData = [NSData dataWithContentsOfFile:edidPath];
            if (!edidData) {
                fprintf(stderr, "Cannot read EDID file: %s\n", [edidPath UTF8String]);
                return 1;
            }
            if (!validEDID((__bridge CFDataRef)edidData)) {
                fprintf(stderr, "Invalid EDID file (need 128/256 bytes with valid checksums and non-zero vendor/product)\n");
                return 1;
            }
            printf("Loaded EDID: %lu bytes from %s\n", (unsigned long)[edidData length], [edidPath UTF8String]);
        }

        io_iterator_t iterator = 0;
        kern_return_t kr = IOServiceGetMatchingServices(
            kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator);
        if (kr != KERN_SUCCESS) {
            fprintf(stderr, "Cannot find DCPAVServiceProxy services (kr=0x%x)\n", kr);
            return 1;
        }

        io_service_t service = 0;
        int changed = 0;
        int failures = 0;
        while ((service = IOIteratorNext(iterator)) != IO_OBJECT_NULL) {
            CFTypeRef location = IORegistryEntrySearchCFProperty(
                service, kIOServicePlane, CFSTR("Location"), kCFAllocatorDefault,
                kIORegistryIterateRecursively);
            NSString *loc = location ? (__bridge NSString *)location : nil;
            if (!loc || ![loc isEqualToString:@"External"]) {
                if (location) CFRelease(location);
                IOObjectRelease(service);
                continue;
            }

            char path[1024] = {0};
            IORegistryEntryGetPath(service, kIOServicePlane, path);
            printf("External display: %s\n", path);

            IOAVServiceRef av = IOAVServiceCreateWithService(kCFAllocatorDefault, service);
            if (!av) {
                fprintf(stderr, "  Cannot create IOAVService\n");
                failures++;
                if (location) CFRelease(location);
                IOObjectRelease(service);
                continue;
            }

            CFDataRef currentEDID = NULL;
            IOReturn readResult = IOAVServiceCopyEDID(av, &currentEDID);
            BOOL needsOverride = (readResult != kIOReturnSuccess) || !validEDID(currentEDID);
            printf("  Current EDID readable: %s (result=0x%x)\n", needsOverride ? "no" : "yes", readResult);
            if (currentEDID) CFRelease(currentEDID);

            if (reset) {
                printf("  Resetting to original EDID%s\n", dryRun ? " (dry-run)" : "");
                if (!dryRun) {
                    IOReturn r = IOAVServiceSetVirtualEDIDMode(av, 0, NULL);
                    printf("  Result: 0x%x\n", r);
                    if (r == kIOReturnSuccess) changed++;
                    else {
                        fprintf(stderr, "  Failed to reset EDID: 0x%x\n", r);
                        failures++;
                    }
                }
            } else if (needsOverride) {
                printf("  Applying custom EDID%s\n", dryRun ? " (dry-run)" : "");
                if (!dryRun) {
                    IOReturn r = IOAVServiceSetVirtualEDIDMode(av, 1, (__bridge CFDataRef)edidData);
                    printf("  Result: 0x%x\n", r);
                    if (r == kIOReturnSuccess) changed++;
                    else {
                        fprintf(stderr, "  Failed to apply EDID: 0x%x\n", r);
                        failures++;
                    }
                }
            } else {
                printf("  Skipping (already has a valid EDID)\n");
            }

            CFRelease(av);
            if (location) CFRelease(location);
            IOObjectRelease(service);
        }
        IOObjectRelease(iterator);

        if (dryRun) {
            printf("Dry run: nothing changed.\n");
        } else {
            printf("Displays updated: %d\n", changed);
            if (failures > 0) {
                fprintf(stderr, "Failures: %d\n", failures);
                return 1;
            }
        }
        return 0;
    }
}
