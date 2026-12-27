#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <stdarg.h>
#import <stdatomic.h>
#import <stdio.h>
#import <string.h>
#import <sys/sysctl.h>
#import <sys/time.h>
#import <time.h>
#import "LogTextView.h"
#import "PlugRemoteCall.h"
#import "kexploit/kexploit_opa334.h"
#import "kexploit/krw.h"
#import "kexploit/persistence.h"
#import "kexploit/terminus_bridge.h"
#import "utils/process.h"

// MARK: Logging shim

static void plug_log_append_c(const char *msg) {
    if (!msg) return;
    PlugRemoteCallAppendLogCString(msg);
}

void log_write(const char *msg) { plug_log_append_c(msg); }
void log_write_raw_no_timestamp(const char *msg) { plug_log_append_c(msg); }
void log_init(void) {}
void log_set_verbose(BOOL enabled) { (void)enabled; }
BOOL log_verbose_enabled(void) { return NO; }
void log_session_begin(void) {}
void log_session_end(void) {}
void log_session_flush(void) {}
void log_session_run_finished(void) {}
BOOL log_session_critical_begin(void) { return NO; }
void log_session_critical_end(BOOL switched) { (void)switched; }
void log_live_flush(void) {}
NSString *log_most_recent_session_path(void) { return nil; }
NSString *log_current_session_path(void) { return nil; }
NSString *log_inapp_buffer_snapshot(void) { return PlugRemoteCallTranscript(); }
void log_set_rc_filter(BOOL hide) { (void)hide; }

void log_user(const char *fmt, ...) {
    char buf[2048];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    plug_log_append_c(buf);
}

// MARK: KRW compatibility layer adapted to Plug's Terminus engine

uint64_t rwSocketPcb = 0;
uint64_t controlSocketPcb = 0;

static _Atomic int gPlugNonfatalDepth = 0;
static _Atomic bool gPlugKrwOpError = false;
static _Atomic uint64_t gPlugKrwOpErrorCount = 0;

void krw_set_nonfatal(bool on) {
    if (on) atomic_fetch_add_explicit(&gPlugNonfatalDepth, 1, memory_order_relaxed);
    else if (atomic_load_explicit(&gPlugNonfatalDepth, memory_order_relaxed) > 0)
        atomic_fetch_sub_explicit(&gPlugNonfatalDepth, 1, memory_order_relaxed);
}

bool krw_op_error(void) { return atomic_load_explicit(&gPlugKrwOpError, memory_order_relaxed); }
void krw_op_error_clear(void) { atomic_store_explicit(&gPlugKrwOpError, false, memory_order_relaxed); }
uint64_t krw_op_error_count(void) { return atomic_load_explicit(&gPlugKrwOpErrorCount, memory_order_relaxed); }

static void plug_note_op_error(void) {
    atomic_store_explicit(&gPlugKrwOpError, true, memory_order_relaxed);
    atomic_fetch_add_explicit(&gPlugKrwOpErrorCount, 1, memory_order_relaxed);
}

bool kexploit_krw_ready(void) {
    return terminus_is_supported_ios27() && terminus_backend_active();
}
bool kexploit_krw_session_active(void) { return kexploit_krw_ready(); }
bool kexploit_krw_peek_live(void) { return kexploit_krw_ready(); }

bool krw_batch_begin(void) { return true; }
void krw_batch_end(void) {}

bool early_kread_checked(uint64_t where, void *read_buf, size_t size) {
    if (!read_buf || size == 0) return false;
    if (!terminus_bridge_kread(where, read_buf, size)) {
        plug_note_op_error();
        memset(read_buf, 0, size);
        return false;
    }
    return true;
}

void early_kread(uint64_t where, void *read_buf, size_t size) {
    if (size) (void)early_kread_checked(where, read_buf, size);
}

uint64_t early_kread64(uint64_t where) {
    uint64_t value = 0;
    early_kread(where, &value, sizeof(value));
    return value;
}

bool early_kwrite32bytes_checked(uint64_t where, const uint8_t writeBuf[EARLY_KRW_LENGTH]) {
    if (!writeBuf) return false;
    if (!terminus_bridge_kwrite(where, writeBuf, EARLY_KRW_LENGTH)) {
        plug_note_op_error();
        return false;
    }
    return true;
}

void early_kwrite32bytes(uint64_t where, uint8_t writeBuf[EARLY_KRW_LENGTH]) {
    (void)early_kwrite32bytes_checked(where, writeBuf);
}

void early_kwritebuf(uint64_t where, const void *writeBuf, size_t size) {
    if (!writeBuf || size == 0) return;
    if (!terminus_bridge_kwrite(where, writeBuf, size)) plug_note_op_error();
}

void early_kwrite64(uint64_t where, uint64_t what) {
    early_kwritebuf(where, &what, sizeof(what));
}

// MARK: Persistence stubs (boot-scoped only)

NSString *krw_persistence_current_boot_uuid(void) {
    char buf[128] = {0};
    size_t len = sizeof(buf) - 1;
    if (sysctlbyname("kern.bootsessionuuid", buf, &len, NULL, 0) != 0 || !buf[0]) return nil;
    return [NSString stringWithUTF8String:buf];
}

long long krw_persistence_current_boot_time_sec(void) {
    struct timeval tv = {0};
    size_t size = sizeof(tv);
    if (sysctlbyname("kern.boottime", &tv, &size, NULL, 0) == 0) return (long long)tv.tv_sec;
    return (long long)time(NULL);
}

bool krw_persistence_stamps_match_current_boot(NSString *savedUUID, NSNumber *savedBootTimeSec) {
    if (!savedBootTimeSec) return false;
    long long now = krw_persistence_current_boot_time_sec();
    long long saved = savedBootTimeSec.longLongValue;
    if (llabs(now - saved) > 120) return false;
    NSString *uuid = krw_persistence_current_boot_uuid();
    if (uuid.length && savedUUID.length) return [uuid isEqualToString:savedUUID];
    return true;
}

bool krw_persistence_recover(void) { return false; }
bool krw_persistence_transfer_to_launchd(void) { return false; }
bool krw_persistence_is_recovered(void) { return false; }
bool krw_persistence_launchd_holds_krw(void) { return false; }
bool krw_persistence_has_saved_recovery(void) { return false; }
bool krw_persistence_consume_launchd_root_file_token(void) { return false; }
bool krw_persistence_detach_for_background(void) { return false; }
bool krw_persistence_reattach_for_foreground(void) { return false; }

// MARK: procmgr fallbacks used only by diagnostics in RemoteCall

int procmgr_task_thread_count_offset(void) { return -1; }
int procmgr_calibrate(void) { return 0; }
int procmgr_calibrate_suspend_count(void) { return 0; }
