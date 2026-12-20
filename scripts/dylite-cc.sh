#!/bin/bash
out="$("$@" 2>&1)"; code=$?
printf '%s\n' "$out"
if [ $code -ne 0 ]; then
  printf '%s\n' "$out" | grep -E 'error:' | head -20 | while IFS= read -r line; do echo "::error::$line"; done
fi
exit $code
