#!/usr/bin/env zsh
# history parsing utilities for zpredict

# _zpredict_parse_history_file <file>
# prints one command per line (timestamps removed) to stdout
function _zpredict_parse_history_file() {
  local file=${1:-${HISTFILE:-$HOME/.zsh_history}}
  if [ ! -r "$file" ]; then
    return 1
  fi
  # Read lines and strip EXTENDED_HISTORY prefix like ': 1786201000:0;cmd'
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    # strip leading extended history metadata
    if [[ $line == :*';'* ]]; then
      # remove up to the first semicolon
      line=${line#*;} 
    fi
    # preserve the raw command (may be empty)
    print -r -- "$line"
  done < "$file"
}
