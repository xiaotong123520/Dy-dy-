# Feature migration matrix

Status is tracked per feature. "Implemented" means code exists; it does not mean tested on every Douyin build.

| Area | Feature | Status | Acceptance gate |
|---|---|---|---|
| Core | Bundle ID guard and module bootstrap | Implemented | Verify injection scope |
| Preferences | Master switch and persistent settings | Implemented | Verify preference pane |
| Theme | Configurable global tint color | Implemented | Validate light/dark UI and reset |
| Comments | Remove author prefix from native copy result | Experimental implementation | Confirm target class/method on each app build |
| Privacy | Local passive audit status | Scaffold | Must not capture request data or upload |
| Home/video UI | Layout, progress and presentation | Planned | Version-specific UI regression |
| Ads/content | Feed ad and special-card filtering | Planned | Stable source identification; preserve feed contracts |
| Profile | Display and tab customization | Planned | No profile scraping |
| Chat | Appearance and local display helpers | Planned | No message harvesting |
| Live | Display overlays and presentation controls | Planned | No automated engagement |
| Media | User-initiated save/export helpers | Planned | Respect permissions and creator rights |
| Compatibility | Version gates and graceful disable | In progress | Fail closed on unknown app versions |
| Account automation | Automated follow/like/bulk actions | Excluded | Not in initial scope |
| Authorization | License and entitlement behavior | Excluded pending ownership proof | No bypass or spoofing |

## Migration process
1. Identify user-visible behavior from source or reproducible tests.
2. Confirm upstream license, exact commit and additional restrictions.
3. Prefer independent implementation; record provenance for any adaptation.
4. Experimental behavior defaults off.
5. Test on disposable devices and supported app builds.
6. Document behavior, privacy impact, and rollback.
