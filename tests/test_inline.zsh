#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
repo_root=$(cd "$thisdir/.." && pwd)
source "$repo_root/zpredict.plugin.zsh"

echo "InlineView unit tests"

ZPREDICT_MIN_CHARS=2

# suffix computation
suf=$(_zpredict_compute_suffix 'git sta' 'git status')
if [[ "$suf" != 'tus' ]]; then
  echo "FAIL: suffix computed '$suf' expected 'tus'"; exit 2
fi
echo "[OK] suffix computation"

# exact command
suf2=$(_zpredict_compute_suffix 'git status' 'git status')
if [[ -n "$suf2" ]]; then
  echo "FAIL: exact command produced non-empty suffix"; exit 2
fi
echo "[OK] exact command"

# unrelated candidate
suf3=$(_zpredict_compute_suffix 'git sta' 'docker ps')
if [[ -n "$suf3" ]]; then
  echo "FAIL: unrelated candidate produced suffix"; exit 2
fi
echo "[OK] unrelated candidate"

# min chars
ZPREDICT_MIN_CHARS=4
_ZPREDICT_CURRENT_PREDICTION=''
_ZPREDICT_CURRENT_SUFFIX=''
_zpredict_update_prediction_for_buffer 'gi'
if [[ -n "${_ZPREDICT_CURRENT_PREDICTION}" ]]; then
  echo "FAIL: prediction created below min chars"; exit 2
fi
echo "[OK] min chars enforcement"

# acceptance logic (pure)
lines=( ${(ps:\x1F:)$( _zpredict_apply_accept 'git sta' 'git status' 7 )} )
if [[ "${lines[1]}" != 'git status' || $(( ${lines[2]:-0} )) -ne 10 ]]; then
  echo "FAIL: acceptance failed got '${lines[1]}' cursor ${lines[2]:-}"; exit 2
fi
echo "[OK] acceptance helper"

# cursor safety
lines2=( ${(ps:\x1F:)$( _zpredict_apply_accept 'git sta' 'git status' 3 )} )
if [[ "${lines2[1]}" != 'git sta' || $(( ${lines2[2]:-0} )) -ne 3 ]]; then
  echo "FAIL: acceptance should not apply when cursor not at end"; exit 2
fi
echo "[OK] cursor safety"

echo "All inline unit tests passed"
