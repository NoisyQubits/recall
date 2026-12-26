# Reading history, and keeping the index in step with the running shell.
#
# zsh does all of the parsing. Its history file escapes non-ASCII bytes and
# spreads multi-line commands over several lines, so reading it line by line
# corrupts both.

zmodload zsh/parameter

typeset -g  _RECALL_HISTORY_FILE=''
typeset -gi _RECALL_HISTORY_LOADED=0
typeset -gi _RECALL_LAST_EVENT=0
typeset -g  _RECALL_LAST_EVENT_TEXT=''

# Set `reply` to the commands in a history file, newest first.
function _recall_read_history_file() {
  local file=$1
  local -i limit=$2
  reply=()
  [[ -f $file && -r $file ]] || return 1

  setopt local_options no_hist_lex_words
  # Swap in a private history list until this function returns (-a). A save
  # size of 0 means the file is never written back.
  fc -p -a "$file" $(( limit + 1 )) 0 2>/dev/null || return 1
  # $history leaves out the newest event, so add one that may be left out.
  print -rs -- x
  reply=( "${(@v)history}" )
}

# Set REPLY to the form of a command worth suggesting, or fail to skip it.
function _recall_normalize_command() {
  REPLY=$1
  if [[ $REPLY == [[:space:]]* ]]; then
    [[ -o hist_ignore_space ]] && return 1
    [[ $REPLY == *[^[:space:]]* ]] || return 1
  fi
  if [[ $REPLY == *[[:space:]] ]]; then
    local trimmed=${REPLY%%[[:space:]]##}
    # The space in `ls dir\ ` is part of the argument.
    [[ $trimmed == *\\ ]] || REPLY=$trimmed
  fi
  [[ -n $REPLY ]]
}

function _recall_load_history() {
  local -a reply
  _RECALL_HISTORY_FILE=${HISTFILE-}
  if ! _recall_read_history_file "$_RECALL_HISTORY_FILE" $RECALL_HISTORY_LIMIT; then
    reply=( "${(@v)history}" )
  fi
  (( ${#reply} > RECALL_HISTORY_LIMIT )) \
    && reply=( "${(@)reply[1,RECALL_HISTORY_LIMIT]}" )
  _recall_build_index
  _RECALL_HISTORY_LOADED=1
  _RECALL_LAST_EVENT=$(( HISTCMD - 1 ))
  _RECALL_LAST_EVENT_TEXT=${history[$_RECALL_LAST_EVENT]-}
}

function _recall_history_is_stale() {
  (( ! _RECALL_HISTORY_LOADED )) \
    || [[ $_RECALL_HISTORY_FILE != "${HISTFILE-}" ]] \
    || (( HISTCMD < _RECALL_LAST_EVENT || _RECALL_WEIGHT > 1e12 ))
}

# Index events added since the last prompt. Working from $history rather than
# from the typed line means HIST_IGNORE_SPACE, zshaddhistory hooks and
# SHARE_HISTORY imports are all respected.
function _recall_sync_history() {
  (( _RECALL_HISTORY_LOADED )) || return 0
  local -i newest=$(( HISTCMD - 1 )) event
  local text

  # An event that zsh was told not to keep lingers for one more command, then
  # its number is reused. Take back what was indexed for it.
  if (( _RECALL_LAST_EVENT > 0 )) \
    && [[ ${history[$_RECALL_LAST_EVENT]-} != "$_RECALL_LAST_EVENT_TEXT" ]]; then
    _recall_index_undo
    (( _RECALL_LAST_EVENT-- ))
  fi

  for (( event = _RECALL_LAST_EVENT + 1; event <= newest; event++ )); do
    text=${history[$event]-}
    _recall_index_add "$text"
  done
  _RECALL_LAST_EVENT=$newest
  _RECALL_LAST_EVENT_TEXT=${history[$newest]-}
}
