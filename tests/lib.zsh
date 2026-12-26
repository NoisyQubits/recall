# Shared by the unit tests: a failing check prints what it got and carries on.

emulate zsh
setopt extended_glob
typeset -g root=${0:A:h:h}
typeset -gi failures=0

function check() {   # check <description> <actual> <expected>
  if [[ $2 == "$3" ]]; then
    print -r -- "  ok   $1"
  else
    print -r -- "  FAIL $1"
    print -r -- "       expected: ${(q+)3}"
    print -r -- "       actual:   ${(q+)2}"
    (( ++failures ))
  fi
}

function finish() {
  (( failures == 0 )) || { print -r -- "$failures check(s) failed"; exit 1 }
  exit 0
}
