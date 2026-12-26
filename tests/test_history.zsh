#!/usr/bin/env zsh
source "${0:A:h}/lib.zsh"
source "$root/recall.plugin.zsh"

print 'History'
typeset -a reply
file=$(mktemp); trap 'rm -f "$file"' EXIT

# Plain and extended entries, a command that looks like metadata, multi-line
# commands, and non-ASCII text in the escaped form that zsh writes.
print -rn -- $'plain\n: 1786201000:3;echo "a;b"\n: 1786201002:0;: foo; bar\n: 1786201001:0;for x in 1; do\\\n  echo $x\\\ndone\nlast\n' > $file
sum=$(cksum < $file)
_recall_read_history_file $file 100
check 'entries are parsed, newest first' "${(j:|:)reply}" \
  $'last|for x in 1; do\n  echo $x\ndone|: foo; bar|echo "a;b"|plain'
check 'the file is not modified' "$(cksum < $file)" "$sum"

_recall_read_history_file $file 2
check 'the limit keeps the newest entries' "${#reply}:$reply[1]" '2:last'

zsh -f -i -c 'HISTFILE=$1 HISTSIZE=10 SAVEHIST=10; print -rs -- "echo café 日本語"; print -rs -- last; fc -W' \
  zsh $file 2>/dev/null
_recall_read_history_file $file 100
check 'non-ASCII text survives' "$reply[2]" 'echo café 日本語'

printf 'git status\nbad \377 byte\ngit stash\n' > $file
output=$(_recall_read_history_file $file 100 2>&1; print -r -- "${#reply}")
check 'invalid bytes are harmless' "$output" 3

_recall_read_history_file /nonexistent 100
check 'a missing file is reported' "$?:${#reply}" '1:0'

function normalized() { local REPLY; _recall_normalize_command "$1" && print -r -- "<$REPLY>" || print skip }
check 'trailing blanks are dropped' "$(normalized $'ls -l  \n')" '<ls -l>'
check 'an escaped trailing space is kept' "$(normalized 'ls dir\ ')" '<ls dir\ >'
check 'blank entries are skipped' "$(normalized '   ')" skip
check 'a leading space is kept by default' "$(normalized ' ls')" '< ls>'
setopt hist_ignore_space
check 'a leading space hides with HIST_IGNORE_SPACE' "$(normalized ' ls')" skip

finish
