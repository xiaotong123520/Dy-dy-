// DYLiteExtraTools.h
// Module 6 (tools / services / account) gap-fill, written from scratch
// against the DYLiteCore API only. Feature scope was chosen by comparing
// feature *lists* (DY778 README / file names, MIT) with what DYLite already
// ships in DYLiteServices.m / DYLiteSettings.m / DYLiteEntry.xm; no DY778
// code was copied.
//
// What this module adds (everything defaults OFF, keys prefixed
// "extra.tool."):
//   extra.tool.cache            cache scan / manual + auto clean
//   extra.tool.cache.maxMB      auto-clean threshold, MB (default 500)
//   extra.tool.cache.maxAgeDays delete cache files older than N days (30)
//   extra.tool.cache.includeTmp also clean NSTemporaryDirectory
//   extra.tool.backupPlus       full-config backup / snapshots / wipe
//   extra.tool.search           searchable settings catalog + quick panel
//   extra.tool.quickEntry       three-finger double-tap opens quick panel
//   extra.tool.quickButton      draggable floating button opens quick panel
//   extra.tool.aiComment        AI comment *drafts* (manual send only)
//   extra.tool.ai.endpoint      user-supplied OpenAI-compatible base URL
//   extra.tool.ai.model         user-supplied model name
//   extra.tool.ai.apiKey        user-supplied key (never exported)
//   extra.tool.ai.persona       persona / style prompt for drafts
//   extra.tool.ai.temperature   sampling temperature (default 0.8)
//   extra.tool.ai.localTemplate offline template drafts when no API set
//   extra.tool.account          account notes / homepage / privacy checklist
//   extra.tool.account.notes    free-text notes (never credentials)
//   extra.tool.account.homepage own homepage link, for copy/open
//   extra.tool.listPlan         list-cleanup planner (plan only, no host ops)
//   extra.tool.confirm          extra confirmation before tool actions
//   extra.tool.quiet            suppress this module's toasts
//   extra.tool.storage          read-only sandbox storage breakdown
//
// Hard limits, by design:
//   * No request signing / signature forging, no token or cookie reading,
//     no credential storage, no automatic posting / following / clearing
//     on the host account. AI output is a draft the user copies and sends
//     manually. Cache cleaning only touches Library/Caches (and, if the
//     user opts in, tmp) inside the host sandbox -- never Documents,
//     preferences, or account data. Backup export strips any key whose
//     name looks like a secret (apiKey / token / secret / password) and
//     never includes auth.* state.

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install gesture / floating-button / auto-cache behaviour for whichever
/// extra.tool.* switches are on. Idempotent; re-reads config on every
/// DYLiteSettingsChangedNotification, so flipping a switch takes effect
/// without reinstalling. Safe to call from any thread.
#ifdef __cplusplus
extern "C" void DYLiteExtraToolsInstall(void);
#else
void DYLiteExtraToolsInstall(void);
#endif

/// Present the tools panel (toggles + entries). Explicit user action, so
/// it works even while every switch is still off -- that is how the user
/// turns them on. The individual *actions* still honour their switch.
#ifdef __cplusplus
extern "C" void DYLiteExtraToolsPresentPanel(void);
extern "C" void DYLiteExtraToolsPresentCache(void);
extern "C" void DYLiteExtraToolsPresentBackup(void);
extern "C" void DYLiteExtraToolsPresentSearch(void);
extern "C" void DYLiteExtraToolsPresentAIComment(void);
extern "C" void DYLiteExtraToolsPresentAccount(void);
extern "C" void DYLiteExtraToolsPresentStorage(void);
extern "C" void DYLiteExtraToolsPresentHelp(void);
#else
void DYLiteExtraToolsPresentPanel(void);
void DYLiteExtraToolsPresentCache(void);
void DYLiteExtraToolsPresentBackup(void);
void DYLiteExtraToolsPresentSearch(void);
void DYLiteExtraToolsPresentAIComment(void);
void DYLiteExtraToolsPresentAccount(void);
void DYLiteExtraToolsPresentStorage(void);
void DYLiteExtraToolsPresentHelp(void);
#endif

/// Total bytes under Library/Caches (plus tmp when includeTmp is on).
/// Synchronous directory walk; call off the main thread for large caches.
#ifdef __cplusplus
extern "C" unsigned long long DYLiteExtraToolsCacheBytes(void);
#else
unsigned long long DYLiteExtraToolsCacheBytes(void);
#endif

/// Delete cache files older than maxAgeDays, then oldest-first until the
/// cache is at or under maxMB. Returns bytes freed. No-op (0) while
/// extra.tool.cache is off.
#ifdef __cplusplus
extern "C" unsigned long long DYLiteExtraToolsRunAutoCacheClean(void);
#else
unsigned long long DYLiteExtraToolsRunAutoCacheClean(void);
#endif

/// JSON of every DYLite config key (known prefixes only, secrets and
/// auth.* stripped). Complements DYLiteServicesExportConfigJSON, which
/// only snapshots its fixed known-key list.
#ifdef __cplusplus
extern "C" NSString *DYLiteExtraToolsExportFullBackupJSON(void);
#else
NSString *DYLiteExtraToolsExportFullBackupJSON(void);
#endif

/// Apply a backup produced above. Returns keys applied, or -1 if malformed.
/// Foreign / secret-looking / auth.* keys in the payload are ignored.
#ifdef __cplusplus
extern "C" NSInteger DYLiteExtraToolsImportFullBackupJSON(NSString *json);
#else
NSInteger DYLiteExtraToolsImportFullBackupJSON(NSString *json);
#endif

/// Generate one AI comment draft for the given post context. Uses the
/// user-configured endpoint/model/key, or local templates when
/// extra.tool.ai.localTemplate is on / no API is configured. The draft is
/// returned to the caller only -- nothing is posted anywhere.
/// Completion runs on the main queue; exactly one of draft/error is set.
#ifdef __cplusplus
extern "C" void DYLiteExtraToolsGenerateAIDraft(
    NSString *context,
    void (^completion)(NSString * _Nullable draft, NSError * _Nullable error));
#else
void DYLiteExtraToolsGenerateAIDraft(
    NSString *context,
    void (^completion)(NSString * _Nullable draft, NSError * _Nullable error));
#endif

NS_ASSUME_NONNULL_END
