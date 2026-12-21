// DYLiteFixCopyMusic.h
// extra.dyyy.gesture.copyMusic — 评论音乐点击复制.
// While the switch is on, visible music-name labels/buttons get a
// non-blocking tap gesture; tapping copies the cleaned music name.
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif
/// Idempotent installer; safe to call more than once / off the main thread.
void DYLiteFixCopyMusicInstall(void);
#ifdef __cplusplus
}
#endif
