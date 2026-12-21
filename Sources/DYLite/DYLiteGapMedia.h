// DYLiteGapMedia.h
// Gap-fill 4/10: download / media / tools.
//
// Clean-room note: scope chosen only from DY778's public feature list
// (README 功能一览 + module file names: ShareParser/ShareDownload/
// ShareMediaSaver/ShareAvatar/CaptionSearch/BackupZip/ToastPreferences/
// CacheCleaner/AudioBoost/RecordDuration) minus what DYLite already
// ships. No DY778 code, assets or config keys are reused.
//
// Already in DYLite (not repeated here): highest-bitrate no-watermark
// video / cover / music export / custom parser template for the current
// work (DYLiteDownload), batch image + Live Photo pair save, author
// avatar, work info card, share-menu hide/order/hide-create-group,
// audio boost, background mix, hide Now Playing, cache auto/manual
// clean, longer recording, music sleep timer (DYLiteExtraMedia),
// online music (DYLiteMusic), cache categories / storage stats /
// JSON backup + snapshots / settings search / quick entry / account
// tools (DYLiteExtraTools), comment sticker save (DYLiteExtraKiller).
//
// Missing items filled here (12), all keys "gap.media.*", default OFF:
//   1 pasteParse    BOOL paste share text / link and parse it (direct
//                   media URL, or the user's own tool.parserURL template)
//   2 selectiveSave BOOL tick a subset of parsed items before saving
//   3 queue         BOOL serial download queue: pause/resume/cancel/
//                   retry per item, with progress
//   4 history       BOOL download history list (re-download / copy /
//                   share file / delete / clear)
//   5 exportFiles   BOOL save downloads to Documents/GapMedia for
//                   Files/share export instead of only the photo album
//   6 shareRename   BOOL rename share-sheet buttons ("old=new,...")
//   7 shareText     BOOL custom share-text template {title}{author}{url}
//   8 captionSearch BOOL find keyword lines in clipboard caption text
//   9 backupZip     BOOL export/import config as a ZIP file (stored,
//                   secrets filtered out, size/path validated on import)
//  10 dedupe        BOOL skip URLs already downloaded before
//  11 limits        BOOL Wi-Fi-only downloads + per-file size cap
//  12 destination   BOOL custom album name + file-name template
//                   {date}{title}{index}{ext}
//
// Value keys (also gap.media.*): shareRenameMap, shareTextTemplate,
// albumName, fileNameTemplate (String); maxMB (Double, 0 = no cap);
// historyLog / seenLog (String JSON, written by this module).
//
// Honest limits: paste-parse of a normal work link needs the user's own
// parser template (tool.parserURL, same rule as DYLiteDownload); no
// endpoint or key is built in and no cookies are sent. The queue is
// in-memory (app restart drops pending jobs; history survives).
// Share-button renaming is a bounded visible-text scan like the other
// Extra modules; unidentified views are left untouched and originals
// are restored when the switch turns off.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install passive parts (share-rename scan, settings observer).
/// Idempotent; with everything off it starts no timer and changes
/// nothing. NOTE: the entry module must register this installer (not
/// done here, per task scope); the Makefile wildcard picks up the .m.
#ifdef __cplusplus
extern "C" void DYLiteGapMediaInstall(void);
#else
void DYLiteGapMediaInstall(void);
#endif

/// Present the gap-media panel (switches + tools). Explicit user
/// action, so it works even while every switch is off; each tool
/// still checks its own switch before doing network/file work.
#ifdef __cplusplus
extern "C" void DYLiteGapMediaPresentPanel(void);
#else
void DYLiteGapMediaPresentPanel(void);
#endif

/// Force one config re-read / share-rename pass. No-op before install.
#ifdef __cplusplus
extern "C" void DYLiteGapMediaRefresh(void);
#else
void DYLiteGapMediaRefresh(void);
#endif

NS_ASSUME_NONNULL_END
