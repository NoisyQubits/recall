#!/usr/bin/env zsh
# ZLE widgets and keymap wrappers for InlineView and ListView.

typeset -gA _RECALL_ORIGINAL_WIDGETS
typeset -ga _RECALL_STANDARD_KEYMAPS
_RECALL_STANDARD_KEYMAPS=(main emacs viins vicmd)
typeset -g _RECALL_RIGHT_KEY=${terminfo[kcuf1]-$'\e[C'}
typeset -g _RECALL_UP_KEY=${terminfo[kcuu1]-$'\e[A'}
typeset -g _RECALL_DOWN_KEY=${terminfo[kcud1]-$'\e[B'}
typeset -g _RECALL_ESCAPE_KEY=$'\e'

function _recall_widget_map() {
  REPLY=${KEYMAP:-main}
}

function _recall_capture_original_widget() {
  local name=$1
  local key=$2
  local fallback=$3
  local map binding widget map_key
  for map in "${_RECALL_STANDARD_KEYMAPS[@]}"; do
    binding=$(bindkey -M "$map" "$key" 2>/dev/null) || binding=''
    if [[ "$binding" == *' '* ]]; then
      widget=${binding##* }
    else
      widget=$fallback
    fi
    [[ -z "$widget" || "$widget" == recall-* ]] && widget=$fallback
    map_key="${map}:${name}"
    _RECALL_ORIGINAL_WIDGETS[$map_key]=$widget
  done
}

function _recall_delegate_widget() {
  local name=$1
  local map=${KEYMAP:-main}
  local map_key="${map}:${name}"
  local widget=${_RECALL_ORIGINAL_WIDGETS[$map_key]-}
  if [[ -z "$widget" ]]; then
    widget=${_RECALL_ORIGINAL_WIDGETS[main:$name]-forward-char}
  fi
  zle "$widget"
}

function _recall_after_buffer_change() {
  _RECALL_CURRENT_PREDICTION=''
  _RECALL_CURRENT_SUFFIX=''
  _RECALL_STATUS_MESSAGE=''
  _RECALL_CANDIDATES=()
  _RECALL_RANKED_CANDIDATES=()
  _RECALL_SELECTED=1
  _RECALL_SUPPRESS_BUFFER=${BUFFER-}
  _RECALL_LAST_BUFFER=${BUFFER-}
  _RECALL_QUERY=${BUFFER-}
  _recall_clear_postdisplay
}

function recall-accept-suggestion() {
  local prediction=${_RECALL_CURRENT_PREDICTION-}
  if [[ "${RECALL_RIGHT_ARROW_ACCEPT:-true}" != true ]] \
    || [ -z "$prediction" ] || (( CURSOR != ${#BUFFER} )); then
    _recall_delegate_widget right
    return
  fi

  BUFFER=$prediction
  CURSOR=${#BUFFER}
  _recall_after_buffer_change
  zle redisplay
}

# Enter accepts the highlighted ListView row before invoking the real
# accept-line widget, so the selected command—not the typed prefix—is what
# actually executes.
function recall-accept-line() {
  local prediction=${_RECALL_CURRENT_PREDICTION-}
  if [[ "${_RECALL_VIEW:-list}" == list ]] \
    && (( ${#_RECALL_CANDIDATES[@]} > 0 )) \
    && [ -n "$prediction" ] \
    && (( CURSOR == ${#BUFFER} )); then
    BUFFER=$prediction
    CURSOR=${#BUFFER}
    _recall_after_buffer_change
  fi
  _recall_delegate_widget accept
}

function _recall_move_selection() {
  local -i delta=${1:-0}
  local -i count=${#_RECALL_CANDIDATES[@]}
  local -i next
  (( count == 0 )) && return 1
  next=$(( _RECALL_SELECTED + delta ))
  if [[ "${RECALL_WRAP_SELECTION:-true}" == true ]]; then
    (( next < 1 )) && next=count
    (( next > count )) && next=1
  else
    (( next < 1 )) && next=1
    (( next > count )) && next=count
  fi
  _RECALL_SELECTED=$next
  _RECALL_CURRENT_PREDICTION=${_RECALL_CANDIDATES[$next]}
  _recall_compute_suffix "${BUFFER-}" "${_RECALL_CURRENT_PREDICTION}" >/dev/null
  _RECALL_CURRENT_SUFFIX=$REPLY
  return 0
}

function recall-next-suggestion() {
  if [[ "${_RECALL_VIEW:-list}" == list ]] \
    && (( ${#_RECALL_CANDIDATES[@]} > 0 )); then
    _recall_move_selection 1
    _recall_render_list
    zle redisplay
  else
    _recall_delegate_widget down
  fi
}

function recall-previous-suggestion() {
  if [[ "${_RECALL_VIEW:-list}" == list ]] \
    && (( ${#_RECALL_CANDIDATES[@]} > 0 )); then
    _recall_move_selection -1
    _recall_render_list
    zle redisplay
  else
    _recall_delegate_widget up
  fi
}

function recall-toggle-view() {
  if [[ "${_RECALL_VIEW:-list}" == list ]]; then
    _RECALL_VIEW=inline
  else
    _RECALL_VIEW=list
  fi

  if [[ "${_RECALL_QUERY-}" != "${BUFFER-}" ]] \
    || (( ${#_RECALL_CANDIDATES[@]} == 0 )); then
    _recall_update_prediction_for_buffer "${BUFFER-}"
    _RECALL_LAST_BUFFER=${BUFFER-}
  fi
  _recall_render_current_view
  if (( ${#_RECALL_CANDIDATES[@]} > 0 )); then
    _RECALL_STATUS_MESSAGE="Recall: ${_RECALL_VIEW} (${#_RECALL_CANDIDATES[@]} matches)"
  else
    _RECALL_STATUS_MESSAGE="Recall: ${_RECALL_VIEW} (no matching history for this prefix)"
  fi
  zle -M "${_RECALL_STATUS_MESSAGE} [${KEYMAP:-main}]"
  zle redisplay
}

# Command-mode alternative for terminals where no convenient key reaches ZLE.
# It also makes it possible to verify the view independently of key delivery:
# run `recall-view inline` or `recall-view list` at a normal shell prompt.
function recall-view() {
  local requested=${1:-}
  case "$requested" in
    inline|list)
      _RECALL_VIEW=$requested
      RECALL_VIEW=$requested
      export RECALL_VIEW
      ;;
    toggle)
      if [[ "${_RECALL_VIEW:-list}" == list ]]; then
        _RECALL_VIEW=inline
      else
        _RECALL_VIEW=list
      fi
      RECALL_VIEW=$_RECALL_VIEW
      export RECALL_VIEW
      ;;
    '')
      print -- "Recall view: ${_RECALL_VIEW:-list}"
      return 0
      ;;
    *)
      print -u2 -- 'Usage: recall-view [inline|list|toggle]'
      return 2
      ;;
  esac

  if (( ${_RECALL_ZLE_READY:-0} )) && zle >/dev/null 2>&1; then
    _recall_update_prediction_for_buffer "${BUFFER-}"
    _recall_render_current_view
    zle redisplay
  else
    print -- "Recall view: ${_RECALL_VIEW}"
  fi
}

function recall-accept-next-word() {
  local prediction=${_RECALL_CURRENT_PREDICTION-}
  local suffix part
  if [ -z "$prediction" ] || (( CURSOR != ${#BUFFER} )); then
    _recall_delegate_widget right
    return
  fi
  _recall_compute_suffix "${BUFFER-}" "$prediction" >/dev/null
  suffix=$REPLY
  [ -z "$suffix" ] && return 0

  if [[ "$suffix" =~ '^[[:space:]]*[^[:space:]]+' ]]; then
    part=${match[0]}
  else
    part=$suffix
  fi
  BUFFER+=$part
  CURSOR=${#BUFFER}
  _recall_after_buffer_change
  zle redisplay
}

function recall-escape() {
  local keymap=${KEYMAP:-main}
  if [[ "${_RECALL_VIEW:-list}" == list ]] \
    || [ -n "${_RECALL_CURRENT_PREDICTION-}" ]; then
    _RECALL_VIEW=inline
    _RECALL_CANDIDATES=()
    _RECALL_SELECTED=1
    _RECALL_CURRENT_PREDICTION=''
    _RECALL_CURRENT_SUFFIX=''
    _RECALL_SUPPRESS_BUFFER=${BUFFER-}
    _RECALL_LAST_BUFFER=${BUFFER-}
    _recall_clear_postdisplay
    # Preserve the normal vi-mode meaning of Escape even when it is also
    # clearing a prediction.
    [[ "$keymap" == viins ]] && zle vi-cmd-mode 2>/dev/null || true
    zle redisplay
  else
    _recall_delegate_widget escape
  fi
}

function _recall_bind_configured_keys_for_map() {
  local map=${1:-main}
  local key
  local -a right_keys up_keys down_keys accept_keys
  # Use the terminal's advertised cursor sequences and keep both common
  # xterm and application-cursor forms. Terminal.app can switch between them
  # while ZLE is active, depending on the active cursor-key mode.
  right_keys=("${_RECALL_RIGHT_KEY}" $'\e[C' $'\eOC')
  up_keys=("${_RECALL_UP_KEY}" $'\e[A' $'\eOA')
  down_keys=("${_RECALL_DOWN_KEY}" $'\e[B' $'\eOB')
  accept_keys=($'\r' $'\n')
  if [[ "${RECALL_RIGHT_ARROW_ACCEPT:-true}" == true ]]; then
    for key in "${right_keys[@]}"; do
      [[ -n "$key" ]] && bindkey -M "$map" "$key" recall-accept-suggestion 2>/dev/null || true
    done
  fi
  for key in "${up_keys[@]}"; do
    [[ -n "$key" ]] && bindkey -M "$map" "$key" recall-previous-suggestion 2>/dev/null || true
  done
  for key in "${down_keys[@]}"; do
    [[ -n "$key" ]] && bindkey -M "$map" "$key" recall-next-suggestion 2>/dev/null || true
  done
  for key in "${accept_keys[@]}"; do
    bindkey -M "$map" "$key" recall-accept-line 2>/dev/null || true
  done
  bindkey -M "$map" "$_RECALL_ESCAPE_KEY" recall-escape 2>/dev/null || true

  if [[ "${RECALL_BIND_F2:-true}" == true && -n "${RECALL_F2_KEY-}" ]]; then
    bindkey -M "$map" "$RECALL_F2_KEY" recall-toggle-view 2>/dev/null || true
  fi
  if [[ "${RECALL_BIND_FALLBACK:-true}" == true && -n "${RECALL_FALLBACK_KEY-}" ]]; then
    bindkey -M "$map" "$RECALL_FALLBACK_KEY" recall-toggle-view 2>/dev/null || true
  fi
  if [[ "${RECALL_BIND_TERMINAL:-true}" == true && -n "${RECALL_TERMINAL_KEY-}" ]]; then
    bindkey -M "$map" "$RECALL_TERMINAL_KEY" recall-toggle-view 2>/dev/null || true
  fi
}

function _recall_bind_configured_keys() {
  local map
  for map in "${_RECALL_STANDARD_KEYMAPS[@]}"; do
    _recall_bind_configured_keys_for_map "$map"
  done
}

function _recall_rebind_widgets() {
  (( ${_RECALL_WIDGETS_REGISTERED:-0} )) || return 0
  _recall_bind_configured_keys
}

function _recall_register_widgets() {
  (( ${_RECALL_WIDGETS_REGISTERED:-0} )) && return 0

  _recall_capture_original_widget right "$_RECALL_RIGHT_KEY" forward-char
  _recall_capture_original_widget up "$_RECALL_UP_KEY" up-line-or-history
  _recall_capture_original_widget down "$_RECALL_DOWN_KEY" down-line-or-history
  _recall_capture_original_widget accept $'\r' accept-line
  _recall_capture_original_widget escape "$_RECALL_ESCAPE_KEY" undefined-key

  zle -N recall-accept-suggestion
  zle -N recall-accept-line
  zle -N recall-accept-next-word
  zle -N recall-toggle-view
  zle -N recall-next-suggestion
  zle -N recall-previous-suggestion
  zle -N recall-escape

  _recall_bind_configured_keys
  typeset -g _RECALL_WIDGETS_REGISTERED=1
}

if (( ${_RECALL_ZLE_READY:-0} )); then
  _recall_register_widgets
fi
