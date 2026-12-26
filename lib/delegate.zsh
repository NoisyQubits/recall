# Widgets that may hand a key back to whatever it was bound to before Recall.
#
# These run other people's widgets, so unlike the rest of Recall they keep the
# user's shell options. Keep them trivial.

typeset -gi _RECALL_DELEGATING=0

function _recall_delegate() {
  _recall_find_delegate "$1" "$_RECALL_DELEGATING" || return 0
  _RECALL_DELEGATING=1
  {
    zle "$_RECALL_DELEGATE"
  } always {
    _RECALL_DELEGATING=0
  }
}

function recall-accept-suggestion() {
  _recall_do_accept || _recall_delegate recall-accept-suggestion
}

function recall-accept-next-word() {
  _recall_do_accept_word || _recall_delegate recall-accept-next-word
}

function recall-previous-suggestion() {
  _recall_do_select -1 && return 0
  _recall_delegate recall-previous-suggestion
  _recall_after_history_move
}

function recall-next-suggestion() {
  _recall_do_select 1 && return 0
  _recall_delegate recall-next-suggestion
  _recall_after_history_move
}

function recall-escape() {
  _recall_do_escape || _recall_delegate recall-escape
}

function recall-toggle-view() {
  _recall_do_toggle
}

# Clear the list, then run the original widget: completion needs the space, and
# an aborted line must not leave the list behind.
function recall-yield() {
  recall-clear
  _recall_delegate recall-yield
  _recall_after_yield
}
