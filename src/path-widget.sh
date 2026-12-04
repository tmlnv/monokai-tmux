#!/usr/bin/env bash

is_path_shown=$(tmux show-option -gqv @monokai-tmux_show_path)
[[ $is_path_shown == 1 && -n ${1:-} ]] || exit 0

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/.."
source "$ROOT_DIR/src/themes.sh"

current_path="$1"
right_style="${2:-}"
path_format=$(tmux show-option -gqv @monokai-tmux_path_format)
if [[ -z $path_format ]]; then
  path_format=relative
  if [[ $right_style == flat ]]; then
    path_format=basename
  fi
fi

case $path_format in
basename)
  if [[ $current_path != / ]]; then
    current_path="${current_path##*/}"
  fi
  ;;
relative)
  case $current_path in
  "$HOME") current_path="~" ;;
  "$HOME/"*) current_path="~/${current_path#"$HOME/"}" ;;
  esac
  ;;
esac

# The result is inserted into a tmux status format, not a shell command.
current_path="${current_path//#/##}"
if [[ $right_style == flat ]]; then
  printf '#[default]#[fg=%s,bg=%s]   %s \n' "${THEME[solid_background]}" "${THEME[yellow]}" "$current_path"
else
  printf '%s#[fg=%s]░  %s%s \n' "$RESET" "${THEME[blue]}" "$RESET" "$current_path"
fi
