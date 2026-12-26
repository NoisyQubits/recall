# Drawing. Everything goes through POSTDISPLAY and region_highlight, so ZLE
# stays in charge of the screen and no escape sequences are written directly.

typeset -gi _RECALL_DRAWN=0
typeset -ga _RECALL_SPANS
typeset -g  _RECALL_MEMO=''
typeset -g  _RECALL_INLINE_SPEC _RECALL_SOURCE_SPEC _RECALL_LIST_SPEC _RECALL_SELECTED_SPEC

# Before 5.9 a memo in region_highlight is misread as part of the style.
autoload -Uz is-at-least
is-at-least 5.9 && _RECALL_MEMO=' memo=recall'

# Turn the configured styles into ones this terminal and zsh can show. Must run
# inside a widget, where region_highlight is live.
function _recall_resolve_styles() {
  (( _RECALL_STYLES_READY )) && return 0
  local -i colors=${terminfo[colors]:-0}
  local muted=underline name spec
  (( colors >= 16 )) && muted='fg=8'
  (( colors >= 256 )) && muted='fg=244'

  # zsh releases up to and including 5.9 silently ignore `faint`, which makes
  # ghost text look exactly like typed text. Ask zsh whether it understood.
  local -a saved=( "${region_highlight[@]}" )
  region_highlight=( '0 1 faint' )
  local -i has_faint=$(( ${${region_highlight[1]-}[(I)faint]} > 0 ))
  region_highlight=( "${saved[@]}" )

  for name in INLINE SOURCE LIST SELECTED; do
    spec=RECALL_${name}_STYLE
    spec=${(P)spec}
    [[ $spec == auto ]] && spec=$muted
    [[ $spec == *faint* ]] && (( ! has_faint )) && spec=${spec//faint/$muted}
    [[ $spec == 'bg=8,fg=15,bold' ]] && (( colors < 16 )) && spec=standout
    typeset -g "_RECALL_${name}_SPEC=$spec"
  done
  _RECALL_STYLES_READY=1
}

# Remove only what Recall drew.
function _recall_erase() {
  local span
  for span in "${_RECALL_SPANS[@]}"; do
    region_highlight=( "${(@)region_highlight:#$span *}" )
  done
  _RECALL_SPANS=()
  (( _RECALL_DRAWN )) && POSTDISPLAY=''
  _RECALL_DRAWN=0
}

# Style part of POSTDISPLAY, given 0-based character offsets into it.
function _recall_highlight() {
  local -i from=$1 to=$2 base=$(( ${#PREDISPLAY-} + ${#BUFFER} ))
  local spec=$3
  [[ -z ${NO_COLOR-} && -n $spec && $spec != none ]] && (( to > from )) || return 0
  local span="P$(( base + from )) $(( base + to ))"
  region_highlight+=( "$span $spec$_RECALL_MEMO" )
  _RECALL_SPANS+=( "$span" )
}

# Set REPLY to an ellipsis the current locale can print.
function _recall_ellipsis() {
  REPLY='…'
  (( ${#REPLY} == 1 )) || REPLY='...'
}

# Set REPLY to a command as a single printable line.
function _recall_one_line() {
  local separator=' ↵ '
  (( ${#separator} == 3 )) || separator=' \n '
  REPLY=${1[1,$(( ${COLUMNS:-80} * 2 ))]}
  REPLY=${REPLY//[[:blank:]]#$'\n'[[:space:]]#/$separator}
  REPLY=${(V)${REPLY//$'\t'/ }}
}

# Set REPLY to text cut or padded to exactly this many screen columns, counting
# wide characters as two.
function _recall_fit() {
  local text=$1
  local -i width=$2
  if (( ${(m)#text} > width )); then
    _recall_ellipsis
    local ellipsis=$REPLY
    local -i room=$(( width - ${#ellipsis} ))
    (( room > 0 )) || { room=$width; ellipsis='' }
    text=${(mr:$room:)text}
    while (( ${(m)#text} > room )); do text=${text[1,-2]}; done
    text+=$ellipsis
  fi
  local -i padding=$(( width - ${(m)#text} ))
  (( padding > 0 )) && text+=${(l:$padding:: :):-}
  REPLY=$text
}

# Leave at least half of a short window to the prompt and the command.
function _recall_visible_rows() {
  local -i lines=${LINES:-0} rows=${#_RECALL_CANDIDATES}
  (( lines > 0 )) || lines=24
  lines=$(( lines / 2 ))
  (( lines > 0 )) || lines=1
  REPLY=$(( rows < lines ? rows : lines ))
}

function _recall_draw_inline() {
  local candidate=${_RECALL_CANDIDATES[1]} REPLY
  [[ $candidate == "$BUFFER"* ]] || return 0
  local suffix=${candidate[$(( ${#BUFFER} + 1 )),-1]}

  # Show only the start of a long script; accepting still inserts all of it.
  local -i max_lines=$(( ${LINES:-24} / 2 )) max_length
  (( max_lines > 0 )) || max_lines=1
  max_length=$(( max_lines * ${COLUMNS:-80} ))
  local -a lines=( "${(@f)suffix}" )
  if (( ${#lines} > max_lines || ${#suffix} > max_length )); then
    _recall_ellipsis
    suffix=${${(F)lines[1,max_lines]}[1,max_length]}$REPLY
  fi

  POSTDISPLAY=$suffix
  _RECALL_DRAWN=1
  _recall_highlight 0 ${#suffix} "$_RECALL_INLINE_SPEC"
}

function _recall_draw_list() {
  local REPLY line marker source='' text=''
  local -i rows row first=1 offset=0 width text_width
  _recall_visible_rows
  rows=$REPLY
  (( _RECALL_SELECTED > rows )) && first=$(( _RECALL_SELECTED - rows + 1 ))

  # Stay out of the last column: filling it makes some terminals wrap early,
  # which shows up as blank lines between the rows.
  width=$(( ${COLUMNS:-80} - 1 ))
  text_width=$(( width - 2 ))
  if _recall_is_true "$RECALL_SHOW_SOURCE"; then
    source="  $RECALL_LIST_SOURCE"
    if (( text_width - ${(m)#source} >= 20 )); then
      (( text_width -= ${(m)#source} ))
    else
      source=''
    fi
  fi

  local -a spans
  for (( row = first; row < first + rows; row++ )); do
    marker='  '
    (( row == _RECALL_SELECTED )) && marker='> '
    _recall_one_line "${_RECALL_CANDIDATES[row]}"
    _recall_fit "$REPLY" $text_width
    line=$marker$REPLY$source
    (( offset++ ))
    if (( row == _RECALL_SELECTED )); then
      spans+=( "$offset" $(( offset + ${#line} )) "$_RECALL_SELECTED_SPEC" )
    else
      spans+=( "$offset" $(( offset + ${#line} - ${#source} )) "$_RECALL_LIST_SPEC" )
      spans+=( $(( offset + ${#line} - ${#source} )) $(( offset + ${#line} )) "$_RECALL_SOURCE_SPEC" )
    fi
    (( offset += ${#line} ))
    text+=$'\n'$line
  done

  POSTDISPLAY=$text
  _RECALL_DRAWN=1
  local from to spec
  for from to spec in "${spans[@]}"; do
    _recall_highlight $from $to "$spec"
  done
}

function _recall_render() {
  _recall_erase
  _recall_is_visible || return 0
  local REPLY
  _recall_current_view
  if [[ $REPLY == list ]]; then
    _recall_draw_list
  else
    _recall_draw_inline
  fi
}
