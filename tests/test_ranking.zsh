#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
repo_root=$(cd "$thisdir/.." && pwd)
source "$repo_root/zpredict.plugin.zsh"
source "$repo_root/lib/history.zsh"
source "$repo_root/lib/ranking.zsh"

fixture="$repo_root/tests/fixtures/history.txt"

# use fixture as HISTFILE for the test
HISTFILE="$fixture"

query="git sta"
echo "Query: $query"
results=()
while IFS= read -r line; do
  results+=("$line")
done <<< "$( zsh -c "source \"$repo_root/zpredict.plugin.zsh\"; source \"$repo_root/lib/ranking.zsh\"; HISTFILE=\"$fixture\"; _zpredict_get_candidates \"$query\" 5" )"

expected=(
  'git status'
  'git status --short'
  'git stash'
)

for i in 1 2 3; do
  if [[ "${results[$i]:-}" != "${expected[$i]}" ]]; then
    echo "Ranking test failed: expected ${expected[$i]} got ${results[$i]:-}"
    exit 2
  fi
done

echo OK
