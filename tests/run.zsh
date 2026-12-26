#!/usr/bin/env zsh
# Run every check. The parts are independent, so they run at the same time.

emulate zsh
root=${0:A:h:h}
zsh_bin=${RECALL_TEST_ZSH:-zsh}
logs=$(mktemp -d "${TMPDIR:-/tmp}/recall-tests.XXXXXX")
trap 'rm -rf "$logs"' EXIT

suites=( test_history test_ranking test_render e2e )
typeset -A jobs
for suite in $suites; do
  "$zsh_bin" -f "$root/tests/$suite.zsh" > $logs/$suite 2>&1 &
  jobs[$suite]="$!"   # unquoted, zsh would store a literal $!
done

typeset -i failed=0
for suite in $suites; do
  wait $jobs[$suite] && result=PASS || { result=FAIL; failed=1 }
  cat $logs/$suite
  print -r -- "[$result] $suite"
done

(( failed )) && { print 'Some tests failed'; exit 1 }
print 'All tests passed'
