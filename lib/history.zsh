#!/usr/bin/env zsh
# history parsing utilities for recall

# Normalize one history line in REPLY.  EXTENDED_HISTORY entries have the form
# ": epoch:duration;command".  Requiring numeric metadata avoids stripping
# ordinary commands such as ": foo; bar".
function _recall_parse_history_line() {
  local line=${1-}
  local -i match_result=0
  if [[ "$line" =~ '^: [0-9]+:[0-9]+;' ]] 2>/dev/null; then
    line=${line#*;}
  else
    match_result=$?
    # Locale-aware regex matching rejects malformed byte sequences. A single
    # corrupt history entry must not print an error or abort the whole cache.
    if (( match_result > 1 )); then
      REPLY=''
      return 0
    fi
  fi
  REPLY=$line
}

# _recall_parse_history_file <file>
# prints one command per line (timestamps removed) to stdout
function _recall_parse_history_file() {
  local file=${1:-${HISTFILE:-$HOME/.zsh_history}}
  if [ ! -r "$file" ]; then
    return 1
  fi
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    _recall_parse_history_line "$line"
    print -r -- "$REPLY"
  done < "$file"
}
