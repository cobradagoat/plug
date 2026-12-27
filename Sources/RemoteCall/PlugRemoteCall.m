#import "PlugRemoteCall.h"
#import "TerminusCore/PlugTerminus.h"
#import "TaskRop/RemoteCall.h"
#import "TaskRop/Exception.h"
#import "kexploit/offsets.h"
#import "kexploit/kutils.h"
#import "kexploit/terminus_bridge.h"
#import "tweaks/remote_objc.h"
#import "tweaks/darksword_tweaks.h"
#import "tweaks/darksword_layout.h"
#import "tweaks/sbcustomizer.h"
#import <pthread.h>
#import <unistd.h>

static NSRecursiveLock *RCLock(void) {
    static NSRecursiveLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        lock = [NSRecursiveLock new];
        lock.name = @"PlugRemoteCall.lock";
    });
    return lock;
}

static NSMutableArray<NSString *> *gTranscript;
static PlugRemoteCallLogHandler gHandler;
static NSString *gStatus = @"Idle";
static BOOL gBusy = NO;
static BOOL gReady = NO;

static void RCPostUpdate(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"PlugRemoteCallDidUpdateNotification" object:nil];
    });
}

static void RCSetStatus(NSString *status) {
    @synchronized (RCLock()) { gStatus = [status copy]; }
    RCPostUpdate();
}

static void RCPersistTranscript(void) {
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    if (!docs.length) return;
    NSString *text = PlugRemoteCallTranscript();
    [text writeToFile:[docs stringByAppendingPathComponent:@"PlugRemoteCall.log"]
           atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

void PlugRemoteCallAppendLogCString(const char *msg) {
    if (!msg || !msg[0]) return;
    @autoreleasepool {
        NSString *line = [NSString stringWithUTF8String:msg];
        if (!line) return;
        line = [line stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        if (!line.length) return;
        PlugRemoteCallLogHandler handler = nil;
        @synchronized (RCLock()) {
            if (!gTranscript) gTranscript = [NSMutableArray array];
            [gTranscript addObject:line];
            if (gTranscript.count > 2500) {
                [gTranscript removeObjectsInRange:NSMakeRange(0, gTranscript.count - 2500)];
            }
            handler = gHandler;
        }
        NSLog(@"[RemoteCall] %@", line);
        if (handler) handler(line);
        RCPostUpdate();
    }
}

NSString *PlugRemoteCallTranscript(void) {
    @synchronized (RCLock()) {
        return [(gTranscript ?: @[]) componentsJoinedByString:@"\n"];
    }
}

void PlugRemoteCallClearTranscript(void) {
    @synchronized (RCLock()) { [gTranscript removeAllObjects]; }
    RCPostUpdate();
}

BOOL PlugRemoteCallHasProfile(void) {
    uint64_t v = 0;
    if (!terminus_bridge_remotecall_offset_present("thread_t_tro", &v) || v == 0) return NO;
    if (!terminus_bridge_remotecall_offset_present("proc_ro", &v) || v == 0) return NO;
    return YES;
}

NSString *PlugRemoteCallProfileDescription(void) {
    return terminus_bridge_remotecall_profile_description() ?: @"";
}

BOOL PlugRemoteCallIsReady(void) {
    @synchronized (RCLock()) { return gReady && remote_call_has_local_state(); }
}

BOOL PlugRemoteCallIsBusy(void) {
    @synchronized (RCLock()) { return gBusy; }
}

NSString *PlugRemoteCallStatus(void) {
    @synchronized (RCLock()) { return gStatus ?: @"Idle"; }
}

static BOOL RCInitSpringBoardLocked(void) {
    if (!PlugTerminusIsReady()) {
        RCSetStatus(@"Terminus KRW is not ready");
        return NO;
    }
    if (!PlugRemoteCallHasProfile()) {
        RCSetStatus(@"No RemoteCall profile for this device/build");
        return NO;
    }
    if (remote_call_has_local_state()) {
        if (gReady) return YES;
        abandon_remote_call();
    }
    offsets_init();
    r_settle_set_mode(2);
    excport_gate_set_backgrounded(false);
    kutils_reset_self_cache();
    BOOL opened = NO;
    for (int attempt = 1; attempt <= 2 && !opened; attempt++) {
        int timeout = attempt == 1 ? 5000 : 12000;
        remote_call_set_next_init_target_threads("SpringBoard", 3);
        int rc = init_remote_call_with_first_exception_timeout("SpringBoard", false, timeout);
        if (rc == 0) {
            opened = YES;
            break;
        }
        NSString *line = [NSString stringWithFormat:@"init_remote_call(SpringBoard) attempt %d/2 failed (%d)", attempt, rc];
        PlugRemoteCallAppendLogCString(line.UTF8String);
        if (attempt < 2) usleep(500000);
    }
    if (!opened) {
        gReady = NO;
        RCSetStatus(@"Could not open SpringBoard RemoteCall session");
        return NO;
    }
    gReady = YES;
    RCSetStatus(@"SpringBoard RemoteCall ready");
    return YES;
}

void PlugRemoteCallStart(PlugRemoteCallLogHandler _Nullable handler) {
    @synchronized (RCLock()) {
        if (gBusy) return;
        gBusy = YES;
        gHandler = [handler copy];
    }
    RCSetStatus(@"Opening SpringBoard RemoteCall session…");
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            @synchronized (RCLock()) {
                if (RCInitSpringBoardLocked()) {
                    PlugRemoteCallAppendLogCString("SpringBoard RemoteCall session ready");
                } else {
                    NSString *msg = [NSString stringWithFormat:@"RemoteCall failed: %@", PlugRemoteCallStatus()];
                    PlugRemoteCallAppendLogCString(msg.UTF8String);
                }
                gBusy = NO;
                gHandler = nil;
            }
            RCPersistTranscript();
            RCPostUpdate();
        }
    });
}

void PlugRemoteCallStop(void) {
    @synchronized (RCLock()) {
        if (gBusy) return;
        gBusy = YES;
    }
    RCSetStatus(@"Closing RemoteCall session…");
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            @synchronized (RCLock()) {
                if (remote_call_has_local_state()) {
                    if (remote_call_inflight_count() == 0) {
                        int rc = destroy_remote_call();
                        PlugRemoteCallAppendLogCString([[NSString stringWithFormat:@"destroy_remote_call rc=%d", rc] UTF8String]);
                        if (rc != 0) abandon_remote_call();
                    }
                }
                gReady = NO;
                RCSetStatus(@"RemoteCall closed");
                gBusy = NO;
            }
            RCPersistTranscript();
            RCPostUpdate();
        }
    });
}

static BOOL RCPrepareOperationLocked(void) {
    if (gReady && remote_call_has_local_state() && remote_call_current_success()) return YES;
    gReady = NO;
    return RCInitSpringBoardLocked();
}

BOOL PlugRemoteCallDarkSwordPending(NSInteger tweak) {
    if (tweak < 0 || tweak >= DSTweakCount) return NO;
    return darksword_tweak_undo_pending((DSTweak)tweak);
}

BOOL PlugRemoteCallApplyDarkSword(NSInteger tweak, BOOL enable) {
    if (tweak < 0 || tweak >= DSTweakCount) return NO;
    @synchronized (RCLock()) {
        if (!RCPrepareOperationLocked()) return NO;
        BOOL ok = NO;
        DSTweak t = (DSTweak)tweak;
        if (enable) {
            switch (t) {
                case DSTweakAppLibrary: ok = darksword_tweak_disable_app_library_in_session(); break;
                case DSTweakIconFlyIn: ok = darksword_tweak_disable_icon_fly_in_in_session(); break;
                case DSTweakNewAppDots: ok = darksword_tweak_hide_new_app_dots_in_session(); break;
                case DSTweakWakeAnimation: ok = darksword_tweak_zero_wake_animation_in_session(); break;
                case DSTweakBacklightFade: ok = darksword_tweak_zero_backlight_fade_in_session(); break;
                case DSTweakDoubleTapLock: ok = darksword_tweak_double_tap_to_lock_in_session(); break;
                default: ok = NO; break;
            }
        } else {
            if (darksword_tweak_undo_pending(t)) ok = darksword_tweak_undo_in_session(t);
            else ok = YES;
        }
        RCPersistTranscript();
        RCPostUpdate();
        return ok;
    }
}

BOOL PlugRemoteCallApplyLayout(double extraLeft, double extraRight,
                               double extraTop, double extraBottom,
                               double dockLeft, double dockRight,
                               double homeScale, double dockScale) {
    @synchronized (RCLock()) {
        if (!RCPrepareOperationLocked()) return NO;
        if (![NSThread isMainThread]) {
            dispatch_sync(dispatch_get_main_queue(), ^{ darksword_layout_prepare_device_info(); });
        } else {
            darksword_layout_prepare_device_info();
        }
        BOOL ok = darksword_layout_apply_in_session(extraLeft, extraRight, extraTop, extraBottom,
                                                    dockLeft, dockRight, homeScale, dockScale);
        RCPersistTranscript();
        RCPostUpdate();
        return ok;
    }
}

BOOL PlugRemoteCallRestoreLayout(void) {
    @synchronized (RCLock()) {
        if (!RCPrepareOperationLocked()) return NO;
        BOOL ok = darksword_layout_restore_in_session();
        RCPersistTranscript();
        RCPostUpdate();
        return ok;
    }
}

BOOL PlugRemoteCallApplySBCustomizer(int dockIcons, int hsCols, int hsRows,
                                     BOOL hideLabels, BOOL arrangePages,
                                     int firstPageIcons, int otherPageIcons,
                                     BOOL autoDockApp, NSString *dockBundleID) {
    @synchronized (RCLock()) {
        if (!RCPrepareOperationLocked()) return NO;
        BOOL ok = sbcustomizer_apply_in_session(dockIcons, hsCols, hsRows, hideLabels,
                                                arrangePages, firstPageIcons, otherPageIcons,
                                                autoDockApp, dockBundleID.UTF8String);
        RCPersistTranscript();
        RCPostUpdate();
        return ok;
    }
}
