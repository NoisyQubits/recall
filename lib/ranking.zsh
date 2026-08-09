#!/usr/bin/env zsh
# Ranking and candidate selection for recall.

# Rank by the cached secondary order, then filter by prefix.  All
# case-sensitive prefix matches outrank case-insensitive matches, while
# frequency, first occurrence, length, and recency remain deterministic.
function _recall_rank_candidates() {
  local query=${1:-}
  local -i max=${2:-${RECALL_MAX_RESULTS:-7}}
  _RECALL_RANKED_CANDIDATES=()

  if (( max < 1 )) || [ -z "$query" ] || [[ ${#query} -lt ${RECALL_MIN_CHARS:-2} ]]; then
    return 0
  fi
  if [[ -z "${query//[[:space:]]/}" ]]; then
    return 0
  fi

  local histfile=${HISTFILE:-$HOME/.zsh_history}
  _recall_load_history_cache "$histfile"
  if (( ${#_RECALL_CACHE_ORDER[@]} == 0 )); then
    return 0
  fi

  local -i i=0 index=0
  local cmd

  # First collect case-sensitive prefix matches.
  for index in "${_RECALL_CACHE_ORDER[@]}"; do
    cmd=${_RECALL_CACHE_CMDS[$index]}
    if [[ "$cmd" == "$query"* ]]; then
      _RECALL_RANKED_CANDIDATES+=("$cmd")
      (( ${#_RECALL_RANKED_CANDIDATES[@]} >= max )) && return 0
    fi
  done

  # Case-insensitive matches are optional and always come after exact-case
  # matches.  Do not add a command twice when it matched the first pass.
  if [[ "${RECALL_CASE_SENSITIVE:-false}" != true ]]; then
    for index in "${_RECALL_CACHE_ORDER[@]}"; do
      cmd=${_RECALL_CACHE_CMDS[$index]}
      [[ "$cmd" == "$query"* ]] && continue
      if [[ "${(L)cmd}" == "${(L)query}"* ]]; then
        _RECALL_RANKED_CANDIDATES+=("$cmd")
        (( ${#_RECALL_RANKED_CANDIDATES[@]} >= max )) && return 0
      fi
    done
  fi
}

# _recall_get_candidates <query> [max]
# prints candidates, one per line, best-first
function _recall_get_candidates() {
  _recall_rank_candidates "${1:-}" "${2:-${RECALL_MAX_RESULTS:-7}}"
  (( ${#_RECALL_RANKED_CANDIDATES[@]} == 0 )) && return 0
  printf '%s\n' "${_RECALL_RANKED_CANDIDATES[@]}"
}
