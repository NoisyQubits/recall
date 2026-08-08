#!/usr/bin/env zsh
# ranking and candidate selection for zpredict

# _zpredict_get_candidates <query> [max]
# prints candidates, one per line, best-first
function _zpredict_get_candidates() {
  local query=$1
  local max=${2:-${ZPREDICT_MAX_RESULTS}}
  if [ -z "$query" ] || [[ ${#query} -lt ${ZPREDICT_MIN_CHARS} ]]; then
    return 0
  fi

  local histfile=${HISTFILE:-$HOME/.zsh_history}
  local -a lines
  local i=0
  while IFS= read -r line || [ -n "$line" ]; do
    lines+=("$line")
    ((++i))
    if (( i >= ZPREDICT_HISTORY_LIMIT )); then
      break
    fi
  done < "$histfile"

  # build parallel arrays of unique commands preserving occurrence order
  local -a cmds freqs first last
  for (( idx_line=1; idx_line<=${#lines[@]}; idx_line++ )); do
    local line=${lines[$idx_line]}
    [ -z "$line" ] && continue
    local found=0
    for ((k=1; k<=${#cmds[@]}; k++)); do
      if [[ "${cmds[$k]}" == "$line" ]]; then
        freqs[$k]=$(( ${freqs[$k]:-0} + 1 ))
        last[$k]=$idx_line
        found=1
        break
      fi
    done
    if (( found == 0 )); then
      cmds+=($line)
      freqs+=(1)
      first+=($idx_line)
      last+=($idx_line)
    fi
  done

  local -a scored
  for ((k=1; k<=${#cmds[@]}; k++)); do
    local cmd=${cmds[$k]}
    local match_quality=0
    if [[ "$cmd" == "$query"* ]]; then
      match_quality=10000
    else
      if [[ "${(L)cmd}" == "${(L)query}"* ]]; then
        match_quality=8000
      else
        continue
      fi
    fi
    local frequency=${freqs[$k]:-0}
    local recency=${last[$k]}
    local firstocc=${first[$k]}
    local score=$(( match_quality + frequency * 100 ))
    local llen=${#cmd}
    scored+=("$score:$llen:$firstocc:$recency:$cmd")
  done

  if (( ${#scored[@]} == 0 )); then
    return 0
  fi

  printf "%s\n" "${scored[@]}" | sort -t: -k1,1nr -k3,3n -k2,2n -k4,4nr -k5,5 | cut -d: -f5- | sed -e 's/^ *//' | uniq | head -n $max
}
