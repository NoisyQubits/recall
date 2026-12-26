# Key bindings and the parts of the widgets that belong to Recall.
#
# A `_recall_do_*` function returns 0 when it handled the key. Otherwise the
# widget in delegate.zsh runs whatever the key was bound to before.

typeset -gA _RECALL_KEYS        # key sequence -> Recall widget
typeset -gA _RECALL_ORIGINALS   # "keymap key" -> widget bound before Recall
typeset -gA _RECALL_FIRST       # the same, as first seen
typeset -g  _RECALL_MAIN_KEYMAP=main
typeset -g  _RECALL_DELEGATE=''
typeset -gA _RECALL_FALLBACKS=(
  recall-accept-suggestion   forward-char
  recall-accept-next-word    forward-word
  recall-previous-suggestion up-line-or-history
  recall-next-suggestion     down-line-or-history
)

function _recall_add_keys() {
  local widget=$1 key
  shift
  for key in "$@"; do
    # Accept bindkey notation (^X, \e[99~), but store the actual bytes because
    # that is what $KEYS contains.
    [[ -n $key ]] && _RECALL_KEYS[${(g:ceo:)key}]=$widget
  done
}

function _recall_define_keys() {
  _recall_unbind_keys
  _RECALL_KEYS=()
  zmodload zsh/terminfo 2>/dev/null

  # Terminals switch between the normal and application cursor sequences.
  _recall_add_keys recall-previous-suggestion "${terminfo[kcuu1]-}" '\e[A' '\eOA'
  _recall_add_keys recall-next-suggestion "${terminfo[kcud1]-}" '\e[B' '\eOB'
  _recall_is_true "$RECALL_RIGHT_ARROW_ACCEPT" \
    && _recall_add_keys recall-accept-suggestion "${terminfo[kcuf1]-}" '\e[C' '\eOC'
  _recall_is_true "$RECALL_BIND_ESCAPE" && _recall_add_keys recall-escape '\e' '\e\e'
  _recall_is_true "$RECALL_BIND_TAB" && _recall_add_keys recall-yield '^I'
  _recall_add_keys recall-yield '^G'

  if _recall_is_true "$RECALL_BIND_F2"; then
    if [[ -n ${RECALL_TOGGLE_KEY:-${RECALL_F2_KEY-}} ]]; then
      _recall_add_keys recall-toggle-view "${RECALL_TOGGLE_KEY:-$RECALL_F2_KEY}"
    else
      _recall_add_keys recall-toggle-view "${terminfo[kf2]-}" '\eOQ' '\e[12~'
    fi
  fi
  _recall_is_true "$RECALL_BIND_FALLBACK" \
    && _recall_add_keys recall-toggle-view "$RECALL_FALLBACK_KEY"
  _recall_is_true "$RECALL_BIND_TERMINAL" \
    && _recall_add_keys recall-toggle-view "$RECALL_TERMINAL_KEY"
  return 0
}

# Take over the configured keys, remembering what each one did. This runs for
# every prompt, so bindings made after Recall was loaded, and `bindkey -v`, are
# picked up too. All lookups share a single fork.
function _recall_bind_keys() {
  local map key slot wanted bound
  local -a slots found
  for map in emacs viins vicmd main; do
    for key in "${(@k)_RECALL_KEYS}"; do
      # In command mode there is nothing on screen to dismiss.
      [[ $map == vicmd && ${_RECALL_KEYS[$key]} == recall-(escape|yield) ]] && continue
      slots+=( "$map" "$key" )
    done
  done
  found=( "${(@f)$(
    bindkey -lL main
    for map key in "${slots[@]}"; do
      bindkey -M $map -- "$key" 2>/dev/null || print -r -- missing
    done
  )}" )
  (( ${#found} == ${#slots} / 2 + 1 )) || return 0

  _RECALL_MAIN_KEYMAP=main
  [[ ${found[1]} == 'bindkey -A '(emacs|viins|vicmd)' main' ]] \
    && _RECALL_MAIN_KEYMAP=${${(z)found[1]}[3]}
  shift found

  for map key in "${slots[@]}"; do
    bound=${found[1]##* }
    shift found
    wanted=${_RECALL_KEYS[$key]}
    [[ $bound == missing || $bound == recall-* ]] && continue
    # `bindkey -s` macros cannot be called later, so do not take those over.
    [[ $bound == *\" && $wanted != recall-toggle-view ]] && continue
    slot="$map $key"
    _RECALL_ORIGINALS[$slot]=$bound
    (( ${+_RECALL_FIRST[$slot]} )) || _RECALL_FIRST[$slot]=$bound
    bindkey -M $map -- "$key" $wanted
  done
}

function _recall_unbind_keys() {
  local slot map key widget
  for slot widget in "${(@kv)_RECALL_ORIGINALS}"; do
    map=${slot%% *} key=${slot#* }
    if [[ $widget == undefined-key || $widget == *\" ]]; then
      bindkey -M $map -r -- "$key"
    else
      bindkey -M $map -- "$key" $widget
    fi
  done
  _RECALL_ORIGINALS=()
}

# Set _RECALL_DELEGATE to the widget that $KEYS ran before Recall.
function _recall_find_delegate() {
  local widget=$1 nested=$2 map=${KEYMAP:-main}
  [[ $map == main ]] && map=$_RECALL_MAIN_KEYMAP
  local slot="$map $KEYS"
  _RECALL_DELEGATE=${_RECALL_ORIGINALS[$slot]-}
  # Another plugin wrapped our widget and we then wrapped theirs. Break the
  # loop by going to the binding from before either of them.
  (( nested )) && _RECALL_DELEGATE=${_RECALL_FIRST[$slot]-}
  if [[ -z $_RECALL_DELEGATE || $_RECALL_DELEGATE == undefined-key ]] \
    || (( ! ${+widgets[$_RECALL_DELEGATE]} )) \
    || { (( nested )) && [[ $_RECALL_DELEGATE == ${_RECALL_ORIGINALS[$slot]-} ]] }; then
    _RECALL_DELEGATE=${_RECALL_FALLBACKS[$widget]-}
  fi
  [[ -n $_RECALL_DELEGATE ]]
}

function _recall_do_accept() {
  [[ $CONTEXT == start ]] && (( CURSOR == ${#BUFFER} )) || return 1
  _recall_update
  _recall_is_visible || return 1
  if (( ! _RECALL_SELECTED )); then
    local REPLY
    _recall_current_view
    # Ghost text is only shown for a match in the same case.
    [[ $REPLY == list || ${_RECALL_CANDIDATES[1]} == "$BUFFER"* ]] || return 1
    BUFFER=${_RECALL_CANDIDATES[1]}
    CURSOR=${#BUFFER}
  fi
  _recall_suppress
}

function _recall_do_accept_word() {
  [[ $CONTEXT == start ]] && (( CURSOR == ${#BUFFER} && ! _RECALL_SELECTED )) || return 1
  _recall_update
  _recall_is_visible || return 1
  local candidate=${_RECALL_CANDIDATES[1]}
  local rest=${candidate[$(( ${#BUFFER} + 1 )),-1]}
  local after=${rest##[[:space:]]#[^[:space:]]##}
  BUFFER=${candidate[1,$(( ${#candidate} - ${#after} ))]}
  CURSOR=${#BUFFER}
}

# Move through the list. The selected command is placed in BUFFER, so Enter
# always runs exactly what is on the command line. Position 0 is what the user
# typed. Down enters the list from there, while Up keeps its normal meaning, so
# history is always one key away.
function _recall_do_select() {
  local -i step=$1 count next
  local REPLY
  [[ $CONTEXT == start ]] || return 1
  _recall_update
  _recall_is_visible || return 1
  count=${#_RECALL_CANDIDATES}
  _recall_current_view
  [[ $REPLY == list ]] || return 1

  next=$(( _RECALL_SELECTED + step ))
  (( next >= 0 )) || return 1
  if (( next > count )); then
    next=$count
    _recall_is_true "$RECALL_WRAP_SELECTION" && next=0
  fi
  _RECALL_SELECTED=$next
  if (( next )); then
    BUFFER=${_RECALL_CANDIDATES[next]}
  else
    BUFFER=$_RECALL_QUERY
  fi
  CURSOR=${#BUFFER}
  _RECALL_LAST_BUFFER=$BUFFER
}

# Returns 0 when Escape has done its job and the original binding should not run.
function _recall_do_escape() {
  [[ $CONTEXT == start ]] || return 1
  local -i shown=$_RECALL_DRAWN
  _recall_suppress
  _recall_erase
  # In vi insert mode Escape is an ordinary editing key; suggestions come back
  # with the next change instead of staying off for the whole line.
  [[ $_RECALL_MAIN_KEYMAP == viins || ${KEYMAP-} == viins ]] && return 1
  _RECALL_DISMISSED=1
  # A second quick press sends the Escape Escape sequence, which Oh My Zsh binds
  # to "prefix with sudo". That must not happen to someone closing the list.
  (( shown ))
}

function _recall_do_toggle() {
  if [[ $_RECALL_VIEW == list ]]; then
    recall-view inline
  else
    recall-view list
  fi
  (( _RECALL_DRAWN )) || zle -M "Recall: $_RECALL_VIEW view"
}

# After Up/Down ran as normal history keys, let the next press do so as well.
function _recall_after_history_move() {
  local -i result=$?
  [[ $CONTEXT == start && ${BUFFER-} != "$_RECALL_LAST_BUFFER" ]] && _recall_suppress
  return $result
}

# Completion has just filled in the line and may still be showing its own list.
function _recall_after_yield() {
  local -i result=$?
  [[ $CONTEXT == start && $_RECALL_VIEW == list ]] && _recall_suppress
  return $result
}

function recall-clear() {
  _recall_erase
}

function recall-refresh() {
  [[ $CONTEXT == start ]] && _recall_render
  return 0
}

# Usable at the prompt or in a widget: show or change the view.
function recall-view() {
  case ${1-} in
    inline|list) _RECALL_VIEW=$1 ;;
    toggle)
      if [[ $_RECALL_VIEW == list ]]; then _RECALL_VIEW=inline; else _RECALL_VIEW=list; fi
      ;;
    '') ;;
    *)
      print -ru2 -- 'Usage: recall view [inline|list|toggle]'
      return 2
      ;;
  esac
  RECALL_VIEW=$_RECALL_VIEW

  if (( _RECALL_ACTIVE )) && zle; then
    _RECALL_DISMISSED=0
    _RECALL_SUPPRESSED=''
    _RECALL_LAST_BUFFER=''
    _recall_update
    _recall_render
  else
    print -r -- "Recall view: $_RECALL_VIEW"
  fi
}
