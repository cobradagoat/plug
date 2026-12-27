#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^PlugRemoteCallLogHandler)(NSString *line);

FOUNDATION_EXPORT void PlugRemoteCallAppendLogCString(const char *msg);

FOUNDATION_EXPORT NSString *PlugRemoteCallTranscript(void);
FOUNDATION_EXPORT void PlugRemoteCallClearTranscript(void);
FOUNDATION_EXPORT BOOL PlugRemoteCallHasProfile(void);
FOUNDATION_EXPORT NSString *PlugRemoteCallProfileDescription(void);
FOUNDATION_EXPORT BOOL PlugRemoteCallIsReady(void);
FOUNDATION_EXPORT BOOL PlugRemoteCallIsBusy(void);
FOUNDATION_EXPORT NSString *PlugRemoteCallStatus(void);

/// Opens a SpringBoard RemoteCall session asynchronously. Terminus KRW must
/// already be initialized and the device/build needs a bundled remotecall
/// profile.
FOUNDATION_EXPORT void PlugRemoteCallStart(PlugRemoteCallLogHandler _Nullable handler);
FOUNDATION_EXPORT void PlugRemoteCallStop(void);

/// DarkSword SpringBoard tweaks. IDs match the DSTweak enum:
/// 0 App Library, 1 Icon Fly-In, 2 New App Dots, 3 Wake Animation,
/// 4 Backlight Fade, 5 Double Tap to Lock. Synchronous; call off-main.
FOUNDATION_EXPORT BOOL PlugRemoteCallDarkSwordPending(NSInteger tweak);
FOUNDATION_EXPORT BOOL PlugRemoteCallApplyDarkSword(NSInteger tweak, BOOL enable);

/// Home Screen / Dock layout extras (SBIconController layout configuration).
/// All deltas are added to SpringBoard's native values. Call off-main except
/// this wrapper handles preparing device info on the main thread.
FOUNDATION_EXPORT BOOL PlugRemoteCallApplyLayout(double extraLeft, double extraRight,
                                                 double extraTop, double extraBottom,
                                                 double dockLeft, double dockRight,
                                                 double homeScale, double dockScale);
FOUNDATION_EXPORT BOOL PlugRemoteCallRestoreLayout(void);

/// SBCustomizer: dock icon count (4-7), home grid columns/rows, label hiding.
/// Synchronous; call off-main.
FOUNDATION_EXPORT BOOL PlugRemoteCallApplySBCustomizer(int dockIcons, int hsCols, int hsRows,
                                                       BOOL hideLabels, BOOL arrangePages,
                                                       int firstPageIcons, int otherPageIcons,
                                                       BOOL autoDockApp,
                                                       NSString *_Nullable dockBundleID);

NS_ASSUME_NONNULL_END
