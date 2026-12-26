#!/usr/bin/env zsh
source "${0:A:h}/lib.zsh"
source "$root/recall.plugin.zsh"

print 'Ranking'
typeset -a reply

function index() {      # oldest first, like a history file
  reply=( "${(@Oa)@}" )
  _recall_build_index
}
function matches() {
  _recall_find_matches "$1" ${2:-7}
  print -rn -- "${(j:|:)reply}"
}

index 'git status' 'git log' 'git push' 'git log'
check 'frequent commands come first' "$(matches git)" 'git log|git push|git status'
check 'the result limit is applied' "$(matches git 2)" 'git log|git push'
check 'a limit of zero gives nothing' "$(matches git 0)" ''
check 'no match gives nothing at all' "$(_recall_find_matches zzz 7; print ${#reply})" 0
check 'the typed text itself is not suggested' "$(matches 'git log')" ''

index 'old habit' 'old habit' 'old habit' "filler "{1..3000} 'old new'
check 'recent beats long ago' "$(matches old)" 'old new|old habit'

index 'git push' 'Git Pull' 'Git Pull' 'git pop'
check 'same case comes before other case' "$(matches 'git p')" 'git pop|git push|Git Pull'
RECALL_CASE_SENSITIVE=true
check 'other case can be turned off' "$(matches 'git p')" 'git pop|git push'
RECALL_CASE_SENSITIVE=false

# Commands are data. None of these may be treated as a pattern, a subscript or
# code, whether they come from history or from the keyboard.
nasty=( 'x]y z' '(r)* z' 'echo $(touch PWNED) z' 'echo `touch PWNED` z' '"q z' "it's z"
  'back\slash z' '[a-z]* z' '* z' '~/x z' '${HOME} z' '@ z' '- z' '-n z' '#c z' '(#i)a z' $'new\nline z' )
cd "$(mktemp -d)" || exit 1
index "${nasty[@]}"
for command in "${nasty[@]}"; do
  _recall_index_add "$command"
  check "literal: ${(V)command}" "$(matches "${command%z}")" "$command"
done
check 'nothing was executed' "$(print -rl -- *(N))" ''
check 'nothing was duplicated' ${#_RECALL_SORTED} ${#nasty}

# Adding commands one at a time must agree with indexing them all at once.
typed=()
for (( i = 1; i <= 300; i++ )); do typed+=( "cmd $(( i * i % 37 ))" ); done
index "${typed[@]}"; expected="${(j:|:)_RECALL_SORTED}"
index "${(@)typed[1,150]}"
for command in "${(@)typed[151,-1]}"; do _recall_index_add "$command"; done
check 'incremental updates match a rebuild' "${(j:|:)_RECALL_SORTED}" "$expected"

before="${(j:|:)_RECALL_SORTED}"
_recall_index_add 'cmd secret'; _recall_index_undo
check 'undo forgets a new command' "${(j:|:)_RECALL_SORTED}" "$before"
_recall_index_add 'cmd 1'; _recall_index_undo
check 'undo restores the order' "${(j:|:)_RECALL_SORTED}" "$before"

finish
