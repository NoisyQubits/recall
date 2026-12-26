# Hooks that keep Recall in step with the shell and the line editor.

typeset -gi _RECALL_ACTIVE=0
typeset -gi _RECALL_TRAPS_INSTALLED=0
typeset -gA _RECALL_USER_TRAPS

function _recall_register_zle_hooks() {
  local hook
  for hook in line-init line-pre-redraw line-finish isearch-update; do
    # A later `zle -N zle-line-init` replaces the dispatcher. Adding the hook
    # again restores it and keeps the other widget as one of its hooks.
    [[ ${widgets[zle-$hook]-} == user:azhw:* ]] && (( $1 )) && continue
    add-zle-hook-widget $hook recall-$hook
  done
}

function _recall_activate() {
  (( ! _RECALL_ACTIVE )) || return 0
  [[ -o interactive && -o zle && ${TERM:-dumb} != dumb ]] || return 0
  is-at-least 5.3 || return 0
  zmodload zsh/zle zsh/terminfo 2>/dev/null || return 0
  autoload -Uz add-zle-hook-widget add-zsh-hook

  local widget
  for widget in line-init line-pre-redraw line-finish isearch-update \
    accept-suggestion accept-next-word next-suggestion previous-suggestion \
    toggle-view escape yield clear refresh; do
    zle -N recall-$widget
  done
  _recall_register_zle_hooks 0
  add-zsh-hook precmd recall-precmd
  _recall_disable_overlapping_suggestions
  _RECALL_ACTIVE=1
}

# Other prompt and highlighting plugins may add redraw hooks after Recall.
# Run last, so that offsets are computed from the final BUFFER.
function _recall_make_redraw_hook_last() {
  local -a hooks others
  zstyle -a zle-line-pre-redraw widgets hooks || return 0
  [[ ${hooks[-1]} == *:recall-line-pre-redraw ]] && return 0
  others=( "${(@)hooks:#*:recall-line-pre-redraw}" )
  local -i last=${${others[-1]-0}%%:*}
  zstyle -- zle-line-pre-redraw widgets "${others[@]}" "$(( last + 1 )):recall-line-pre-redraw"
}

# ZLE offers no hook for Ctrl-C or for a resize, and without one the old list
# is left on the screen. Recall's traps exist only while a line is being edited,
# so they never affect commands, functions or loops that the user runs. A trap
# that is already set still runs afterwards.

# Set REPLY to the command of a `trap '...' SIGNAL` trap, or fail.
function _recall_read_trap() {
  local listing
  local -a words
  # `trap` shows nothing useful in a subshell, so read it through a file.
  () { trap >| $1; listing=$(<$1) } =(:)
  words=( "${(@z)listing}" )
  local -i at
  for (( at = 4; at <= ${#words}; at++ )); do
    if [[ ${words[at]} == $1 && ${words[at-2]} == -- && ${words[at-3]} == trap ]]; then
      REPLY=${(Q)words[at-1]}
      return 0
    fi
  done
  return 1
}

function _recall_install_traps() {
  (( ! _RECALL_TRAPS_INSTALLED )) || return 0
  _RECALL_TRAPS_INSTALLED=1
  _RECALL_USER_TRAPS=()
  local signal widget action REPLY
  for signal widget in INT recall-clear WINCH recall-refresh; do
    [[ $signal == INT ]] && _recall_hook_powerlevel10k && continue
    action="zle && zle $widget && zle -R; "
    if (( ${+functions[TRAP$signal]} )); then
      _RECALL_USER_TRAPS[$signal]=function
      functions[_recall_user_trap_$signal]=${functions[TRAP$signal]}
      # Only an explicit `return` tells zsh whether to abort the line.
      action+="_recall_user_trap_$signal \"\$@\"; return \$?"
    elif _recall_read_trap $signal; then
      # An empty command means the signal is ignored.
      [[ -n $REPLY ]] || continue
      _RECALL_USER_TRAPS[$signal]=string
      _RECALL_USER_TRAPS[$signal-text]=$REPLY
      # Run it from a function rather than extending the string: zsh crashes
      # when a string trap calls a widget outside of any function. Unlike a
      # function, a string trap that just ends counts as having succeeded.
      action+=$REPLY$'\n''return 0'
    elif [[ $signal == INT ]]; then
      action+='return $(( 128 + $1 ))'
    else
      action+='return 0'
    fi
    functions[TRAP$signal]=$action
  done
}

# Put things back, unless something else has replaced the trap in the meantime.
function _recall_remove_traps() {
  (( _RECALL_TRAPS_INSTALLED )) || return 0
  _RECALL_TRAPS_INSTALLED=0
  local signal
  for signal in INT WINCH; do
    [[ ${functions[TRAP$signal]-} == *'zle recall-'* ]] || continue
    unfunction TRAP$signal
    case ${_RECALL_USER_TRAPS[$signal]-} in
      function)
        functions[TRAP$signal]=${functions[_recall_user_trap_$signal]}
        unfunction _recall_user_trap_$signal
        ;;
      string) trap -- "${_RECALL_USER_TRAPS[$signal-text]}" $signal ;;
    esac
  done
}

function recall-precmd() {
  # line-finish does not run after Ctrl-C.
  _recall_remove_traps
  _recall_register_zle_hooks 1
  _recall_history_is_stale && _recall_load_history
  return 0
}

function recall-line-init() {
  # Not in vared, select, or the later lines of an unfinished command.
  [[ $CONTEXT == start ]] || return 0
  _recall_reset_state
  _RECALL_LAST_HISTNO=$HISTNO
  _recall_resolve_styles
  _recall_disable_overlapping_suggestions
  _recall_make_redraw_hook_last
  _recall_bind_keys
  _recall_sync_history
  _recall_install_traps
}

function recall-line-pre-redraw() {
  [[ $CONTEXT == start ]] || return 0
  # More input is already waiting, so nobody would see this result.
  (( PENDING || KEYS_QUEUED_COUNT )) && return 0

  # Walking through history must not open a list that then captures Up/Down.
  if (( HISTNO != _RECALL_LAST_HISTNO )); then
    _RECALL_LAST_HISTNO=$HISTNO
    _recall_suppress
  fi
  _recall_update
  _recall_render
}

function recall-isearch-update() {
  _recall_erase
}

function recall-line-finish() {
  [[ $CONTEXT == start ]] || return 0
  _recall_erase
  _recall_reset_state
  _recall_remove_traps
}
