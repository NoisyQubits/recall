#!/usr/bin/env zsh
# default configuration for recall

: ${RECALL_VIEW:=list}
: ${RECALL_MAX_RESULTS:=7}
: ${RECALL_MIN_CHARS:=2}
: ${RECALL_HISTORY_LIMIT:=10000}
: ${RECALL_MATCH_MODE:=prefix}
: ${RECALL_CASE_SENSITIVE:=false}
: ${RECALL_SHOW_SOURCE:=true}
: ${RECALL_BIND_F2:=true}
: ${RECALL_BIND_FALLBACK:=true}
: ${RECALL_BIND_TERMINAL:=true}
: ${RECALL_RIGHT_ARROW_ACCEPT:=true}
: ${RECALL_WRAP_SELECTION:=true}
: ${RECALL_DEBUG:=false}
: ${RECALL_LIST_SOURCE:=History}
# ZLE highlight specifications. Normal rows inherit the terminal profile;
# selection uses that profile's gray and bright-white palette entries.
: ${RECALL_INLINE_STYLE:=faint}
: ${RECALL_LIST_STYLE:=none}
# ANSI 8 follows the profile's powder-gray palette entry; ANSI 15 keeps the
# selected row bright and readable in both light and dark profiles.
: ${RECALL_SELECTED_STYLE:=bg=8,fg=15,bold}
# Zsh-autosuggestions and Recall both use ZLE's POSTDISPLAY area.  Let
# Recall own it by default so ListView cannot be replaced by a ghost suffix.
# Set this to false only if another plugin is intentionally managing that area.
: ${RECALL_DISABLE_ZSH_AUTOSUGGEST:=true}

# F2 is not a reliable physical key on Mac laptops because the top row is
# normally owned by macOS for brightness and other hardware controls.  Keep a
# plain control-key fallback that is handled entirely by ZLE.  Users can set
# this to an empty value and disable it with RECALL_BIND_FALLBACK=false.
if [[ -z ${RECALL_FALLBACK_KEY+x} ]]; then
  RECALL_FALLBACK_KEY='^X'
fi

# A terminal-profile escape sequence is a second, collision-free escape hatch.
# Apple Terminal can be configured to send this sequence from any unused
# Command/Option shortcut (see the README).  The plugin binds it by default;
# no terminal emits it until the user creates that profile mapping.
if [[ -z ${RECALL_TERMINAL_KEY+x} ]]; then
  RECALL_TERMINAL_KEY=$'\e[99~'
fi

# Friendly alias for users who do not want the setting named after F2.
if [[ -n ${RECALL_TOGGLE_KEY-} ]]; then
  RECALL_F2_KEY=$RECALL_TOGGLE_KEY
fi

if [[ -z ${RECALL_F2_KEY+x} ]]; then
  if (( ${_RECALL_ZLE_READY:-0} )); then
    RECALL_F2_KEY=${terminfo[kf2]-}
  else
    RECALL_F2_KEY=''
  fi
fi

if [[ "$RECALL_VIEW" != inline && "$RECALL_VIEW" != list ]]; then
  RECALL_VIEW=list
fi
if [[ "$RECALL_MATCH_MODE" != prefix ]]; then
  RECALL_MATCH_MODE=prefix
fi

export RECALL_VIEW RECALL_MAX_RESULTS RECALL_MIN_CHARS RECALL_HISTORY_LIMIT
export RECALL_MATCH_MODE RECALL_CASE_SENSITIVE RECALL_SHOW_SOURCE
export RECALL_BIND_F2 RECALL_BIND_FALLBACK RECALL_BIND_TERMINAL
export RECALL_RIGHT_ARROW_ACCEPT
export RECALL_WRAP_SELECTION RECALL_DEBUG RECALL_LIST_SOURCE
export RECALL_INLINE_STYLE RECALL_LIST_STYLE RECALL_SELECTED_STYLE
export RECALL_DISABLE_ZSH_AUTOSUGGEST
export RECALL_F2_KEY RECALL_TOGGLE_KEY RECALL_FALLBACK_KEY
export RECALL_TERMINAL_KEY
