// DYLiteMusic.h
// Online music module (tool.music, default OFF). Talks only to the public
// Meting API at api.i-meto.com, sending nothing but the search keyword and
// song ids — no account, no cookies.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install the floating capsule mini-player if tool.music is on.
#ifdef __cplusplus
extern "C" void DYLiteMusicInstall(void);
#else
void DYLiteMusicInstall(void);
#endif

/// Present the music page (search / favorites / recent / player + lyrics).
#ifdef __cplusplus
extern "C" void DYLiteMusicPresent(void);
#else
void DYLiteMusicPresent(void);
#endif

/// Toggle play/pause of the current track (no-op if nothing loaded).
#ifdef __cplusplus
extern "C" void DYLiteMusicTogglePlayback(void);
#else
void DYLiteMusicTogglePlayback(void);
#endif

NS_ASSUME_NONNULL_END
