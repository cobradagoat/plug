//
//  Thread.h
//  Cyanide
//
//  Created by seo on 4/4/26.
//

#import <stdbool.h>
#import <stdint.h>

#import "RemoteCall.h"

// iOS 27 checked primitives (Thread.m): double-read verify for reads, read-back
// verify for writes; u32 write is an 8-byte aligned RMW (adjacent 4 bytes kept).
bool thread_read64_checked(uint64_t addr, uint64_t *out);
bool thread_write64_checked(uint64_t addr, uint64_t value);
bool thread_read_u32_checked(uint64_t addr, uint32_t *out);
bool thread_write_u32_checked(uint64_t addr, uint32_t value);
// Clear TH_IN_MACH_EXCEPTION (thread+0xc8 bit15) before replying a state.
bool thread_clear_in_mach_exception(uint64_t thread);

bool inject_guard_exception(uint64_t thread, uint64_t code);
// Un-arms a thread we armed. Returns true when the thread is verifiably NOT
// armed afterwards (cleared, or already unarmed); false when it could not be
// checked or the clear did not take (it may still carry our guard).
bool clear_guard_exception(uint64_t thread);
bool thread_get_state_wrapper(mach_port_t machThread, arm_thread_state64_internal *outState);
bool thread_set_state_wrapper(mach_port_t machThread, uint64_t threadAddr, arm_thread_state64_internal *state);
bool thread_resume_wrapper(mach_port_t machThread);
// Installs the signing keys and reads both back (F-10). false = a write did
// not land (or could not be verified): do not resume the thread to sign.
bool thread_set_pac_keys(uint64_t threadAddr, uint64_t keyA, uint64_t keyB);
