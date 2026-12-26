# Changelog

## 0.3.0 - 2026-12-26

Changed behavior:

- Enter runs exactly what is on the command line. It used to run the first
  suggestion, so `cd /folder` could run `cd /folder/path1` and a mistyped or
  shortened command could run something else entirely.
- Selecting a suggestion with Down puts it on the command line.
- Up keeps its normal history behavior until a suggestion is selected. It used
  to be captured by the list, which made it impossible to walk through history.
- Suggestions are ordered by a mix of frequency and recency.
- Escape hides suggestions for the current line only. It used to switch the
  whole session to InlineView. Pressing it twice to close the list no longer
  triggers Oh My Zsh's `sudo` shortcut.
- Settings are no longer exported to child processes.

Fixed:

- vi mode: Escape enters command mode again
- commands hidden with `HIST_IGNORE_SPACE` or a `zshaddhistory` hook were suggested
- non-ASCII and multi-line history entries were corrupted
- InlineView suggestions looked like typed text, because Zsh 5.9 has no `faint` style
- the list stayed on screen after Ctrl-C or Ctrl-G, and was garbled by resizing
- suggestions appeared inside `vared` and on continuation lines
- wide characters, narrow windows and short windows broke the layout
- key bindings made after loading Recall were lost
- `recall-accept-next-word` did nothing
- unusual shell options and aliases could break Recall, and it overwrote a
  variable named `cmd`
- commands from other shells are suggested when `SHARE_HISTORY` is set

Added:

- `recall view`, `recall status` and a `recall doctor` that inspects the running shell
- `RECALL_SOURCE_STYLE`, `RECALL_BIND_ESCAPE`, `RECALL_BIND_TAB`
- end-to-end tests in a real terminal, on macOS and Linux

Loading 10,000 history entries takes about 0.1 seconds instead of 0.85.

## 0.2.0 - 2026-08-09

- standardize the full public and internal API on Recall naming
- keep the history cache warm across commands to prevent first-keystroke lag
- use terminal-native, theme-agnostic styles for inline, list, and selected rows

## 0.1.0 - initial

- scaffold
- history parser and ranking
