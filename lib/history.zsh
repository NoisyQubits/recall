#!/usr/bin/env zsh
# history parsing utilities for zpredict

# Normalize one history line in REPLY.  EXTENDED_HISTORY entries have the form
# ": epoch:duration;command".  Requiring numeric metadata avoids stripping
# ordinary commands such as ": foo; bar".
function _zpredict_parse_history_line() {
  local line=${1-}
  if [[ "$line" =~ '^: [0-9]+:[0-9]+;' ]]; then
    line=${line#*;}
  fi
  REPLY=$line
}

# _zpredict_parse_history_file <file>
# prints one command per line (timestamps removed) to stdout
function _zpredict_parse_history_file() {
  local file=${1:-${HISTFILE:-$HOME/.zsh_history}}
  if [ ! -r "$file" ]; then
    return 1
  fi
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    _zpredict_parse_history_line "$line"
    print -r -- "$REPLY"
  done < "$file"
}
