// mdc_primitive.h — MDC-style file overwrite primitive over the Xen0n escapes.
//
// The FaceTime and TCC race modules are copied unchanged from DopaminePlus.
// This adapter runs them, reports their real results, and exposes a
// MacDirtyCow-style flow: pull a file out of its container, replace it, keep a
// backup, and restore it. When the race modules do not confirm an escape, the
// KAMUI/BQCore class-7 extension is used for the actual file access.

#ifndef MDC_PRIMITIVE_H
#define MDC_PRIMITIVE_H

#import <Foundation/Foundation.h>
#include <stddef.h>
#include <sys/types.h>

NS_ASSUME_NONNULL_BEGIN

#define MDC_OVERWRITE_CHUNK_SIZE 0x4000u
#define MDC_OVERWRITE_CHUNK_RETRIES 2

extern NSString * const MDCErrorDomain;
extern NSString * const MDCLogNotification;

typedef NS_ENUM(NSInteger, MDCEscapeProvider) {
    MDCEscapeProviderAuto = 0,      // FaceTime -> TCC -> KAMUI
    MDCEscapeProviderFaceTime = 1,
    MDCEscapeProviderTCC = 2,
    MDCEscapeProviderKAMUI = 3,
};

@interface MDCStatus : NSObject
@property (nonatomic, assign) BOOL active;
@property (nonatomic, assign) MDCEscapeProvider requestedProvider;
@property (nonatomic, copy) NSString *providerName;
@property (nonatomic, assign) BOOL faceTimeTried;
@property (nonatomic, assign) BOOL faceTimeEscaped;
@property (nonatomic, assign) BOOL tccTried;
@property (nonatomic, assign) BOOL tccEscaped;
@property (nonatomic, assign) BOOL kamuiReady;
@property (nonatomic, assign) BOOL kamuiEscaped;
@property (nonatomic, copy) NSString *lastDetail;
@end

/// Open the overwrite primitive. On Auto this runs FaceTime, TCC, then KAMUI.
BOOL mdc_open(MDCEscapeProvider provider);
void mdc_close(void);
MDCStatus *mdc_status(void);

/// Filesystem operations. All of them use the active escape and are
/// serialized around KAMUI's app-group symlink lease.
NSData * _Nullable mdc_read_file(NSString *path);
BOOL mdc_write_file(NSString *path, NSData *data, BOOL backupExisting);
BOOL mdc_pull_file(NSString *path, NSString *localPath);
BOOL mdc_push_file(NSString *localPath, NSString *targetPath, BOOL backupExisting);
BOOL mdc_patch_file(NSString *path, uint64_t offset, NSData *bytes);

/// MDC-shaped page overwrite.
///
/// Mirrors CVE-2022-46689's overwrite_file()/unaligned_copy_switch_race()
/// call shape: an open descriptor, an offset, bytes, and a 0x4000-byte chunk
/// loop with MDC_OVERWRITE_CHUNK_RETRIES attempts per chunk, read-back
/// verification, and rollback on failure. On iOS 27 the write permission
/// comes from the active escape lease because the MacDirtyCow COW race is
/// fixed. The target is never resized: length must fit between file_offset
/// and EOF, like MDC's font overwrite.
bool mdc_overwrite_fd(int fd, off_t file_offset, const void *data, size_t length);
BOOL mdc_overwrite_file(NSString *path, NSData *data, BOOL backupExisting);
BOOL mdc_overwrite_range(NSString *path, uint64_t offset, NSData *data, BOOL backupExisting);
NSString *mdc_last_overwrite(void);

/// Backups live in Documents/MDCBackups, keyed by SHA-256 of the target path.
BOOL mdc_backup_file(NSString *path);
BOOL mdc_restore_file(NSString *path);
BOOL mdc_has_backup(NSString *path);
NSString * _Nullable mdc_backup_path(NSString *path);
NSArray<NSString *> *mdc_list_backups(void);

/// Property-list helpers (binary or XML preserved).
NSDictionary * _Nullable mdc_read_plist(NSString *path);
BOOL mdc_write_plist(NSString *path, NSDictionary *plist, BOOL binary, BOOL backupExisting);
/// Dot-separated key path, e.g. "CacheExtra.YlEtTtHlNesRBMal1CqRaA".
BOOL mdc_set_plist_key(NSString *path, NSString *keyPath, id _Nullable value, BOOL backupExisting);

/// Certificate blacklist preset (the Whitelist/MDC app workflow).
/// Paths: /private/var/db/MobileIdentityData/{Rejections,AuthListBannedUpps,
/// AuthListBannedCdHashes}.plist. "clear" overwrites existing files with an
/// empty XML plist padded to the original size (page overwrite), backing up
/// first. Missing files are never created.
NSArray<NSDictionary<NSString *, id> *> *mdc_blacklist_status(void);
NSArray<NSDictionary<NSString *, id> *> *mdc_blacklist_clear(void);
NSArray<NSDictionary<NSString *, id> *> *mdc_blacklist_restore(void);

/// Individual escape operations for the escapes screen.
NSDictionary<NSString *, id> *mdc_probe_facetime(void);
NSDictionary<NSString *, id> *mdc_run_facetime(void);
NSDictionary<NSString *, id> *mdc_probe_tcc(void);
NSDictionary<NSString *, id> *mdc_run_tcc(void);
NSDictionary<NSString *, id> *mdc_run_kamui(void);

/// Last error / last access path ("kamui", "facetime-direct", ...).
NSString *mdc_last_error(void);
NSString *mdc_last_via(void);
void mdc_set_log_handler(void (^ _Nullable handler)(NSString *line));

/// NeoSpring/WebKit respring used by KAMUI (BQRespring).
void mdc_respring(void);

NS_ASSUME_NONNULL_END

#endif /* MDC_PRIMITIVE_H */
