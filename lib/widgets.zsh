#!/usr/bin/env zsh
# ZLE widgets and keymap wrappers for InlineView and ListView.

typeset -gA _ZPREDICT_ORIGINAL_WIDGETS
typeset -ga _ZPREDICT_STANDARD_KEYMAPS
_ZPREDICT_STANDARD_KEYMAPS=(main emacs viins vicmd)
typeset -g _ZPREDICT_RIGHT_KEY=${terminfo[kcuf1]-$'\e[C'}
typeset -g _ZPREDICT_UP_KEY=${terminfo[kcuu1]-$'\e[A'}
typeset -g _ZPREDICT_DOWN_KEY=${terminfo[kcud1]-$'\e[B'}
typeset -g _ZPREDICT_ESCAPE_KEY=$'\e'

function _zpredict_widget_map() {
  REPLY=${KEYMAP:-main}
}

function _zpredict_capture_original_widget() {
  local name=$1
  local key=$2
  local fallback=$3
  local map binding widget map_key
  for map in "${_ZPREDICT_STANDARD_KEYMAPS[@]}"; do
    binding=$(bindkey -M "$map" "$key" 2>/dev/null) || binding=''
    if [[ "$binding" == *' '* ]]; then
      widget=${binding##* }
    else
      widget=$fallback
    fi
    [[ -z "$widget" || "$widget" == zpredict-* ]] && widget=$fallback
    map_key="${map}:${name}"
    _ZPREDICT_ORIGINAL_WIDGETS[$map_key]=$widget
  done
}

function _zpredict_delegate_widget() {
  local name=$1
  local map=${KEYMAP:-main}
  local map_key="${map}:${name}"
  local widget=${_ZPREDICT_ORIGINAL_WIDGETS[$map_key]-}
  if [[ -z "$widget" ]]; then
    widget=${_ZPREDICT_ORIGINAL_WIDGETS[main:$name]-forward-char}
  fi
  zle "$widget"
}

function _zpredict_after_buffer_change() {
  _ZPREDICT_CURRENT_PREDICTION=''
  _ZPREDICT_CURRENT_SUFFIX=''
  _ZPREDICT_STATUS_MESSAGE=''
  _ZPREDICT_CANDIDATES=()
  _ZPREDICT_RANKED_CANDIDATES=()
  _ZPREDICT_SELECTED=1
  _ZPREDICT_SUPPRESS_BUFFER=${BUFFER-}
  _ZPREDICT_LAST_BUFFER=${BUFFER-}
  _ZPREDICT_QUERY=${BUFFER-}
  _zpredict_clear_postdisplay
}

function zpredict-accept-suggestion() {
  local prediction=${_ZPREDICT_CURRENT_PREDICTION-}
  if [[ "${ZPREDICT_RIGHT_ARROW_ACCEPT:-true}" != true ]] \
    || [ -z "$prediction" ] || (( CURSOR != ${#BUFFER} )); then
    _zpredict_delegate_widget right
    return
  fi

  BUFFER=$prediction
  CURSOR=${#BUFFER}
  _zpredict_after_buffer_change
  zle redisplay
}

# Enter accepts the highlighted ListView row before invoking the real
# accept-line widget, so the selected command—not the typed prefix—is what
# actually executes.
function zpredict-accept-line() {
  local prediction=${_ZPREDICT_CURRENT_PREDICTION-}
  if [[ "${_ZPREDICT_VIEW:-list}" == list ]] \
    && (( ${#_ZPREDICT_CANDIDATES[@]} > 0 )) \
    && [ -n "$prediction" ] \
    && (( CURSOR == ${#BUFFER} )); then
    BUFFER=$prediction
    CURSOR=${#BUFFER}
    _zpredict_after_buffer_change
  fi
  _zpredict_delegate_widget accept
}

function _zpredict_move_selection() {
  local -i delta=${1:-0}
  local -i count=${#_ZPREDICT_CANDIDATES[@]}
  local -i next
  (( count == 0 )) && return 1
  next=$(( _ZPREDICT_SELECTED + delta ))
  if [[ "${ZPREDICT_WRAP_SELECTION:-true}" == true ]]; then
    (( next < 1 )) && next=count
    (( next > count )) && next=1
  else
    (( next < 1 )) && next=1
    (( next > count )) && next=count
  fi
  _ZPREDICT_SELECTED=$next
  _ZPREDICT_CURRENT_PREDICTION=${_ZPREDICT_CANDIDATES[$next]}
  _zpredict_compute_suffix "${BUFFER-}" "${_ZPREDICT_CURRENT_PREDICTION}" >/dev/null
  _ZPREDICT_CURRENT_SUFFIX=$REPLY
  return 0
}

function zpredict-next-suggestion() {
  if [[ "${_ZPREDICT_VIEW:-list}" == list ]] \
    && (( ${#_ZPREDICT_CANDIDATES[@]} > 0 )); then
    _zpredict_move_selection 1
    _zpredict_render_list
    zle redisplay
  else
    _zpredict_delegate_widget down
  fi
}

function zpredict-previous-suggestion() {
  if [[ "${_ZPREDICT_VIEW:-list}" == list ]] \
    && (( ${#_ZPREDICT_CANDIDATES[@]} > 0 )); then
    _zpredict_move_selection -1
    _zpredict_render_list
    zle redisplay
  else
    _zpredict_delegate_widget up
  fi
}

function zpredict-toggle-view() {
  if [[ "${_ZPREDICT_VIEW:-list}" == list ]]; then
    _ZPREDICT_VIEW=inline
  else
    _ZPREDICT_VIEW=list
  fi

  if [[ "${_ZPREDICT_QUERY-}" != "${BUFFER-}" ]] \
    || (( ${#_ZPREDICT_CANDIDATES[@]} == 0 )); then
    _zpredict_update_prediction_for_buffer "${BUFFER-}"
    _ZPREDICT_LAST_BUFFER=${BUFFER-}
  fi
  _zpredict_render_current_view
  if (( ${#_ZPREDICT_CANDIDATES[@]} > 0 )); then
    _ZPREDICT_STATUS_MESSAGE="ZPredict: ${_ZPREDICT_VIEW} (${#_ZPREDICT_CANDIDATES[@]} matches)"
  else
    _ZPREDICT_STATUS_MESSAGE="ZPredict: ${_ZPREDICT_VIEW} (no matching history for this prefix)"
  fi
  zle -M "${_ZPREDICT_STATUS_MESSAGE} [${KEYMAP:-main}]"
  zle redisplay
}

# Command-mode alternative for terminals where no convenient key reaches ZLE.
# It also makes it possible to verify the view independently of key delivery:
# run `zpredict-view inline` or `zpredict-view list` at a normal shell prompt.
function zpredict-view() {
  local requested=${1:-}
  case "$requested" in
    inline|list)
      _ZPREDICT_VIEW=$requested
      ZPREDICT_VIEW=$requested
      export ZPREDICT_VIEW
      ;;
    toggle)
      if [[ "${_ZPREDICT_VIEW:-list}" == list ]]; then
        _ZPREDICT_VIEW=inline
      else
        _ZPREDICT_VIEW=list
      fi
      ZPREDICT_VIEW=$_ZPREDICT_VIEW
      export ZPREDICT_VIEW
      ;;
    '')
      print -- "ZPredict view: ${_ZPREDICT_VIEW:-list}"
      return 0
      ;;
    *)
      print -u2 -- 'Usage: zpredict-view [inline|list|toggle]'
      return 2
      ;;
  esac

  if (( ${_ZPREDICT_ZLE_READY:-0} )) && zle >/dev/null 2>&1; then
    _zpredict_update_prediction_for_buffer "${BUFFER-}"
    _zpredict_render_current_view
    zle redisplay
  else
    print -- "ZPredict view: ${_ZPREDICT_VIEW}"
  fi
}

function zpredict-accept-next-word() {
  local prediction=${_ZPREDICT_CURRENT_PREDICTION-}
  local suffix part
  if [ -z "$prediction" ] || (( CURSOR != ${#BUFFER} )); then
    _zpredict_delegate_widget right
    return
  fi
  _zpredict_compute_suffix "${BUFFER-}" "$prediction" >/dev/null
  suffix=$REPLY
  [ -z "$suffix" ] && return 0

  if [[ "$suffix" =~ '^[[:space:]]*[^[:space:]]+' ]]; then
    part=${match[0]}
  else
    part=$suffix
  fi
  BUFFER+=$part
  CURSOR=${#BUFFER}
  _zpredict_after_buffer_change
  zle redisplay
}

function zpredict-escape() {
  local keymap=${KEYMAP:-main}
  if [[ "${_ZPREDICT_VIEW:-list}" == list ]] \
    || [ -n "${_ZPREDICT_CURRENT_PREDICTION-}" ]; then
    _ZPREDICT_VIEW=inline
    _ZPREDICT_CANDIDATES=()
    _ZPREDICT_SELECTED=1
    _ZPREDICT_CURRENT_PREDICTION=''
    _ZPREDICT_CURRENT_SUFFIX=''
    _ZPREDICT_SUPPRESS_BUFFER=${BUFFER-}
    _ZPREDICT_LAST_BUFFER=${BUFFER-}
    _zpredict_clear_postdisplay
    # Preserve the normal vi-mode meaning of Escape even when it is also
    # clearing a prediction.
    [[ "$keymap" == viins ]] && zle vi-cmd-mode 2>/dev/null || true
    zle redisplay
  else
    _zpredict_delegate_widget escape
  fi
}

function _zpredict_bind_configured_keys_for_map() {
  local map=${1:-main}
  local key
  local -a right_keys up_keys down_keys accept_keys
  # Use the terminal's advertised cursor sequences and keep both common
  # xterm and application-cursor forms. Terminal.app can switch between them
  # while ZLE is active, depending on the active cursor-key mode.
  right_keys=("${_ZPREDICT_RIGHT_KEY}" $'\e[C' $'\eOC')
  up_keys=("${_ZPREDICT_UP_KEY}" $'\e[A' $'\eOA')
  down_keys=("${_ZPREDICT_DOWN_KEY}" $'\e[B' $'\eOB')
  accept_keys=($'\r' $'\n')
  if [[ "${ZPREDICT_RIGHT_ARROW_ACCEPT:-true}" == true ]]; then
    for key in "${right_keys[@]}"; do
      [[ -n "$key" ]] && bindkey -M "$map" "$key" zpredict-accept-suggestion 2>/dev/null || true
    done
  fi
  for key in "${up_keys[@]}"; do
    [[ -n "$key" ]] && bindkey -M "$map" "$key" zpredict-previous-suggestion 2>/dev/null || true
  done
  for key in "${down_keys[@]}"; do
    [[ -n "$key" ]] && bindkey -M "$map" "$key" zpredict-next-suggestion 2>/dev/null || true
  done
  for key in "${accept_keys[@]}"; do
    bindkey -M "$map" "$key" zpredict-accept-line 2>/dev/null || true
  done
  bindkey -M "$map" "$_ZPREDICT_ESCAPE_KEY" zpredict-escape 2>/dev/null || true

  if [[ "${ZPREDICT_BIND_F2:-true}" == true && -n "${ZPREDICT_F2_KEY-}" ]]; then
    bindkey -M "$map" "$ZPREDICT_F2_KEY" zpredict-toggle-view 2>/dev/null || true
  fi
  if [[ "${ZPREDICT_BIND_FALLBACK:-true}" == true && -n "${ZPREDICT_FALLBACK_KEY-}" ]]; then
    bindkey -M "$map" "$ZPREDICT_FALLBACK_KEY" zpredict-toggle-view 2>/dev/null || true
  fi
  if [[ "${ZPREDICT_BIND_TERMINAL:-true}" == true && -n "${ZPREDICT_TERMINAL_KEY-}" ]]; then
    bindkey -M "$map" "$ZPREDICT_TERMINAL_KEY" zpredict-toggle-view 2>/dev/null || true
  fi
}

function _zpredict_bind_configured_keys() {
  local map
  for map in "${_ZPREDICT_STANDARD_KEYMAPS[@]}"; do
    _zpredict_bind_configured_keys_for_map "$map"
  done
}

function _zpredict_rebind_widgets() {
  (( ${_ZPREDICT_WIDGETS_REGISTERED:-0} )) || return 0
  _zpredict_bind_configured_keys
}

function _zpredict_register_widgets() {
  (( ${_ZPREDICT_WIDGETS_REGISTERED:-0} )) && return 0

  _zpredict_capture_original_widget right "$_ZPREDICT_RIGHT_KEY" forward-char
  _zpredict_capture_original_widget up "$_ZPREDICT_UP_KEY" up-line-or-history
  _zpredict_capture_original_widget down "$_ZPREDICT_DOWN_KEY" down-line-or-history
  _zpredict_capture_original_widget accept $'\r' accept-line
  _zpredict_capture_original_widget escape "$_ZPREDICT_ESCAPE_KEY" undefined-key

  zle -N zpredict-accept-suggestion
  zle -N zpredict-accept-line
  zle -N zpredict-accept-next-word
  zle -N zpredict-toggle-view
  zle -N zpredict-next-suggestion
  zle -N zpredict-previous-suggestion
  zle -N zpredict-escape

  _zpredict_bind_configured_keys
  typeset -g _ZPREDICT_WIDGETS_REGISTERED=1
}

if (( ${_ZPREDICT_ZLE_READY:-0} )); then
  _zpredict_register_widgets
fi
