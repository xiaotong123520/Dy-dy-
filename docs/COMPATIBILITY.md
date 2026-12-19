# Compatibility policy

- Minimum deployment target: iOS 14.0.
- Intended architectures: arm64 and arm64e.
- Injection target: `com.ss.iphone.ugc.Aweme` only.
- Unknown app builds must fail closed for private runtime hooks.
- Public UIKit behavior may be used only when the feature is enabled and must preserve original behavior when disabled.
- Private classes/selectors are optional: resolve dynamically, check method availability, and skip installation if absent.
- Every new hook requires a test case for the original behavior, enabled behavior, disabled behavior, and missing-selector behavior.
- A package is not considered release-ready until it is installed and tested on a real jailbroken device.
