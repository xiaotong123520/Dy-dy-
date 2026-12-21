// DYLiteXuuZConfig.h
// Module 10 (config & icons), clean-room: feature names only were compared
// against a closed-source reference; all code here is original and built
// solely on the DYLiteCore API. ARC required.
//
// What this module adds (everything defaults OFF):
//   xuuz.config.enabled   master switch for this module (default NO)
//   xuuz.config.iconMap   icon-name -> local image path mapping, stored as
//                         a JSON string ({"<iconName>": "<path>", ...}) so
//                         other modules can read it with DYLString() and so
//                         it travels inside a settings export. This module
//                         only *manages the mapping records*; clearing the
//                         map ("恢复原始图标") removes the key entirely.
//
// Panel contents:
//   * 插件设置导出/恢复 -- export every DYLite defaults entry whose key is
//     on the prefix whitelist (extra. gap. visual. tool. live. comment.
//     filter. batch. chat. service. fans. play. transform. bubble. board.
//     entry. voice. piece. shareCard. msgHeader. music. musicViz. float.
//     wallpaper. marquee. dy3. toolbox. xuuz.) as one JSON document the
//     user can copy or share; import by pasting JSON back, with the same
//     whitelist re-validated key by key before anything is applied.
//   * 图标映射素材管理 -- add / edit / delete icon-name = local-path
//     records, see whether each file currently exists, and one button to
//     clear all mappings (restore original icons).
//   * 账号数据处理说明 -- a plain-language page stating what this module
//     deliberately does NOT do (see hard limits).
//
// Hard limits, by design (login-bypass prevention):
//   * No login data is ever exported or imported: auth.* (authorization
//     state) and any key whose name looks like a secret (token / cookie /
//     password / secret / apiKey / aiKey / credential / session / login)
//     are stripped on export and rejected on import, even if a hand-made
//     payload contains them.
//   * No account backup, restore, switching, or delegated login. Moving to
//     a new device means logging in again through the host app itself;
//     a settings JSON can only restore plugin preferences.
//   * Import is merge-only (same keys overwritten, other keys untouched),
//     size/key-count capped, and only JSON-safe values (string / number /
//     array / dictionary) are accepted.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// Idempotent installer; safe to call more than once / off the main thread.
/// This module installs no hooks and runs no timers: while
/// xuuz.config.enabled is off it does nothing at all, and while on, all
/// behaviour is driven explicitly from the panel below.
void DYLiteXuuZConfigInstall(void);

/// Present the config & icons panel. Explicit user action, so it opens even
/// while xuuz.config.enabled is still off -- that is how the user turns it
/// on. The individual actions (export / import / icon edits) honour the
/// switch and ask the user to enable it first.
void DYLiteXuuZConfigPresentPanel(void);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
