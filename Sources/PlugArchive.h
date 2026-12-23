#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Extracts a ZIP / .aicon archive into dest. Rejects traversal and oversized entries.
FOUNDATION_EXPORT BOOL plug_unzip_data(NSData *data, NSString *dest, NSString ** _Nullable err);

/// Builds an uncompressed (stored) ZIP archive from filename -> data.
FOUNDATION_EXPORT NSData * _Nullable plug_zip_store(NSDictionary<NSString *, NSData *> *files, NSString ** _Nullable err);

NS_ASSUME_NONNULL_END
