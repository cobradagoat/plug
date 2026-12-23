// kfd27.h — KFD-style kernel read/write API for the Xen0n iOS 27 chain.
//
// The public surface mirrors libkfd:
//   kopen(pages, entry, kread, kwrite) -> opaque handle (0 on failure)
//   kread(handle, kaddr, uaddr, size) -> 0 on success
//   kwrite(handle, uaddr, kaddr, size) -> 0 on success
//   kclose(handle)
//
// The copied Xen0n modules are unchanged. This layer only selects them,
// runs a KASLR stage, and verifies the kread primitive before kopen succeeds.

#ifndef KFD27_H
#define KFD27_H

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

// Entry / exploit family. Values are part of the app bridge.
enum {
    KFD27_ENTRY_AUTO     = 0,   // isurface kread first, then AVE, FSComp, Lograce
    KFD27_ENTRY_AVE      = 1,   // AppleAVE2 HEVC (CVE-2026-112466 / 112470)
    KFD27_ENTRY_GPU      = 2,   // GPU F1OOB KASLR + IOSurface kread chain
    KFD27_ENTRY_ISURFACE = 3,   // CVE-2026-112477 IOSurface chain
};

// Kread backend. Values are part of the app bridge.
enum {
    KFD27_KREAD_AUTO     = 0,
    KFD27_KREAD_AVE      = 1,
    KFD27_KREAD_ISURFACE = 2,
    KFD27_KREAD_FSCOMP   = 3,
    KFD27_KREAD_LOGRACE  = 4,
};

// Kwrite backend. Values are part of the app bridge.
enum {
    KFD27_KWRITE_AUTO   = 0,
    KFD27_KWRITE_AVE    = 1,
    KFD27_KWRITE_VMCOPY = 2,
    KFD27_KWRITE_IGMP   = 3,
};

// KFD-compatible entry points. puaf_pages is validated (16..2048) for API
// parity; the imported iOS 27 backends do not consume it yet.
uint64_t kopen(uint64_t puaf_pages, uint64_t puaf_method,
               uint64_t kread_method, uint64_t kwrite_method);
int kread(uint64_t kfd, uint64_t kaddr, void *uaddr, uint64_t size);
int kwrite(uint64_t kfd, const void *uaddr, uint64_t kaddr, uint64_t size);
void kclose(uint64_t kfd);

// Convenience typed accessors (little-endian arm64e).
bool kfd27_kread64(uint64_t kfd, uint64_t kaddr, uint64_t *out);
uint32_t kfd27_kread32(uint64_t kfd, uint64_t kaddr, bool *ok);
bool kfd27_kwrite64(uint64_t kfd, uint64_t kaddr, uint64_t value);
bool kfd27_kwrite32(uint64_t kfd, uint64_t kaddr, uint32_t value);

// Runtime state.
bool kfd27_is_open(void);
uint64_t kfd27_kernel_base(void);
uint64_t kfd27_kernel_slide(void);
int kfd27_kread_backend(void);
int kfd27_kwrite_backend(void);
const char *kfd27_last_error(void);

// Non-empty reason why kopen currently refuses to run (crash-only PoCs disabled).
const char *kfd27_krw_unavailable_reason(void);

// Backend labels for the UI.
const char *kfd27_entry_name(int entry);
const char *kfd27_kread_name(int method);
const char *kfd27_kwrite_name(int method);

#ifdef __cplusplus
}
#endif

#endif /* KFD27_H */
