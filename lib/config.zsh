#!/usr/bin/env zsh
# default configuration for zpredict

: ${ZPREDICT_VIEW:=list}
: ${ZPREDICT_MAX_RESULTS:=7}
: ${ZPREDICT_MIN_CHARS:=2}
: ${ZPREDICT_HISTORY_LIMIT:=10000}
: ${ZPREDICT_MATCH_MODE:=prefix}
: ${ZPREDICT_CASE_SENSITIVE:=false}
: ${ZPREDICT_SHOW_SOURCE:=true}
: ${ZPREDICT_BIND_F2:=true}
: ${ZPREDICT_BIND_FALLBACK:=true}
: ${ZPREDICT_BIND_TERMINAL:=true}
: ${ZPREDICT_RIGHT_ARROW_ACCEPT:=true}
: ${ZPREDICT_WRAP_SELECTION:=true}
: ${ZPREDICT_DEBUG:=false}
: ${ZPREDICT_LIST_SOURCE:=History}
# Zsh-autosuggestions and ZPredict both use ZLE's POSTDISPLAY area.  Let
# ZPredict own it by default so ListView cannot be replaced by a ghost suffix.
# Set this to false only if another plugin is intentionally managing that area.
: ${ZPREDICT_DISABLE_ZSH_AUTOSUGGEST:=true}

# F2 is not a reliable physical key on Mac laptops because the top row is
# normally owned by macOS for brightness and other hardware controls.  Keep a
# plain control-key fallback that is handled entirely by ZLE.  Users can set
# this to an empty value and disable it with ZPREDICT_BIND_FALLBACK=false.
if [[ -z ${ZPREDICT_FALLBACK_KEY+x} ]]; then
  ZPREDICT_FALLBACK_KEY='^X'
fi

# A terminal-profile escape sequence is a second, collision-free escape hatch.
# Apple Terminal can be configured to send this sequence from any unused
# Command/Option shortcut (see the README).  The plugin binds it by default;
# no terminal emits it until the user creates that profile mapping.
if [[ -z ${ZPREDICT_TERMINAL_KEY+x} ]]; then
  ZPREDICT_TERMINAL_KEY=$'\e[99~'
fi

# Friendly alias for users who do not want the setting named after F2.
if [[ -n ${ZPREDICT_TOGGLE_KEY-} ]]; then
  ZPREDICT_F2_KEY=$ZPREDICT_TOGGLE_KEY
fi

if [[ -z ${ZPREDICT_F2_KEY+x} ]]; then
  if (( ${_ZPREDICT_ZLE_READY:-0} )); then
    ZPREDICT_F2_KEY=${terminfo[kf2]-}
  else
    ZPREDICT_F2_KEY=''
  fi
fi

if [[ "$ZPREDICT_VIEW" != inline && "$ZPREDICT_VIEW" != list ]]; then
  ZPREDICT_VIEW=list
fi
if [[ "$ZPREDICT_MATCH_MODE" != prefix ]]; then
  ZPREDICT_MATCH_MODE=prefix
fi

export ZPREDICT_VIEW ZPREDICT_MAX_RESULTS ZPREDICT_MIN_CHARS ZPREDICT_HISTORY_LIMIT
export ZPREDICT_MATCH_MODE ZPREDICT_CASE_SENSITIVE ZPREDICT_SHOW_SOURCE
export ZPREDICT_BIND_F2 ZPREDICT_BIND_FALLBACK ZPREDICT_BIND_TERMINAL
export ZPREDICT_RIGHT_ARROW_ACCEPT
export ZPREDICT_WRAP_SELECTION ZPREDICT_DEBUG ZPREDICT_LIST_SOURCE
export ZPREDICT_DISABLE_ZSH_AUTOSUGGEST
export ZPREDICT_F2_KEY ZPREDICT_TOGGLE_KEY ZPREDICT_FALLBACK_KEY
export ZPREDICT_TERMINAL_KEY
