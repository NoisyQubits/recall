#!/usr/bin/env zsh
# zpredict plugin bootstrap

ZPREDICT_VERSION=0.1.0

: ${ZPREDICT_VIEW:=inline}

thisdir=${0:A:h}
libdir="${thisdir}/lib"

if [ -d "$libdir" ]; then
  for f in "$libdir"/*.zsh; do
    [ -r "$f" ] && source "$f"
  done
fi

export ZPREDICT_VERSION
