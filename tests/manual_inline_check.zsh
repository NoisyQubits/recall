#!/usr/bin/env zsh
set -u
# Simulate interactive environment for hook/widget definitions
ZLE_VERSION=1
zmodload zsh/zle 2>/dev/null || true
HISTFILE=tests/fixtures/history.txt
source ./zpredict.plugin.zsh
# capture prompt variables
orig_PROMPT=${PROMPT-}
orig_RPROMPT=${RPROMPT-}

echo "Manual InlineView simulation tests"

# Test 1: Basic InlineView
BUFFER="git sta"
CURSOR=${#BUFFER}
zpredict-line-pre-redraw
echo "[TEST1] BUFFER='${BUFFER}' POSTDISPLAY='${POSTDISPLAY}'"

# Test 2: Accept simulation (pure helper)
readbuf=( ${(ps:\x1F:)$( _zpredict_apply_accept "$BUFFER" "${_ZPREDICT_CURRENT_PREDICTION}" $CURSOR )} )
echo "[TEST2] after accept helper newbuf='${readbuf[1]}' cursor='${readbuf[2]}'"

# Test 3: Cursor safety (simulate cursor not at end)
BUFFER="git sta"
CURSOR=3
readbuf2=( ${(ps:\x1F:)$( _zpredict_apply_accept "$BUFFER" "${_ZPREDICT_CURRENT_PREDICTION}" $CURSOR )} )
echo "[TEST3] cursor not-at-end: newbuf='${readbuf2[1]}' cursor='${readbuf2[2]}'"

# Test 4: Backspace/edit
BUFFER="git sta"
CURSOR=${#BUFFER}
zpredict-line-pre-redraw
before_postdisplay="$POSTDISPLAY"
# backspace
BUFFER="git st"
CURSOR=${#BUFFER}
zpredict-line-pre-redraw
after_postdisplay="$POSTDISPLAY"
echo "[TEST4] before_postdisplay='${before_postdisplay}' after_postdisplay='${after_postdisplay}'"

# Test 5: Ctrl+C (simulate by line-finish)
BUFFER="git sta"
CURSOR=${#BUFFER}
zpredict-line-pre-redraw
zpredict-line-finish
echo "[TEST5] after finish POSTDISPLAY='${POSTDISPLAY}'"

# Test 6: Powerlevel10k prompt untouched
if [[ "${PROMPT-}" != "${orig_PROMPT}" || "${RPROMPT-}" != "${orig_RPROMPT}" ]]; then
  echo "[TEST6] PROMPT/ RPROMPT changed"
else
  echo "[TEST6] PROMPT unchanged"
fi

# Test 7: zsh-syntax-highlighting - presence check (non-invasive)
if typeset -f zsh_highlight_highlight >/dev/null 2>&1; then
  echo "[TEST7] zsh-syntax-highlighting present"
else
  echo "[TEST7] zsh-syntax-highlighting not detected (ok)"
fi

# Test 8: Atuin Ctrl+R mapping preserved
map_ctrl_r=$(bindkey "^R" 2>/dev/null || true)
echo "[TEST8] bindkey ^R -> ${map_ctrl_r}"

# Right Arrow binding check
map_right=$(bindkey $'\e[C' 2>/dev/null || true)
echo "[INFO] Right Arrow binding now -> ${map_right}"
