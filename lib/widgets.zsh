#!/usr/bin/env zsh
# Widgets for InlineView

if [[ -n ${ZLE_VERSION-} ]]; then
  # Determine original Right Arrow widget for common Right Arrow sequence
  local _ZPREDICT_ORIG_RIGHT_WIDGET
  _ZPREDICT_ORIG_RIGHT_WIDGET=$(bindkey $'\e[C' 2>/dev/null | awk '{print $2}' || true)
  if [ -z "$_ZPREDICT_ORIG_RIGHT_WIDGET" ]; then
    _ZPREDICT_ORIG_RIGHT_WIDGET=forward-char
  fi

  # Acceptance widget
  function zpredict-accept-suggestion() {
    # If no prediction or cursor not at end, delegate to original widget
    if [ -z "${_ZPREDICT_CURRENT_PREDICTION-}" ]; then
      zle ${_ZPREDICT_ORIG_RIGHT_WIDGET}
      return
    fi
    if (( CURSOR != ${#BUFFER} )); then
      zle ${_ZPREDICT_ORIG_RIGHT_WIDGET}
      return
    fi
    # Accept suggestion into BUFFER but do not execute
    BUFFER=${_ZPREDICT_CURRENT_PREDICTION}
    CURSOR=${#BUFFER}
    # clear visual state
    _ZPREDICT_CURRENT_PREDICTION=''
    _ZPREDICT_CURRENT_SUFFIX=''
    _zpredict_clear_postdisplay
    zle redisplay
  }

  zle -N zpredict-accept-suggestion

  # Bind the Right Arrow key sequence to our widget in the current keymap
  bindkey $'\e[C' zpredict-accept-suggestion
fi
