# Defaults and validation. Nothing here is exported: configuration belongs to
# this shell, and exporting it would freeze old values into child shells.

function _recall_is_true() {
  [[ ${(L)1-} == (true|yes|on|1) ]]
}

# Fall back to the default when a numeric setting is not a whole number.
function _recall_default_number() {
  [[ ${(P)1-} == <-> ]] || typeset -g "$1=$2"
}

function _recall_configure() {
  : ${RECALL_VIEW:=list}
  : ${RECALL_CASE_SENSITIVE:=false}
  : ${RECALL_SHOW_SOURCE:=true}
  : ${RECALL_LIST_SOURCE:=History}
  : ${RECALL_WRAP_SELECTION:=true}
  : ${RECALL_RIGHT_ARROW_ACCEPT:=true}
  : ${RECALL_BIND_F2:=true}
  : ${RECALL_BIND_FALLBACK:=true}
  : ${RECALL_BIND_TERMINAL:=true}
  : ${RECALL_BIND_ESCAPE:=true}
  : ${RECALL_BIND_TAB:=true}

  # ZLE highlight specifications. `auto` picks a muted gray that suits the
  # number of colours the terminal supports.
  : ${RECALL_INLINE_STYLE:=auto}
  : ${RECALL_SOURCE_STYLE:=auto}
  : ${RECALL_LIST_STYLE:=none}
  : ${RECALL_SELECTED_STYLE:=bg=8,fg=15,bold}

  # zsh-autosuggestions draws in the same place (POSTDISPLAY) as Recall.
  : ${RECALL_DISABLE_ZSH_AUTOSUGGEST:=true}

  # F2 is a hardware key on Mac laptops, so there is also a control key, and an
  # otherwise unused sequence that a terminal profile can be told to send. An
  # empty value turns either of them off.
  : ${RECALL_FALLBACK_KEY=^X}
  : ${RECALL_TERMINAL_KEY=$'\e[99~'}

  _recall_default_number RECALL_MAX_RESULTS 7
  _recall_default_number RECALL_MIN_CHARS 2
  _recall_default_number RECALL_HISTORY_LIMIT 10000
  (( RECALL_HISTORY_LIMIT > 0 )) || RECALL_HISTORY_LIMIT=1
  [[ $RECALL_VIEW == (inline|list) ]] || RECALL_VIEW=list

  typeset -g _RECALL_VIEW=$RECALL_VIEW
  typeset -g _RECALL_STYLES_READY=0
  _recall_define_keys
}
