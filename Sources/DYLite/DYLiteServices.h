// DYLiteServices.h
// Services module: config backup, feedback form, changelog, diagnostics.
// Each service.* switch defaults OFF.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Module version string used in backup/diagnostics payloads.
extern NSString *const DYLiteServicesVersion;

/// Install enabled services (currently: nothing hooks the host app; the
/// pages below are presented on demand from settings). Safe to repeat.
#ifdef __cplusplus
extern "C" void DYLiteServicesInstall(void);
#else
void DYLiteServicesInstall(void);
#endif

/// Present the services menu (backup / feedback / changelog / diagnostics),
/// showing only the entries whose service.* switch is on.
#ifdef __cplusplus
extern "C" void DYLiteServicesPresentMenu(void);
#else
void DYLiteServicesPresentMenu(void);
#endif

#ifdef __cplusplus
extern "C" void DYLiteServicesPresentBackup(void);
#else
void DYLiteServicesPresentBackup(void);
#endif
#ifdef __cplusplus
extern "C" void DYLiteServicesPresentFeedback(void);
#else
void DYLiteServicesPresentFeedback(void);
#endif
#ifdef __cplusplus
extern "C" void DYLiteServicesPresentChangelog(void);
#else
void DYLiteServicesPresentChangelog(void);
#endif
#ifdef __cplusplus
extern "C" void DYLiteServicesPresentDiagnostics(void);
#else
void DYLiteServicesPresentDiagnostics(void);
#endif

/// JSON snapshot of all known config keys (for backup export).
NSString *DYLiteServicesExportConfigJSON(void);

/// Apply a config JSON produced by DYLiteServicesExportConfigJSON.
/// Returns the number of keys applied, or -1 on malformed input.
#ifdef __cplusplus
extern "C" NSInteger DYLiteServicesImportConfigJSON(NSString *json);
#else
NSInteger DYLiteServicesImportConfigJSON(NSString *json);
#endif

NS_ASSUME_NONNULL_END
