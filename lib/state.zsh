#!/usr/bin/env zsh
# Shared state and pure logic helpers for zpredict.

typeset -g _ZPREDICT_VIEW=${_ZPREDICT_VIEW:-${ZPREDICT_VIEW:-list}}
typeset -g _ZPREDICT_QUERY=''
typeset -g _ZPREDICT_CURRENT_PREDICTION=''
typeset -g _ZPREDICT_CURRENT_SUFFIX=''
typeset -g _ZPREDICT_LAST_BUFFER=''
typeset -g _ZPREDICT_SUPPRESS_BUFFER=''
typeset -g _ZPREDICT_STATUS_MESSAGE=''
typeset -g -a _ZPREDICT_CANDIDATES _ZPREDICT_RANKED_CANDIDATES
typeset -g -i _ZPREDICT_SELECTED=1

# History cache globals
typeset -g _ZPREDICT_HISTORY_CACHE_FILE=''
typeset -g _ZPREDICT_HISTORY_CACHE_LIMIT=''
typeset -g -i _ZPREDICT_HISTORY_CACHE_LOADED=0
typeset -g -a _ZPREDICT_CACHE_CMDS _ZPREDICT_CACHE_FREQS _ZPREDICT_CACHE_FIRST _ZPREDICT_CACHE_LAST _ZPREDICT_CACHE_ORDER

function _zpredict_invalidate_history_cache() {
  _ZPREDICT_HISTORY_CACHE_FILE=''
  _ZPREDICT_HISTORY_CACHE_LIMIT=''
  _ZPREDICT_HISTORY_CACHE_LOADED=0
  _ZPREDICT_CACHE_CMDS=()
  _ZPREDICT_CACHE_FREQS=()
  _ZPREDICT_CACHE_FIRST=()
  _ZPREDICT_CACHE_LAST=()
  _ZPREDICT_CACHE_ORDER=()
}

function _zpredict_load_history_cache() {
  local histfile=${1:-${HISTFILE:-$HOME/.zsh_history}}
  local -i limit=${ZPREDICT_HISTORY_LIMIT:-10000}
  (( limit < 1 )) && limit=1

  if (( _ZPREDICT_HISTORY_CACHE_LOADED )) \
    && [[ "${_ZPREDICT_HISTORY_CACHE_FILE}" == "$histfile" ]] \
    && [[ "${_ZPREDICT_HISTORY_CACHE_LIMIT}" == "$limit" ]]; then
    return 0
  fi

  _zpredict_invalidate_history_cache
  _ZPREDICT_HISTORY_CACHE_FILE=$histfile
  _ZPREDICT_HISTORY_CACHE_LIMIT=$limit
  if [ ! -r "$histfile" ]; then
    _ZPREDICT_HISTORY_CACHE_LOADED=1
    return 0
  fi

  # Keep only the most recent `limit` physical lines in a ring.  This bounds
  # memory while ensuring recency is based on the newest history, not the first
  # part of a large file.
  local -a ring
  local -i total=0 slot=0 count=0 start=1 j=0 idx=0 logical=0
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    (( ++total ))
    slot=$(( (total - 1) % limit + 1 ))
    ring[$slot]=$line
  done < "$histfile"

  if (( total > limit )); then
    count=$limit
    start=$(( total % limit + 1 ))
  else
    count=$total
  fi

  # Build unique commands and retain the metadata used by ranking.  Parsing is
  # done here rather than through command substitution so the cache remains in
  # the interactive shell process.
  local -A idx_map
  for (( j=0; j<count; j++ )); do
    idx=$(( (start - 1 + j) % limit + 1 ))
    line=${ring[$idx]-}
    _zpredict_parse_history_line "$line"
    line=$REPLY
    [ -z "$line" ] && continue
    (( ++logical ))
    if [[ -n "${idx_map[$line]-}" ]]; then
      local -i k=${idx_map[$line]}
      _ZPREDICT_CACHE_FREQS[$k]=$(( _ZPREDICT_CACHE_FREQS[$k] + 1 ))
      _ZPREDICT_CACHE_LAST[$k]=$logical
    else
      _ZPREDICT_CACHE_CMDS+=("$line")
      local -i newidx=${#_ZPREDICT_CACHE_CMDS[@]}
      idx_map[$line]=$newidx
      _ZPREDICT_CACHE_FREQS[$newidx]=1
      _ZPREDICT_CACHE_FIRST[$newidx]=$logical
      _ZPREDICT_CACHE_LAST[$newidx]=$logical
    fi
  done

  # Ranking metadata is independent of the query.  Pre-order command indexes
  # once so each subsequent keypress only performs prefix comparisons.
  local -a order_keys sorted_order_keys
  local -A order_index
  local order_key
  local -i order_i=0 order_frequency=0 order_recency=0 order_first=0
  for (( order_i=1; order_i<=${#_ZPREDICT_CACHE_CMDS[@]}; order_i++ )); do
    order_frequency=${_ZPREDICT_CACHE_FREQS[$order_i]:-1}
    order_recency=${_ZPREDICT_CACHE_LAST[$order_i]:-0}
    order_first=${_ZPREDICT_CACHE_FIRST[$order_i]:-0}
    order_key="${(l:10::0:)$((100000000 - order_frequency))}:${(l:10::0:)${order_first}}:${(l:6::0:)${#_ZPREDICT_CACHE_CMDS[$order_i]}}:${(l:10::0:)$((100000000 - order_recency))}:${(l:10::0:)${order_i}}"
    order_keys+=("$order_key")
    order_index[$order_key]=$order_i
  done
  sorted_order_keys=( ${(o)order_keys} )
  for order_key in "${sorted_order_keys[@]}"; do
    _ZPREDICT_CACHE_ORDER+=("${order_index[$order_key]}")
  done
  _ZPREDICT_HISTORY_CACHE_LOADED=1
}

# Compute the suffix given a buffer and a candidate. Pure string function.
## Usage: _zpredict_compute_suffix <buffer> <candidate>
function _zpredict_compute_suffix() {
  local buffer=${1:-}
  local candidate=${2:-}
  REPLY=''
  # empty inputs -> no suffix
  if [ -z "$buffer" ] || [ -z "$candidate" ]; then
    print -rn -- "$REPLY"
    return 0
  fi
  # candidate must start with buffer exactly
  if [[ "$candidate" == "$buffer" ]]; then
    print -rn -- "$REPLY"
    return 0
  fi
  if [[ "$candidate" == "$buffer"* ]]; then
    REPLY=${candidate[$(( ${#buffer} + 1 )),-1]}
    print -rn -- "$REPLY"
    return 0
  fi
  print -rn -- "$REPLY"
}

# Compute ranked candidates for a buffer and update the shared prediction state.
function _zpredict_update_prediction_for_buffer() {
  local buffer=${1:-}
  _ZPREDICT_QUERY=$buffer
  _ZPREDICT_CURRENT_PREDICTION=''
  _ZPREDICT_CURRENT_SUFFIX=''
  _ZPREDICT_CANDIDATES=()
  _ZPREDICT_RANKED_CANDIDATES=()
  _ZPREDICT_SELECTED=1

  # basic guards
  if [ -z "$buffer" ]; then
    return 0
  fi
  if [[ -z "${buffer//[[:space:]]/}" ]]; then
    return 0
  fi
  if (( ${#buffer} < ${ZPREDICT_MIN_CHARS:-2} )); then
    return 0
  fi

  _zpredict_rank_candidates "$buffer" "${ZPREDICT_MAX_RESULTS:-7}" 2>/dev/null || true
  if (( ${#_ZPREDICT_RANKED_CANDIDATES[@]} == 0 )); then
    return 0
  fi
  _ZPREDICT_CANDIDATES=( "${_ZPREDICT_RANKED_CANDIDATES[@]}" )
  local candidate=${_ZPREDICT_CANDIDATES[1]}
  # ensure candidate begins with buffer
  if [[ "$candidate" != "$buffer"* ]]; then
    return 0
  fi
  _ZPREDICT_CURRENT_PREDICTION=$candidate
  _zpredict_compute_suffix "$buffer" "$candidate" >/dev/null
  _ZPREDICT_CURRENT_SUFFIX=$REPLY
}

# Pure helper to apply acceptance into a buffer given a cursor position.
# Usage: _zpredict_apply_accept <buffer> <prediction> <cursor>
# Prints new_buffer and sets REPLY to new cursor position separated by a newline.
function _zpredict_apply_accept() {
  local buffer=${1:-}
  local prediction=${2:-}
  local cursor=${3:-0}
  if [ -z "$prediction" ]; then
    printf '%s%s%s' "$buffer" $'\x1F' "$cursor"
    return 0
  fi
  # only accept when cursor at end
  if (( cursor != ${#buffer} )); then
    printf '%s%s%s' "$buffer" $'\x1F' "$cursor"
    return 0
  fi
  local newbuf="$prediction"
  local newcur=${#newbuf}
  # Output separated by ASCII unit separator (0x1F) to avoid newline/word-splitting
  printf '%s%s%s' "$newbuf" $'\x1F' "$newcur"
}
