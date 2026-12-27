#import "PlugTerminus.h"

#import "terminus/krw/krw.h"
#import "terminus/krw/sandbox_token.h"
#import "terminus/krw/target_profile.h"

#import <UIKit/UIKit.h>
#import <sys/sysctl.h>
#import <fcntl.h>
#import <unistd.h>

extern int64_t sandbox_extension_consume(const char *token);

NSNotificationName const PlugTerminusDidUpdateNotification =
    @"PlugTerminusDidUpdateNotification";

static NSObject *gLock(void) {
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    return lock;
}

static NSMutableArray<NSString *> *gTranscript;
static PlugTerminusLogHandler gHandler;
static NSString *gLastMessage;
static BOOL gRunning;
static BOOL gReady;
static BOOL gSandboxReady;
static BOOL gSandboxCacheChecked;

static NSString *SysctlString(const char *name) {
    size_t size = 0;
    if (sysctlbyname(name, NULL, &size, NULL, 0) != 0 || size == 0) return @"";
    NSMutableData *data = [NSMutableData dataWithLength:size];
    if (sysctlbyname(name, data.mutableBytes, &size, NULL, 0) != 0) return @"";
    const uint8_t *bytes = data.bytes;
    while (size && bytes[size - 1] == 0) size--;
    return [[NSString alloc] initWithBytes:bytes length:size encoding:NSUTF8StringEncoding] ?: @"";
}

static void PostUpdate(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:PlugTerminusDidUpdateNotification
                                                            object:nil];
    });
}

static void AppendLog(NSString *line) {
    if (!line.length) return;
    NSString *entry = [NSString stringWithFormat:@"%@  %@", [NSDate date], line];
    PlugTerminusLogHandler handler = nil;
    @synchronized (gLock()) {
        if (!gTranscript) gTranscript = [NSMutableArray array];
        [gTranscript addObject:entry];
        if (gTranscript.count > 3000) {
            [gTranscript removeObjectsInRange:NSMakeRange(0, gTranscript.count - 3000)];
        }
        handler = gHandler;
    }
    NSLog(@"[Terminus] %@", line);
    if (handler) handler(line);
    PostUpdate();
}

static void SetMessage(NSString *message) {
    @synchronized (gLock()) {
        gLastMessage = [message copy];
    }
    PostUpdate();
}

static void PersistTranscript(void) {
    NSString *text = PlugTerminusTranscript();
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    if (!docs.length || !text.length) return;
    [text writeToFile:[docs stringByAppendingPathComponent:@"PlugTerminus.log"]
           atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

BOOL PlugTerminusBuildSupported(void) {
    NSString *build = SysctlString("kern.osversion");
    return [build hasPrefix:@"24A"] || [build hasPrefix:@"24B"];
}

BOOL PlugTerminusIsRunning(void) {
    @synchronized (gLock()) { return gRunning; }
}

BOOL PlugTerminusIsReady(void) {
    @synchronized (gLock()) { return gReady; }
}

NSString *PlugTerminusDeviceDescription(void) {
    return [NSString stringWithFormat:@"%@ / iOS %@ (%@)",
        SysctlString("hw.machine"),
        [[UIDevice currentDevice] systemVersion],
        SysctlString("kern.osversion")];
}

NSString *PlugTerminusProfileDescription(void) {
    NSString *machine = SysctlString("hw.machine");
    NSString *build = SysctlString("kern.osversion");
    const KRWTargetProfile *profile = KRWTargetProfileFind(machine, build);
    if (profile && profile->identifier && profile->identifier[0]) {
        return [NSString stringWithFormat:@"static profile %s", profile->identifier];
    }
    return [NSString stringWithFormat:@"automatic KPF profile (%@)",
        KRWTargetIdentifier(machine, build)];
}

NSString *PlugTerminusKernelcachePath(void) {
    NSString *machine = SysctlString("hw.machine");
    NSString *build = SysctlString("kern.osversion");
    NSString *identifier = KRWTargetIdentifier(machine, build);
    NSArray<NSString *> *names = @[
        [NSString stringWithFormat:@"kernelcache.%@", identifier],
        @"kernelcache",
    ];
    for (NSString *name in names) {
        NSString *path = [NSBundle.mainBundle pathForResource:name ofType:nil];
        if (path.length) return path;
    }
    NSArray<NSURL *> *caches = [NSFileManager.defaultManager
        URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask];
    NSURL *dir = [caches.firstObject URLByAppendingPathComponent:@"Kernelcaches"];
    return [dir URLByAppendingPathComponent:
        [NSString stringWithFormat:@"kernelcache.%@.im4p", identifier]].path ?: @"";
}

NSString *PlugTerminusLastMessage(void) {
    @synchronized (gLock()) { return gLastMessage ?: @""; }
}

NSString *PlugTerminusLastError(void) {
    NSString *error = krw_last_error();
    return error ?: @"";
}

NSString *PlugTerminusTranscript(void) {
    @synchronized (gLock()) {
        return [(gTranscript ?: @[]) componentsJoinedByString:@"\n"];
    }
}

void PlugTerminusClearTranscript(void) {
    @synchronized (gLock()) {
        [gTranscript removeAllObjects];
    }
    PostUpdate();
}

NSString *PlugTerminusInfoSummary(void) {
    if (!PlugTerminusIsReady()) return @"";
    KRWInfo info = krw_info();
    KRWProcessLayout layout = {0};
    BOOL haveLayout = krw_process_layout(&layout);
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"kernelBase: 0x%016llx\n", info.kernelBase];
    [out appendFormat:@"kernelSlide: 0x%016llx\n", info.kernelSlide];
    [out appendFormat:@"capabilities: 0x%016llx\n", info.capabilities];
    [out appendFormat:@"readable: 0x%llx + 0x%llx\n", info.readableBase, info.readableSize];
    [out appendFormat:@"readWidth: %zu  guard: %zu  bulkWindow: %zu\n",
        info.primitiveReadSize, info.sourceGuardSize, info.bulkReadWindowSize];
    [out appendFormat:@"scratch: 0x%016llx + 0x%zx\n",
        info.reversibleScratchBase, info.reversibleScratchSize];
    if (haveLayout) {
        [out appendFormat:@"allproc: 0x%016llx  pid: 0x%x  procRO: 0x%x\n",
            layout.allproc, layout.procPidOffset, layout.procROOffset];
        [out appendFormat:@"procROCred: 0x%x  credLabel: 0x%x  labelSandbox: 0x%x\n",
            layout.procROCredOffset, layout.credLabelOffset, layout.labelSandboxOffset];
    } else {
        [out appendString:@"processLayout: unavailable\n"];
    }
    return out;
}

void PlugTerminusStart(PlugTerminusLogHandler _Nullable handler) {
    @synchronized (gLock()) {
        if (gRunning) return;
        gRunning = YES;
        gHandler = [handler copy];
        if (!gTranscript) gTranscript = [NSMutableArray array];
    }
    SetMessage(@"Terminus starting…");

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            AppendLog([NSString stringWithFormat:@"Terminus starting: %@",
                PlugTerminusDeviceDescription()]);
            if (!PlugTerminusBuildSupported()) {
                NSString *message = [NSString stringWithFormat:
                    @"Terminus requires iOS 27.0-27.2.1 (24A/24B build); found %@",
                    SysctlString("kern.osversion")];
                AppendLog(message);
                SetMessage(message);
                @synchronized (gLock()) { gRunning = NO; gReady = NO; gHandler = nil; }
                PersistTranscript();
                PostUpdate();
                return;
            }
            AppendLog([NSString stringWithFormat:@"Profile source: %@",
                PlugTerminusProfileDescription()]);

            NSInteger status = krw_init(^(NSString *line) { AppendLog(line); });
            if (status == KRWStatusSlideStaged) {
                AppendLog(@"KASLR slide staged; retrying krw_init");
                status = krw_init(^(NSString *line) { AppendLog(line); });
            }
            BOOL ok = (status == KRWStatusOK);
            NSString *message = ok ? @"Terminus KRW ready"
                : [NSString stringWithFormat:@"krw_init failed (%ld): %@",
                    (long)status, PlugTerminusLastError()];
            @synchronized (gLock()) { gRunning = NO; gReady = ok; gHandler = nil; }
            SetMessage(message);
            AppendLog(message);
            if (ok) {
                AppendLog(PlugTerminusInfoSummary());
                AppendLog([NSString stringWithFormat:@"Kernelcache: %@",
                    PlugTerminusKernelcachePath()]);
            }
            PersistTranscript();
        }
    });
}

void PlugTerminusRunProbe(PlugTerminusLogHandler _Nullable handler) {
    if (!PlugTerminusIsReady()) {
        SetMessage(@"Terminus KRW is not initialized");
        return;
    }
    @synchronized (gLock()) {
        gHandler = [handler copy];
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            int status = krw_run_probe();
            NSString *message = status == 0 ? @"Terminus KRW probe passed"
                : [NSString stringWithFormat:@"Terminus KRW probe failed (%d): %@",
                    status, PlugTerminusLastError()];
            AppendLog(message);
            @synchronized (gLock()) { gHandler = nil; }
            SetMessage(message);
            PersistTranscript();
        }
    });
}

void PlugTerminusShutdown(void) {
    if (!PlugTerminusIsReady() && !PlugTerminusIsRunning()) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            int rc = krw_deinit();
            @synchronized (gLock()) { gReady = NO; gRunning = NO; }
            AppendLog([NSString stringWithFormat:@"krw_deinit rc=%d", rc]);
            SetMessage(@"Terminus KRW stopped");
            PersistTranscript();
        }
    });
}

int PlugTerminusKRead(uint64_t address, void *output, size_t size) {
    return krw_kreadbuf(address, output, size);
}
static NSString *SandboxTokenCachePath(void) {
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    return docs.length ? [docs stringByAppendingPathComponent:@".plug_terminus_tokens.plist"] : nil;
}

static NSString *SandboxBootIdentity(void) {
    NSString *boot = SysctlString("kern.bootsessionuuid");
    if (boot.length) return boot;
    struct timeval tv = {0};
    size_t size = sizeof(tv);
    if (sysctlbyname("kern.boottime", &tv, &size, NULL, 0) == 0 && tv.tv_sec > 0) {
        return [NSString stringWithFormat:@"boot-%lld", (long long)tv.tv_sec];
    }
    return @"";
}

static BOOL ProbeSandboxWrite(void) {
    const char *probe = "/private/var/mobile/.plug_sbx_probe";
    int fd = open(probe, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return NO;
    close(fd);
    unlink(probe);
    return YES;
}

static BOOL ConsumeTokenDictionary(NSDictionary<NSString *, NSString *> *tokens) {
    BOOL any = NO;
    for (NSString *path in tokens) {
        NSString *token = tokens[path];
        if (![token isKindOfClass:NSString.class] || !token.length) continue;
        int64_t handle = sandbox_extension_consume(token.UTF8String);
        AppendLog([NSString stringWithFormat:@"[SBX] consume %@ -> handle %lld", path, handle]);
        if (handle >= 0) any = YES;
    }
    return any;
}

BOOL PlugTerminusHasSandboxAccess(void) {
    if (!gSandboxCacheChecked) PlugTerminusConsumeCachedSandboxTokens();
    return gSandboxReady;
}

void PlugTerminusConsumeCachedSandboxTokens(void) {
    if (gSandboxCacheChecked) return;
    gSandboxCacheChecked = YES;
    NSString *cachePath = SandboxTokenCachePath();
    NSDictionary *cache = cachePath ? [NSDictionary dictionaryWithContentsOfFile:cachePath] : nil;
    NSString *boot = SandboxBootIdentity();
    NSDictionary *tokens = [cache[@"tokens"] isKindOfClass:NSDictionary.class] ? cache[@"tokens"] : nil;
    if (!boot.length || ![cache[@"boot"] isEqual:boot] || !tokens.count) return;
    ConsumeTokenDictionary(tokens);
    gSandboxReady = ProbeSandboxWrite();
}

void PlugTerminusGrantSandboxAccess(PlugTerminusLogHandler _Nullable handler) {
    if (!PlugTerminusIsReady()) {
        SetMessage(@"Start Terminus KRW before granting sandbox access");
        return;
    }
    @synchronized (gLock()) {
        if (gRunning) return;
        gRunning = YES;
        gHandler = [handler copy];
    }
    SetMessage(@"Issuing sandbox extension tokens via Terminus…");
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            AppendLog(@"Requesting Terminus sandbox extension tokens for / and /private/var");
            NSString *failure = nil;
            krw_log_block_t logger = ^(NSString *line) { AppendLog(line); };
            NSDictionary<NSString *, NSString *> *tokens = krw_sandbox_issue_tokens(
                @[@"/", @"/private/var"], logger, &failure);
            BOOL ok = tokens.count > 0;
            if (ok) {
                ConsumeTokenDictionary(tokens);
                gSandboxReady = ProbeSandboxWrite();
                ok = gSandboxReady;
                if (ok) {
                    NSString *cachePath = SandboxTokenCachePath();
                    NSString *boot = SandboxBootIdentity();
                    if (cachePath.length && boot.length) {
                        NSDictionary *cache = @{@"boot": boot, @"tokens": tokens};
                        [cache writeToFile:cachePath atomically:YES];
                    }
                }
            }
            NSString *message;
            if (ok) {
                message = [NSString stringWithFormat:@"Sandbox escape active: %lu token(s) issued",
                           (unsigned long)tokens.count];
            } else {
                message = [NSString stringWithFormat:@"Sandbox escape failed: %@",
                           failure.length ? failure : @"probe write denied"];
            }
            AppendLog(message);
            @synchronized (gLock()) { gRunning = NO; gHandler = nil; }
            SetMessage(message);
            PersistTranscript();
        }
    });
}


int PlugTerminusKWrite(uint64_t address, const void *input, size_t size) {
    return krw_kwritebuf(address, input, size);
}
