#!/bin/bash
err=$(mktemp)
xcrun clang "$@" 2>"$err"
code=$?
cat "$err" >&2
if [ $code -ne 0 ]; then
  grep -E 'error:|Undefined symbols|undefined|duplicate symbol|ld: |^ +_[A-Za-z]|referenced from' "$err" | head -25 | while IFS= read -r line; do echo "::error::$line"; done
fi
rm -f "$err"
exit $code
