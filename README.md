# Recall

History-backed command suggestions for Zsh, in the style of PowerShell's
PSReadLine.

As you type, Recall lists the commands from your history that start the same
way. Press Down to pick one, or keep typing and ignore it. Prefer a single gray
suggestion after the cursor? Press F2 to switch to InlineView.

```text
% git st
  git status                                              History
  git stash list                                          History
  git status --short                                      History
```

- **Enter only ever runs what is on the command line.** Suggestions are never
  run unless you put them there.
- **Your keys keep working.** Up still walks through history, Tab still
  completes, and Ctrl-R is not touched. Existing bindings are looked up and
  called whenever Recall does not need the key.
- **Local.** No network access, nothing stored, and no other programs started
  while you type.

Recall needs Zsh 5.8 or later and nothing else. It works with or without
Oh My Zsh, Powerlevel10k, zsh-syntax-highlighting and fzf.

## Keys

| Key | ListView | InlineView |
| --- | --- | --- |
| Down | Select the next suggestion and put it on the command line | Normal behavior |
| Up | Select the previous one; with nothing selected, normal history | Normal behavior |
| Right (at the end of the line) | Accept the selected or first suggestion | Accept the suggestion |
| Enter | Run the command line | Run the command line |
| Escape | Hide suggestions for this line | Hide suggestions for this line |
| Tab | Hide the list and complete as usual | Complete as usual |
| F2 or Ctrl-X | Switch to InlineView | Switch to ListView |

Moving past the last suggestion returns to what you typed. In vi mode, Escape
enters command mode as usual, and suggestions return with your next edit.

To accept one word at a time, bind the optional widget:

```zsh
bindkey '^F' recall-accept-next-word
```

## Install

With Homebrew:

```zsh
brew tap noisyqubits/noisyqubits
brew install recall
echo 'source "$(brew --prefix recall)/libexec/recall.plugin.zsh"' >> ~/.zshrc
```

From a checkout, or an extracted release archive:

```zsh
echo 'source /path/to/recall/recall.plugin.zsh' >> ~/.zshrc
```

Open a new shell afterwards. Put the line near the end of `.zshrc`, after other
plugins. Recall never edits shell configuration files itself.

## Configuration

Set any of these before the `source` line. The values shown are the defaults.

```zsh
RECALL_VIEW=list                 # list or inline
RECALL_MAX_RESULTS=7
RECALL_MIN_CHARS=2               # characters to type before suggesting
RECALL_HISTORY_LIMIT=10000       # most recent history entries to use
RECALL_CASE_SENSITIVE=false      # other-case matches are listed last
RECALL_WRAP_SELECTION=true       # Down on the last row goes back to the top
RECALL_SHOW_SOURCE=true          # the "History" label

# Keys. Set to false to leave a key alone.
RECALL_RIGHT_ARROW_ACCEPT=true
RECALL_BIND_ESCAPE=true
RECALL_BIND_TAB=true
RECALL_BIND_F2=true
RECALL_BIND_FALLBACK=true
RECALL_FALLBACK_KEY='^X'
# RECALL_TOGGLE_KEY='^G'         # use this key instead of F2

# Styles, in the format of ZLE's zle_highlight. `auto` is a readable gray.
RECALL_INLINE_STYLE=auto
RECALL_SOURCE_STYLE=auto
RECALL_LIST_STYLE=none
RECALL_SELECTED_STYLE='bg=8,fg=15,bold'

RECALL_DISABLE_ZSH_AUTOSUGGEST=true
```

Setting `NO_COLOR` turns styling off. zsh-autosuggestions draws in the same
place as Recall, so it is switched off for the session when both are loaded;
you can remove it from your configuration.

Suggestions are ordered by how often and how recently you used a command.
Commands that Zsh was told not to remember, for example with
`HIST_IGNORE_SPACE`, are not suggested, and with `SHARE_HISTORY` commands from
other open shells are.

## The `recall` command

```text
recall view [inline|list|toggle]   Show or change the view
recall status                      Settings and key bindings in this shell
recall doctor                      Check for problems and conflicts
recall benchmark                   Measure latency
```

## F2 on a Mac

The top row of a Mac laptop sends brightness and volume keys, so press Fn-F2 or
use Ctrl-X. Ctrl-X is also the first half of shortcuts such as Ctrl-X Ctrl-E.
Those keep working if you type them without a pause; otherwise choose another
`RECALL_FALLBACK_KEY`.

You can also map any shortcut in your terminal to Recall by having it send
`Esc [99~`. In Terminal.app: Settings > Profiles > Keyboard > Add, choose a
shortcut, set the action to "Send Escape Sequence", and enter `[99~`.

## Limits

- Suggestions come from Zsh's own line editor, so they do not appear inside
  other programs, or in shells on other machines where Recall is not installed.
- After Escape there is a short pause while Zsh waits to see whether it is the
  start of another key. `KEYTIMEOUT=10` in `.zshrc` shortens it to 0.1 seconds.
- Making a window narrower while the list is open redraws the list, but the
  terminal itself may leave traces of the old, wider lines.

## Development

```zsh
zsh tests/run.zsh              # everything; the end-to-end tests need tmux
zsh tests/e2e.zsh escape vi    # only scenarios with these words in their names
RECALL_TEST_ZSH=/path/to/zsh zsh tests/run.zsh
```

The end-to-end tests type into a real shell in a real terminal emulator. Add a
scenario there for anything that involves keys or the screen.

## Uninstall

Remove the `source` line from `.zshrc` and open a new shell. Recall leaves no
other files behind.
