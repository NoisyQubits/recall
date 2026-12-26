#!/usr/bin/env zsh
# Recall plugin bootstrap.

typeset -g RECALL_VERSION=0.3.0

# Sourcing again in the same shell re-reads the configuration. Hooks and
# widgets are only ever registered once.
if [[ -n ${_RECALL_LOADED-} ]]; then
  _recall_configure
  return 0
fi

typeset -g _RECALL_ROOT=${${(%):-%x}:A:h}
typeset -g _RECALL_LIBDIR=$_RECALL_ROOT/lib

# `emulate zsh -c` makes every function below "sticky": whatever options the
# user has set (KSH_ARRAYS, SH_WORD_SPLIT, NO_UNSET, XTRACE, ...), Recall's own
# code runs with these. NO_ALIASES keeps user aliases, global ones included,
# from being expanded into the source while it is parsed.
builtin emulate zsh -o no_aliases -o extended_glob -o no_xtrace -c '
  () {
    local lib
    for lib in config compat history ranking state render hooks widgets; do
      builtin source "$_RECALL_LIBDIR/$lib.zsh" || return 1
    done
  }
' || return 1

# Loaded without the sticky options on purpose: these functions run the
# widgets that other plugins and the user bound, which expect user options.
builtin source "$_RECALL_LIBDIR/delegate.zsh" || return 1

typeset -g _RECALL_LOADED=1
_recall_configure
_recall_activate
