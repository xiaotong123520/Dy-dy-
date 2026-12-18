# Feature migration matrix

Planning register only; not a claim that features are implemented.

| Area | Planned scope | State | Acceptance gate |
|---|---|---|---|
| Home/video UI | Layout, progress display, playback presentation | Planned | Version-specific UI regression |
| Theme | Colors, fonts, spacing, appearance presets | Planned | User-controlled and reversible |
| Profile | Display and tab customization | Planned | No profile scraping |
| Comments | Sorting/display helpers, copy utilities | Planned | Respect access and user action |
| Chat | Appearance and local display helpers | Planned | No message harvesting |
| Live | Display overlays and presentation controls | Planned | No automated engagement |
| Media | User-initiated save/export helpers | Planned | Respect permissions and creator rights |
| Privacy | Explainable local controls | Scaffold | No hidden telemetry |
| Network audit | Local metadata-only diagnostics | Passive placeholder | No headers, bodies, cookies, tokens, or uploads |
| Compatibility | Build/version gates | Planned | Fail closed on unknown app versions |
| Account automation | Automated follow/like/bulk actions | Excluded | Not in initial scope |
| Authorization | License and entitlement behavior | Excluded pending ownership proof | No bypass or spoofing |

## Process
1. Identify user-visible behavior from source or reproducible tests.
2. Confirm upstream license and exact commit before adapting code.
3. Implement independently or adapt only when permitted.
4. Experimental behavior defaults off.
5. Test on disposable devices and supported app builds.
6. Document behavior, privacy impact, and rollback.
