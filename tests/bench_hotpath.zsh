#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
repo_root=$(cd "$thisdir/.." && pwd)
source "$repo_root/recall.plugin.zsh"

print 'Hot-path benchmark: building temporary history (10k entries)'
hist_tmp=$(mktemp)
trap 'rm -f "$hist_tmp"' EXIT

{
  for i in {1..8000}; do
    print -r -- "git status --porcelain $i"
  done
  for i in {1..1000}; do
    print -r -- "docker ps -a $i"
  done
  for i in {1..1000}; do
    print -r -- "cd ~/project$i"
  done
} > "$hist_tmp"

HISTFILE=$hist_tmp
zmodload zsh/datetime

function benchmark() {
  local label=$1
  local iterations=$2
  local operation=$3
  local setup=${4:-}
  local -a durations
  local -i i p95_index
  typeset -F 6 start elapsed_ms

  for (( i=1; i<=iterations; i++ )); do
    [[ -n "$setup" ]] && "$setup"
    start=$EPOCHREALTIME
    "$operation" >/dev/null
    elapsed_ms=$(( (EPOCHREALTIME - start) * 1000.0 ))
    durations+=("$elapsed_ms")
  done

  durations=( ${(on)durations} )
  p95_index=$(( (95 * iterations + 99) / 100 ))
  print -r -- "$label (ms): median=${durations[$(( (iterations + 1) / 2 ))]} p95=${durations[$p95_index]} max=${durations[-1]}"
}

function bench_cold_update() {
  _recall_invalidate_history_cache
  _recall_update_prediction_for_buffer 'git st'
}

function bench_warm_update() {
  _recall_update_prediction_for_buffer 'git st'
}

function bench_cache_maintenance() {
  BUFFER="git status --bench-${RANDOM}"
  recall-line-finish
}

function setup_after_command() {
  BUFFER="git status --bench-${RANDOM}"
  recall-line-finish
}

function bench_after_command() {
  _recall_update_prediction_for_buffer 'git st'
}

function bench_render() {
  BUFFER='git st'
  COLUMNS=100
  region_highlight=()
  _recall_render_list
}

print 'Measuring cold construction, normal typing, post-command typing, and rendering'
benchmark 'cold update' 5 bench_cold_update
_recall_update_prediction_for_buffer 'git st'
benchmark 'warm update' 100 bench_warm_update
benchmark 'cache maintenance on Enter' 100 bench_cache_maintenance
benchmark 'first typing update after command' 100 bench_after_command setup_after_command
benchmark 'list render' 100 bench_render
