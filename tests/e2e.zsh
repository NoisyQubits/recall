#!/usr/bin/env zsh
# End-to-end tests: a real interactive zsh in a real terminal emulator (tmux).
#
#   zsh tests/e2e.zsh              run everything
#   zsh tests/e2e.zsh escape vi    run the scenarios whose names contain a word
#
# RECALL_TEST_ZSH selects the zsh to test, RECALL_TEST_JOBS how many scenarios
# run at once. Every scenario has its own tmux server, home directory and
# history file; nothing of the user's is read or written.

emulate zsh
setopt extended_glob typeset_silent
root=${0:A:h:h}
zsh_bin=${RECALL_TEST_ZSH:-$(command -v zsh)}

if ! command -v tmux >/dev/null; then
  print 'SKIP: tmux is not installed'
  [[ -n ${CI-} ]] && exit 1
  exit 0
fi

# Not every system has the same UTF-8 locale installed.
utf8=${${(M)${(f)"$(locale -a 2>/dev/null)"}:#(en_US|C).(UTF-8|utf8)}[1]:-en_US.UTF-8}
export LC_ALL=$utf8

# --- Harness -----------------------------------------------------------------

function tm() { tmux -L "$socket" -f /dev/null "$@" }

# start [zshrc line]...   Uses: hist (array), cols, rows, term, before (array)
function start() {
  print -rl -- "${hist[@]}" > $home/.zsh_history
  # Ubuntu runs compinit for every shell, and that can stop to ask a question.
  print -r -- 'skip_global_compinit=1' > $home/.zshenv
  {
    print -rl -- "PROMPT='%% '" 'unsetopt PROMPT_SP' 'KEYTIMEOUT=10' \
      "HISTFILE=$home/.zsh_history HISTSIZE=1000 SAVEHIST=1000" "${before[@]}"
    print -r -- "source ${(q)root}/recall.plugin.zsh"
    print -rl -- "$@"
  } > $home/.zshrc
  open_shell main
}

function open_shell() {
  local -a cmd=( env -i HOME=$home ZDOTDIR=$home TERM=${term:-screen-256color}
    PATH=$PATH LANG=${lang:-$utf8} "${environment[@]}" "$zsh_bin" -i )
  pane=$1
  tm new-session -d -s $1 -x ${cols:-70} -y ${rows:-16} "${(j: :)${(@q)cmd}}"
  see '%'
}

function type() { tm send-keys -t $pane -l -- "$1" 2>/dev/null }
function key() { tm send-keys -t $pane "$@" 2>/dev/null }
function capture() {
  screen=$(tm capture-pane -p "$@" -t $pane 2>/dev/null) || screen='(the shell exited)'
}

function fail() {
  capture
  print -r -- "  FAIL [$scenario] $1"
  print -r -- "${${(F)${(@f)screen}}//(#s)/    | }" | sed 's/^/    | /;s/^    |     | /    | /'
  failed=1
  return 1
}

# Poll until the screen contains / no longer contains some text.
function see() {
  repeat 100; do capture; [[ $screen == *"$1"* ]] && return 0; sleep 0.05; done
  fail "expected to see: ${(q+)1}"
}
function gone() {
  repeat 100; do capture; [[ $screen != *"$1"* ]] && return 0; sleep 0.05; done
  fail "expected not to see: ${(q+)1}"
}
# Wait for the screen to stop changing, then compare.
function settle() {
  local previous=$'\0'
  local -i same=0
  repeat 100; do
    capture
    if [[ $screen == "$previous" ]]; then (( ++same >= 4 )) && return 0; else same=0; fi
    previous=$screen
    sleep 0.05
  done
}
function never() { settle; [[ $screen != *"$1"* ]] || fail "unexpected: ${(q+)1}" }
# The screen, without trailing blanks, is exactly these lines.
function screen_is() {
  local want=${(F)@} got
  repeat 60; do
    capture
    got=${(F)${(@)${(@f)screen}%%[[:space:]]#}}
    got=${got%%$'\n'##}
    [[ $got == "$want" ]] && return 0
    sleep 0.05
  done
  fail "expected the screen to be:"$'\n'"${(F)${(@)@/#/      }}"
}
# Run a command on a fresh prompt and wait for its output.
function ask() { key C-c; sleep 0.1; key C-u C-l; type "$1"; key Enter; see "$2" }

# --- Editing and running commands --------------------------------------------

function test_enter_runs_only_what_was_typed() {
  hist=( 'echo one DANGER' 'echo one DANGER' )
  start 'print READY'
  see READY; type 'echo one'; see 'DANGER'; key Enter
  screen_is READY '% echo one' one '%'
}

function test_down_selects_and_enter_runs_selection() {
  hist=( 'echo first' 'echo second' )
  start
  type 'echo'; see '  echo second'; key Down
  see '> echo second'; see '% echo second'
  key Down; see '% echo first'; key Enter
  screen_is '% echo first' first '%'
}

function test_selection_wraps_through_typed_text() {
  hist=( 'echo first' 'echo second' )
  start 'RECALL_SHOW_SOURCE=false'
  type 'ech'; see 'echo first'
  key Down; screen_is '% echo second' '> echo second' '  echo first'
  key Down; screen_is '% echo first' '  echo second' '> echo first'
  key Down; screen_is '% ech' '  echo second' '  echo first'
  key Down Up; type 'o'; screen_is '% echo' '  echo second' '  echo first'
}

function test_no_wrap_stops_at_the_last_row() {
  hist=( 'echo first' 'echo second' )
  before=( RECALL_WRAP_SELECTION=false )
  start; type 'echo'; see 'echo first'; key Down Down Down Down; see '> echo first'
}

# Reported by a user: these ran `claude -c` and `cd /folder/path1`.
function test_shorter_commands_can_be_run() {
  hist=( 'claude -c' 'claude -c' 'cd ~/folder/path1' 'cd ~/folder/path1' )
  start 'claude() { print "ran claude [$*]" }' 'mkdir -p ~/folder/path1'
  type 'claude'; see 'claude -c'; key Enter; see 'ran claude []'
  type 'cd ~/folder'; see 'folder/path1'; key Enter
  ask 'print at=${PWD##*/}' 'at=folder'
}

function test_up_with_typed_text_uses_history() {
  hist=( 'echo first' 'echo second' 'true last' )
  start; type 'echo'; see 'echo first'; key Up; screen_is '% true last'
  key Up; screen_is '% echo second'; key Up; screen_is '% echo first'
}

function test_double_escape_closes_the_list_before_anything_else() {
  hist=( 'echo first' )
  start 'add-sudo() { LBUFFER="sudo $LBUFFER" }; zle -N add-sudo' \
    "bindkey -M emacs '\\e\\e' add-sudo" 'KEYTIMEOUT=40'
  type 'echo'; see 'first'; key Escape Escape; gone 'first'; never 'sudo'
  sleep 0.5; key Escape Escape; see '% sudo echo'
}

function test_right_accepts_without_running() {
  hist=( 'echo first thing' )
  start
  type 'echo'; see 'first thing'; key Right
  screen_is '% echo first thing'
  type '!!'; key BSpace BSpace; type ' more'; key Enter
  screen_is '% echo first thing more' 'first thing more' '%'
}

function test_right_moves_cursor_inside_line() {
  hist=( 'echo first thing' )
  start
  type 'echo x'; key Left Left Left; key Right; type 'Z'
  see '% echoZ x'
}

function test_editing_after_selecting_starts_over() {
  hist=( 'git push' 'git push --force' 'git push --tags' 'git log' )
  start 'RECALL_SHOW_SOURCE=false' 'git() { print GIT "$@" }'
  type 'git'; see 'git log'; key Down Down Down Down; see '> git push'
  type ' --t'; screen_is '% git push --t' '  git push --tags'
}

function test_undo_restores_typed_text() {
  hist=( 'echo first' )
  start; type 'ech'; see 'echo first'; key Down; see '> echo first'
  key C-_; see '% ech'; see '  echo first'
}

function test_short_and_blank_input_shows_nothing() {
  hist=( 'echo first' )
  start; type 'e'; never 'first'; type 'c'; see 'echo first'
  key BSpace BSpace; type '    '; never 'first'
}

function test_no_match_draws_no_row() {
  hist=( 'echo first' )
  start; type 'echo'; see 'first'; type 'zz'; screen_is '% echozz'
}

function test_ctrl_c_string_trap_that_aborts() {
  hist=( 'echo first' )
  start "precmd() { trap 'print -n P10KLIKE; return 130' INT }"
  type 'echo'; see 'first'; key C-c; see P10KLIKE; gone 'first'
  type 'echo'; see 'first'; key C-c; gone 'first'
  ask 'trap' "return 130' INT"
}

function test_typeahead_is_not_lost() {
  hist=( 'echo first' 'echo second' )
  start 'sleep 0.5'
  type 'echo'; key Down Down Enter
  see $'% echo first\nfirst'
}

# --- Leaving the line --------------------------------------------------------

function test_ctrl_c_leaves_nothing_behind() {
  hist=( 'echo first' 'echo second' )
  start; type 'echo'; see 'first'; key C-c
  screen_is '% echo' '%'
  type 'print status=$?'; key Enter; see 'status=130'
}

function test_ctrl_g_leaves_nothing_behind() {
  hist=( 'echo first' 'echo second' )
  start; type 'echo'; see 'first'; key C-g; screen_is '% echo' '%'
}

function test_ctrl_c_user_function_trap_still_runs() {
  hist=( 'echo first' )
  start 'TRAPINT() { print -n USERTRAP; return 130 }'
  type 'echo'; see 'first'; key C-c; see USERTRAP; gone 'first'
  ask 'print "[${functions[TRAPINT]}]"' '[	print -n USERTRAP'
}

function test_ctrl_c_user_string_trap_is_kept() {
  hist=( 'echo first' )
  start "trap 'print -n STRINGTRAP' INT"
  type 'echo'; see 'first'; key C-c; see STRINGTRAP; gone 'first'
  ask 'trap' "trap -- 'print -n STRINGTRAP' INT"
}

function test_no_traps_while_commands_run() {
  start
  ask 'print "[${(k)functions[(I)TRAP*]}]"' $'\n[]'
  type 'sleep 20; print AFTER=$?'; key Enter; sleep 0.3; key C-c; never 'AFTER=0'
}

function test_escape_hides_for_this_line() {
  hist=( 'echo first' )
  start; type 'ech'; see 'first'; key Escape; gone 'first'
  type 'o'; never 'first'; see '% echo'; key Enter
  type 'ech'; see 'first'
}

function test_escape_keeps_the_view() {
  start; type 'echo'; key Escape; sleep 0.3; ask 'recall view' 'view: list'
}

# --- Vi mode -----------------------------------------------------------------

function test_vi_escape_enters_command_mode() {
  hist=( 'echo first' )
  start 'bindkey -v'
  type 'echo'; see 'first'; key Escape; gone 'first'; sleep 0.2
  type '0iX'; see '% Xecho'
}

function test_vi_suggestions_return_after_escape() {
  hist=( 'echo first' )
  start 'bindkey -v'
  type 'ech'; see 'first'; key Escape; gone 'first'; sleep 0.2
  type 'Ao'; see 'echo first'; key Down Enter; see $'\nfirst'
}

function test_vi_mode_enabled_later() {
  hist=( 'echo first' )
  start; type 'bindkey -v'; key Enter
  type 'echo'; see 'first'; key Escape; sleep 0.3; type '0iX'; see '% Xecho'
}

function test_vi_history_keys_in_command_mode() {
  hist=( 'echo first' 'echo second' )
  start 'bindkey -v'
  key Escape; sleep 0.2; key Up Up; screen_is '% echo first'
}

# --- History -----------------------------------------------------------------

function test_up_walks_history() {
  hist=( 'echo one' 'echo two' 'echo three' )
  start; key Up; see 'three'; key Up; see 'two'; key Up; screen_is '% echo one'
  key Down; screen_is '% echo two'; key C-p; screen_is '% echo one'
}

function test_up_walks_history_with_prefix_search() {
  hist=( 'true a' 'echo x' 'true b' 'echo y' )
  before=( RECALL_VIEW=inline 'autoload -Uz up-line-or-beginning-search'
    'zle -N up-line-or-beginning-search'
    "bindkey '^[[A' up-line-or-beginning-search"
    "bindkey '^[OA' up-line-or-beginning-search" )
  start; type 'true'; key Up; screen_is '% true b'; key Up; screen_is '% true a'
}

function test_ignored_space_commands_are_not_suggested() {
  hist=( ' echo filesecret' )
  start 'setopt HIST_IGNORE_SPACE'
  type ' echo sessionsecret'; key Enter; see $'\nsessionsecret'
  key C-l; type ' ech'; never 'secret'
  key C-u; type 'true'; key Enter C-l; type ' ech'; never 'secret'
}

function test_history_hook_rejections_are_forgotten() {
  start 'zshaddhistory() { [[ $1 != *hidden* ]] }'
  type 'echo hidden'; key Enter; type 'echo kept'; key Enter; see $'\nkept'
  key C-l; type 'ech'; see 'echo kept'; never 'hidden'
}

function test_new_commands_are_suggested_at_once() {
  hist=( 'echo old' 'echo old' )
  start; type 'echo brandnew'; key Enter; key C-l
  type 'ech'; see 'echo brandnew'; key Down; see '% echo '
}

function test_shared_history_between_shells() {
  before=( 'setopt SHARE_HISTORY' )
  start; open_shell other
  type 'echo from-other'; key Enter; see $'\nfrom-other'
  pane=main; key Enter; type 'ech'; see 'echo from-other'
}

function test_unicode_and_multiline_history() {
  start
  type "print -rs -- 'echo café 日本語'; print -rs -- \$'for x in 1; do\\n  echo loop-\$x\\ndone'; fc -W; exec \$0"
  key Enter; sleep 0.3; key C-l
  type 'echo'; see 'echo café 日本語'; never 'loop'; key C-u
  type 'for x'; see 'for x in 1; do ↵ echo loop-$x ↵ done'
  key Right; see $'done'; key Enter; see 'loop-1'
}

function test_history_file_is_never_modified() {
  hist=( 'echo one' ': 1700000000:0;echo two' )
  start 'SAVEHIST=0'
  local before_sum=$(cksum < $home/.zsh_history)
  type 'echo'; see 'two'; key Down Enter; see $'\n'; key C-c
  [[ $before_sum == "$(cksum < $home/.zsh_history)" ]] || fail 'history file changed'
}

function test_missing_history_file() {
  start 'rm -f $HISTFILE' 'HISTFILE='
  never 'zsh:'; type 'echo first'; key Enter C-l; type 'ech'; see 'echo first'
}

function test_reverse_search() {
  hist=( 'true zebra' 'echo first' )
  start; type 'echo'; see 'first'; key C-r; type 'zeb'
  see 'bck-i-search: zeb'; gone 'first'; key Enter; see '% true zebra'
}

# --- Places where suggestions do not belong ----------------------------------

function test_not_in_vared() {
  hist=( 'echo first' )
  start 'v=x'; type 'vared v; print got=$v'; key Enter; see $'\nx'
  key BSpace; type 'echo'; never 'first'; key Enter; see 'got=echo'
}

function test_not_on_continuation_lines() {
  hist=( 'echo first' )
  start; type 'for i in 1; do'; key Enter; see 'for>'
  type 'echo'; never 'first'
}

function test_dumb_terminal_stays_plain() {
  hist=( 'echo first' ); term=dumb
  start; type 'echo'; never 'first'; key Enter; ask 'print ok-$((1+1))' 'ok-2'
}

# --- Layout ------------------------------------------------------------------

function test_wide_characters_line_up() {
  hist=( 'echo 日本語日本語日本語日本語日本語日本語日本語' 'echo plain' ); cols=40
  start; type 'ech'
  screen_is '% ech' '  echo plain                    History' \
    '  echo 日本語日本語日本語日本…  History'
}

function test_narrow_terminal() {
  hist=( 'git status --short --branch' 'git stash list' ); cols=18
  start; type 'git'
  screen_is '% git' '  git stash list' '  git status --s…'
}

function test_short_terminal() {
  hist=( 'echo '{1..9} ); rows=6
  start; type 'echo'; screen_is '% echo' '  echo 9'"${(l:53:: :):-} History" \
    '  echo 8'"${(l:53:: :):-} History" '  echo 7'"${(l:53:: :):-} History"
  key Down Down Down Down Down; see '> echo 5'; see '% echo 5'
}

function test_resize_redraws() {
  hist=( 'git status --short --branch --porcelain' 'git stash list' ); cols=60
  start; type 'git'; see 'History'; tm resize-window -t $pane -x 40
  screen_is '% git' '  git stash list                History' '  git status --short --branch…  History'
  type ' st'; see '% git st'; ask 'print $COLUMNS' $'\n40'
}

function test_c_locale_uses_ascii() {
  hist=( 'git status --short --branch' ); cols=18 lang=C
  start; type 'git'; see 'git status -...'
}

function test_control_characters_are_harmless() {
  start; type "print -rs -- \$'echo \\e[31mred\\x07'"; key Enter C-l
  type 'echo'; see 'echo ^[[31mred^G'
}

# --- Views and styles --------------------------------------------------------

function test_inline_ghost_text_is_dimmed() {
  hist=( 'git status --short' ); before=( RECALL_VIEW=inline )
  start; type 'git'; see 'git status --short'
  capture -e; [[ $screen == *$'% git\e[38;5;244m status --short'* ]] || fail 'ghost text is not styled'
  key Right; settle; capture -e
  [[ $screen == *'% git status --short'* ]] || fail 'accepted text is still styled'
}

function test_explicit_faint_is_still_visible() {
  hist=( 'git status' ); before=( RECALL_VIEW=inline RECALL_INLINE_STYLE=faint )
  start; type 'git'; see 'git status'
  capture -e; [[ $screen == *$'git\e['* ]] || fail 'ghost text is not styled'
}

function test_no_color() {
  hist=( 'git status' ); environment=( NO_COLOR=1 )
  start; type 'git'; see 'git status'; key Down; see '> git status'
  capture -e; [[ $screen != *$'\e['[1-9]* ]] || fail 'colours used despite NO_COLOR'
}

function test_accept_next_word() {
  hist=( 'git status --short' ); before=( RECALL_VIEW=inline )
  start "bindkey '^F' recall-accept-next-word"
  type 'git'; see '--short'; key C-f C-f; type 'X'; see '% git status --shortX'
  key C-u; type 'git'; see 'status'; key C-f; type 'X'; see '% git statusX'
}

function test_toggle_keys() {
  hist=( 'git status' )
  start 'RECALL_SHOW_SOURCE=false'
  type 'git'; screen_is '% git' '  git status'
  key F2; screen_is '% git status'; key F2; screen_is '% git' '  git status'
  key C-x; sleep 0.2; screen_is '% git status'
}

function test_view_command_and_resourcing() {
  hist=( 'git status' )
  start; ask 'recall view inline' 'Recall view: inline'; ask 'recall view' 'view: inline'
  ask "RECALL_VIEW=list; source ${(q)root}/recall.plugin.zsh; recall view" 'view: list'
  type 'git'; see '  git status'; key Down Right; key C-u; type 'git'; see 'git status'
}

# --- Coexistence -------------------------------------------------------------

function test_tab_completion_replaces_the_list() {
  hist=( 'ls /alpha' )
  start 'autoload -Uz compinit; compinit -u -d ~/.zcd' "zstyle ':completion:*' menu select" \
    'mkdir -p ~/d/xa ~/d/yb; cd ~/d'
  type 'ls '; see '/alpha'; key Tab; see 'yb/'; gone '/alpha'
  key Tab Enter; settle; type 'Z'; see '% ls xa/Z'
}

function test_bindings_made_after_loading_are_used() {
  hist=( 'echo first' )
  start 'mine() { LBUFFER+=MINE }; zle -N mine' "bindkey '^[[A' mine; bindkey '^[OA' mine"
  key Up; see '% MINE'; key C-u; type 'echo'; see 'first'; key Up; see '% echoMINE'; gone 'first'
}

function test_macro_bindings_are_left_alone() {
  start "bindkey -s '^[[A' 'MACRO'; bindkey -s '^[OA' 'MACRO'"
  key Up; see '% MACRO'
}

function test_two_wrappers_do_not_loop() {
  hist=( 'echo first' )
  start 'zle -A recall-previous-suggestion saved-up' \
    'wrap() { zle saved-up }; zle -N wrap' "bindkey '^[[A' wrap; bindkey '^[OA' wrap"
  key Up; screen_is '% echo first'
}

function test_control_x_prefix_still_works() {
  start 'hit() { LBUFFER+=HIT }; zle -N hit' "bindkey '^X^E' hit"
  key C-x C-e; see '% HIT'
}

function test_replaced_hook_widgets_are_recovered() {
  hist=( 'echo first' )
  start 'zle-line-init() { : }; zle -N zle-line-init' \
    'zle-line-pre-redraw() { : }; zle -N zle-line-pre-redraw'
  type 'echo'; see 'first'; key Down; see '> echo first'
}

function test_unusual_shell_options() {
  hist=( 'echo first' 'echo second' )
  start 'setopt KSH_ARRAYS SH_WORD_SPLIT NO_UNSET GLOB_SUBST NO_CLOBBER CSH_NULL_GLOB'
  type 'echo'; see 'second'; key Down Down; see '> echo first'; key Enter
  see $'\nfirst'; never 'recall'; ask 'setopt' 'ksharrays'
}

function test_xtrace_is_not_flooded() {
  hist=( 'echo first' )
  start; type 'set -x'; key Enter C-l; type 'echo'; see 'first'; never '_recall_find'
}

function test_user_aliases_do_not_break_loading() {
  hist=( 'echo first' )
  before=( "alias local=false print=false zle=false; alias -g reply=X in=Y to=Z" )
  start; never 'zsh:'; type 'echo'; see 'first'; key Right; screen_is '% echo first'
}

function test_no_stray_or_exported_variables() {
  hist=( 'echo first' )
  before=( 'cmd=MINE line=MINE' )
  start; type 'echo'; see 'first'; key Down Enter
  ask 'print $cmd $line; env | grep -c "^_*RECALL"' $'MINE MINE\n0'
  ask 'print stray:${(k)parameters[(I)(spec|span|row|rows|text|slots|found|reply|REPLY_*)]}.' 'stray:.'
}

function test_exit_status_is_preserved() {
  start; type 'false'; key Enter; type 'print rc=$?'; key Enter; see 'rc=1'
}

# --- Runner ------------------------------------------------------------------

function run_scenario() {
  local scenario=$1 socket=recall-test-$$-$1 screen='' pane=main
  local cols rows term lang
  local -a hist before environment
  local -i failed=0
  local home=$(mktemp -d "${TMPDIR:-/tmp}/recall-e2e.XXXXXX")
  home=${home:A}
  {
    test_$scenario
  } always {
    tm kill-server 2>/dev/null
    rm -f "${TMUX_TMPDIR:-/tmp}/tmux-$UID/$socket"
    rm -rf "$home"
  }
  (( failed )) || print -r -- "  ok   $scenario"
  return $failed
}

typeset -a scenarios
for name in ${(ok)functions[(I)test_*]}; do
  name=${name#test_}
  (( $# == 0 )) && scenarios+=( $name ) && continue
  for word in "$@"; do [[ $name == *$word* ]] && scenarios+=( $name ) && break; done
done

results=$(mktemp -d "${TMPDIR:-/tmp}/recall-e2e.XXXXXX")
typeset -i jobs=${RECALL_TEST_JOBS:-6} failures=0 worker
print "End-to-end: ${#scenarios} scenarios with zsh $("$zsh_bin" -fc 'print $ZSH_VERSION')"
for (( worker = 1; worker <= jobs; worker++ )); do
  {
    for (( i = worker; i <= ${#scenarios}; i += jobs )); do
      run_scenario ${scenarios[i]} > $results/${scenarios[i]}.log 2>&1 || : > $results/${scenarios[i]}.failed
    done
  } &
done
wait
for name in $scenarios; do cat $results/$name.log; done
failed_logs=( $results/*.failed(N) )
failures=${#failed_logs}
rm -rf "$results"
if (( failures )); then print "$failures of ${#scenarios} scenarios failed"; exit 1; fi
print "All ${#scenarios} scenarios passed"
