#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
repo_root=$(cd "$thisdir/.." && pwd)
source "$repo_root/zpredict.plugin.zsh"

print 'View and selection tests'
NO_COLOR=1
HISTFILE="$repo_root/tests/fixtures/history.txt"
_zpredict_update_prediction_for_buffer 'git sta'

_ZPREDICT_VIEW=list
COLUMNS=40
_zpredict_render_list
if [[ "$POSTDISPLAY" != $'\n> git status'* ]]; then
  print -u2 -- "FAIL: ListView did not render selected candidate: <$POSTDISPLAY>"
  exit 2
fi
if [[ "$POSTDISPLAY" == *$'\e'* || "$POSTDISPLAY" == *'%{'* ]]; then
  print -u2 -- 'FAIL: ListView contains raw terminal styling bytes'
  exit 2
fi
print '[OK] ListView rendering'

_ZPREDICT_VIEW=inline
_zpredict_render_current_view
if [[ "$POSTDISPLAY" != 'tus' || "$POSTDISPLAY" == *$'\e'* || "$POSTDISPLAY" == *'%{'* ]]; then
  print -u2 -- "FAIL: InlineView contains invalid styling bytes: <$POSTDISPLAY>"
  exit 2
fi
_ZPREDICT_VIEW=list
print '[OK] terminal-safe rendering'

_zpredict_move_selection 1
if [[ "${_ZPREDICT_SELECTED}" -ne 2 || "${_ZPREDICT_CURRENT_PREDICTION}" != 'git status --short' ]]; then
  print -u2 -- 'FAIL: selection did not move down'
  exit 2
fi
print '[OK] selection movement'

_ZPREDICT_WRAP_SELECTION=true
_zpredict_move_selection 5
if [[ "${_ZPREDICT_SELECTED}" -ne 1 ]]; then
  print -u2 -- 'FAIL: selection did not wrap'
  exit 2
fi
print '[OK] selection wrapping'

# The view command is the key-free alternative for terminals that cannot
# deliver a usable function key or control sequence.
zpredict-view list >/dev/null
if [[ "${_ZPREDICT_VIEW}" != list || "${ZPREDICT_VIEW}" != list ]]; then
  print -u2 -- 'FAIL: zpredict-view list did not persist ListView'
  exit 2
fi
zpredict-view inline >/dev/null
if [[ "${_ZPREDICT_VIEW}" != inline || "${ZPREDICT_VIEW}" != inline ]]; then
  print -u2 -- 'FAIL: zpredict-view inline did not restore InlineView'
  exit 2
fi
print '[OK] key-free view command'

# Verify the actual interactive keymaps, including vi command mode.  A
# binding in `main` alone is insufficient when ZLE switches to `vicmd`.
env -u ZPREDICT_VIEW -u ZPREDICT_F2_KEY -u ZPREDICT_TOGGLE_KEY \
  TERM=xterm-256color ZPREDICT_TOGGLE_KEY='^X' zsh -f -i -c '
  source "$1/zpredict.plugin.zsh"
  [[ "$_ZPREDICT_VIEW" == list ]] || exit 4
  for map in main emacs viins vicmd; do
    [[ "$(bindkey -M "$map" "^X")" == *zpredict-toggle-view ]] || exit 2
    [[ "$(bindkey -M "$map" "$ZPREDICT_TERMINAL_KEY")" == *zpredict-toggle-view ]] || exit 3
  done
' zsh "$repo_root"
print '[OK] interactive fallback bindings across keymaps'

print 'All view tests passed'
