#!/usr/bin/env zsh
# Compatibility helpers and doctor-related warnings for InlineView

function _zpredict_doctor_inlineview_checks() {
  # Report basic compatibility for InlineView
  if [[ -z ${ZLE_VERSION-} ]]; then
    echo "ZLE not available"
  else
    echo "ZLE available (version ${ZLE_VERSION})"
  fi
  # warn if zsh-autosuggestions loaded
  if typeset -f _zsh_autosuggest_start >/dev/null 2>&1; then
    echo "Warning: zsh-autosuggestions may conflict with InlineView ghost text"
  fi
}
