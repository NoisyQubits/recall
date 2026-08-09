#!/usr/bin/env zsh
# Rendering helpers for InlineView and ListView.

function _zpredict_style_suffix() {
  local suffix=${1:-}
  # POSTDISPLAY is raw ZLE text, not a prompt.  ANSI bytes placed directly in
  # it are rendered literally as ^[[...m by macOS Terminal.  Keep the text
  # plain and apply colour through region_highlight instead.
  REPLY=$suffix
  printf '%s' "$suffix"
}

function _zpredict_clear_region_highlight() {
  if (( ${+region_highlight} )); then
    region_highlight=( "${(@)region_highlight:#*memo=zpredict}" )
  fi
}

function _zpredict_highlight_postdisplay() {
  local style=${1:-fg=242}
  local buffer=${BUFFER-}
  local predisplay=${PREDISPLAY-}
  local display=${POSTDISPLAY-}
  local -i start=$(( ${#predisplay} + ${#buffer} ))
  local -i end=$(( start + ${#display} ))
  if (( ${+region_highlight} )) && (( end > start )); then
    region_highlight+=( "P${start} ${end} ${style} memo=zpredict" )
  fi
}

function _zpredict_highlight_selected_list_line() {
  local -a lines=( "$@" )
  local buffer=${BUFFER-}
  local predisplay=${PREDISPLAY-}
  local -i offset=1 line_start line_end i
  local selected=${_ZPREDICT_SELECTED:-1}
  (( selected < 1 || selected > ${#lines[@]} )) && return 0
  for (( i=1; i<selected; i++ )); do
    offset=$(( offset + ${#lines[$i]} + 1 ))
  done
  line_start=$(( ${#predisplay} + ${#buffer} + offset ))
  line_end=$(( line_start + ${#lines[$selected]} ))
  if (( ${+region_highlight} )) && (( line_end > line_start )); then
    region_highlight+=( "P${line_start} ${line_end} bold memo=zpredict" )
  fi
}

function _zpredict_render_postdisplay() {
  _zpredict_clear_region_highlight
  if [[ "${_ZPREDICT_VIEW:-list}" == list ]]; then
    _zpredict_render_list
    return 0
  fi
  local suffix=${_ZPREDICT_CURRENT_SUFFIX:-}
  if [ -z "$suffix" ]; then
    _zpredict_clear_postdisplay
    return 0
  fi
  _zpredict_style_suffix "$suffix" >/dev/null
  typeset -g POSTDISPLAY
  POSTDISPLAY=$REPLY
  [[ -z "${NO_COLOR-}" ]] && _zpredict_highlight_postdisplay 'fg=242'
  return 0
}

function _zpredict_truncate() {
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

function _zpredict_render_list() {
  _zpredict_clear_region_highlight
  local -i count=${#_ZPREDICT_CANDIDATES[@]}
  if (( count == 0 )); then
    _zpredict_clear_postdisplay
    return 0
  fi

  local -i width=${COLUMNS:-80}
  (( width < 20 )) && width=80
  # Do not fill the terminal's last column.  A POSTDISPLAY row that ends
  # exactly at COLUMNS can autowrap before ZLE's newline, which appears as a
  # blank line between every candidate in Terminal.app.
  (( width > 1 )) && (( width-- ))
  local source=${ZPREDICT_LIST_SOURCE:-History}
  local -i show_source=1
  [[ "${ZPREDICT_SHOW_SOURCE:-true}" == true ]] || show_source=0
  local -i source_width=${#source}
  local -i i=0 command_width=0 gap=0
  local marker cmd_display line source_display spaces
  local -a lines

  for (( i=1; i<=count; i++ )); do
    marker='  '
    (( i == _ZPREDICT_SELECTED )) && marker='> '
    command_width=$(( width - ${#marker} - 2 ))
    if (( show_source )); then
      command_width=$(( command_width - source_width - 2 ))
      if (( command_width < 12 )); then
        show_source=0
        command_width=$(( width - ${#marker} ))
      fi
    fi

    cmd=${_ZPREDICT_CANDIDATES[$i]}
    _zpredict_truncate "$cmd" "$command_width"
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
    _zpredict_highlight_postdisplay 'fg=242'
    _zpredict_highlight_selected_list_line "${lines[@]}"
  fi
  return 0
}

function _zpredict_render_current_view() {
  if [[ "${_ZPREDICT_VIEW:-list}" == list ]]; then
    _zpredict_render_list
  else
    _zpredict_render_postdisplay
  fi
}

function _zpredict_clear_postdisplay() {
  typeset -g POSTDISPLAY=''
  _zpredict_clear_region_highlight
}
