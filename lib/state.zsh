# What Recall is currently predicting, independent of how it is drawn.

typeset -g  _RECALL_QUERY=''            # what the user typed
typeset -ga _RECALL_CANDIDATES          # suggestions for _RECALL_QUERY
typeset -gi _RECALL_SELECTED=0          # highlighted row; 0 is the typed text
typeset -g  _RECALL_LAST_BUFFER=''      # BUFFER as of the last update
typeset -g  _RECALL_SUPPRESSED=''       # no suggestions while BUFFER is this
typeset -gi _RECALL_DISMISSED=0         # Escape was pressed on this line
typeset -gi _RECALL_LAST_HISTNO=0

function _recall_reset_state() {
  _RECALL_QUERY=''
  _RECALL_CANDIDATES=()
  _RECALL_SELECTED=0
  _RECALL_LAST_BUFFER=''
  _RECALL_SUPPRESSED=''
  _RECALL_DISMISSED=0
}

function _recall_wants_prediction() {
  local buffer=$1
  (( ! _RECALL_DISMISSED )) || return 1
  (( ${#buffer} >= RECALL_MIN_CHARS && ${#buffer} <= 1000 )) || return 1
  [[ $buffer == *[^[:space:]]* && $buffer != "$_RECALL_SUPPRESSED" ]]
}

# Bring the candidates up to date with BUFFER. Cheap when nothing changed.
function _recall_update() {
  local buffer=${BUFFER-}
  [[ $buffer != "$_RECALL_LAST_BUFFER" ]] || return 0
  _RECALL_LAST_BUFFER=$buffer
  _RECALL_QUERY=$buffer
  _RECALL_SELECTED=0
  _RECALL_CANDIDATES=()
  [[ $buffer == "$_RECALL_SUPPRESSED" ]] || _RECALL_SUPPRESSED=''
  _recall_wants_prediction "$buffer" || return 0

  local -a reply
  _recall_find_matches "$buffer" $RECALL_MAX_RESULTS
  _RECALL_CANDIDATES=( "${reply[@]}" )
}

# Offer nothing more until the line is edited again.
function _recall_suppress() {
  _RECALL_SUPPRESSED=${BUFFER-}
  _RECALL_LAST_BUFFER=${BUFFER-}
  _RECALL_CANDIDATES=()
  _RECALL_SELECTED=0
}

# The view that can actually be used right now.
function _recall_current_view() {
  REPLY=$_RECALL_VIEW
  if [[ $REPLY == list ]] && { [[ -o single_line_zle ]] || (( ${COLUMNS:-80} < 12 )) }; then
    REPLY=inline
  fi
}

# Whether there is anything to show. Command mode shows nothing, and Up/Down
# belong to the editor while the typed text spans several lines.
function _recall_is_visible() {
  (( ${#_RECALL_CANDIDATES} )) || return 1
  [[ ${KEYMAP-} != vicmd ]] || return 1
  local REPLY
  _recall_current_view
  if [[ $REPLY == list ]]; then
    (( _RECALL_SELECTED )) || [[ $BUFFER != *$'\n'* ]]
  else
    (( CURSOR == ${#BUFFER} ))
  fi
}
