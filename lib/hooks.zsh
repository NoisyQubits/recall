#!/usr/bin/env zsh
# ZLE hooks that keep prediction state synchronized with the editable buffer.

function _zpredict_disable_overlapping_suggestions() {
  [[ "${ZPREDICT_DISABLE_ZSH_AUTOSUGGEST:-true}" == true ]] || return 0
  (( ${_ZPREDICT_AUTOSUGGEST_HANDLED:-0} )) && return 0
  if typeset -f _zsh_autosuggest_disable >/dev/null 2>&1; then
    # zsh-autosuggestions normally re-wraps ZLE widgets from a precmd hook.
    # Its documented manual-rebind mode is the stable way to stop that hook
    # from putting POSTDISPLAY back under another writer after each command.
    if typeset -f _zsh_autosuggest_start >/dev/null 2>&1; then
      typeset -g ZSH_AUTOSUGGEST_MANUAL_REBIND=1
      autoload -Uz add-zsh-hook
      add-zsh-hook -d precmd _zsh_autosuggest_start 2>/dev/null || true
    fi
    _zsh_autosuggest_disable

    # autosuggestions leaves every modified widget wrapped after its public
    # disable function runs.  Those wrappers can swallow the redraw cycle,
    # even though they no longer fetch a suggestion. Restore their generated
    # originals so ZPredict's line-pre-redraw hook runs normally. This is
    # idempotent: restored widgets no longer match the wrapper prefix.
    local widget binding descriptor count original
    local prefix=${ZSH_AUTOSUGGEST_ORIGINAL_WIDGET_PREFIX:-autosuggest-orig-}
    for widget in ${(k)widgets}; do
      binding=${widgets[$widget]-}
      [[ "$binding" == user:_zsh_autosuggest_bound_* ]] || continue
      descriptor=${binding#user:_zsh_autosuggest_bound_}
      count=${descriptor%%_*}
      original="${prefix}${count}-${widget}"
      if (( ${+widgets[$original]} )); then
        zle -A "$original" "$widget" 2>/dev/null || true
      fi
    done
    typeset -g _ZPREDICT_AUTOSUGGEST_HANDLED=1
  fi
}

function _zpredict_make_redraw_hook_last() {
  local -a current_hooks reordered
  local hook
  local -i max_index=0 index
  zstyle -a zle-line-pre-redraw widgets current_hooks 2>/dev/null || return 0

  for hook in "${current_hooks[@]}"; do
    if [[ "${hook#*:}" == zpredict-line-pre-redraw ]]; then
      continue
    fi
    reordered+=("$hook")
    if [[ "$hook" =~ '^([0-9]+):' ]]; then
      index=${match[1]}
      (( index > max_index )) && max_index=$index
    fi
  done
  reordered+=("$((max_index + 1)):zpredict-line-pre-redraw")
  zstyle -- zle-line-pre-redraw widgets "${reordered[@]}"
}

function zpredict-line-init() {
  # zsh-autosuggestions writes a ghost suffix to POSTDISPLAY.  Disable that
  # competing writer before the first redraw; this also works when the plugin
  # was sourced before autosuggestions and the function appeared later.
  _zpredict_disable_overlapping_suggestions
  # Prompt frameworks such as Powerlevel10k can add their redraw hook after
  # ZPredict is sourced.  They may overwrite POSTDISPLAY, so keep ZPredict's
  # renderer last in the redraw chain.
  _zpredict_make_redraw_hook_last
  if typeset -f _zpredict_rebind_widgets >/dev/null 2>&1; then
    _zpredict_rebind_widgets
  fi
  _ZPREDICT_LAST_BUFFER=''
  _ZPREDICT_QUERY=''
  _ZPREDICT_CURRENT_PREDICTION=''
  _ZPREDICT_CURRENT_SUFFIX=''
  _ZPREDICT_STATUS_MESSAGE=''
  _ZPREDICT_CANDIDATES=()
  _ZPREDICT_RANKED_CANDIDATES=()
  _ZPREDICT_SELECTED=1
  _ZPREDICT_SUPPRESS_BUFFER=''
  _zpredict_clear_postdisplay
}

function zpredict-line-pre-redraw() {
  local buf=${BUFFER-}

  # An empty buffer is always a hard boundary: never leave the previous
  # query's candidates visible after the user backspaces to the prompt.
  if [[ -z "$buf" ]]; then
    _zpredict_update_prediction_for_buffer ''
    _ZPREDICT_SUPPRESS_BUFFER=''
    _ZPREDICT_LAST_BUFFER=''
  elif [[ "$buf" != "${_ZPREDICT_LAST_BUFFER-}" ]]; then
    if [[ "$buf" == "${_ZPREDICT_SUPPRESS_BUFFER-}" ]]; then
      _ZPREDICT_QUERY=$buf
    else
      _ZPREDICT_SUPPRESS_BUFFER=''
      _zpredict_update_prediction_for_buffer "$buf"
    fi
    _ZPREDICT_LAST_BUFFER=$buf
  fi

  _zpredict_render_current_view
}

function zpredict-line-finish() {
  _ZPREDICT_QUERY=''
  _ZPREDICT_CURRENT_PREDICTION=''
  _ZPREDICT_CURRENT_SUFFIX=''
  _ZPREDICT_CANDIDATES=()
  _ZPREDICT_RANKED_CANDIDATES=()
  _ZPREDICT_SELECTED=1
  _ZPREDICT_LAST_BUFFER=''
  _ZPREDICT_SUPPRESS_BUFFER=''
  _ZPREDICT_STATUS_MESSAGE=''
  _zpredict_clear_postdisplay
  # The command just entered is now available to the history file/database.
  _zpredict_invalidate_history_cache
}

# Vi mode changes from viins to vicmd while a line is active.  A binding in
# `main` does not cover that local keymap, so re-apply the configured keys when
# ZLE changes modes.
function zpredict-keymap-select() {
  if typeset -f _zpredict_bind_configured_keys_for_map >/dev/null 2>&1; then
    _zpredict_bind_configured_keys_for_map "${KEYMAP:-main}"
  fi
}

if (( ${_ZPREDICT_ZLE_READY:-0} )); then
  autoload -Uz add-zle-hook-widget
  if (( ! ${_ZPREDICT_HOOKS_REGISTERED:-0} )); then
    add-zle-hook-widget line-init zpredict-line-init
    add-zle-hook-widget line-pre-redraw zpredict-line-pre-redraw
    add-zle-hook-widget line-finish zpredict-line-finish
    typeset -g _ZPREDICT_HOOKS_REGISTERED=1
  fi
  if (( ! ${_ZPREDICT_KEYMAP_HOOK_REGISTERED:-0} )); then
    if add-zle-hook-widget keymap-select zpredict-keymap-select 2>/dev/null; then
      typeset -g _ZPREDICT_KEYMAP_HOOK_REGISTERED=1
    fi
  fi
fi
