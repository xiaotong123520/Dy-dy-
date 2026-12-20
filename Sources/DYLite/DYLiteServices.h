// DYLiteServices.h
// Services module: config backup, feedback form, changelog, diagnostics.
// Each service.* switch defaults OFF.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Module version string used in backup/diagnostics payloads.
extern NSString *const DYLiteServicesVersion;

/// Install enabled services (currently: nothing hooks the host app; the
/// pages below are presented on demand from settings). Safe to repeat.
void DYLiteServicesInstall(void);

/// Present the services menu (backup / feedback / changelog / diagnostics),
/// showing only the entries whose service.* switch is on.
void DYLiteServicesPresentMenu(void);

void DYLiteServicesPresentBackup(void);
void DYLiteServicesPresentFeedback(void);
void DYLiteServicesPresentChangelog(void);
void DYLiteServicesPresentDiagnostics(void);

/// JSON snapshot of all known config keys (for backup export).
NSString *DYLiteServicesExportConfigJSON(void);

/// Apply a config JSON produced by DYLiteServicesExportConfigJSON.
/// Returns the number of keys applied, or -1 on malformed input.
NSInteger DYLiteServicesImportConfigJSON(NSString *json);

NS_ASSUME_NONNULL_END
