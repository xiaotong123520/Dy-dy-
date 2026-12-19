# Release checklist

- [ ] Build rootless package with Theos.
- [ ] Build rootful package with Theos.
- [ ] Confirm tweak injects only into com.ss.iphone.ugc.Aweme.
- [ ] Confirm master switch disables every module.
- [ ] Confirm accent color validates HEX and leaves invalid values unchanged.
- [ ] Confirm comment-copy module is inactive when target class/selector is absent.
- [ ] Confirm content filters are off by default and restore original hidden state when disabled.
- [ ] Confirm filters only match explicit accessibilityIdentifier values.
- [ ] Confirm no ordinary feed card is hidden on supported app builds.
- [ ] Export settings and verify no account secrets or personal data are present.
- [ ] Import valid settings JSON; reject malformed JSON and ignore unknown keys.
- [ ] Test document picker and share sheet on iPhone and iPad.
- [ ] Confirm no network request, cookie, token, password, or device identifier is collected.
- [ ] Confirm passive audit does not intercept or upload traffic.
- [ ] Test app launch, feed scroll, profile, comments, chat, and live playback for regressions.
- [ ] Record exact Douyin version, iOS version, device architecture, and test result.


## Device-bound authorization (not release-ready until every item passes)
- [ ] Confirm Secure Enclave key creation on supported iPhone hardware.
- [ ] Confirm software Keychain fallback is explicitly reported as not hardware-backed.
- [ ] Confirm an existing key survives app/process restart without silent rotation.
- [ ] Confirm Preferences and injected Tweak use one proven identity through a reviewed IPC/access-group design; never assume separate host processes share Keychain items.
- [ ] Confirm enrollment challenge is random, short-lived, single-use, and signature-verified server-side.
- [ ] Confirm profile is a valid Apple Configuration Profile with a working SCEP/CA endpoint, not merely a custom plist payload.
- [ ] Confirm iOS displays its native profile installation flow and cancellation leaves the plugin unauthorized.
- [ ] Confirm the installed certificate identity is readable by the injected Tweak on the target jailbreak/iOS versions.
- [ ] Confirm the signed entitlement binds product, license ID, expiry, and the exact public-key fingerprint.
- [ ] Confirm a profile issued for device A is rejected on device B.
- [ ] Confirm tampering, expiry, revocation, replayed challenges, and missing identity all fail closed.
- [ ] Confirm no private key or CA signing key is present in Git history, package artifacts, or client logs.
- [ ] Record actual iPhone model, iOS version, jailbreak/bootstrap, Douyin version, and test evidence.
