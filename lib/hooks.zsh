#!/usr/bin/env zsh
# ZLE hooks to keep InlineView state updated

if [[ -n ${ZLE_VERSION-} ]]; then
  function zpredict-line-init() {
    # Clear cached buffer and prediction
    _ZPREDICT_LAST_BUFFER=''
    _ZPREDICT_CURRENT_PREDICTION=''
    _ZPREDICT_CURRENT_SUFFIX=''
    _zpredict_clear_postdisplay
  }

  function zpredict-line-pre-redraw() {
    # Called before each redraw; keep this fast and Zsh-native only
    local buf=$BUFFER
    # whitespace-only -> clear
    if [[ -z "$buf" || "$buf" =~ '^\s*$' || ${#buf} -lt ${ZPREDICT_MIN_CHARS:-2} ]]; then
      _ZPREDICT_CURRENT_PREDICTION=''
      _ZPREDICT_CURRENT_SUFFIX=''
      _zpredict_clear_postdisplay
      return 0
    fi
    if [[ "$buf" == "${_ZPREDICT_LAST_BUFFER}" ]]; then
      # reuse cached
      _zpredict_render_postdisplay
      return 0
    fi
    # compute new prediction
    _zpredict_update_prediction_for_buffer "$buf"
    _ZPREDICT_LAST_BUFFER=$buf
    _zpredict_render_postdisplay
  }

  function zpredict-line-finish() {
    _ZPREDICT_CURRENT_PREDICTION=''
    _ZPREDICT_CURRENT_SUFFIX=''
    _ZPREDICT_LAST_BUFFER=''
    _zpredict_clear_postdisplay
  }

  autoload -Uz add-zle-hook-widget
  add-zle-hook-widget line-init zpredict-line-init
  add-zle-hook-widget line-pre-redraw zpredict-line-pre-redraw
  add-zle-hook-widget line-finish zpredict-line-finish
fi
