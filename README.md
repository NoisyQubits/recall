# Recall

History-backed predictive command suggestions for Zsh.

Recall reads local Zsh history and shows matching commands in a ranked ListView
by default. Up/Down selects a candidate, Enter executes the selected command,
and Right Arrow accepts it without executing. Toggle to InlineView when you
want a single ghost-text suggestion.

The first Recall release keeps the existing `ZPREDICT_*` configuration names
and `zpredict-*` widget names for compatibility with the working plugin.
`recall-*` convenience names and the `recall` CLI are provided for new users.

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
tar -xzf dist/recall-0.1.0.tar.gz
source /absolute/path/to/recall-0.1.0/recall.plugin.zsh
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
ZPREDICT_MAX_RESULTS=7
ZPREDICT_MIN_CHARS=2
ZPREDICT_HISTORY_LIMIT=10000
ZPREDICT_VIEW=list         # list or inline; ListView is the default
ZPREDICT_DISABLE_ZSH_AUTOSUGGEST=true # keep ListView visible with that plugin
ZPREDICT_CASE_SENSITIVE=false
# Mac-safe fallback; this is enabled by default.
ZPREDICT_FALLBACK_KEY='^X'
# Equivalent friendly alias for an explicit toggle key:
# ZPREDICT_TOGGLE_KEY='^X'
# Optional terminal-profile sequence; the README explains the one-time mapping.
# ZPREDICT_TERMINAL_KEY=$'\e[99~'
source /absolute/path/to/recall/recall.plugin.zsh
```

The plugin does not bind Ctrl-R, change `PROMPT`/`RPROMPT`, or contact a network
service. It only executes a command after you explicitly press Enter on a
selected ListView row. `recall doctor` reports likely conflicts with
zsh-autosuggestions and terminal capability information. To inspect the actual
bindings in the current interactive shell, run `recall-status`.

Because zsh-autosuggestions and Recall both use ZLE's display suffix, Recall
disables zsh-autosuggestions by default when it is installed. Set
`ZPREDICT_DISABLE_ZSH_AUTOSUGGEST=false` if another setup must keep it enabled.

## macOS key input

On a Mac laptop, the top-row F keys are normally brightness and hardware keys.
The plugin therefore binds Ctrl-X as a fallback and also reserves the unusual
escape sequence `Esc [99~` for a terminal-level shortcut. If Ctrl-X is already
used by another ZLE setup, configure the terminal-level shortcut once:

1. In Terminal, open Settings > Profiles > Keyboard and click **Add**.
2. Choose an unused shortcut such as Command-Shift-P.
3. Set Action to **Send Escape Sequence** and enter `[99~`.
4. Start a new shell, source Recall, and run `recall-status`.

The status output must show `zpredict-toggle-view` for the `terminal` binding in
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

The optional widget `zpredict-accept-next-word` can be bound by the user, for
example: `bindkey '^F' zpredict-accept-next-word`.

If ZPredict is already loaded, you can rebind an alternate toggle key directly:

```zsh
ZPREDICT_FALLBACK_KEY='^G'
source /absolute/path/to/recall/recall.plugin.zsh
```

## Uninstall

Remove the Recall `source` line from `.zshrc`, then start a new shell or run
`exec zsh`. No history or other shell files are modified by uninstalling.
