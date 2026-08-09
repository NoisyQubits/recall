#!/usr/bin/env zsh
# Public Recall loader. The zpredict-prefixed implementation remains the
# compatibility layer so existing shell configurations do not break.

typeset -g _RECALL_ROOT=${0:A:h}
source "${_RECALL_ROOT}/zpredict.plugin.zsh"
typeset -g RECALL_VERSION=${ZPREDICT_VERSION}
export RECALL_VERSION

function recall-status() {
  zpredict-status "$@"
}

function recall-view() {
  zpredict-view "$@"
}

function recall-toggle-view() {
  zpredict-toggle-view "$@"
}
