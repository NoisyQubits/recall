# The command index: which commands exist, and in what order to suggest them.
#
# Every use of a command adds to its score, and later uses add more: a use
# counts double one made 500 commands earlier. Because weights grow instead of
# old scores decaying, running a command only changes that command's position.

typeset -gA _RECALL_SCORES
typeset -ga _RECALL_SORTED
typeset -gF _RECALL_WEIGHT=1.0
typeset -gF _RECALL_WEIGHT_GROWTH=1.0013872557113346
typeset -g  _RECALL_LAST_ADDED=''

# Build the index from `reply` (newest first).
function _recall_build_index() {
  local command REPLY
  local -F weight=1.0
  local -F 6 score
  local -a rows
  _RECALL_SCORES=()

  for command in "${(@Oa)reply}"; do
    (( weight *= _RECALL_WEIGHT_GROWTH ))
    if [[ -z $command || $command == [[:space:]]* || $command == *[[:space:]] ]]; then
      _recall_normalize_command "$command" || continue
      command=$REPLY
    fi
    _RECALL_SCORES[$command]=$(( ${_RECALL_SCORES[$command]:-0} + weight ))
  done

  # Sort on a zero-padded score, then strip it again. Comparing bytes is several
  # times faster than using the locale's collation rules.
  local LC_ALL=C
  for command score in "${(@kv)_RECALL_SCORES}"; do
    rows+=( "${(l:28::0:)score} $command" )
  done
  rows=( "${(@O)rows}" )
  _RECALL_SORTED=( "${(@)rows#* }" )
  _RECALL_WEIGHT=$weight
  _RECALL_LAST_ADDED=''
}

# Move a command to the position its score calls for. Zero removes it.
function _recall_index_place() {
  local command=$1 other
  local -F score=$2
  local -i at=${_RECALL_SORTED[(ie)$command]}
  (( at <= ${#_RECALL_SORTED} )) && _RECALL_SORTED[at]=()
  _RECALL_SCORES[$command]=$score
  (( score > 0 )) || return 0

  local -i low=1 high=${#_RECALL_SORTED} middle
  while (( low <= high )); do
    middle=$(( (low + high) / 2 ))
    other=${_RECALL_SORTED[middle]}
    if (( ${_RECALL_SCORES[$other]:-0} > score )); then
      low=$(( middle + 1 ))
    else
      high=$(( middle - 1 ))
    fi
  done
  _RECALL_SORTED[low,low-1]=( "$command" )
}

function _recall_index_add() {
  local REPLY
  _RECALL_LAST_ADDED=''
  _recall_normalize_command "$1" || return 0
  (( _RECALL_WEIGHT *= _RECALL_WEIGHT_GROWTH ))
  _RECALL_LAST_ADDED=$REPLY
  _recall_index_place "$REPLY" $(( ${_RECALL_SCORES[$REPLY]:-0} + _RECALL_WEIGHT ))
}

function _recall_index_undo() {
  local command=$_RECALL_LAST_ADDED
  [[ -n $command ]] || return 0
  _RECALL_LAST_ADDED=''
  local -F score=$(( ${_RECALL_SCORES[$command]:-0} - _RECALL_WEIGHT ))
  # What is left of a single use is rounding error.
  (( score > 0.001 )) || score=0
  _recall_index_place "$command" $score
}

# Set `reply` to at most $2 commands that extend $1, best first. Matches in the
# typed case always come before matches in another case. The array filters run
# inside zsh, so this takes about a millisecond for 10,000 commands.
function _recall_find_matches() {
  local query=$1
  local -i max=$2
  local -a loose
  reply=()
  (( max > 0 )) && [[ -n $query ]] || return 0

  reply=( "${(@M)_RECALL_SORTED:#$query*}" )
  reply=( "${(@)reply:#$query}" )
  if (( ${#reply} < max )) && ! _recall_is_true "$RECALL_CASE_SENSITIVE"; then
    loose=( "${(@M)_RECALL_SORTED:#(#i)$query*}" )
    reply+=( "${(@)loose:#$query*}" )
  fi
  # Slicing an empty array would produce one empty element.
  (( ${#reply} > max )) && reply=( "${(@)reply[1,max]}" )
  return 0
}
