# ZPredict — PSReadLine-Style Predictive IntelliSense for Zsh

> **Coding Agent Implementation Specification**
>
> Working project name: `zpredict`
>
> Goal: build a standalone, open-source Zsh plugin that recreates the interaction model of PowerShell PSReadLine Predictive IntelliSense, especially the `InlineView` + `ListView` experience and `F2` switching, while remaining compatible with a modern macOS Zsh setup.

---

## 0. Read This First

This document is the source of truth for implementation.

Do **not** reinterpret the project into:

- another `fzf` history picker,
- another `Ctrl+R` tool,
- an Atuin wrapper,
- a generic Zsh completion plugin,
- an AI/LLM command generator,
- a prompt/theme,
- a fork of Powerlevel10k,
- or a collection of `.zshrc` snippets.

The product is specifically a **PSReadLine Predictive IntelliSense-style command predictor for Zsh**.

The most important behavior is:

1. The user starts typing a command.
2. A history-based prediction appears **live**, without pressing `Ctrl+R`.
3. In `InlineView`, the best suggestion appears as dim/ghost text after the cursor.
4. Pressing **Right Arrow** at the end of the buffer accepts the suggestion.
5. Pressing **F2** switches to `ListView`.
6. `ListView` shows several ranked suggestions below the current command line.
7. Up/Down navigates those suggestions.
8. The selected suggestion can be accepted without immediately executing it.
9. Pressing **F2** again switches back to `InlineView`.
10. The plugin must not replace or modify the user's prompt.

This should feel familiar to someone moving from PowerShell/PSReadLine to Zsh.

---

# 1. Reference Behavior

The behavioral reference is Microsoft's PSReadLine Predictive IntelliSense.

PSReadLine supports:

- history-based full-command predictions,
- plugin prediction sources,
- `InlineView`,
- `ListView`,
- `F2` to switch prediction views,
- Right Arrow to accept an inline suggestion,
- navigation through suggestions in ListView,
- accepting the next word of a suggestion,
- display of a prediction source in ListView.

Official reference:

- https://learn.microsoft.com/powershell/scripting/learn/shell/using-predictors
- https://learn.microsoft.com/powershell/module/psreadline/about/about_psreadline_functions

Do not attempt to copy PSReadLine internals. Recreate the **user experience** using Zsh/ZLE APIs.

---

# 2. Target Environment

The first supported environment is:

- macOS
- Zsh 5.8+
- Apple Silicon and Intel Macs
- Homebrew
- Oh My Zsh supported, but **not required**
- Powerlevel10k supported
- `zsh-syntax-highlighting` supported
- Atuin supported
- fzf supported
- zoxide supported

The developer's current shell setup contains tools such as:

- Zsh
- Oh My Zsh
- Powerlevel10k
- `zsh-syntax-highlighting`
- `zsh-autosuggestions`
- Atuin
- fzf
- zoxide

`zsh-autosuggestions` is expected to conflict visually/functionally with ZPredict's InlineView. ZPredict must detect this and warn the user through `zpredict doctor`.

Linux support is desirable and should be included when it does not complicate the macOS-first MVP.

---

# 3. Product Principles

## 3.1 Fast

Typing must remain instantaneous.

A prediction plugin is a failure if users notice keyboard latency.

Target after warm-up:

- prediction computation: `< 30 ms` preferred,
- `< 50 ms` acceptable,
- no blocking disk/network access per keystroke,
- no noticeable shell startup regression.

Do not perform network calls while the user types.

---

## 3.2 Local and private

History stays local.

The plugin must have:

- no telemetry,
- no analytics,
- no cloud synchronization,
- no API calls,
- no LLM calls,
- no automatic uploads.

---

## 3.3 Non-destructive

The plugin must:

- never automatically execute a prediction,
- never silently modify `.zshrc`,
- never modify `PROMPT`, `RPROMPT`, Powerlevel10k configuration, or themes,
- never delete history,
- never replace Atuin's database,
- never rewrite shell history.

An installer may print the exact `source ...` line the user should add manually.

---

## 3.4 Standalone

ZPredict must work without:

- Oh My Zsh,
- Powerlevel10k,
- Atuin,
- fzf,
- zsh-autocomplete,
- zsh-autosuggestions.

External tools can be integrated later, but the core must not depend on them.

---

# 4. MVP Scope

Version `0.1.0` must contain:

- live history predictions,
- InlineView,
- ListView,
- F2 switching,
- Up/Down ListView navigation,
- Right Arrow acceptance,
- configurable result count,
- duplicate elimination,
- deterministic ranking,
- Powerlevel10k compatibility,
- Oh My Zsh compatibility,
- zsh-syntax-highlighting compatibility,
- `zpredict doctor`,
- `zpredict version`,
- Homebrew-installable package,
- tests,
- README,
- clean uninstall instructions.

Do not add AI prediction, natural-language-to-command generation, shell completion prediction, remote synchronization, or a GUI before `0.1.0` is stable.

---

# 5. UX Specification

## 5.1 InlineView

Default state:

```text
Feedback CE LDRP-ITR ❯ git sta[tus]
                              ^^^^^
                              ghost prediction
```

The part in brackets above is conceptual only. The actual terminal should display it as dim text, not literal brackets.

If the editable `BUFFER` is:

```text
git sta
```

and the top prediction is:

```text
git status
```

only:

```text
tus
```

should be displayed as ghost text.

The ghost text is **not part of `BUFFER`** until accepted.

### Inline acceptance

When:

- the cursor is at the end of `BUFFER`, and
- an active prediction exists,

Right Arrow must accept the full suggestion.

Before:

```text
❯ git sta[tus]
```

After pressing Right Arrow:

```text
❯ git status
```

The command must **not execute**.

The user can edit it or press Enter normally.

If:

- there is no active prediction, or
- the cursor is not at the end,

Right Arrow must behave exactly as the user's normal Zsh Right Arrow binding.

---

## 5.2 Optional next-word acceptance

Provide a ZLE widget:

```text
zpredict-accept-next-word
```

It accepts only the next word/token from the current prediction.

Do not force a default binding if it causes compatibility problems.

Document an example binding such as:

```zsh
bindkey '^F' zpredict-accept-next-word
```

---

# 6. ListView

Pressing F2 switches to ListView.

Example:

```text
Feedback CE LDRP-ITR ❯ git

  > git status                              History
    git add .                               History
    git commit -m "update"                  History
    git push origin main                    History
    git log --oneline                       History
```

Requirements:

- show between 1 and `ZPREDICT_MAX_RESULTS` results,
- default maximum: `7`,
- selected item gets a visible marker,
- selected item should have stronger highlighting,
- source appears right-aligned when terminal width allows,
- source for MVP is `History`,
- truncate intelligently if the terminal is narrow,
- never wrap dozens of lines,
- never damage the prompt display.

If no predictions exist, ListView should render nothing.

---

# 7. F2 Behavior

F2 is the primary parity feature.

State machine:

```text
InlineView --F2--> ListView
ListView   --F2--> InlineView
```

The state persists during the current shell session.

Default:

```text
InlineView
```

Configuration may change the initial view.

Use terminal capabilities instead of hardcoding an F2 escape sequence whenever possible:

```zsh
$terminfo[kf2]
```

If `terminfo[kf2]` is unavailable:

- do not crash,
- emit a diagnostic in `zpredict doctor`,
- allow a custom key sequence.

---

# 8. ListView Navigation

While ListView is active:

### Down Arrow

Select next prediction.

At the last item, wrap to the first item.

### Up Arrow

Select previous prediction.

At the first item, wrap to the last item.

### Escape

Close the current prediction display and return to normal editing.

It must not delete `BUFFER`.

### Right Arrow

If:

- cursor is at end of `BUFFER`,
- ListView has a selected suggestion,

accept the selected suggestion into `BUFFER`.

Do not execute it.

### Enter

Enter must preserve normal shell safety.

Default behavior:

- Enter executes the **actual editable `BUFFER`**.
- Merely highlighting an item in ListView must not cause that command to execute.

Do not create an accidental-execution path.

---

# 9. Prediction Source — MVP

The first provider is Zsh history.

Input:

```text
BUFFER
```

Output:

top matching historical commands.

For `0.1.0`, matching should prioritize **prefix matches** to remain predictable and PSReadLine-like.

Example history:

```text
git status
git add .
git commit -m "fix"
git status --short
git stash
docker compose up
```

Input:

```text
git st
```

Candidates:

```text
git status
git status --short
git stash
```

A command that only contains `git st` in the middle should not outrank prefix matches.

---

# 10. History Parsing

Support normal Zsh history and extended history.

Typical simple entry:

```text
git status
```

Typical `EXTENDED_HISTORY` entry:

```text
: 1786201000:3;git status
```

The history parser must return the actual command:

```text
git status
```

and must not render timestamp metadata as part of the prediction.

Multiline shell commands should not crash parsing.

For MVP, handling multiline history perfectly is less important than handling normal single-line commands correctly.

---

# 11. Candidate Deduplication

Do not show identical commands repeatedly.

History:

```text
git status
git add .
git status
git status
git log
```

ListView should show one:

```text
git status
```

Frequency may affect ranking.

---

# 12. Ranking

Ranking must be deterministic.

Suggested initial score:

```text
score =
    match_quality
  + recency_score
  + frequency_score
```

Priority:

1. exact full-buffer match extension,
2. case-sensitive prefix,
3. case-insensitive prefix,
4. optional fuzzy matching later.

A simple implementation is preferred over fake intelligence.

### Suggested ranking strategy

For each unique command:

```text
prefix_score:
    case-sensitive prefix     = 10000
    case-insensitive prefix   = 8000
    otherwise                 = reject in MVP

recency_score:
    newer occurrence => larger score

frequency_score:
    repeated command => modest bonus
```

Do not let frequency overwhelm match quality.

Example:

Typing:

```text
git sta
```

should rank:

```text
git status
```

above an extremely frequent unrelated command.

---

# 13. Minimum Input

Default:

```text
ZPREDICT_MIN_CHARS=2
```

Do not fill the terminal with predictions when `BUFFER` is empty.

Configurable.

Whitespace-only input should produce no suggestions.

---

# 14. History Limit

Default:

```text
ZPREDICT_HISTORY_LIMIT=10000
```

Do not scan an unbounded 100,000+ entry history file synchronously on every keystroke.

Preferred strategy:

1. use in-memory Zsh history when possible,
2. cache parsed candidate data,
3. invalidate/update cache after accepted commands,
4. avoid reparsing the complete history file on every redraw.

If the simple implementation cannot meet latency targets, optimize the history index before adding features.

---

# 15. ZLE Architecture

Use native Zsh Line Editor functionality.

Relevant APIs include:

- `BUFFER`
- `LBUFFER`
- `RBUFFER`
- `CURSOR`
- `POSTDISPLAY`
- `PREDISPLAY`
- `region_highlight`
- `zle -R`
- custom widgets via `zle -N`
- `add-zle-hook-widget`
- `zle-line-pre-redraw`
- `zle-line-init`
- `zle-line-finish`

Reference:

https://zsh.sourceforge.io/Doc/Release/Zsh-Line-Editor.html

Do not implement terminal interaction using repeated `printf` calls that corrupt ZLE's redraw state.

---

# 16. Rendering Strategy

## InlineView

Preferred approach:

- keep editable command solely in `BUFFER`,
- calculate suggestion suffix,
- render suffix through `POSTDISPLAY`,
- use dim styling for the suggestion,
- call `zle -R` only when necessary.

Pseudo-logic:

```text
on line-pre-redraw:
    query = BUFFER

    if mode != inline:
        return

    prediction = get_best_prediction(query)

    if prediction begins with query:
        suffix = prediction[len(query):]
        POSTDISPLAY = styled(suffix)
    else:
        POSTDISPLAY = ""
```

Do not mutate `BUFFER` merely to display ghost text.

---

## ListView

Prototype using multiline `POSTDISPLAY`.

Conceptually:

```text
POSTDISPLAY =
    "\n" +
    render(candidate_1) +
    "\n" +
    render(candidate_2) +
    ...
```

If multiline `POSTDISPLAY` proves unreliable for selection/highlighting across supported terminals, evaluate `zle -M` or a ZLE-native menu approach.

Do not switch implementation strategies without first documenting the concrete rendering bug.

The chosen implementation must survive:

- terminal resize,
- long commands,
- wrapped prompt lines,
- Powerlevel10k,
- command editing,
- Ctrl+C,
- Escape,
- clearing the line.

---

# 17. Hooks

Use `add-zle-hook-widget` where possible so ZPredict can coexist with other plugins.

Recommended hooks:

```text
line-init
line-pre-redraw
line-finish
```

Responsibilities:

### line-init

- initialize current prediction state,
- clear stale selection,
- set initial configured view.

### line-pre-redraw

- detect `BUFFER` changes,
- update candidates,
- update ghost text/ListView,
- avoid recomputation if query has not changed.

### line-finish

- clear `POSTDISPLAY`,
- clear selected candidate,
- clean transient state.

---

# 18. Widget Wrapping

Do not permanently destroy existing bindings.

For keys such as Right Arrow, Up, and Down:

1. preserve the user's existing widget,
2. register a wrapper,
3. call the original behavior when ZPredict does not need the key.

Conceptual Right Arrow wrapper:

```text
if cursor_at_end && active_prediction:
    accept_prediction
else:
    call_original_right_arrow_widget
```

This is critical for compatibility.

---

# 19. Internal State

Use a clearly namespaced state.

Example:

```text
_ZPREDICT_VIEW
_ZPREDICT_QUERY
_ZPREDICT_CANDIDATES
_ZPREDICT_SELECTED
_ZPREDICT_CURRENT_PREDICTION
_ZPREDICT_LAST_HISTORY_ID
```

Do not pollute the global namespace with generic names such as:

```text
mode
results
query
selected
```

All functions should be namespaced:

```text
_zpredict_update
_zpredict_history_candidates
_zpredict_rank
_zpredict_render_inline
_zpredict_render_list
_zpredict_accept
_zpredict_next
_zpredict_previous
```

Public widgets:

```text
zpredict-toggle-view
zpredict-accept-suggestion
zpredict-accept-next-word
zpredict-next-suggestion
zpredict-previous-suggestion
```

---

# 20. Configuration

Use environment/global Zsh variables for `0.1.0`.

Defaults:

```zsh
: ${ZPREDICT_VIEW:=inline}
: ${ZPREDICT_MAX_RESULTS:=7}
: ${ZPREDICT_MIN_CHARS:=2}
: ${ZPREDICT_HISTORY_LIMIT:=10000}
: ${ZPREDICT_MATCH_MODE:=prefix}
: ${ZPREDICT_CASE_SENSITIVE:=false}
: ${ZPREDICT_SHOW_SOURCE:=true}
: ${ZPREDICT_BIND_F2:=true}
: ${ZPREDICT_RIGHT_ARROW_ACCEPT:=true}
: ${ZPREDICT_WRAP_SELECTION:=true}
```

Allow users to define them before sourcing the plugin.

Example:

```zsh
ZPREDICT_VIEW=list
ZPREDICT_MAX_RESULTS=5
source /path/to/zpredict.plugin.zsh
```

Later versions may expose `zstyle`, but do not make configuration unnecessarily complicated in MVP.

---

# 21. Colors

Reasonable defaults:

- inline prediction: faint/dim gray,
- unselected ListView command: terminal default,
- source label: dim,
- selected marker: bold,
- selected command: bold or standout.

Respect:

```text
NO_COLOR
```

If `NO_COLOR` is set, render without color escape sequences.

Do not assume a specific terminal color theme.

---

# 22. Terminal Width

Use:

```text
COLUMNS
```

to fit ListView.

A result line should approximately reserve:

```text
2 chars marker
1 separator
command width
2 separator
source width
```

If space is insufficient:

1. preserve the beginning of the command,
2. truncate with an ellipsis if Unicode is enabled,
3. hide the source label before making the command unreadable.

Do not dump raw strings beyond terminal width.

---

# 23. Compatibility Requirements

## Powerlevel10k

Must work without modifying:

```text
PROMPT
RPROMPT
POWERLEVEL9K_*
~/.p10k.zsh
```

ZPredict is a line-editor plugin, not a prompt plugin.

---

## Oh My Zsh

Must work when loaded after:

```zsh
source $ZSH/oh-my-zsh.sh
```

Recommended user configuration:

```zsh
source $ZSH/oh-my-zsh.sh
source "$(brew --prefix)/share/zpredict/zpredict.plugin.zsh"
```

The plugin must also work without Oh My Zsh.

---

## zsh-syntax-highlighting

Must coexist.

Do not wipe the entire:

```text
region_highlight
```

array.

If ZPredict adds highlighting, append its own regions and avoid deleting regions belonging to other plugins.

---

## zsh-autosuggestions

This overlaps directly with InlineView.

Do not try to render two ghost suggestions simultaneously.

`zpredict doctor` must detect likely loading of `zsh-autosuggestions` and report:

```text
WARN: zsh-autosuggestions appears to be loaded.
      It overlaps with ZPredict InlineView.
      Disable zsh-autosuggestions for the closest PSReadLine experience.
```

Do not automatically edit the user's plugin list.

---

## Atuin

Atuin should remain usable.

ZPredict should **not bind Ctrl+R by default**.

That lets the user retain:

```text
Ctrl+R -> Atuin history browser
F2     -> ZPredict Inline/List toggle
```

This is desirable.

---

## fzf / zoxide

No special behavior required.

Do not override their bindings unnecessarily.

---

# 24. Provider Architecture

Although `0.1.0` only requires History, design a small provider API so future predictor sources can be added.

Concept:

```zsh
zpredict-register-provider "History" _zpredict_provider_history 100
zpredict-register-provider "Completion" _zpredict_provider_completion 50
```

Provider receives the current command buffer and returns candidates.

A candidate conceptually contains:

```text
text
source
score
optional_description
```

Do not implement Completion or AI providers in `0.1.0`.

Only build the registration mechanism if it does not delay the MVP.

---

# 25. Candidate Data Model

Because Zsh does not have structs, choose one safe representation.

Preferred:

- parallel arrays, or
- associative array indexed by generated candidate ID.

Avoid parsing candidate fields using delimiters that commonly occur in shell commands.

Commands can contain:

```text
tabs
pipes
semicolons
quotes
colons
Unicode
```

Do not naïvely serialize internal candidate data as:

```text
command|source|score
```

unless escaping is implemented correctly.

---

# 26. CLI

Homebrew installation should expose:

```bash
zpredict
```

Minimum commands:

```bash
zpredict version
zpredict doctor
zpredict help
```

Optional:

```bash
zpredict benchmark
```

---

# 27. `zpredict doctor`

This command is important.

Example:

```text
$ zpredict doctor

ZPredict Doctor

[OK] zsh: 5.9
[OK] terminal: xterm-256color
[OK] F2 key capability detected
[OK] Powerlevel10k detected; compatible
[OK] zsh-syntax-highlighting detected
[OK] Atuin detected; Ctrl+R left untouched
[WARN] zsh-autosuggestions detected
       Disable it to avoid duplicate inline suggestions.
[OK] plugin path is readable

Overall: usable with 1 recommendation
```

Doctor checks:

- Zsh version,
- running shell,
- terminal type,
- `terminfo[kf2]`,
- plugin installation,
- likely Oh My Zsh presence,
- Powerlevel10k presence,
- zsh-autosuggestions,
- zsh-syntax-highlighting,
- Atuin,
- whether ZPredict appears sourced,
- required ZLE module availability.

Doctor must not modify configuration.

---

# 28. File Layout

Use:

```text
zpredict/
├── README.md
├── LICENSE
├── CHANGELOG.md
├── zpredict.plugin.zsh
├── bin/
│   └── zpredict
├── lib/
│   ├── config.zsh
│   ├── state.zsh
│   ├── history.zsh
│   ├── ranking.zsh
│   ├── render.zsh
│   ├── widgets.zsh
│   ├── hooks.zsh
│   └── compat.zsh
├── tests/
│   ├── run.zsh
│   ├── test_history.zsh
│   ├── test_ranking.zsh
│   ├── test_config.zsh
│   └── fixtures/
│       └── history.txt
├── packaging/
│   └── homebrew/
│       └── zpredict.rb
└── .github/
    └── workflows/
        └── test.yml
```

Do not put the entire implementation into one 2,000-line `.zsh` file.

`zpredict.plugin.zsh` should primarily bootstrap `lib/*`.

---

# 29. Installation Without Homebrew

Document:

```bash
git clone https://github.com/<OWNER>/zpredict.git ~/.zpredict
```

Then:

```zsh
source ~/.zpredict/zpredict.plugin.zsh
```

Restart:

```bash
exec zsh
```

---

# 30. Homebrew Packaging

Initial release should support a custom Homebrew tap.

Expected user experience:

```bash
brew install <OWNER>/tap/zpredict
```

or:

```bash
brew tap <OWNER>/tap
brew install zpredict
```

Homebrew tap repository naming convention:

```text
homebrew-tap
```

Example repository:

```text
<OWNER>/homebrew-tap
```

Formula:

```text
Formula/zpredict.rb
```

Reference:

https://docs.brew.sh/How-to-Create-and-Maintain-a-Tap

---

# 31. Homebrew Formula Requirements

The formula should:

- download a tagged release tarball,
- verify SHA-256,
- install `zpredict.plugin.zsh`,
- install `lib/*`,
- install `bin/zpredict`,
- expose a stable share path,
- print shell integration instructions.

Desired installation path concept:

```text
$(brew --prefix)/share/zpredict/zpredict.plugin.zsh
```

User setup:

```zsh
source "$(brew --prefix)/share/zpredict/zpredict.plugin.zsh"
```

Do not make the formula directly edit `.zshrc`.

---

# 32. Versioning

Use Semantic Versioning.

Start:

```text
0.1.0
```

CLI:

```bash
zpredict version
```

Output:

```text
zpredict 0.1.0
```

Tag releases:

```text
v0.1.0
```

---

# 33. Tests

At minimum, automated tests must cover pure logic.

## History parser

Test:

- normal Zsh history,
- `EXTENDED_HISTORY`,
- duplicates,
- blank lines,
- Unicode,
- commands containing semicolons,
- commands containing quotes.

---

## Ranking

Given fixed history and input, ranking must be deterministic.

Example:

History:

```text
git status
git stash
git status --short
git add .
git status
```

Input:

```text
git sta
```

Expected first candidate:

```text
git status
```

---

## Minimum characters

Input shorter than configured minimum:

```text
g
```

with:

```text
ZPREDICT_MIN_CHARS=2
```

must return zero candidates.

---

## Deduplication

Repeated commands appear once.

---

## Config

User values defined before sourcing must not be overwritten.

---

# 34. Syntax Validation

Every CI run must execute:

```bash
zsh -n zpredict.plugin.zsh
```

and syntax-check all Zsh source files.

Do not rely on Bash-specific syntax.

The code is Zsh.

---

# 35. CI

GitHub Actions should test at least:

- `ubuntu-latest`
- `macos-latest`

Steps:

1. install/use Zsh,
2. syntax validation,
3. run logic tests,
4. invoke `zpredict help`,
5. invoke `zpredict version`,
6. invoke non-destructive portions of `zpredict doctor`.

Do not require the developer's personal dotfiles in CI.

---

# 36. Interactive Testing

ZLE behavior needs manual or pseudo-terminal testing.

Manual acceptance suite:

### A. Inline prediction

1. Run `git status` once.
2. Start a new line.
3. Type `git st`.
4. `atus` appears dimly.
5. Press Right Arrow.
6. Buffer becomes `git status`.
7. Nothing executes until Enter.

### B. F2 toggle

1. Type `git`.
2. Inline suggestion appears.
3. Press F2.
4. ListView appears.
5. Press F2.
6. ListView disappears and InlineView returns.

### C. Navigation

1. Enter ListView.
2. Down changes selection.
3. Up changes selection.
4. Selection wraps if configured.

### D. Safe Enter

1. Highlight a suggestion.
2. Ensure Enter does not unexpectedly execute a command different from visible `BUFFER`.

### E. Edit after acceptance

1. Accept a prediction.
2. Edit the command.
3. Shell editing remains normal.

### F. Cursor movement

1. Move cursor into the middle of the command.
2. Right Arrow behaves as normal cursor movement.
3. It must not unexpectedly accept a prediction.

### G. Ctrl+C

1. Display predictions.
2. Press Ctrl+C.
3. Prediction UI clears.
4. Next prompt renders correctly.

### H. Resize

1. Open ListView.
2. Resize terminal.
3. UI remains usable.

### I. Powerlevel10k

Prompt remains visually intact before and after predictions.

### J. Atuin

Ctrl+R still opens Atuin if the user configured Atuin.

---

# 37. Performance Test

Create:

```bash
zpredict benchmark
```

if practical.

Generate or load:

```text
10,000 history entries
```

Measure prediction retrieval for common prefix queries.

Report approximately:

```text
history entries: 10000
queries: 100
median: 8.2 ms
p95: 18.4 ms
max: 26.7 ms
```

Do not manipulate benchmark results.

If p95 exceeds approximately `50 ms`, optimize before release.

---

# 38. Startup Performance

Measure:

```bash
time zsh -i -c exit
```

with and without plugin.

The plugin should not introduce a visibly annoying delay.

Do not eagerly parse enormous history files during shell startup.

Prefer lazy initialization on first prediction request.

---

# 39. Cache Strategy

For MVP:

- lazily load history,
- maintain a recent-history cache,
- update cache after commands are added,
- recompute candidates only when `BUFFER` changes.

Keep:

```text
last_query
last_results
```

If the current query extends the last query:

```text
git
git s
git st
```

it is acceptable to filter the previous candidate set instead of rescanning all history.

This optimization is recommended but not required if benchmarks already pass.

---

# 40. Security

History contains sensitive information.

Therefore:

- do not log commands by default,
- do not print history in debug logs unless explicitly requested,
- do not transmit history,
- do not create world-readable caches,
- respect normal user file permissions.

If persistent cache is later introduced, use:

```text
0600
```

for sensitive files where applicable.

---

# 41. Debug Mode

Optional config:

```zsh
ZPREDICT_DEBUG=false
```

If enabled, debug output should go to a designated log file, not directly into the active ZLE display.

Never spam the terminal while the user types.

---

# 42. Error Handling

The plugin must fail gracefully.

If prediction logic errors:

- shell remains usable,
- ZLE remains usable,
- prompt renders normally,
- plugin can disable itself for the current line if necessary.

A command predictor must never make the shell unusable.

---

# 43. README Structure

README must contain:

1. one-sentence description,
2. screenshot/GIF placeholder,
3. feature list,
4. installation,
5. `.zshrc` setup,
6. keybindings,
7. configuration,
8. compatibility,
9. Atuin coexistence,
10. disabling `zsh-autosuggestions`,
11. troubleshooting,
12. `zpredict doctor`,
13. uninstall,
14. development,
15. license.

---

# 44. README Opening Copy

Use approximately:

```markdown
# ZPredict

PSReadLine-style Predictive IntelliSense for Zsh.

ZPredict brings live command predictions, an inline ghost-text view,
a navigable prediction ListView, and F2 view switching to Zsh — without
replacing your prompt or shell history tools.
```

---

# 45. Keybinding Documentation

Document the defaults clearly:

| Key | InlineView | ListView |
|---|---|---|
| `F2` | Switch to ListView | Switch to InlineView |
| `Right Arrow` | Accept suggestion when cursor is at end | Accept selected suggestion when cursor is at end |
| `Up` | Preserve normal behavior | Previous suggestion |
| `Down` | Preserve normal behavior | Next suggestion |
| `Esc` | Clear prediction | Exit prediction list |
| `Enter` | Normal Zsh behavior | Normal/safe Zsh behavior |

If terminal-specific function-key behavior differs, `zpredict doctor` must explain it.

---

# 46. Suggested Public Commands

```text
zpredict help
zpredict version
zpredict doctor
zpredict benchmark
```

Do not create dozens of subcommands for `0.1.0`.

---

# 47. Suggested Development Milestones

## Milestone 1 — Skeleton

Deliver:

- repository structure,
- plugin bootstrap,
- config loader,
- CLI,
- tests harness,
- CI.

Acceptance:

```bash
zsh -n zpredict.plugin.zsh
zpredict version
zpredict doctor
```

work.

---

## Milestone 2 — History Engine

Deliver:

- history parser,
- prefix matching,
- deduplication,
- ranking,
- unit tests.

No interactive UI yet.

Acceptance:

Given fixtures, candidate order exactly matches tests.

---

## Milestone 3 — InlineView

Deliver:

- ZLE hooks,
- live prediction,
- ghost suffix,
- Right Arrow acceptance,
- cursor safety.

Acceptance:

Inline manual tests A, E, F, G pass.

---

## Milestone 4 — ListView

Deliver:

- multiline candidate rendering,
- selection state,
- Up/Down,
- selected-item acceptance,
- width truncation.

Acceptance:

manual tests C, D, H pass.

---

## Milestone 5 — F2 Parity

Deliver:

- reliable F2 binding through terminfo,
- Inline/List state switch,
- doctor diagnostics.

Acceptance:

manual test B passes in:

- macOS Terminal,
- iTerm2 if available,
- VS Code integrated terminal if available.

---

## Milestone 6 — Compatibility

Test:

- plain `zsh -f`,
- Oh My Zsh,
- Powerlevel10k,
- zsh-syntax-highlighting,
- Atuin.

Add warnings for zsh-autosuggestions.

Acceptance:

no prompt corruption or broken default navigation.

---

## Milestone 7 — Homebrew

Deliver:

- tagged `v0.1.0`,
- release tarball,
- formula,
- tap instructions,
- SHA-256,
- install test.

Acceptance:

A clean machine can run:

```bash
brew install <OWNER>/tap/zpredict
```

and source the plugin.

---

# 48. DO NOT Scope-Creep Before 0.1.0

Do not implement these until core parity is stable:

- AI suggestions,
- OpenAI integration,
- local LLM integration,
- command explanations,
- natural language command generation,
- shell-completion provider,
- Git-aware ranking,
- directory-aware ranking,
- remote history,
- cloud accounts,
- sync,
- GUI preferences,
- TUI settings manager,
- Fish/Bash support.

These can be future issues.

---

# 49. Future Roadmap

After `0.1.x` is stable:

## 0.2

- provider API,
- Zsh completion provider,
- `AcceptNextSuggestionWord`,
- more configurable ListView,
- plugin source labels.

## 0.3

- optional directory-aware ranking,
- optional Git-repository-aware ranking,
- optional Atuin history provider,
- better multiline handling.

## 0.4

- Bash investigation,
- Fish investigation,
- plugin SDK documentation.

## 1.0

Only after:

- stable ZLE rendering,
- strong compatibility,
- tested Homebrew distribution,
- no common prompt corruption,
- acceptable performance.

---

# 50. Optional Atuin Provider — Future Only

Atuin is already useful as a history database/search tool.

Later, an optional provider could run against Atuin for richer history metadata.

It must be:

- optional,
- disabled unless Atuin exists,
- asynchronous or cached enough to avoid typing lag.

Do not make Atuin a required dependency.

Ctrl+R should remain available for Atuin's normal interactive search.

---

# 51. Optional Completion Provider — Future Only

PSReadLine can combine History with plugin predictors.

A future ZPredict provider can expose Zsh completion candidates as predictions.

ListView could then look like:

```text
> git status                         History
  git stash                          History

  git switch main                    Completion
  git switch develop                 Completion
```

Provider grouping is desirable later.

Do not implement this in the initial MVP unless every MVP acceptance test already passes.

---

# 52. Compatibility With zsh-autocomplete

`zsh-autocomplete` is a useful implementation reference because it demonstrates real-time type-ahead lists using Zsh's completion system.

Reference:

https://github.com/marlonrichert/zsh-autocomplete

However:

- ZPredict must not simply become a config preset for it,
- do not require it,
- do not copy large code sections without respecting its license and attribution,
- focus ZPredict on PSReadLine-style predictive UX.

If the user already has `zsh-autocomplete`, `zpredict doctor` may warn about potentially overlapping live completion UI.

---

# 53. Compatibility With zsh-autosuggestions

ZPredict InlineView intentionally overlaps with zsh-autosuggestions.

For the intended experience, recommend removing:

```text
zsh-autosuggestions
```

from the Oh My Zsh plugin list.

Do not remove it automatically.

---

# 54. Developer Safety Rules

The coding agent must follow these rules while developing:

1. Do not overwrite the developer's real `~/.zshrc`.
2. Do not overwrite `~/.p10k.zsh`.
3. Do not remove Oh My Zsh plugins.
4. Do not uninstall Atuin.
5. Do not alter shell history.
6. Use temporary isolated Zsh configuration for tests.
7. Before any test requiring the developer's shell config, print the exact command and reason.
8. Do not execute arbitrary commands from history.
9. Predictions are strings; never `eval` a prediction during ranking/rendering.
10. Never execute candidate text as code.

This is non-negotiable.

---

# 55. Test Isolation

Use a temporary directory:

```text
tests/tmp-home/
```

or system temp path.

Run isolated tests conceptually with:

```bash
HOME=/tmp/zpredict-test-home zsh -f
```

Create fixture history instead of using the developer's personal command history for automated tests.

---

# 56. Coding Style

- Zsh-native code.
- Quote expansions unless intentional splitting is required.
- Avoid `eval`.
- Avoid external processes inside per-keystroke hot paths.
- Avoid `sed`, `awk`, `grep`, `python`, `ruby`, etc. in the prediction hot path.
- Prefer Zsh builtins and parameter expansion.
- Keep rendering separate from history/ranking logic.
- Functions should be small and testable.
- Add comments for ZLE-specific behavior.
- Do not comment obvious syntax.

---

# 57. Hot Path Rule

The following path runs while the user types:

```text
key press
  -> line-pre-redraw
  -> candidate lookup
  -> ranking
  -> rendering
```

This hot path must avoid:

```text
network
git subprocess
brew subprocess
atuin subprocess
fzf subprocess
python
node
ruby
disk-wide scans
```

A subprocess per keypress is unacceptable.

---

# 58. Definition of Done for 0.1.0

The release is done only when all are true:

- [ ] Typing produces history predictions automatically.
- [ ] InlineView renders only the prediction suffix.
- [ ] Ghost text is not inserted into `BUFFER`.
- [ ] Right Arrow accepts a suggestion at end-of-line.
- [ ] Right Arrow still moves normally when appropriate.
- [ ] F2 switches InlineView -> ListView.
- [ ] F2 switches ListView -> InlineView.
- [ ] ListView displays multiple suggestions.
- [ ] Up/Down navigates ListView.
- [ ] A highlighted prediction is never auto-executed.
- [ ] Duplicate history items are removed.
- [ ] Ranking is deterministic.
- [ ] Empty/short buffers do not spam suggestions.
- [ ] Powerlevel10k remains intact.
- [ ] Oh My Zsh remains intact.
- [ ] zsh-syntax-highlighting remains intact.
- [ ] Atuin Ctrl+R can remain intact.
- [ ] zsh-autosuggestions conflict is diagnosed.
- [ ] Ctrl+C leaves a clean prompt.
- [ ] Terminal resize does not permanently corrupt display.
- [ ] No per-keystroke network calls.
- [ ] Performance p95 is acceptable.
- [ ] `zpredict doctor` works.
- [ ] `zpredict version` works.
- [ ] Tests pass on macOS and Linux.
- [ ] README documents install/config/uninstall.
- [ ] Homebrew formula installs a tagged release.
- [ ] No user dotfiles are modified automatically.

---

# 59. Expected End-User Experience

After installation:

```zsh
source "$(brew --prefix)/share/zpredict/zpredict.plugin.zsh"
```

User opens a new shell.

They type:

```text
❯ ssh ser
```

ZPredict shows:

```text
❯ ssh ser[ver.example.com]
```

as dim ghost text.

Right Arrow:

```text
❯ ssh server.example.com
```

F2:

```text
❯ ssh

  > ssh server.example.com                 History
    ssh dev@192.168.1.20                   History
    ssh production                         History
    ssh-add ~/.ssh/id_ed25519              History
```

Down selects another prediction.

Right Arrow accepts it into the command buffer.

Nothing runs until the user presses Enter.

Ctrl+R can still open Atuin.

Powerlevel10k still controls the prompt.

That is the product.

---

# 60. Agent Execution Instructions

Proceed in milestone order.

Do not start Homebrew packaging before the core ZLE experience works.

For every milestone:

1. implement only that milestone,
2. add/update tests,
3. run syntax checks,
4. run relevant tests,
5. record known limitations,
6. commit with a clear message.

Suggested commits:

```text
chore: initialize zpredict project
feat: add zsh history parser and ranking
feat: add inline prediction rendering
feat: add prediction acceptance widgets
feat: add list view rendering and navigation
feat: add F2 prediction view switching
feat: add compatibility diagnostics
test: add zle and history regression coverage
docs: add installation and configuration guide
build: add homebrew formula
release: prepare v0.1.0
```

If an implementation detail is uncertain, prefer a small working prototype and benchmark it.

Do not solve uncertainty by adding dependencies.

---

# 61. First Task for the Coding Agent

Start with **Milestone 1 and Milestone 2 only**.

The first deliverable must:

1. create the repository structure,
2. create `zpredict.plugin.zsh`,
3. create the CLI,
4. implement config defaults,
5. implement history parsing,
6. implement deduplication,
7. implement deterministic prefix ranking,
8. add fixture-based tests,
9. add GitHub Actions,
10. leave interactive ZLE rendering for the next milestone.

Before moving to InlineView, prove the history engine can produce:

```text
query: git sta

1. git status
2. git status --short
3. git stash
```

from a deterministic fixture.

Only then proceed to ZLE rendering.

---

# 62. Technical References

## PSReadLine Predictive IntelliSense

https://learn.microsoft.com/powershell/scripting/learn/shell/using-predictors

## PSReadLine prediction functions

https://learn.microsoft.com/powershell/module/psreadline/about/about_psreadline_functions

## Zsh Line Editor

https://zsh.sourceforge.io/Doc/Release/Zsh-Line-Editor.html

## Zsh completion/ZLE widgets

https://zsh.sourceforge.io/Doc/Release/Completion-Widgets.html

## Zsh hook helpers

https://zsh.sourceforge.io/Doc/Release/User-Contributions.html

## zsh-autocomplete reference implementation

https://github.com/marlonrichert/zsh-autocomplete

## Homebrew taps

https://docs.brew.sh/How-to-Create-and-Maintain-a-Tap

---

# 63. Final Product Statement

**ZPredict is not a history search tool.**

It is a live, predictive command-line editing layer for Zsh inspired by PSReadLine Predictive IntelliSense.

The success criterion is simple:

> A PowerShell user should move to Zsh, type a few characters, press F2, and immediately feel at home.
