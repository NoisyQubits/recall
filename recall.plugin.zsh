#!/usr/bin/env zsh
# Recall plugin bootstrap.

typeset -g RECALL_VERSION=0.2.0

# Sourcing a ZLE plugin twice can duplicate hooks and wrap a widget with itself.
# Keep loading idempotent while allowing the pure helpers to be sourced directly
# by tests when needed.
if [[ -n ${_RECALL_LOADED-} ]]; then
  # Allow a user to correct view/key settings and source the plugin again in
  # the same shell without duplicating hooks or widgets.
  if [[ "${RECALL_VIEW-}" == inline || "${RECALL_VIEW-}" == list ]]; then
    _RECALL_VIEW=$RECALL_VIEW
  fi
  if [[ -n ${RECALL_TOGGLE_KEY-} ]]; then
    RECALL_F2_KEY=$RECALL_TOGGLE_KEY
  fi
  if typeset -f _recall_rebind_widgets >/dev/null 2>&1; then
    _recall_rebind_widgets
  fi
  if typeset -f _recall_disable_overlapping_suggestions >/dev/null 2>&1; then
    _recall_disable_overlapping_suggestions
  fi
  return 0
fi
typeset -g _RECALL_LOADED=1

# ZLE_VERSION is only populated while ZLE is running a widget on some Zsh
# versions.  Interactive mode is the reliable signal at .zshrc load time.
if [[ -o interactive ]]; then
  zmodload zsh/zle 2>/dev/null || true
  zmodload zsh/terminfo 2>/dev/null || true
fi
if [[ -o interactive || -n ${ZLE_VERSION-} ]]; then
  typeset -g _RECALL_ZLE_READY=1
else
  typeset -g _RECALL_ZLE_READY=0
fi

typeset -g _RECALL_ROOT=${0:A:h}
typeset -g _RECALL_LIBDIR="${_RECALL_ROOT}/lib"

# Keep the source order explicit: configuration and parsing helpers must exist
# before state initialization, while hooks/widgets are registered last.
if [[ -d "$_RECALL_LIBDIR" ]]; then
  for _recall_lib in config compat history state ranking render hooks widgets; do
    _recall_path="${_RECALL_LIBDIR}/${_recall_lib}.zsh"
    [[ -r "$_recall_path" ]] && source "$_recall_path"
  done
fi

# In a normal .zshrc this plugin is commonly sourced after zsh-autosuggestions,
# so disable its POSTDISPLAY writer immediately.  line-init repeats this check
# for configurations that source plugins in the opposite order.
if typeset -f _recall_disable_overlapping_suggestions >/dev/null 2>&1; then
  _recall_disable_overlapping_suggestions
fi

export RECALL_VERSION
