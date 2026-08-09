#!/usr/bin/env zsh
# Compatibility helpers and diagnostics.

function _recall_status_binding() {
  local map=$1
  local label=$2
  local key=$3
  local binding
  [[ -n "$key" ]] || return 0
  if binding=$(bindkey -M "$map" "$key" 2>/dev/null); then
    print -- "  ${map} ${label} ${(q)key}: ${binding}"
  else
    print -- "  ${map} ${label} ${(q)key}: unavailable"
  fi
}

# Unlike the external `recall doctor` command, this function runs in the
# current interactive shell and can inspect the parent shell's actual ZLE
# keymaps.  It is the authoritative way to distinguish a bad binding from a
# terminal that never sent the configured bytes.
function recall-status() {
  local map
  local -a maps=(main emacs viins vicmd)
  print 'Recall status'
  print "  view: ${_RECALL_VIEW:-${RECALL_VIEW:-list}}"
  print "  ZLE ready: ${_RECALL_ZLE_READY:-0}"
  print "  widgets registered: ${_RECALL_WIDGETS_REGISTERED:-0}"
  print "  F2/explicit key: ${(q)RECALL_F2_KEY-<none>}"
  print "  Ctrl-key fallback: ${(q)RECALL_FALLBACK_KEY-<none>} (enabled=${RECALL_BIND_FALLBACK:-false})"
  print "  Terminal profile key: ${(q)RECALL_TERMINAL_KEY-<none>} (enabled=${RECALL_BIND_TERMINAL:-false})"

  if (( ${_RECALL_ZLE_READY:-0} )); then
    print '  toggle bindings:'
    for map in "${maps[@]}"; do
      _recall_status_binding "$map" up "${_RECALL_UP_KEY-}"
      _recall_status_binding "$map" down "${_RECALL_DOWN_KEY-}"
      _recall_status_binding "$map" right "${_RECALL_RIGHT_KEY-}"
      _recall_status_binding "$map" F2 "${RECALL_F2_KEY-}"
      _recall_status_binding "$map" fallback "${RECALL_FALLBACK_KEY-}"
      _recall_status_binding "$map" terminal "${RECALL_TERMINAL_KEY-}"
    done
    print '  If these show recall-toggle-view but a key still does nothing, the terminal is not sending that sequence.'
  else
    print '  Run recall-status after sourcing the plugin from an interactive Zsh.'
  fi
}

function _recall_doctor_inlineview_checks() {
  print 'Recall Doctor'
  print ''
  print "[OK] zsh: ${ZSH_VERSION:-unknown}"

  if (( ${_RECALL_ZLE_READY:-0} )); then
    print '[OK] ZLE module available'
  else
    print '[WARN] ZLE is unavailable in this shell; source Recall from an interactive Zsh'
  fi

  if [[ -n "${TERM-}" ]]; then
    print "[OK] terminal: ${TERM}"
  else
    print '[WARN] TERM is unset'
  fi

  if [[ -n "${RECALL_F2_KEY-}" ]]; then
    print '[OK] F2/explicit key capability detected'
  else
    print '[INFO] F2 is unavailable; the Ctrl-key and terminal-profile fallbacks remain available'
  fi

  if (( ${_RECALL_WIDGETS_REGISTERED:-0} )); then
    print '[OK] ZLE widgets registered'
  elif (( ${_RECALL_ZLE_READY:-0} )); then
    print '[WARN] ZLE is available but Recall widgets are not registered'
  else
    print '[OK] plugin helpers loaded (non-interactive shell)'
  fi

  if [[ -n "${POWERLEVEL9K_MODE-}" || -n "${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS-}" ]] \
    || typeset -f _p9k_init >/dev/null 2>&1; then
    print '[OK] Powerlevel10k detected; prompt variables are untouched'
  else
    print '[OK] no Powerlevel10k detected'
  fi

  if typeset -f _zsh_highlight_highlight >/dev/null 2>&1 \
    || typeset -f zsh_highlight_highlight >/dev/null 2>&1; then
    print '[OK] zsh-syntax-highlighting detected'
  else
    print '[OK] zsh-syntax-highlighting not detected'
  fi

  if typeset -f _zsh_autosuggest_start >/dev/null 2>&1 \
    || typeset -f _zsh_autosuggest_bind_widgets >/dev/null 2>&1; then
    if [[ "${RECALL_DISABLE_ZSH_AUTOSUGGEST:-true}" == true ]]; then
      print '[OK] zsh-autosuggestions detected; disabled with manual rebind while Recall owns ListView'
    else
      print '[WARN] zsh-autosuggestions detected; it can overwrite Recall display'
    fi
  else
    print '[OK] zsh-autosuggestions not detected'
  fi

  if (( $+commands[atuin] )) || typeset -f _atuin_search_widget >/dev/null 2>&1; then
    print '[OK] Atuin detected; Ctrl-R is left untouched'
  else
    print '[OK] Atuin not detected'
  fi

  if [[ -r "${_RECALL_ROOT:-}/recall.plugin.zsh" ]]; then
    print '[OK] plugin path is readable'
  else
    print '[WARN] plugin path is not readable'
  fi

  print ''
  print 'Recall does not modify PROMPT, RPROMPT, shell history, or Ctrl-R.'
  print 'Inside the interactive shell, run: recall-status'
}
