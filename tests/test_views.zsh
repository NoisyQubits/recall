#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
repo_root=$(cd "$thisdir/.." && pwd)
source "$repo_root/recall.plugin.zsh"

print 'View and selection tests'
NO_COLOR=1
HISTFILE="$repo_root/tests/fixtures/history.txt"
_recall_update_prediction_for_buffer 'git sta'

_RECALL_VIEW=list
COLUMNS=40
_recall_render_list
if [[ "$POSTDISPLAY" != $'\n> git status'* ]]; then
  print -u2 -- "FAIL: ListView did not render selected candidate: <$POSTDISPLAY>"
  exit 2
fi
if [[ "$POSTDISPLAY" == *$'\e'* || "$POSTDISPLAY" == *'%{'* ]]; then
  print -u2 -- 'FAIL: ListView contains raw terminal styling bytes'
  exit 2
fi
print '[OK] ListView rendering'

_RECALL_VIEW=inline
_recall_render_current_view
if [[ "$POSTDISPLAY" != 'tus' || "$POSTDISPLAY" == *$'\e'* || "$POSTDISPLAY" == *'%{'* ]]; then
  print -u2 -- "FAIL: InlineView contains invalid styling bytes: <$POSTDISPLAY>"
  exit 2
fi
_RECALL_VIEW=list
print '[OK] terminal-safe rendering'

# Selection styling uses ZLE metadata rather than embedding terminal escapes.
# Normal rows inherit the terminal profile; selected rows use its powder-gray
# and bright-white palette entries in both light and dark themes.
unset NO_COLOR
typeset -a region_highlight
region_highlight=()
BUFFER='git sta'
PREDISPLAY=''
RECALL_LIST_STYLE='none'
RECALL_SELECTED_STYLE='bg=8,fg=15,bold'
_RECALL_VIEW=list
_RECALL_SELECTED=1
_recall_render_list
if [[ "${region_highlight[-1]-}" != *'bg=8,fg=15,bold memo=recall' ]]; then
  print -u2 -- "FAIL: selected row did not use theme-aware style: ${region_highlight[*]}"
  exit 2
fi
if [[ "$POSTDISPLAY" == *$'\e'* ]]; then
  print -u2 -- 'FAIL: themed ListView contains raw terminal styling bytes'
  exit 2
fi
NO_COLOR=1
print '[OK] theme-aware selected row'

theme_defaults=$( env -u RECALL_INLINE_STYLE -u RECALL_LIST_STYLE \
  -u RECALL_SELECTED_STYLE zsh -f -c '
  source "$1/recall.plugin.zsh"
  print -r -- "$RECALL_INLINE_STYLE:$RECALL_LIST_STYLE:$RECALL_SELECTED_STYLE"
' zsh "$repo_root" )
if [[ "$theme_defaults" != 'faint:none:bg=8,fg=15,bold' ]]; then
  print -u2 -- "FAIL: default theme styles changed: $theme_defaults"
  exit 2
fi
print '[OK] theme-aware defaults'

_recall_move_selection 1
if [[ "${_RECALL_SELECTED}" -ne 2 || "${_RECALL_CURRENT_PREDICTION}" != 'git status --short' ]]; then
  print -u2 -- 'FAIL: selection did not move down'
  exit 2
fi
print '[OK] selection movement'

_RECALL_WRAP_SELECTION=true
_recall_move_selection 5
if [[ "${_RECALL_SELECTED}" -ne 1 ]]; then
  print -u2 -- 'FAIL: selection did not wrap'
  exit 2
fi
print '[OK] selection wrapping'

# The view command is the key-free alternative for terminals that cannot
# deliver a usable function key or control sequence.
recall-view list >/dev/null
if [[ "${_RECALL_VIEW}" != list || "${RECALL_VIEW}" != list ]]; then
  print -u2 -- 'FAIL: recall-view list did not persist ListView'
  exit 2
fi
recall-view inline >/dev/null
if [[ "${_RECALL_VIEW}" != inline || "${RECALL_VIEW}" != inline ]]; then
  print -u2 -- 'FAIL: recall-view inline did not restore InlineView'
  exit 2
fi
print '[OK] key-free view command'

# Verify the actual interactive keymaps, including vi command mode.  A
# binding in `main` alone is insufficient when ZLE switches to `vicmd`.
env -u RECALL_VIEW -u RECALL_F2_KEY -u RECALL_TOGGLE_KEY \
  -u RECALL_TERMINAL_KEY \
  TERM=xterm-256color RECALL_TOGGLE_KEY='^X' zsh -f -i -c '
  source "$1/recall.plugin.zsh"
  [[ "$_RECALL_VIEW" == list ]] || exit 4
  for map in main emacs viins vicmd; do
    [[ "$(bindkey -M "$map" "^X")" == *recall-toggle-view ]] || exit 2
    [[ "$(bindkey -M "$map" "$RECALL_TERMINAL_KEY")" == *recall-toggle-view ]] || exit 3
  done
' zsh "$repo_root"
print '[OK] interactive fallback bindings across keymaps'

print 'All view tests passed'
