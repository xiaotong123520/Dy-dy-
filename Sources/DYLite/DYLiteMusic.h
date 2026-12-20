// DYLiteMusic.h
// Online music module (tool.music, default OFF). Talks only to the public
// Meting API at api.i-meto.com, sending nothing but the search keyword and
// song ids — no account, no cookies.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Install the floating capsule mini-player if tool.music is on.
void DYLiteMusicInstall(void);

/// Present the music page (search / favorites / recent / player + lyrics).
void DYLiteMusicPresent(void);

/// Toggle play/pause of the current track (no-op if nothing loaded).
void DYLiteMusicTogglePlayback(void);

NS_ASSUME_NONNULL_END
