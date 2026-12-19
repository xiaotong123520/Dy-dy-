# Source review and provenance

Review date: 2026-12-19.

## DYKiller
Repository: https://github.com/HierarchThurs/DYKiller
Observed repository metadata reports MIT. Its README also states the project is for learning/testing and prohibits commercial use. DYNext does not copy its implementation files. Feature behavior is used as a research checklist only until the license/notice discrepancy and author intent are clarified.

## Huami DYYY
Repository: https://github.com/huami1314/DYYY
Observed repository metadata reports MIT. Its README states non-commercial use and a 24-hour deletion request. DYNext does not copy implementation files or assets. Its feature descriptions and build layout are treated as research references only; no redistribution of DYYY source is performed.

## DYIns
The user supplied a compiled universal Mach-O binary. It is not source code. Static strings/selectors are only candidate evidence; they do not prove runtime behavior. No binary code is included in DYNext.

## Migration rule
Prefer independent implementations based on documented, user-visible behavior. If source adaptation is ever proposed, record exact commit, license file, notices, provenance, and compatibility restrictions before including it.
