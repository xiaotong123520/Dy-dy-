// DYLiteXuuZDisplay.h
// Module 5 (XuuZ local display tweaks), clean-room: written from scratch
// against the DYLiteCore API only. Only feature *names* were compared
// with the closed-source reference; no reference code was seen or copied.
// ARC required.
//
// 纯本机显示修改（自慰式改数）：只改本机屏幕上已经渲染出来的文字，
// 不改服务器数据、不改账号真实天数/等级、他人看不到、截图之外无任何
// 效力。真实火花天数与粉丝团等级以服务器为准，本模块不发送任何请求，
// 也不拦截/伪造任何接口返回。
// Local-display only: this rewrites already-rendered label text on this
// device. It never changes server-side data, sends no requests, and
// intercepts/forges no API responses; other users see the real values.
//
// Everything defaults OFF under the "xuuz." prefix:
//   xuuz.display.sparkDays        BOOL, default NO
//   xuuz.display.sparkDaysValue   number (DYLDouble), days to show;
//                                 <= 0 means "not set": no replacement
//                                 and no scanning for this item
//   xuuz.display.fansLevel        BOOL, default NO
//   xuuz.display.fansLevelValue   number (DYLDouble), level to show;
//                                 <= 0 means "not set", as above
//
// Behaviour:
//   * 火花天数： labels containing 火花…天 / …天…火花 / 🔥…天 /
//     火花天数：N have their day count replaced; a standalone "N天" (or a
//     bare number next to a 火花天数 caption) is replaced when a nearby
//     sibling label mentions 火花.
//   * 粉丝团等级： labels containing 粉丝团/灯牌 with Lv.N or N级 (the
//     same replacement covers the wallet's 粉丝团数据 rows, where the
//     粉丝团 caption may sit in a sibling label), plus standalone short
//     "Lv.N" / "N级" labels. 财富/荣誉/会员/主播 Lv labels and
//     粉丝团人数/成员 counts are deliberately left alone.
//   * No method hooks (UILabel.setText: is already owned elsewhere and
//     DYLHook is first-wins): a bounded view-tree scan runs at most
//     about once a second, only while at least one item above is on
//     with a value set. While everything is off there is no timer and
//     no scanning at all -- turning an item off restores the original
//     text of the labels it touched (tracked weakly) and stops.
//   * Anti-flicker: a label already showing the target text is never
//     rewritten; originals are kept in associated objects, attributed
//     label styling is preserved across the number swap, and host
//     rewrites (cell reuse) are followed rather than fought.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Idempotent installer; safe to call more than once / off the main
/// thread. Installs only a settings-change observer up front: with both
/// switches off (the default) it starts no timer, scans nothing and
/// changes nothing. Flipping xuuz.display.* in settings takes effect
/// via DYLiteSettingsChangedNotification without reinstalling.
#ifdef __cplusplus
extern "C" void DYLiteXuuZDisplayInstall(void);
#else
void DYLiteXuuZDisplayInstall(void);
#endif

NS_ASSUME_NONNULL_END
