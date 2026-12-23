// kfd27_support.m — symbols expected by the copied Xen0n kernel modules.
//
// gpu_kptr.m was copied verbatim from Xen0n and calls
// isurf_prim_kaslr_kbase_unslid(). The full isurf_primitive.m pulls in a large
// unrelated research surface, so this file provides only the documented
// chip-family fallback from that module. It returns the unslid base; the GPU
// stage supplies the slide when its OOB read succeeds.

#import <Foundation/Foundation.h>
#include <sys/sysctl.h>
#include <string.h>
#include "isurf_primitive.h"

uint64_t isurf_prim_kaslr_kbase_unslid(void) {
    char machine[64] = {0};
    size_t size = sizeof(machine);
    if (sysctlbyname("hw.machine", machine, &size, NULL, 0) != 0) {
        return 0;
    }

    // iPhone 16e is A18 despite the 17,5 model identifier. Xen0n records this
    // beta-3 unslid base separately from the generic A18 table entry.
    if (strcmp(machine, "iPhone17,5") == 0) {
        return 0xfffffff008458000ULL;
    }
    // A19 / A19 Pro (iPhone 17, 17 Plus, 17 Pro, 17 Pro Max).
    if (strncmp(machine, "iPhone17,", 9) == 0) {
        return 0xfffffff021148000ULL;
    }
    // A18 / A18 Pro.
    if (strncmp(machine, "iPhone16,", 9) == 0) {
        return 0xfffffff021004000ULL;
    }
    // A15 / A16 / A17 Pro family.
    if (strncmp(machine, "iPhone14,", 9) == 0 ||
        strncmp(machine, "iPhone15,", 9) == 0) {
        return 0xfffffff007004000ULL;
    }
    return 0;
}
