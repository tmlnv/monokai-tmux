#!/usr/bin/env bash
# +++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
# title      Monokai                                                  +
# version    1.0.0                                                    +
# repository https://github.com/tmlnv/monokai-tmux                    +
# author     tmlnv                                                    +
# email      -                                                        +
# +++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_PATH="$CURRENT_DIR/src"

source "$SCRIPTS_PATH/themes.sh"

tmux set -g status-left-length 80
tmux set -g status-right-length 150

RESET="#[fg=${THEME[foreground]},bg=${THEME[background]},nobold,noitalics,nounderscore,nodim]"
# Highlight colors
tmux set -g mode-style "fg=${THEME[bgreen]},bg=${THEME[bblack]}"

tmux set -g message-style "fg=${THEME[solid_background]},bg=${THEME[cyan]},fill=${THEME[cyan]}"
tmux set -g message-command-style "fg=${THEME[cyan]},bg=${THEME[solid_background]},fill=${THEME[solid_background]}"
tmux set -gq popup-style "fg=${THEME[foreground]},bg=${THEME[black]}"
tmux set -gq popup-border-style "fg=${THEME[bblack]}"
tmux set -gq menu-selected-style "fg=${THEME[solid_background]},bg=${THEME[cyan]}"
tmux set -g clock-mode-colour "${THEME[blue]}"

tmux set -g pane-border-style "fg=${THEME[bblack]}"
tmux set -g pane-active-border-style "fg=${THEME[blue]}"
tmux set -g pane-border-status off

tmux set -g status-style bg="${THEME[background]}"

theme_option() {
  tmux show-option -gqv "@monokai-tmux_$1"
}

window_id_style="$(theme_option window_id_style)"
pane_id_style="$(theme_option pane_id_style)"
zoom_id_style="$(theme_option zoom_id_style)"
terminal_icon="$(theme_option terminal_icon)"
active_terminal_icon="$(theme_option active_terminal_icon)"
window_tidy="$(theme_option window_tidy_icons)"

window_id_style="${window_id_style:-digital}"
pane_id_style="${pane_id_style:-hsquare}"
zoom_id_style="${zoom_id_style:-dsquare}"
terminal_icon="${terminal_icon:-}"
active_terminal_icon="${active_terminal_icon:-}"
window_space=""
if [[ $window_tidy == 0 ]]; then
  window_space=" "
fi

window_title_width="$(theme_option window_title_width)"
window_title='#{window_name}'
if [[ $window_title_width == 1 ]]; then
  window_title='#{?#{e|>:#{w:window_name},1},…,#{window_name}}'
elif [[ $window_title_width =~ ^[1-9][0-9]*$ ]]; then
  # The trim modifier adds the ellipsis outside its width limit.
  window_title="#{?#{e|>:#{w:window_name},$window_title_width},#{=/#{e|-:$window_title_width,1}/…:window_name},#{window_name}}"
fi
window_label="$window_title$(theme_option window_suffix)"

right_style=""
if [[ $(theme_option right_style) == flat ]]; then
  right_style=flat
fi

# Quote the script directory once; tmux quotes the pane path at redraw time.
script_path="'${SCRIPTS_PATH//\'/\'\\\'\'}'"
pane_path='#{q:pane_current_path}'
netspeed=""
if [[ $(theme_option show_netspeed) == 1 ]]; then
  netspeed="#($script_path/netspeed.sh $right_style)"
fi
cmus_status="#($script_path/music-tmux-statusbar.sh)"
git_status=""
if [[ $(theme_option show_git) != 0 ]]; then
  git_status="#($script_path/git-status.sh $pane_path $right_style)"
fi
wb_git_status=""
if [[ $(theme_option show_wbg) == 1 ]]; then
  wb_git_status="#($script_path/wb-git-status.sh $pane_path)"
fi
window_number="#($script_path/custom-number.sh #I $window_id_style)"
custom_pane="#($script_path/custom-number.sh #P $pane_id_style)"
zoom_number="#($script_path/custom-number.sh #P $zoom_id_style)"
date_and_time="$("$SCRIPTS_PATH/datetime-widget.sh")"
current_path=""
if [[ $(theme_option show_path) == 1 ]]; then
  current_path="#($script_path/path-widget.sh $pane_path $right_style)"
fi
battery_status="#($script_path/battery-widget.sh)"
hostname="#($script_path/hostname-widget.sh)"

#+--- Bars LEFT ---+
# Session name
tmux set -g status-left "#[fg=${THEME[bblack]},bg=${THEME[blue]},bold] #{?client_prefix,󰠠 ,#[dim]󰤂 }#[bold,nodim]#S$hostname "

#+--- Windows ---+
# Focus
tmux set -g window-status-current-format "$RESET#[fg=${THEME[green]},bg=${THEME[bblack]}] #{?#{==:#{pane_current_command},ssh},󰣀 ,$active_terminal_icon $window_space}#[fg=${THEME[foreground]},bold,nodim]$window_number$window_label#[nobold]#{?window_zoomed_flag, $zoom_number, $custom_pane}#{?window_last_flag, , }"
# Unfocused
tmux set -g window-status-format "$RESET#[fg=${THEME[foreground]}] #{?#{==:#{pane_current_command},ssh},󰣀 ,$terminal_icon $window_space}${RESET}$window_number$window_label#[nobold,dim]#{?window_zoomed_flag, $zoom_number, $custom_pane}#[fg=${THEME[yellow]}]#{?window_last_flag,󰁯  , }"

#+--- Bars RIGHT ---+
if [[ $right_style == flat ]]; then
  cpu_status=""
  if [[ $(theme_option show_cpu) == 1 ]]; then
    # tmux-cpu replaces its placeholder in status-right after this theme loads.
    cpu_status="#[default]#[fg=${THEME[solid_background]}#,bg=${THEME[green]}]  #{cpu_percentage} "
  fi
  metrics=""
  if [[ -n $cpu_status || -n $netspeed ]]; then
    metrics_min_width="$(theme_option metrics_min_width)"
    if [[ ! $metrics_min_width =~ ^(0|[1-9][0-9]*)$ ]]; then
      metrics_min_width=120
    fi
    metrics="#{?#{e|>=:#{client_width},$metrics_min_width},$cpu_status$netspeed,}"
  fi
  tmux set -g status-right "$battery_status$cmus_status$current_path$git_status$metrics#[default]$wb_git_status$date_and_time"
else
  tmux set -g status-right "$battery_status$current_path$cmus_status$netspeed$git_status$wb_git_status$date_and_time"
fi
tmux set -g window-status-separator ""
