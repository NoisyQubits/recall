#!/usr/bin/env zsh
set -euo pipefail
thisdir=${0:A:h}
repo_root=$(cd "$thisdir/.." && pwd)
source "$repo_root/zpredict.plugin.zsh"

echo "Hot-path benchmark: building temporary history (10k entries)"
hist_tmp=$(mktemp)
trap 'rm -f "$hist_tmp"' EXIT

# build representative history: many git-* commands plus others
for i in {1..8000}; do
  printf 'git status --porcelain %s\n' "$i" >> "$hist_tmp"
done
for i in {1..1000}; do
  printf 'docker ps -a %s\n' "$i" >> "$hist_tmp"
done
for i in {1..1000}; do
  printf 'cd ~/project%s\n' "$i" >> "$hist_tmp"
done

HISTFILE="$hist_tmp"

echo "Running warmup and 100 measured queries and measuring _zpredict_get_candidates latency"
zmodload zsh/datetime 2>/dev/null || true
typeset -a durations
typeset -F start end elapsed_ms

# warmup
for i in {1..20}; do
  _zpredict_get_candidates "git st" 5 >/dev/null
done

for q in {1..100}; do
  # pick a few representative prefixes cycling through
  case $((q % 5)) in
    0) prefix='git s' ;;
    1) prefix='git st' ;;
    2) prefix='git status' ;;
    3) prefix='do' ;;
    4) prefix='cd ~' ;;
  esac
  start=$EPOCHREALTIME
  _zpredict_get_candidates "$prefix" 5 >/dev/null
  end=$EPOCHREALTIME
  # compute ms using floating arithmetic; convert to integer ms
  (( elapsed_ms = (end - start) * 1000.0 ))
  typeset -i im
  (( im = elapsed_ms ))
  durations+=$im
done

# compute median, p95, max using zsh sorting
sorted=( ${(on)durations} )
local -i n=${#sorted}
median=${sorted[$(( (n+1)/2 ))]}
p95_index=$(( (95*n + 99)/100 ))
p95=${sorted[$p95_index]}
max=${sorted[-1]}

echo "Benchmark results (ms): median=$median p95=$p95 max=$max"
