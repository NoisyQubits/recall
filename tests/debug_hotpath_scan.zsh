#!/usr/bin/env zsh
set -x
hot_files=( "lib/hooks.zsh" "lib/state.zsh" "lib/ranking.zsh" "lib/history.zsh" )
banned=(sort sed uniq head grep awk cut tail cat wc git fzf atuin python node ruby brew)
for hf in "${hot_files[@]}"; do
  echo "Scanning $hf"
  lineno=0
  while IFS= read -r line || [ -n "$line" ]; do
    ((lineno++))
    s=${line##[[:space:]]}
    [[ $s = \#* ]] && continue
    [[ $line = *tests/fixtures/* ]] && continue
    for b in ${banned[@]}; do
      if [[ "$line" =~ (^|[^[:alnum:]_])$b([^[:alnum:]_]|$) ]]; then
        echo "MATCH in $hf:$lineno -> $line"
      fi
    done
  done < $hf
done
