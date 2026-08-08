#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
repo_root=$(cd "$thisdir/.." && pwd)
source "$repo_root/zpredict.plugin.zsh"
source "$repo_root/lib/history.zsh"

fixture="$repo_root/tests/fixtures/history.txt"

print "Parsing fixture..."
if _zpredict_parse_history_file "$fixture" | sed -n '1,3p' >/dev/null; then
  echo OK
else
  echo FAIL
  exit 1
fi
