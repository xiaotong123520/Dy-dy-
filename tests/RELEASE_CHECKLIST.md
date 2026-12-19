# Release checklist

- [ ] Build rootless package with Theos.
- [ ] Build rootful package with Theos.
- [ ] Confirm tweak injects only into com.ss.iphone.ugc.Aweme.
- [ ] Confirm master switch disables every module.
- [ ] Confirm accent color validates HEX and leaves invalid values unchanged.
- [ ] Confirm comment-copy module is inactive when target class/selector is absent.
- [ ] Confirm content filters are off by default.
- [ ] Confirm filters only match explicit accessibilityIdentifier values.
- [ ] Confirm no ordinary feed card is hidden on supported app builds.
- [ ] Confirm no network request, cookie, token, password, or device identifier is collected.
- [ ] Confirm passive audit does not intercept or upload traffic.
- [ ] Test app launch, feed scroll, profile, comments, chat, and live playback for regressions.
- [ ] Record exact Douyin version, iOS version, device architecture, and test result.
