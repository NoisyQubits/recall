# Recall packaging and local testing

From the repository root:

```zsh
zsh packaging/package.zsh
```

The command creates:

```text
dist/recall-0.2.0.tar.gz
dist/recall-0.2.0.tar.gz.sha256
```

To test the packaged copy rather than the checkout:

```zsh
tar -xzf dist/recall-0.2.0.tar.gz
cd recall-0.2.0
zsh tests/run.zsh
zsh bin/recall doctor
source "$PWD/recall.plugin.zsh"
```

The archive has two Mac-safe alternatives to the laptop brightness key:

1. Ctrl-X is bound by default.
2. A terminal profile can send `Esc [99~` from any unused shortcut.

ListView is active by default. Ctrl-X is only the optional toggle to InlineView;
you do not need to press it to start seeing predictions.

If zsh-autosuggestions is installed, Recall disables it by default because
both plugins write the same ZLE display suffix. Set
`RECALL_DISABLE_ZSH_AUTOSUGGEST=false` before sourcing if you intentionally
want to keep it enabled.

For Apple Terminal, open Settings > Profiles > Keyboard, click **Add**, choose
an unused shortcut such as Command-Shift-P, select **Send Escape Sequence**, and
enter `[99~`. Then start a new shell and run:

```zsh
source "$PWD/recall.plugin.zsh"
recall-status
```

The status command must show `recall-toggle-view` in the active keymaps. The
key-free alternative is `recall-view inline`, `recall-view list`, or
`recall-view toggle`.

To choose a different control key before sourcing:

```zsh
RECALL_FALLBACK_KEY='^G'
source "$PWD/recall.plugin.zsh"
```

The archive is self-contained and has no runtime dependency beyond Zsh.
Its packaging check sources the staged plugin in a clean shell and requires
`RECALL_SELECTED_STYLE='bg=8,fg=15,bold'`, which is the same artifact installed
by the Homebrew formula. Users can still override the style before sourcing.
