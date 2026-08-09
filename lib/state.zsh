#!/usr/bin/env zsh
# Shared state and pure logic helpers for recall.

typeset -g _RECALL_VIEW=${_RECALL_VIEW:-${RECALL_VIEW:-list}}
typeset -g _RECALL_QUERY=''
typeset -g _RECALL_CURRENT_PREDICTION=''
typeset -g _RECALL_CURRENT_SUFFIX=''
typeset -g _RECALL_LAST_BUFFER=''
typeset -g _RECALL_SUPPRESS_BUFFER=''
typeset -g _RECALL_STATUS_MESSAGE=''
typeset -g -a _RECALL_CANDIDATES _RECALL_RANKED_CANDIDATES
typeset -g -i _RECALL_SELECTED=1

# History cache globals
typeset -g _RECALL_HISTORY_CACHE_FILE=''
typeset -g _RECALL_HISTORY_CACHE_LIMIT=''
typeset -g -i _RECALL_HISTORY_CACHE_LOADED=0
typeset -g -a _RECALL_CACHE_CMDS _RECALL_CACHE_FREQS _RECALL_CACHE_FIRST _RECALL_CACHE_LAST _RECALL_CACHE_ORDER
typeset -g -a _RECALL_CACHE_KEYS _RECALL_CACHE_HISTORY_LINES _RECALL_CACHE_HISTORY_POS
typeset -gA _RECALL_CACHE_INDEX
typeset -g -i _RECALL_CACHE_HISTORY_START=1
typeset -g -i _RECALL_CACHE_HISTORY_COUNT=0
typeset -g -i _RECALL_CACHE_HISTORY_SERIAL=0

function _recall_invalidate_history_cache() {
  _RECALL_HISTORY_CACHE_FILE=''
  _RECALL_HISTORY_CACHE_LIMIT=''
  _RECALL_HISTORY_CACHE_LOADED=0
  _RECALL_CACHE_CMDS=()
  _RECALL_CACHE_FREQS=()
  _RECALL_CACHE_FIRST=()
  _RECALL_CACHE_LAST=()
  _RECALL_CACHE_ORDER=()
  _RECALL_CACHE_KEYS=()
  _RECALL_CACHE_INDEX=()
  _RECALL_CACHE_HISTORY_LINES=()
  _RECALL_CACHE_HISTORY_POS=()
  _RECALL_CACHE_HISTORY_START=1
  _RECALL_CACHE_HISTORY_COUNT=0
  _RECALL_CACHE_HISTORY_SERIAL=0
}

function _recall_cache_order_key() {
  local -i index=${1:-0}
  local -i frequency=${_RECALL_CACHE_FREQS[$index]:-1}
  local -i recency=${_RECALL_CACHE_LAST[$index]:-0}
  local -i first=${_RECALL_CACHE_FIRST[$index]:-0}
  REPLY="${(l:10::0:)$((100000000 - frequency))}:${(l:10::0:)${first}}:${(l:6::0:)${#_RECALL_CACHE_CMDS[$index]}}:${(l:10::0:)$((100000000 - recency))}:${(l:10::0:)${index}}"
}

# Only one or two commands change when a new history line is accepted. Keep
# the already-sorted index array and reposition those commands instead of
# sorting the complete history again on the next keypress.
function _recall_reposition_cache_index() {
  local -i index=${1:-0}
  (( index > 0 )) || return 0

  local command=${_RECALL_CACHE_CMDS[$index]-}
  local key=''
  if [[ -n "$command" ]]; then
    _recall_cache_order_key "$index"
    key=$REPLY
    _RECALL_CACHE_KEYS[$index]=$key
  else
    _RECALL_CACHE_KEYS[$index]=''
  fi

  # Array filtering and slicing happen inside zsh rather than copying every
  # entry in a shell loop. Since the remaining array is already sorted, a
  # binary search finds the changed command's new position in O(log n).
  local -a reordered=( "${(@)_RECALL_CACHE_ORDER:#${index}}" )
  if [[ -z "$command" ]]; then
    _RECALL_CACHE_ORDER=("${reordered[@]}")
    return 0
  fi

  local -i low=1 high=${#reordered[@]} mid=0 position=1 current_index=0
  while (( low <= high )); do
    mid=$(( (low + high) / 2 ))
    current_index=${reordered[$mid]}
    if [[ "$key" < "${_RECALL_CACHE_KEYS[$current_index]}" ]]; then
      high=$(( mid - 1 ))
    else
      low=$(( mid + 1 ))
    fi
  done
  position=$low

  if (( position == 1 )); then
    _RECALL_CACHE_ORDER=("$index" "${reordered[@]}")
  elif (( position > ${#reordered[@]} )); then
    _RECALL_CACHE_ORDER=("${reordered[@]}" "$index")
  else
    _RECALL_CACHE_ORDER=(
      "${(@)reordered[1,$(( position - 1 ))]}"
      "$index"
      "${(@)reordered[$position,-1]}"
    )
  fi
}

# Update a warm cache from the line that just left ZLE. This keeps history
# fresh without forcing the next typed character to parse and sort the entire
# history file. The fixed-size ring preserves RECALL_HISTORY_LIMIT exactly.
function _recall_record_history_command() {
  local command=${1-}
  [[ -n "$command" ]] || return 0
  [[ -n "${command//[[:space:]]/}" ]] || return 0
  (( _RECALL_HISTORY_CACHE_LOADED )) || return 0

  local histfile=${HISTFILE:-$HOME/.zsh_history}
  local -i limit=${RECALL_HISTORY_LIMIT:-10000}
  (( limit < 1 )) && limit=1
  [[ "$_RECALL_HISTORY_CACHE_FILE" == "$histfile" ]] || return 0
  [[ "$_RECALL_HISTORY_CACHE_LIMIT" == "$limit" ]] || return 0

  local -i slot=0 evicted_index=0 index=0 j=0 scan_slot=0
  local evicted=''
  local -a affected

  if (( _RECALL_CACHE_HISTORY_COUNT < limit )); then
    slot=$(( (_RECALL_CACHE_HISTORY_START + _RECALL_CACHE_HISTORY_COUNT - 1) % limit + 1 ))
    (( ++_RECALL_CACHE_HISTORY_COUNT ))
  else
    slot=$_RECALL_CACHE_HISTORY_START
    evicted=${_RECALL_CACHE_HISTORY_LINES[$slot]-}
    _RECALL_CACHE_HISTORY_START=$(( _RECALL_CACHE_HISTORY_START % limit + 1 ))

    if [[ -n "$evicted" && -n "${_RECALL_CACHE_INDEX[$evicted]-}" ]]; then
      evicted_index=${_RECALL_CACHE_INDEX[$evicted]}
      affected+=("$evicted_index")
      _RECALL_CACHE_FREQS[$evicted_index]=$(( _RECALL_CACHE_FREQS[$evicted_index] - 1 ))
      if (( _RECALL_CACHE_FREQS[$evicted_index] == 0 )); then
        unset "_RECALL_CACHE_INDEX[$evicted]"
        _RECALL_CACHE_CMDS[$evicted_index]=''
        _RECALL_CACHE_FIRST[$evicted_index]=0
        _RECALL_CACHE_LAST[$evicted_index]=0
      elif (( _RECALL_CACHE_FIRST[$evicted_index] == _RECALL_CACHE_HISTORY_POS[$slot] )); then
        # Find the next occurrence in chronological order. The overwritten
        # slot is excluded; it is no longer part of the logical ring.
        for (( j=0; j<_RECALL_CACHE_HISTORY_COUNT-1; j++ )); do
          scan_slot=$(( (_RECALL_CACHE_HISTORY_START + j - 1) % limit + 1 ))
          if [[ "${_RECALL_CACHE_HISTORY_LINES[$scan_slot]-}" == "$evicted" ]]; then
            _RECALL_CACHE_FIRST[$evicted_index]=${_RECALL_CACHE_HISTORY_POS[$scan_slot]}
            break
          fi
        done
      fi
    fi
  fi

  (( ++_RECALL_CACHE_HISTORY_SERIAL ))
  _RECALL_CACHE_HISTORY_LINES[$slot]=$command
  _RECALL_CACHE_HISTORY_POS[$slot]=$_RECALL_CACHE_HISTORY_SERIAL

  if [[ -n "${_RECALL_CACHE_INDEX[$command]-}" ]]; then
    index=${_RECALL_CACHE_INDEX[$command]}
    (( ++_RECALL_CACHE_FREQS[$index] ))
    _RECALL_CACHE_LAST[$index]=$_RECALL_CACHE_HISTORY_SERIAL
  else
    _RECALL_CACHE_CMDS+=("$command")
    index=${#_RECALL_CACHE_CMDS[@]}
    _RECALL_CACHE_INDEX[$command]=$index
    _RECALL_CACHE_FREQS[$index]=1
    _RECALL_CACHE_FIRST[$index]=$_RECALL_CACHE_HISTORY_SERIAL
    _RECALL_CACHE_LAST[$index]=$_RECALL_CACHE_HISTORY_SERIAL
  fi
  affected+=("$index")

  local -A repositioned
  for index in "${affected[@]}"; do
    [[ -n "${repositioned[$index]-}" ]] && continue
    repositioned[$index]=1
    _recall_reposition_cache_index "$index"
  done
}

function _recall_load_history_cache() {
  local histfile=${1:-${HISTFILE:-$HOME/.zsh_history}}
  local -i limit=${RECALL_HISTORY_LIMIT:-10000}
  (( limit < 1 )) && limit=1

  if (( _RECALL_HISTORY_CACHE_LOADED )) \
    && [[ "${_RECALL_HISTORY_CACHE_FILE}" == "$histfile" ]] \
    && [[ "${_RECALL_HISTORY_CACHE_LIMIT}" == "$limit" ]]; then
    return 0
  fi

  _recall_invalidate_history_cache
  _RECALL_HISTORY_CACHE_FILE=$histfile
  _RECALL_HISTORY_CACHE_LIMIT=$limit
  if [ ! -r "$histfile" ]; then
    _RECALL_HISTORY_CACHE_LOADED=1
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
  _RECALL_CACHE_HISTORY_START=$start
  _RECALL_CACHE_HISTORY_COUNT=$count
  for (( j=0; j<count; j++ )); do
    idx=$(( (start - 1 + j) % limit + 1 ))
    line=${ring[$idx]-}
    _recall_parse_history_line "$line"
    line=$REPLY
    _RECALL_CACHE_HISTORY_LINES[$idx]=$line
    _RECALL_CACHE_HISTORY_POS[$idx]=0
    [ -z "$line" ] && continue
    (( ++logical ))
    _RECALL_CACHE_HISTORY_POS[$idx]=$logical
    if [[ -n "${_RECALL_CACHE_INDEX[$line]-}" ]]; then
      local -i k=${_RECALL_CACHE_INDEX[$line]}
      _RECALL_CACHE_FREQS[$k]=$(( _RECALL_CACHE_FREQS[$k] + 1 ))
      _RECALL_CACHE_LAST[$k]=$logical
    else
      _RECALL_CACHE_CMDS+=("$line")
      local -i newidx=${#_RECALL_CACHE_CMDS[@]}
      _RECALL_CACHE_INDEX[$line]=$newidx
      _RECALL_CACHE_FREQS[$newidx]=1
      _RECALL_CACHE_FIRST[$newidx]=$logical
      _RECALL_CACHE_LAST[$newidx]=$logical
    fi
  done

  # Ranking metadata is independent of the query.  Pre-order command indexes
  # once so each subsequent keypress only performs prefix comparisons.
  _RECALL_CACHE_HISTORY_SERIAL=$logical
  local -a order_keys sorted_order_keys
  local -A order_index
  local order_key
  local -i order_i=0 order_frequency=0 order_recency=0 order_first=0
  for (( order_i=1; order_i<=${#_RECALL_CACHE_CMDS[@]}; order_i++ )); do
    order_frequency=${_RECALL_CACHE_FREQS[$order_i]:-1}
    order_recency=${_RECALL_CACHE_LAST[$order_i]:-0}
    order_first=${_RECALL_CACHE_FIRST[$order_i]:-0}
    order_key="${(l:10::0:)$((100000000 - order_frequency))}:${(l:10::0:)${order_first}}:${(l:6::0:)${#_RECALL_CACHE_CMDS[$order_i]}}:${(l:10::0:)$((100000000 - order_recency))}:${(l:10::0:)${order_i}}"
    _RECALL_CACHE_KEYS[$order_i]=$order_key
    order_keys+=("$order_key")
    order_index[$order_key]=$order_i
  done
  sorted_order_keys=( ${(o)order_keys} )
  for order_key in "${sorted_order_keys[@]}"; do
    _RECALL_CACHE_ORDER+=("${order_index[$order_key]}")
  done
  _RECALL_HISTORY_CACHE_LOADED=1
}

# Compute the suffix given a buffer and a candidate. Pure string function.
## Usage: _recall_compute_suffix <buffer> <candidate>
function _recall_compute_suffix() {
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
function _recall_update_prediction_for_buffer() {
  local buffer=${1:-}
  _RECALL_QUERY=$buffer
  _RECALL_CURRENT_PREDICTION=''
  _RECALL_CURRENT_SUFFIX=''
  _RECALL_CANDIDATES=()
  _RECALL_RANKED_CANDIDATES=()
  _RECALL_SELECTED=1

  # basic guards
  if [ -z "$buffer" ]; then
    return 0
  fi
  if [[ -z "${buffer//[[:space:]]/}" ]]; then
    return 0
  fi
  if (( ${#buffer} < ${RECALL_MIN_CHARS:-2} )); then
    return 0
  fi

  _recall_rank_candidates "$buffer" "${RECALL_MAX_RESULTS:-7}" 2>/dev/null || true
  if (( ${#_RECALL_RANKED_CANDIDATES[@]} == 0 )); then
    return 0
  fi
  _RECALL_CANDIDATES=( "${_RECALL_RANKED_CANDIDATES[@]}" )
  local candidate=${_RECALL_CANDIDATES[1]}
  # ensure candidate begins with buffer
  if [[ "$candidate" != "$buffer"* ]]; then
    return 0
  fi
  _RECALL_CURRENT_PREDICTION=$candidate
  _recall_compute_suffix "$buffer" "$candidate" >/dev/null
  _RECALL_CURRENT_SUFFIX=$REPLY
}

# Pure helper to apply acceptance into a buffer given a cursor position.
# Usage: _recall_apply_accept <buffer> <prediction> <cursor>
# Prints new_buffer and sets REPLY to new cursor position separated by a newline.
function _recall_apply_accept() {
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
