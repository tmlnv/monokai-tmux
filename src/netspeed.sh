#!/usr/bin/env bash
#<------------------------------Netspeed widget for TMUX------------------------------------>
# author : @tribhuwan-kumar
# email : freakybytes@duck.com
#<------------------------------------------------------------------------------------------>

# Check if enabled
is_netspeed_shown=$(tmux show-option -gqv @monokai-tmux_show_netspeed)
[[ $is_netspeed_shown == 1 ]] || exit 0

# Imports
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/.."
source "$ROOT_DIR/src/themes.sh"
source "$ROOT_DIR/lib/netspeed.sh"

# Get network interface
INTERFACE=$(tmux show-option -gv @monokai-tmux_netspeed_iface 2>/dev/null)
# Show IP address
SHOW_IP=$(tmux show-option -gv @monokai-tmux_netspeed_showip 2>/dev/null)
# Time between refresh
TIME_DIFF=$(tmux show-option -gv @monokai-tmux_netspeed_refresh 2>/dev/null)
TIME_DIFF=${TIME_DIFF:-1}

# Icons
declare -A NET_GLYPHS
NET_GLYPHS[wifi_up]=$'\U000f05a9'    # nf-md-wifi
NET_GLYPHS[wifi_down]=$'\U000f05aa'  # nf-md-wifi_off
NET_GLYPHS[wired_up]=$'\U000f0318'   # nf-md-lan_connect
NET_GLYPHS[wired_down]=$'\U000f0319' # nf-md-lan_disconnect
NET_GLYPHS[traffic_tx]=$'\U000f06f6' # nf-md-upload_network
NET_GLYPHS[traffic_rx]=$'\U000f06f4' # nf-md-download_network
NET_GLYPHS[ip]=$'\U000f0a5f'         # nf-md-ip

# Determine interface if not set
if [[ -z $INTERFACE ]]; then
  INTERFACE=$(find_interface)
  [[ -z $INTERFACE ]] && exit 1
  # Update tmux option for this session
  tmux set-option -g @monokai-tmux_netspeed_iface "$INTERFACE"
fi

# Echo network speed. At most one counter read per accepted sample; redraws
# inside @monokai-tmux_netspeed_refresh reuse the last computed rates.
REFRESH_MS=$(netspeed_refresh_ms "$TIME_DIFF")
read -r RX_RATE TX_RATE < <(netspeed_current_rates "$INTERFACE" "$REFRESH_MS")
RX_RATE=${RX_RATE:-0}
TX_RATE=${TX_RATE:-0}

RX_VALUE=$(readable_format "$RX_RATE" 1)
TX_VALUE=$(readable_format "$TX_RATE" 1)

# Interface icon
if [[ ${INTERFACE} == "en0" ]] || [[ -d /sys/class/net/${INTERFACE}/wireless ]]; then
  IFACE_TYPE="wifi"
else
  IFACE_TYPE="wired"
fi

# Detect interface IPv4 and state
if IPV4_ADDR=$(interface_ipv4 "$INTERFACE"); then
  IFACE_STATUS="up"
else
  IFACE_STATUS="down"
fi

if [[ ${1:-} == flat ]]; then
  OUTPUT="#[default]#[fg=${THEME[solid_background]},bg=${THEME[cyan]},nobold,noitalics,nounderscore,nodim]"
  OUTPUT+=" ${NET_GLYPHS[traffic_rx]} $RX_VALUE ${NET_GLYPHS[traffic_tx]} $TX_VALUE"
  OUTPUT+=" ${NET_GLYPHS[${IFACE_TYPE}_${IFACE_STATUS}]} $INTERFACE "
  if [[ $SHOW_IP -ne 0 && -n $IPV4_ADDR ]]; then
    OUTPUT+="${NET_GLYPHS[ip]} $IPV4_ADDR "
  fi
  printf '%s\n' "$OUTPUT"
else
  interface_color=${THEME[foreground]}
  if [[ $IFACE_STATUS == down ]]; then
    interface_color=${THEME[red]}
  fi
  OUTPUT="${RESET}░ #[fg=${THEME[bgreen]}]${NET_GLYPHS[traffic_rx]} #[fg=${THEME[foreground]}]$RX_VALUE"
  OUTPUT+=" #[fg=${THEME[bblue]}]${NET_GLYPHS[traffic_tx]} #[fg=${THEME[foreground]}]$TX_VALUE"
  OUTPUT+=" #[fg=$interface_color]${NET_GLYPHS[${IFACE_TYPE}_${IFACE_STATUS}]} #[dim]$INTERFACE "
  if [[ $SHOW_IP -ne 0 && -n $IPV4_ADDR ]]; then
    OUTPUT+="#[fg=${THEME[foreground]}]${NET_GLYPHS[ip]} $IPV4_ADDR "
  fi
  printf '%s\n' "$OUTPUT"
fi
