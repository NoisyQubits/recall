# Recall

History-backed predictive command suggestions for Zsh.

Recall reads local Zsh history and shows matching commands in a ranked ListView
by default. Up/Down selects a candidate, Enter executes the selected command,
and Right Arrow accepts it without executing. Toggle to InlineView when you
want a single ghost-text suggestion.

Configuration uses `RECALL_*` variables, internal helpers use `_recall_*`, and
public ZLE widgets and shell helpers use the `recall-*` prefix.

## Try it from this checkout

```zsh
source /absolute/path/to/recall/recall.plugin.zsh
```

Open a new line and type a prefix such as `git st`. The command remains in
`BUFFER` until you press Enter.

Run the checks with:

```zsh
zsh tests/run.zsh
zsh bin/recall doctor
zsh bin/recall benchmark
```

## Install from a release archive

Build an archive:

```zsh
zsh packaging/package.zsh
```

Extract it and source the plugin from the extracted directory:

```zsh
tar -xzf dist/recall-0.2.0.tar.gz
source /absolute/path/to/recall-0.2.0/recall.plugin.zsh
```

## Install with Homebrew

```zsh
brew tap noisyqubits/noisyqubits
brew trust noisyqubits/noisyqubits
brew install recall
echo 'source "$(brew --prefix recall)/libexec/recall.plugin.zsh"' >> ~/.zshrc
```

Start a new shell after adding the source line. Recall never edits shell
configuration files automatically.

## Configuration

Set values before sourcing the plugin:

```zsh
RECALL_MAX_RESULTS=7
RECALL_MIN_CHARS=2
RECALL_HISTORY_LIMIT=10000
RECALL_VIEW=list         # list or inline; ListView is the default
RECALL_DISABLE_ZSH_AUTOSUGGEST=true # keep ListView visible with that plugin
RECALL_CASE_SENSITIVE=false
# Theme-aware ZLE highlight specifications (no raw ANSI escapes):
RECALL_INLINE_STYLE='faint'
RECALL_LIST_STYLE='none'
RECALL_SELECTED_STYLE='bg=8,fg=15,bold'
# Mac-safe fallback; this is enabled by default.
RECALL_FALLBACK_KEY='^X'
# Equivalent friendly alias for an explicit toggle key:
# RECALL_TOGGLE_KEY='^X'
# Optional terminal-profile sequence; the README explains the one-time mapping.
# RECALL_TERMINAL_KEY=$'\e[99~'
source /absolute/path/to/recall/recall.plugin.zsh
```

Recall leaves list rows on the terminal's normal foreground. The selected `>`
row uses the profile's powder-gray ANSI 8 background and bright-white ANSI 15
text, keeping the foreground white in both light and dark profiles. Ghost text
remains `faint`. The settings also accept explicit ZLE highlight specifications
such as `fg=cyan` or `bg=blue,fg=white`. Set `NO_COLOR=1` to disable styling.

The plugin does not bind Ctrl-R, change `PROMPT`/`RPROMPT`, or contact a network
service. It only executes a command after you explicitly press Enter on a
selected ListView row. `recall doctor` reports likely conflicts with
zsh-autosuggestions and terminal capability information. To inspect the actual
bindings in the current interactive shell, run `recall-status`.

Because zsh-autosuggestions and Recall both use ZLE's display suffix, Recall
disables zsh-autosuggestions by default when it is installed. Set
`RECALL_DISABLE_ZSH_AUTOSUGGEST=false` if another setup must keep it enabled.

## macOS key input

On a Mac laptop, the top-row F keys are normally brightness and hardware keys.
The plugin therefore binds Ctrl-X as a fallback and also reserves the unusual
escape sequence `Esc [99~` for a terminal-level shortcut. If Ctrl-X is already
used by another ZLE setup, configure the terminal-level shortcut once:

1. In Terminal, open Settings > Profiles > Keyboard and click **Add**.
2. Choose an unused shortcut such as Command-Shift-P.
3. Set Action to **Send Escape Sequence** and enter `[99~`.
4. Start a new shell, source Recall, and run `recall-status`.

The status output must show `recall-toggle-view` for the `terminal` binding in
`main`, `emacs`, `viins`, and `vicmd`. This is the same two-layer arrangement
used by Windows Terminal and PSReadLine: the terminal converts a physical key
into an input sequence, then the line editor maps that sequence to a command.

For a completely key-free test or override, run `recall-view inline`,
`recall-view list`, or `recall-view toggle` at a shell prompt.

## Keybindings

| Key | InlineView | ListView |
| --- | --- | --- |
| F2 (or Fn-F2) | Switch to ListView | Switch to InlineView |
| Ctrl-X | Switch to ListView | Switch to InlineView |
| Terminal profile key | Switch to ListView | Switch to InlineView |
| Right Arrow | Accept at end of line | Accept selected command at end of line |
| Up/Down | Normal Zsh behavior | Previous/next candidate |
| Escape | Clear prediction | Exit prediction display |
| Enter | Normal Zsh behavior | Normal Zsh behavior |

The optional widget `recall-accept-next-word` can be bound by the user, for
example: `bindkey '^F' recall-accept-next-word`.

If Recall is already loaded, you can rebind an alternate toggle key directly:

```zsh
RECALL_FALLBACK_KEY='^G'
source /absolute/path/to/recall/recall.plugin.zsh
```

## Uninstall

Remove the Recall `source` line from `.zshrc`, then start a new shell or run
`exec zsh`. No history or other shell files are modified by uninstalling.
