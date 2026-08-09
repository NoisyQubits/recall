#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
repo_root=$(cd "$thisdir/.." && pwd)
source "$repo_root/recall.plugin.zsh"

echo "Regression tests"

# Ensure we use temporary files for any generated history fixtures
ext_tmp=''
special_tmp=''
invalid_tmp=''
repo_backup=$(mktemp)
trap 'rm -f "$ext_tmp" "$special_tmp" "$invalid_tmp" "$repo_backup"' EXIT

# Arithmetic/regression: run in a strict subshell (set -e) to ensure no exit
zsh -c "set -euo pipefail; source \"$repo_root/recall.plugin.zsh\"; source \"$repo_root/lib/ranking.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _recall_get_candidates 'git sta' 5" >/dev/null
echo "[OK] arithmetic/strict-mode invocation"

# Deduplication & ordering
out=$( zsh -c "source \"$repo_root/recall.plugin.zsh\"; source \"$repo_root/lib/ranking.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _recall_get_candidates 'git sta' 5" )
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
out2=$( zsh -c "source \"$repo_root/recall.plugin.zsh\"; source \"$repo_root/lib/history.zsh\"; _recall_parse_history_file \"$ext_tmp\"" )
if ! echo "$out2" | grep -q 'echo "hello;world"'; then
  echo "FAIL: extended history parsing failed"; exit 2
fi
echo "[OK] extended history parsing"

# Extended-history entries must also be used by ranking, not just the parser.
out2_rank=$( zsh -c "source \"$repo_root/recall.plugin.zsh\"; HISTFILE=\"$ext_tmp\"; _recall_get_candidates 'git st' 5" )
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
out3=$( zsh -c "source \"$repo_root/recall.plugin.zsh\"; source \"$repo_root/lib/ranking.zsh\"; HISTFILE=\"$special_tmp\"; _recall_get_candidates 'echo ' 5" )
if ! echo "$out3" | grep -q 'echo "a; b"'; then
  echo "FAIL: special chars not preserved"; exit 2
fi
echo "[OK] semicolon/quote preservation"

# Corrupt/non-UTF-8 history bytes must be skipped silently rather than causing
# zsh's locale-aware regex matcher to report "illegal byte sequence".
invalid_tmp=$(mktemp)
printf 'git status\nbad \377 byte\ngit stash\n' > "$invalid_tmp"
invalid_output=$( LC_ALL=C.UTF-8 zsh -f -c "source \"$repo_root/recall.plugin.zsh\"; HISTFILE=\"$invalid_tmp\"; _recall_get_candidates 'git st' 5" 2>&1 )
if [[ "$invalid_output" != $'git status\ngit stash' ]]; then
  echo "FAIL: malformed history was not skipped cleanly: $invalid_output"; exit 2
fi
echo "[OK] malformed history bytes skipped"

# RECALL_MIN_CHARS honored
repo_backup=$(mktemp)
env | grep RECALL_MIN_CHARS > "$repo_backup" || true
RECALL_MIN_CHARS=3
out4=$( zsh -c "source \"$repo_root/recall.plugin.zsh\"; source \"$repo_root/lib/ranking.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _recall_get_candidates 'gi' 5" )
if [[ -n "${out4}" ]]; then
  echo "FAIL: MIN_CHARS not honored"; exit 2
fi
echo "[OK] RECALL_MIN_CHARS enforced"

# The interactive update path must retain its cache in the current shell.
cache_count=$( zsh -c "source \"$repo_root/recall.plugin.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _recall_update_prediction_for_buffer 'git sta'; print -r -- \"\${#_RECALL_CACHE_CMDS[@]}\"" )
if [[ "$cache_count" -ne 7 ]]; then
  echo "FAIL: interactive cache was not retained (count=$cache_count)"; exit 2
fi
echo "[OK] interactive cache retained"

# Finishing a line must update the warm cache in place. Rebuilding it during
# the next redraw is perceptible as input lag with large history files.
cache_lifecycle=$( zsh -c "source \"$repo_root/recall.plugin.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _recall_update_prediction_for_buffer 'git sta'; BUFFER='git status --new'; recall-line-finish; print -r -- \"\${_RECALL_HISTORY_CACHE_LOADED}:\${_RECALL_CACHE_INDEX[git status --new]-0}\"" )
if [[ "$cache_lifecycle" != 1:<-> ]]; then
  echo "FAIL: line-finish invalidated or failed to update the cache ($cache_lifecycle)"; exit 2
fi
echo "[OK] line-finish keeps cache warm"

# Incremental eviction must preserve exactly the same ranking as reparsing the
# bounded history window.
special_tmp=$(mktemp)
print -l -- 'git a' 'git b' 'git b' 'git c' > "$special_tmp"
RECALL_HISTORY_LIMIT=4
HISTFILE=$special_tmp
_recall_invalidate_history_cache
_recall_load_history_cache "$HISTFILE"
_recall_record_history_command 'git c'
typeset -a incremental_rows rebuilt_rows
for index in "${_RECALL_CACHE_ORDER[@]}"; do
  incremental_rows+=("${_RECALL_CACHE_CMDS[$index]}=${_RECALL_CACHE_FREQS[$index]}")
done
print -r -- 'git c' >> "$special_tmp"
_recall_invalidate_history_cache
_recall_load_history_cache "$HISTFILE"
for index in "${_RECALL_CACHE_ORDER[@]}"; do
  rebuilt_rows+=("${_RECALL_CACHE_CMDS[$index]}=${_RECALL_CACHE_FREQS[$index]}")
done
if [[ "${(j:|:)incremental_rows}" != "${(j:|:)rebuilt_rows}" ]]; then
  echo "FAIL: incremental eviction changed ranking"; exit 2
fi
RECALL_HISTORY_LIMIT=10000
echo "[OK] incremental eviction matches full rebuild"

# A zero result limit must return no candidates rather than one candidate.
zero_results=$( zsh -c "source \"$repo_root/recall.plugin.zsh\"; HISTFILE=\"$repo_root/tests/fixtures/history.txt\"; _recall_get_candidates 'git sta' 0" )
if [[ -n "$zero_results" ]]; then
  echo "FAIL: zero result limit returned candidates"; exit 2
fi
echo "[OK] zero result limit"

echo "Checking actual hot-path function bodies for external subprocess invocations"
typeset -a hot_funcs
hot_funcs=(recall-line-pre-redraw _recall_update_prediction_for_buffer _recall_get_candidates _recall_parse_history_file _recall_load_history_cache)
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
RECALL_MAX_RESULTS=3
source "$repo_root/recall.plugin.zsh"
if [[ "$RECALL_MAX_RESULTS" -ne 3 ]]; then
  echo "FAIL: user config overwritten"; exit 2
fi
echo "[OK] user config preserved"

echo "All regression tests passed"
