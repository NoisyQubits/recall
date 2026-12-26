#!/usr/bin/env zsh
source "${0:A:h}/lib.zsh"
source "$root/recall.plugin.zsh"

print 'Rendering'
function fit() { local REPLY; _recall_fit "$@"; print -rn -- "[$REPLY]" }
function one_line() { local REPLY; _recall_one_line "$1"; print -rn -- "$REPLY" }

check 'short text is padded' "$(fit abc 5)" '[abc  ]'
check 'exact text is unchanged' "$(fit abcde 5)" '[abcde]'
check 'long text is cut' "$(LC_ALL=en_US.UTF-8 fit abcdef 5)" '[abcd…]'
check 'one column still works' "$(fit abcdef 1)" '[a]'
if (( ${(m)#:-日} == 2 )); then
  check 'wide text is padded by width' "$(fit 日本 5)" '[日本 ]'
  check 'wide text is cut by width' "$(fit 日本語 5)" '[日本…]'
  check 'wide text never overflows' "$(fit 日本語 4)" '[日… ]'
fi

COLUMNS=80
check 'several lines become one' "$(one_line $'for x; do\n\t echo\ndone')" 'for x; do ↵ echo ↵ done'
check 'control characters are shown' "$(one_line $'a\e[31mb\tc')" 'a^[[31mb c'

print 'Configuration'
function config() { zsh -f -c "$1; source ${(q)root}/recall.plugin.zsh; print -r -- \"$2\"" }
check 'defaults' "$(config : '$RECALL_VIEW $RECALL_MAX_RESULTS $RECALL_MIN_CHARS $RECALL_SELECTED_STYLE')" \
  'list 7 2 bg=8,fg=15,bold'
check 'user values are kept' "$(config 'RECALL_VIEW=inline RECALL_MAX_RESULTS=3' '$RECALL_VIEW $RECALL_MAX_RESULTS')" 'inline 3'
check 'nonsense falls back' "$(config 'RECALL_VIEW=x RECALL_MAX_RESULTS=lots' '$RECALL_VIEW $RECALL_MAX_RESULTS')" 'list 7'
check 'a key can be turned off' "$(config 'RECALL_FALLBACK_KEY=' '[$RECALL_FALLBACK_KEY]')" '[]'
check 'strict mode' "$(config 'set -euo pipefail' ok 2>&1)" ok

print 'Command'
check 'version' "$(zsh "$root/bin/recall" version)" "recall $RECALL_VERSION"
check 'help' "${"$(zsh "$root/bin/recall" help)"%%$'\n'*}" 'Usage: recall <command>'
zsh "$root/bin/recall" nonsense >/dev/null 2>&1; check 'unknown commands fail' $? 2
check 'doctor explains how to load it' "$(zsh "$root/bin/recall" doctor | grep -c 'not loaded')" 1

finish
