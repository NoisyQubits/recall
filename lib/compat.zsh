# Coexistence with other plugins, and the `recall` command.

# zsh-autosuggestions and Recall both draw in POSTDISPLAY, so only one of them
# can work at a time.
function _recall_disable_overlapping_suggestions() {
  _recall_is_true "$RECALL_DISABLE_ZSH_AUTOSUGGEST" || return 0
  (( ${+functions[_zsh_autosuggest_disable]} )) || return 0
  # Once is enough, unless it was loaded again and wrapped everything anew.
  if (( ${_RECALL_AUTOSUGGEST_HANDLED:-0} )); then
    (( ${precmd_functions[(I)_zsh_autosuggest_start]} )) \
      || [[ ${widgets[recall-line-pre-redraw]-} == user:_zsh_autosuggest_bound_* ]] \
      || return 0
  fi

  # It re-wraps every widget from a precmd hook unless manual rebinding is on.
  typeset -g ZSH_AUTOSUGGEST_MANUAL_REBIND=1
  autoload -Uz add-zsh-hook
  add-zsh-hook -d precmd _zsh_autosuggest_start
  _zsh_autosuggest_disable

  # Disabling leaves its wrappers in place; put the wrapped widgets back.
  local widget count original
  for widget in "${(@k)widgets}"; do
    [[ ${widgets[$widget]} == user:_zsh_autosuggest_bound_* ]] || continue
    count=${${widgets[$widget]#user:_zsh_autosuggest_bound_}%%_*}
    original=${ZSH_AUTOSUGGEST_ORIGINAL_WIDGET_PREFIX:-autosuggest-orig-}$count-$widget
    (( ${+widgets[$original]} )) && zle -A "$original" "$widget"
  done
  typeset -g _RECALL_AUTOSUGGEST_HANDLED=1
}

# Powerlevel10k resets the INT trap around nearly everything it does, so a trap
# installed next to it does not last. Its trap always calls this function, which
# makes that the dependable place to clear the list.
function _recall_hook_powerlevel10k() {
  (( ${+functions[_p9k_trapint]} )) || return 1
  [[ ${functions[_p9k_trapint]} == *recall-clear* ]] \
    || functions[_p9k_trapint]="zle && zle recall-clear && zle -R
${functions[_p9k_trapint]}"
}

function _recall_help() {
  print -r -- 'Usage: recall <command>

Commands:
  help                          Show this help
  version                       Show the version
  view [inline|list|toggle]     Show or change how suggestions are displayed
  status                        Show settings and key bindings in this shell
  doctor                        Check this shell for problems and conflicts
  benchmark                     Measure prediction latency'
}

# The same command works as a function in a shell that loaded the plugin, where
# it can see that shell, and as the installed `recall` executable elsewhere.
function recall() {
  local command=${1:-help}
  (( $# )) && shift
  case $command in
    help|-h|--help) _recall_help ;;
    version|-v|--version) print -r -- "recall $RECALL_VERSION" ;;
    view|status)
      if (( ! _RECALL_ACTIVE )); then
        print -ru2 -- 'recall: the plugin is not loaded in this shell'
        return 1
      fi
      recall-$command "$@"
      ;;
    doctor) _recall_doctor ;;
    benchmark) command zsh -f "$_RECALL_ROOT/tests/bench_hotpath.zsh" ;;
    *)
      print -ru2 -- "recall: unknown command: $command"
      _recall_help >&2
      return 2
      ;;
  esac
}

function recall-status() {
  local key map binding
  print -r -- "Recall $RECALL_VERSION"
  print -r -- "  view:      $_RECALL_VIEW"
  print -r -- "  active:    ${${_RECALL_ACTIVE/1/yes}/0/no}"
  print -r -- "  commands:  ${#_RECALL_SORTED} indexed from ${_RECALL_HISTORY_FILE:-memory}"
  (( _RECALL_ACTIVE )) || return 0
  print -r -- "  keys in the current keymap ($_RECALL_MAIN_KEYMAP):"
  for key in "${(@ko)_RECALL_KEYS}"; do
    binding=$(bindkey -M main -- "$key")
    print -r -- "    ${(r:12:)${(V)key}} ${binding##* }"
  done
  print -r -- '  If a key is listed but does nothing, the terminal is not sending it.'
}

function _recall_doctor() {
  local -i warnings=0
  local plugin

  function _recall_ok() { print -r -- "[OK]   $1" }
  function _recall_warn() { print -r -- "[WARN] $1"; (( ++warnings )) }
  {
    print -r -- "Recall $RECALL_VERSION doctor"
    print
    if is-at-least 5.8; then
      _recall_ok "zsh $ZSH_VERSION"
    else
      _recall_warn "zsh $ZSH_VERSION is older than 5.8, the oldest supported version"
    fi
    if [[ ${TERM:-dumb} == dumb ]]; then
      _recall_warn 'this terminal cannot show suggestions (TERM is unset or dumb)'
    else
      _recall_ok "terminal: $TERM, ${terminfo[colors]:-unknown} colours"
    fi

    if (( ! _RECALL_ACTIVE )); then
      if [[ -o interactive ]]; then
        _recall_warn 'Recall is loaded but could not start in this shell'
      else
        _recall_warn 'Recall is not loaded in the shell you ran this from'
        print -r -- "       Add this line to ~/.zshrc, open a new shell and try again:"
        # Homebrew's versioned directory goes away with the next upgrade.
        plugin=${_RECALL_ROOT/\/Cellar\/recall\/[^\/]##\///opt/recall/}/recall.plugin.zsh
        print -r -- "         source ${(q-)plugin}"
      fi
    else
      _recall_ok "${#_RECALL_SORTED} commands indexed from ${_RECALL_HISTORY_FILE:-this session}"
      if [[ -z ${HISTFILE-} ]]; then
        _recall_warn 'HISTFILE is not set, so only this session is suggested'
      elif (( ${SAVEHIST:-0} == 0 )); then
        _recall_warn 'SAVEHIST is 0, so commands are not kept for later sessions'
      fi
      if [[ -n ${terminfo[kf2]-} ]]; then
        _recall_ok 'F2 switches views'
      else
        _recall_warn "the terminal does not describe F2; use ${(V)RECALL_FALLBACK_KEY:-another key} instead"
      fi
      if (( ${+functions[_zsh_autosuggest_disable]} )); then
        if (( ${_RECALL_AUTOSUGGEST_HANDLED:-0} )); then
          _recall_ok 'zsh-autosuggestions is loaded; Recall turned it off (it can be removed)'
        else
          _recall_warn 'zsh-autosuggestions is active and will overwrite suggestions'
        fi
      fi
      if (( ${+functions[.autocomplete:async:start]} || ${+functions[.autocomplete__async]} )); then
        _recall_warn 'zsh-autocomplete shows its own live list below the prompt'
      fi
      for plugin in '_zsh_highlight:zsh-syntax-highlighting' 'p10k:Powerlevel10k' \
        '_atuin_search:Atuin' 'fzf-history-widget:fzf history search'; do
        (( ${+functions[${plugin%%:*}]} )) && _recall_ok "${plugin#*:} detected; compatible"
      done
    fi

    print
    if (( warnings )); then
      print -r -- "$warnings problem(s) found."
    else
      print -r -- 'No problems found.'
    fi
  } always {
    unfunction _recall_ok _recall_warn
  }
  (( warnings == 0 ))
}
