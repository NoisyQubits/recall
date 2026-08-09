#!/usr/bin/env zsh
# Rendering helpers for InlineView and ListView.

function _recall_style_suffix() {
  local suffix=${1:-}
  # POSTDISPLAY is raw ZLE text, not a prompt.  ANSI bytes placed directly in
  # it are rendered literally as ^[[...m by macOS Terminal.  Keep the text
  # plain and apply colour through region_highlight instead.
  REPLY=$suffix
  printf '%s' "$suffix"
}

function _recall_clear_region_highlight() {
  if (( ${+region_highlight} )); then
    region_highlight=( "${(@)region_highlight:#*memo=recall}" )
  fi
}

function _recall_highlight_postdisplay() {
  local style=${1:-${RECALL_INLINE_STYLE:-faint}}
  local buffer=${BUFFER-}
  local predisplay=${PREDISPLAY-}
  local display=${POSTDISPLAY-}
  local -i start=$(( ${#predisplay} + ${#buffer} ))
  local -i end=$(( start + ${#display} ))
  if (( ${+region_highlight} )) && (( end > start )); then
    region_highlight+=( "P${start} ${end} ${style} memo=recall" )
  fi
}

function _recall_highlight_selected_list_line() {
  local -a lines=( "$@" )
  local buffer=${BUFFER-}
  local predisplay=${PREDISPLAY-}
  local -i offset=1 line_start line_end i
  local selected=${_RECALL_SELECTED:-1}
  local style=${RECALL_SELECTED_STYLE:-bg=8,fg=15,bold}
  (( selected < 1 || selected > ${#lines[@]} )) && return 0
  for (( i=1; i<selected; i++ )); do
    offset=$(( offset + ${#lines[$i]} + 1 ))
  done
  line_start=$(( ${#predisplay} + ${#buffer} + offset ))
  line_end=$(( line_start + ${#lines[$selected]} ))
  if (( ${+region_highlight} )) && (( line_end > line_start )); then
    region_highlight+=( "P${line_start} ${line_end} ${style} memo=recall" )
  fi
}

function _recall_render_postdisplay() {
  _recall_clear_region_highlight
  if [[ "${_RECALL_VIEW:-list}" == list ]]; then
    _recall_render_list
    return 0
  fi
  local suffix=${_RECALL_CURRENT_SUFFIX:-}
  if [ -z "$suffix" ]; then
    _recall_clear_postdisplay
    return 0
  fi
  _recall_style_suffix "$suffix" >/dev/null
  typeset -g POSTDISPLAY
  POSTDISPLAY=$REPLY
  [[ -z "${NO_COLOR-}" ]] && _recall_highlight_postdisplay "${RECALL_INLINE_STYLE:-faint}"
  return 0
}

function _recall_truncate() {
  local text=${1-}
  local -i width=${2:-0}
  local ellipsis='…'
  if (( width <= 0 )); then
    REPLY=''
  elif (( ${#text} <= width )); then
    REPLY=$text
  elif (( width == 1 )); then
    REPLY=$ellipsis
  else
    REPLY="${text[1,$(( width - 1 ))]}${ellipsis}"
  fi
}

function _recall_render_list() {
  _recall_clear_region_highlight
  local -i count=${#_RECALL_CANDIDATES[@]}
  if (( count == 0 )); then
    _recall_clear_postdisplay
    return 0
  fi

  local -i width=${COLUMNS:-80}
  (( width < 20 )) && width=80
  # Do not fill the terminal's last column.  A POSTDISPLAY row that ends
  # exactly at COLUMNS can autowrap before ZLE's newline, which appears as a
  # blank line between every candidate in Terminal.app.
  (( width > 1 )) && (( width-- ))
  local source=${RECALL_LIST_SOURCE:-History}
  local -i show_source=1
  [[ "${RECALL_SHOW_SOURCE:-true}" == true ]] || show_source=0
  local -i source_width=${#source}
  local -i i=0 command_width=0 gap=0
  local marker cmd_display line source_display spaces
  local -a lines

  for (( i=1; i<=count; i++ )); do
    marker='  '
    (( i == _RECALL_SELECTED )) && marker='> '
    command_width=$(( width - ${#marker} - 2 ))
    if (( show_source )); then
      command_width=$(( command_width - source_width - 2 ))
      if (( command_width < 12 )); then
        show_source=0
        command_width=$(( width - ${#marker} ))
      fi
    fi

    cmd=${_RECALL_CANDIDATES[$i]}
    _recall_truncate "$cmd" "$command_width"
    cmd_display=$REPLY
    line="${marker}${cmd_display}"

    if (( show_source )); then
      gap=$(( width - ${#line} - source_width ))
      if (( gap < 2 )); then
        show_source=0
      else
        spaces=${(l:$(( gap - 1 )):: :)${:-}}
        line+="$spaces ${source}"
      fi
    fi

    lines+=("$line")
  done

  typeset -g POSTDISPLAY
  POSTDISPLAY=$'\n'"${lines[1]}"
  for (( i=2; i<=${#lines[@]}; i++ )); do
    POSTDISPLAY+=$'\n'"${lines[$i]}"
  done
  if [[ -z "${NO_COLOR-}" ]]; then
    _recall_highlight_postdisplay "${RECALL_LIST_STYLE:-none}"
    _recall_highlight_selected_list_line "${lines[@]}"
  fi
  return 0
}

function _recall_render_current_view() {
  if [[ "${_RECALL_VIEW:-list}" == list ]]; then
    _recall_render_list
  else
    _recall_render_postdisplay
  fi
}

function _recall_clear_postdisplay() {
  typeset -g POSTDISPLAY=''
  _recall_clear_region_highlight
}
