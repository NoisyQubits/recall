#!/usr/bin/env zsh
# InlineView state and pure logic helpers for zpredict

typeset -g _ZPREDICT_VIEW=${_ZPREDICT_VIEW:-inline}
typeset -g _ZPREDICT_QUERY=''
typeset -g _ZPREDICT_CURRENT_PREDICTION=''
typeset -g _ZPREDICT_CURRENT_SUFFIX=''
typeset -g _ZPREDICT_LAST_BUFFER=''

# Compute the suffix given a buffer and a candidate. Pure string function.
## Usage: _zpredict_compute_suffix <buffer> <candidate>
function _zpredict_compute_suffix() {
  local buffer=${1:-}
  local candidate=${2:-}
  # empty inputs -> no suffix
  if [ -z "$buffer" ] || [ -z "$candidate" ]; then
    printf '%s' ""
    return 0
  fi
  # candidate must start with buffer exactly
  if [[ "$candidate" == "$buffer" ]]; then
    printf '%s' ""
    return 0
  fi
  if [[ "$candidate" == "$buffer"* ]]; then
    printf '%s' "${candidate#${buffer}}"
    return 0
  fi
  printf '%s' ""
}

# Compute best prediction for a given buffer using existing ranking engine.
# Sets global vars `_ZPREDICT_CURRENT_PREDICTION` and `_ZPREDICT_CURRENT_SUFFIX`.
function _zpredict_update_prediction_for_buffer() {
  local buffer=${1:-}
  _ZPREDICT_QUERY=$buffer
  _ZPREDICT_CURRENT_PREDICTION=''
  _ZPREDICT_CURRENT_SUFFIX=''

  # basic guards
  if [ -z "$buffer" ]; then
    return 0
  fi
  if [[ -z "${buffer//[[:space:]]/}" ]]; then
    return 0
  fi
  if (( ${#buffer} < ${ZPREDICT_MIN_CHARS:-2} )); then
    return 0
  fi

  # Call ranking engine to get top candidate. Keep errors contained.
  local candidate
  candidate=$(_zpredict_get_candidates "$buffer" 1 2>/dev/null) || true
  if [ -z "$candidate" ]; then
    return 0
  fi
  # ensure candidate begins with buffer
  if [[ "$candidate" != "$buffer"* ]]; then
    return 0
  fi
  _ZPREDICT_CURRENT_PREDICTION=$candidate
  _ZPREDICT_CURRENT_SUFFIX=$(_zpredict_compute_suffix "$buffer" "$candidate")
}

# Pure helper to apply acceptance into a buffer given a cursor position.
# Usage: _zpredict_apply_accept <buffer> <prediction> <cursor>
# Prints new_buffer and sets REPLY to new cursor position separated by a newline.
function _zpredict_apply_accept() {
  local buffer=${1:-}
  local prediction=${2:-}
  local cursor=${3:-0}
  if [ -z "$prediction" ]; then
    printf '%s%s%s' "$buffer" $'\x1F' "$cursor"
    return 0
  fi
  # only accept when cursor at end
  if (( cursor != ${#buffer} )); then
    printf '%s%s%s' "$buffer" $'\x1F' "$cursor"
    return 0
  fi
  local newbuf="$prediction"
  local newcur=${#newbuf}
  # Output separated by ASCII unit separator (0x1F) to avoid newline/word-splitting
  printf '%s%s%s' "$newbuf" $'\x1F' "$newcur"
}
