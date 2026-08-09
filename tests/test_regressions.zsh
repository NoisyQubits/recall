#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
repo_root=$(cd "$thisdir/.." && pwd)
source "$repo_root/zpredict.plugin.zsh"

echo "Regression tests"

# Ensure we use temporary files for any generated history fixtures
ext_tmp=''
special_tmp=''
repo_backup=$(mktemp)
trap 'rm -f "$ext_tmp" "$special_tmp" "$repo_backup"' EXIT

# Arithmetic/regression: run in a strict subshell (set -e) to ensure no exit
zsh -c "set -euo pipefail; source \"$repo_root/zpredict.plugin.zsh\"; source \"$repo_root/lib/ranking.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _zpredict_get_candidates 'git sta' 5" >/dev/null
echo "[OK] arithmetic/strict-mode invocation"

# Deduplication & ordering
out=$( zsh -c "source \"$repo_root/zpredict.plugin.zsh\"; source \"$repo_root/lib/ranking.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _zpredict_get_candidates 'git sta' 5" )
lines=( ${(f)out} )
if [[ "${lines[1]}" != "git status" ]]; then
  echo "FAIL: first candidate was '${lines[1]}'"; exit 2
fi
if [[ "${lines[2]}" != "git status --short" ]]; then
  echo "FAIL: second candidate was '${lines[2]}'"; exit 2
fi
if [[ "${lines[3]}" != "git stash" ]]; then
  echo "FAIL: third candidate was '${lines[3]}'"; exit 2
fi
echo "[OK] ordering and deduplication"

# EXTENDED_HISTORY parsing
ext_tmp=$(mktemp)
cat > "$ext_tmp" <<'EOF'
: 1786201000:0;echo "hello;world"
: 1786202000:0;git status
: 1786203000:0;git status --short
EOF
out2=$( zsh -c "source \"$repo_root/zpredict.plugin.zsh\"; source \"$repo_root/lib/history.zsh\"; _zpredict_parse_history_file \"$ext_tmp\"" )
if ! echo "$out2" | grep -q 'echo "hello;world"'; then
  echo "FAIL: extended history parsing failed"; exit 2
fi
echo "[OK] extended history parsing"

# Extended-history entries must also be used by ranking, not just the parser.
out2_rank=$( zsh -c "source \"$repo_root/zpredict.plugin.zsh\"; HISTFILE=\"$ext_tmp\"; _zpredict_get_candidates 'git st' 5" )
lines2_rank=( ${(f)out2_rank} )
if [[ "${lines2_rank[1]:-}" != "git status" || "${lines2_rank[2]:-}" != "git status --short" ]]; then
  echo "FAIL: extended history ranking failed: ${lines2_rank[*]}"; exit 2
fi
echo "[OK] extended history ranking"

# Commands with semicolons and quotes produce candidates
special_tmp=$(mktemp)
cat > "$special_tmp" <<'EOF'
echo "a; b"
git status
git status --short
EOF
out3=$( zsh -c "source \"$repo_root/zpredict.plugin.zsh\"; source \"$repo_root/lib/ranking.zsh\"; HISTFILE=\"$special_tmp\"; _zpredict_get_candidates 'echo ' 5" )
if ! echo "$out3" | grep -q 'echo "a; b"'; then
  echo "FAIL: special chars not preserved"; exit 2
fi
echo "[OK] semicolon/quote preservation"

# ZPREDICT_MIN_CHARS honored
repo_backup=$(mktemp)
env | grep ZPREDICT_MIN_CHARS > "$repo_backup" || true
ZPREDICT_MIN_CHARS=3
out4=$( zsh -c "source \"$repo_root/zpredict.plugin.zsh\"; source \"$repo_root/lib/ranking.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _zpredict_get_candidates 'gi' 5" )
if [[ -n "${out4}" ]]; then
  echo "FAIL: MIN_CHARS not honored"; exit 2
fi
echo "[OK] ZPREDICT_MIN_CHARS enforced"

# The interactive update path must retain its cache in the current shell.
cache_count=$( zsh -c "source \"$repo_root/zpredict.plugin.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _zpredict_update_prediction_for_buffer 'git sta'; print -r -- \"\${#_ZPREDICT_CACHE_CMDS[@]}\"" )
if [[ "$cache_count" -ne 7 ]]; then
  echo "FAIL: interactive cache was not retained (count=$cache_count)"; exit 2
fi
echo "[OK] interactive cache retained"

# A zero result limit must return no candidates rather than one candidate.
zero_results=$( zsh -c "source \"$repo_root/zpredict.plugin.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _zpredict_get_candidates 'git sta' 0" )
if [[ -n "$zero_results" ]]; then
  echo "FAIL: zero result limit returned candidates"; exit 2
fi
echo "[OK] zero result limit"

echo "Checking actual hot-path function bodies for external subprocess invocations"
typeset -a hot_funcs
hot_funcs=(zpredict-line-pre-redraw _zpredict_update_prediction_for_buffer _zpredict_get_candidates _zpredict_parse_history_file _zpredict_load_history_cache)
typeset -a hot_files
hot_files=("$repo_root/lib/hooks.zsh" "$repo_root/lib/state.zsh" "$repo_root/lib/ranking.zsh" "$repo_root/lib/history.zsh")
typeset -a banned=(sort sed uniq head grep awk cut tail cat wc git fzf atuin python node ruby brew)

for hf in "${hot_files[@]}"; do
  if [ ! -f "$hf" ]; then
    continue
  fi
  local lineno=0
  local in_fn=
  local fn_name=
  while IFS= read -r line || [ -n "$line" ]; do
    ((++lineno))
    # detect function entry: function NAME() {
    if [[ "$line" =~ ^[[:space:]]*function[[:space:]]+([_[:alnum:]]+)\(\) ]]; then
      fn_name=${match[1]}
      in_fn=0
      for f in ${hot_funcs[@]}; do
        if [[ "$fn_name" == "$f" ]]; then
          in_fn=1
          break
        fi
      done
      continue
    fi
    # detect end of function by a line starting with '}' when in function
    if [[ -n "$in_fn" && "$line" =~ ^[[:space:]]*}\s*$ ]]; then
      in_fn=
      fn_name=
      continue
    fi
    if [[ -n "$in_fn" ]]; then
      # skip comments
      [[ "${line##[[:space:]]}" = \#* ]] && continue
      # skip strings referencing fixtures
      [[ "$line" == *tests/fixtures/* ]] && continue
      for b in ${banned[@]}; do
        if [[ "$line" =~ (^|[^[:alnum:]_])$b([^[:alnum:]_]|$) ]]; then
          echo "FAIL: banned external command '$b' found in $hf function $fn_name at line $lineno: $line"; exit 2
        fi
      done
    fi
  done < "$hf"
done
echo "[OK] hot-path contains no external subprocesses"

# Config preservation: user values should not be overwritten by sourcing
ZPREDICT_MAX_RESULTS=3
source "$repo_root/zpredict.plugin.zsh"
if [[ "$ZPREDICT_MAX_RESULTS" -ne 3 ]]; then
  echo "FAIL: user config overwritten"; exit 2
fi
echo "[OK] user config preserved"

echo "All regression tests passed"
