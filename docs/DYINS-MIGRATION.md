# DYIns static inventory and migration decisions

The supplied DYIns artifact is a universal Mach-O binary (arm64 + arm64e), not its original source tree. Static strings and selectors suggest feature families but do not prove execution.

Candidate families: home/video UI, profile, chat, live, comments/media, feedback/network, WebView bridge, authorization/backup, and account automation.

| Family | Decision | Evidence needed |
|---|---|---|
| Theme/layout and playback presentation | Candidate for independent implementation | UI behavior and version-specific tests |
| Profile display | Candidate | Hook validation and privacy review |
| Chat appearance | Candidate | Rendering tests; no message harvesting |
| Live display | Staged candidate | Runtime behavior and compatibility |
| Comment utilities | Staged candidate | Confirm user-visible behavior and content permissions |
| Feedback upload | Excluded pending audit | Call graph, consent, payload, endpoint ownership |
| WebView bridge | Excluded pending audit | Origin/action allowlists and validation |
| Auto-follow/auto-like/bulk actions | Excluded | No silent account actions |
| Authorization/license | Not migrated from binary | Ownership and protocol documentation; no bypass |
| Third-party endpoints | Excluded pending review | Ownership, terms, payload and privacy |

No DYIns binary routines are embedded in this repository.
