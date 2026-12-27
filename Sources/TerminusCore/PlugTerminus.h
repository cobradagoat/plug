#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^PlugTerminusLogHandler)(NSString *line);

FOUNDATION_EXPORT NSNotificationName const PlugTerminusDidUpdateNotification;

/// Asynchronous Terminus KRW startup. Krw_init performs automatic profile
/// selection/derivation: static profile if present, otherwise exact
/// kernelcache download via libgrabkernel2 + KPF kernel patchfinder.
FOUNDATION_EXPORT void PlugTerminusStart(PlugTerminusLogHandler _Nullable handler);

FOUNDATION_EXPORT BOOL PlugTerminusBuildSupported(void);
FOUNDATION_EXPORT BOOL PlugTerminusIsRunning(void);
FOUNDATION_EXPORT BOOL PlugTerminusIsReady(void);
FOUNDATION_EXPORT NSString *PlugTerminusDeviceDescription(void);
FOUNDATION_EXPORT NSString *PlugTerminusProfileDescription(void);
FOUNDATION_EXPORT NSString *PlugTerminusKernelcachePath(void);
FOUNDATION_EXPORT NSString *PlugTerminusLastMessage(void);
FOUNDATION_EXPORT NSString *PlugTerminusLastError(void);
FOUNDATION_EXPORT NSString *PlugTerminusInfoSummary(void);
FOUNDATION_EXPORT NSString *PlugTerminusTranscript(void);
FOUNDATION_EXPORT void PlugTerminusClearTranscript(void);

/// Runs the built-in Terminus KRW read/write/restore probe.
FOUNDATION_EXPORT void PlugTerminusRunProbe(PlugTerminusLogHandler _Nullable handler);
FOUNDATION_EXPORT void PlugTerminusShutdown(void);

FOUNDATION_EXPORT int PlugTerminusKRead(uint64_t address, void *output, size_t size);
FOUNDATION_EXPORT int PlugTerminusKWrite(uint64_t address, const void *input, size_t size);

/// Filesystem sandbox escape using Terminus kernel R/W. Issues read-write
/// sandbox extension tokens for "/" and "/private/var" and consumes them in
/// this process. Tokens are cached for this boot in
/// Documents/.plug_terminus_tokens.plist and re-consumed on later launches.
FOUNDATION_EXPORT BOOL PlugTerminusHasSandboxAccess(void);
FOUNDATION_EXPORT void PlugTerminusConsumeCachedSandboxTokens(void);
FOUNDATION_EXPORT void PlugTerminusGrantSandboxAccess(PlugTerminusLogHandler _Nullable handler);

NS_ASSUME_NONNULL_END
