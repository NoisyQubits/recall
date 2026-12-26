#!/usr/bin/env zsh
# Time what happens at startup, on each keystroke and after each command, with
# 10,000 different commands in the history.

emulate zsh
zmodload zsh/datetime
source "${0:A:h:h}/recall.plugin.zsh"

HISTFILE=$(mktemp); trap 'rm -f "$HISTFILE"' EXIT
{
  for i in {1..8000}; do print -r -- "git status --porcelain $i"; done
  for i in {1..1000}; do print -r -- "docker ps -a $i"; done
  for i in {1..1000}; do print -r -- "cd ~/project$i"; done
} > "$HISTFILE"

function measure() {   # measure <label> <times> <command>...
  local label=$1 start
  local -i times=$2 i
  local -a took
  shift 2
  for (( i = 1; i <= times; i++ )); do
    start=$EPOCHREALTIME
    "$@"
    took+=( ${(l:12::0:)$(( int((EPOCHREALTIME - start) * 1000000) ))} )
  done
  took=( ${(o)took} )
  printf '%-34s median %7.2f ms   p95 %7.2f ms   max %7.2f ms\n' "$label" \
    $(( took[(times + 1) / 2] / 1000.0 )) $(( took[(95 * times + 99) / 100] / 1000.0 )) \
    $(( took[-1] / 1000.0 ))
}

function keystroke() { BUFFER=$1; _RECALL_LAST_BUFFER=''; _recall_update; _recall_render }
function command_run() { _recall_index_add "git status --porcelain $RANDOM" }

zmodload zsh/mathfunc
COLUMNS=100 LINES=30 CURSOR=0 PREDISPLAY=''
typeset -a region_highlight
print "Recall $RECALL_VERSION, zsh $ZSH_VERSION, 10,000 commands"
measure 'load history (once per shell)' 5 _recall_load_history
measure 'keystroke, many matches' 100 keystroke 'git st'
measure 'keystroke, one match' 100 keystroke 'docker ps -a 77'
measure 'keystroke, no match' 100 keystroke 'nothing like it'
measure 'keystroke, other case' 100 keystroke 'GIT ST'
measure 'after each command' 100 command_run
