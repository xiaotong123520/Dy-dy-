# Comment copy module test cases

Run only on a disposable test account and a supported app build. The module is disabled by default.

| Case | Native clipboard result | Expected DYNext result |
|---|---|---|
| Normal copy, module off | `@Alice: hello` | Unchanged |
| Module on, ASCII colon | `@Alice: hello` | `hello` |
| Module on, full-width colon | `@Alice：你好` | `你好` |
| Module on, no author prefix | `plain text` | Unchanged |
| Module on, similar but non-matching prefix | `@Alice2: text` | Unchanged |
| Empty nickname | Any | Native behavior |
| Target class absent | Any | Module remains inactive; no crash |
| Target selector absent | Any | Module remains inactive; no crash |
| Master switch off | Any | Native behavior |
| Comment option off | Any | Native behavior |

Also verify:
- No clipboard reads occur before the user invokes the native copy action.
- No clipboard content is sent over the network or written to persistent logs.
- Only plain-text clipboard values are modified.
- App crashes or selector mismatches disable the feature rather than blocking the original action.
