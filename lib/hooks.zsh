#!/usr/bin/env zsh
# ZLE hooks that keep prediction state synchronized with the editable buffer.

function _recall_disable_overlapping_suggestions() {
  [[ "${RECALL_DISABLE_ZSH_AUTOSUGGEST:-true}" == true ]] || return 0
  (( ${_RECALL_AUTOSUGGEST_HANDLED:-0} )) && return 0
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
    # originals so Recall's line-pre-redraw hook runs normally. This is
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
    typeset -g _RECALL_AUTOSUGGEST_HANDLED=1
  fi
}

function _recall_make_redraw_hook_last() {
  local -a current_hooks reordered
  local hook
  local -i max_index=0 index
  zstyle -a zle-line-pre-redraw widgets current_hooks 2>/dev/null || return 0

  for hook in "${current_hooks[@]}"; do
    if [[ "${hook#*:}" == recall-line-pre-redraw ]]; then
      continue
    fi
    reordered+=("$hook")
    if [[ "$hook" =~ '^([0-9]+):' ]]; then
      index=${match[1]}
      (( index > max_index )) && max_index=$index
    fi
  done
  reordered+=("$((max_index + 1)):recall-line-pre-redraw")
  zstyle -- zle-line-pre-redraw widgets "${reordered[@]}"
}

function recall-line-init() {
  # zsh-autosuggestions writes a ghost suffix to POSTDISPLAY.  Disable that
  # competing writer before the first redraw; this also works when the plugin
  # was sourced before autosuggestions and the function appeared later.
  _recall_disable_overlapping_suggestions
  # Prompt frameworks such as Powerlevel10k can add their redraw hook after
  # Recall is sourced.  They may overwrite POSTDISPLAY, so keep Recall's
  # renderer last in the redraw chain.
  _recall_make_redraw_hook_last
  if typeset -f _recall_rebind_widgets >/dev/null 2>&1; then
    _recall_rebind_widgets
  fi
  _RECALL_LAST_BUFFER=''
  _RECALL_QUERY=''
  _RECALL_CURRENT_PREDICTION=''
  _RECALL_CURRENT_SUFFIX=''
  _RECALL_STATUS_MESSAGE=''
  _RECALL_CANDIDATES=()
  _RECALL_RANKED_CANDIDATES=()
  _RECALL_SELECTED=1
  _RECALL_SUPPRESS_BUFFER=''
  _recall_clear_postdisplay
}

# Build the initial history index while the prompt is being prepared, before
# ZLE starts accepting input. Subsequent commands update this cache
# incrementally in line-finish, keeping cache construction off the typing path.
function recall-precmd() {
  if (( ! ${_RECALL_HISTORY_CACHE_LOADED:-0} )); then
    _recall_load_history_cache "${HISTFILE:-$HOME/.zsh_history}"
  fi
}

function recall-line-pre-redraw() {
  local buf=${BUFFER-}

  # An empty buffer is always a hard boundary: never leave the previous
  # query's candidates visible after the user backspaces to the prompt.
  if [[ -z "$buf" ]]; then
    _recall_update_prediction_for_buffer ''
    _RECALL_SUPPRESS_BUFFER=''
    _RECALL_LAST_BUFFER=''
  elif [[ "$buf" != "${_RECALL_LAST_BUFFER-}" ]]; then
    if [[ "$buf" == "${_RECALL_SUPPRESS_BUFFER-}" ]]; then
      _RECALL_QUERY=$buf
    else
      _RECALL_SUPPRESS_BUFFER=''
      _recall_update_prediction_for_buffer "$buf"
    fi
    _RECALL_LAST_BUFFER=$buf
  fi

  _recall_render_current_view
}

function recall-line-finish() {
  local finished_buffer=${BUFFER-}
  _RECALL_QUERY=''
  _RECALL_CURRENT_PREDICTION=''
  _RECALL_CURRENT_SUFFIX=''
  _RECALL_CANDIDATES=()
  _RECALL_RANKED_CANDIDATES=()
  _RECALL_SELECTED=1
  _RECALL_LAST_BUFFER=''
  _RECALL_SUPPRESS_BUFFER=''
  _RECALL_STATUS_MESSAGE=''
  _recall_clear_postdisplay
  # Preserve a warm cache and update only the accepted command. Invalidating
  # here used to make the next typed prefix rebuild the full history file.
  _recall_record_history_command "$finished_buffer"
}

# Vi mode changes from viins to vicmd while a line is active.  A binding in
# `main` does not cover that local keymap, so re-apply the configured keys when
# ZLE changes modes.
function recall-keymap-select() {
  if typeset -f _recall_bind_configured_keys_for_map >/dev/null 2>&1; then
    _recall_bind_configured_keys_for_map "${KEYMAP:-main}"
  fi
}

if (( ${_RECALL_ZLE_READY:-0} )); then
  autoload -Uz add-zle-hook-widget
  autoload -Uz add-zsh-hook
  if (( ! ${_RECALL_PRECMD_HOOK_REGISTERED:-0} )); then
    add-zsh-hook precmd recall-precmd
    typeset -g _RECALL_PRECMD_HOOK_REGISTERED=1
  fi
  if (( ! ${_RECALL_HOOKS_REGISTERED:-0} )); then
    add-zle-hook-widget line-init recall-line-init
    add-zle-hook-widget line-pre-redraw recall-line-pre-redraw
    add-zle-hook-widget line-finish recall-line-finish
    typeset -g _RECALL_HOOKS_REGISTERED=1
  fi
  if (( ! ${_RECALL_KEYMAP_HOOK_REGISTERED:-0} )); then
    if add-zle-hook-widget keymap-select recall-keymap-select 2>/dev/null; then
      typeset -g _RECALL_KEYMAP_HOOK_REGISTERED=1
    fi
  fi
fi
