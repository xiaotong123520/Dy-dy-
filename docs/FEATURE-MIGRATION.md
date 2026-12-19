# Feature migration matrix

"Implemented" means code exists, not that it is compatible with every Douyin release.

| Area | Feature | Status | Acceptance gate |
|---|---|---|---|
| Core | Bundle ID guard and module bootstrap | Implemented | Verify injection scope |
| Preferences | Master switch and persistent settings | Implemented | Verify preference pane |
| Theme | Configurable global tint color | Implemented | Validate light/dark UI and reset |
| Comments | Remove author prefix from native copy result | Experimental | Confirm target class/method on each app build |
| Content | Hide explicitly identified sponsored cards | Experimental | Verify accessibility identifiers on target build |
| Content | Hide explicitly identified commerce cards | Experimental | Verify identifiers and ensure no ordinary content is hidden |
| Backup | Export/import allowlisted local settings JSON | Implemented | Test malformed files, unknown keys, and iPad share/picker UI |
| Privacy | Local passive audit status | Scaffold | Must not capture request data or upload |
| Home/video UI | Layout, progress and presentation | Planned | Version-specific UI regression |
| Profile | Display and tab customization | Planned | No profile scraping |
| Chat | Appearance and local display helpers | Planned | No message harvesting |
| Live | Display overlays and presentation controls | Planned | No automated engagement |
| Danmaku | Local color and style presentation | Planned | Rendering regression |
| Floating controls | User-positioned speed/clear-screen controls | Planned | Gesture, safe-area and persistence tests |
| Media | User-initiated save/export helpers | Planned | Respect permissions and creator rights |
| Download parser | User-provided resource parser | Planned | Strict URL validation; no credential forwarding |
| Compatibility | Version gates and graceful disable | In progress | Fail closed on unknown app versions |
| Account automation | Automated follow/like/bulk actions | Excluded | No silent account actions |
| Authorization | License and entitlement bypass/spoofing | Excluded | No bypass or spoofing |

## Migration process
1. Identify user-visible behavior from source or reproducible tests.
2. Confirm upstream license, exact commit and additional restrictions.
3. Prefer independent implementation; record provenance for any adaptation.
4. Experimental behavior defaults off.
5. Test on disposable devices and supported app builds.
6. Document behavior, privacy impact, and rollback.
