#!/usr/bin/env zsh
# Rendering helpers for InlineView; use POSTDISPLAY to show ghost suffix

function _zpredict_style_suffix() {
  local suffix=${1:-}
  # Respect NO_COLOR
  if [[ -n "${NO_COLOR-}" ]]; then
    printf '%s' "$suffix"
    return 0
  fi
  # Use faint (ANSI 2) if available
  local faint=$'\e[2m'
  local reset=$'\e[0m'
  printf '%s%s%s' "$faint" "$suffix" "$reset"
}

function _zpredict_render_postdisplay() {
  local suffix=${_ZPREDICT_CURRENT_SUFFIX:-}
  if [ -z "$suffix" ]; then
    POSTDISPLAY=''
    return 0
  fi
  local styled
  styled=$(_zpredict_style_suffix "$suffix")
  # POSTDISPLAY is printed after the prompt; set it globally
  typeset -g POSTDISPLAY
  POSTDISPLAY=$styled
}

function _zpredict_clear_postdisplay() {
  POSTDISPLAY=''
}
