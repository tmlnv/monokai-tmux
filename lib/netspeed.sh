#!/usr/bin/env bash

# Get network transmit data
function get_bytes() {
  local interface="$1"
  if [[ "$(uname)" == "Linux" ]]; then
    awk -v interface="$interface" '$1 == interface ":" {print $2, $10}' /proc/net/dev
  elif [[ "$(uname)" == "Darwin" ]]; then
    netstat -ib | awk -v interface="$interface" '/^'"${interface}"'/ {print $7, $10}' | head -n1
  else
    # Unsupported operating system
    exit 1
  fi
}

# Convert into readable format
function readable_format() {
  local bytes=$1
  local secs=${2:-1}

  if [[ $bytes -lt 1048576 ]]; then
    echo "$(bc -l <<<"scale=1; $bytes / 1024 / $secs")KB/s"
  else
    echo "$(bc -l <<<"scale=1; $bytes / 1048576 / $secs")MB/s"
  fi
}

# Auto-determine interface
function find_interface() {
  local interface
  if [[ $(uname) == "Linux" ]]; then
    interface=$(awk '$2 == 00000000 {print $1}' /proc/net/route)
  elif [[ $(uname) == "Darwin" ]]; then
    interface=$(route get default 2>/dev/null | grep interface | awk '{print $2}')
    # If VPN, fallback to en0
    [[ ${interface:0:4} == "utun" ]] && interface="en0"
  fi
  echo "$interface"
}

# Timestamp in milliseconds for sub-second sampling intervals. Use a
# monotonic clock when available so wall-clock jumps do not create spikes.
function netspeed_now_ms() {
  local now
  if command -v perl >/dev/null 2>&1; then
    now=$(perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC \
      -e 'printf "%.0f\n", clock_gettime(CLOCK_MONOTONIC) * 1000' 2>/dev/null) || now=""
    if [[ $now =~ ^[0-9]+$ ]]; then
      printf '%s\n' "$now"
      return 0
    fi
    now=$(perl -MTime::HiRes=time -e 'printf "%.0f\n", time * 1000' 2>/dev/null) || now=""
    if [[ $now =~ ^[0-9]+$ ]]; then
      printf '%s\n' "$now"
      return 0
    fi
  fi
  # GNU date supports milliseconds; BSD date fails the numeric check.
  now=$(date +%s%3N 2>/dev/null) || now=""
  if [[ $now =~ ^[0-9]+$ ]]; then
    printf '%s\n' "$now"
    return 0
  fi
  printf '%s000\n' "$(date +%s)"
}

# Convert the refresh option (seconds, fractional allowed) to milliseconds.
function netspeed_refresh_ms() {
  local value="${1:-1}"
  if [[ ! $value =~ ^([0-9]+([.][0-9]*)?|[.][0-9]+)$ ]]; then
    value=1
  fi
  awk -v value="$value" 'BEGIN { printf "%d\n", (value * 1000) + 0.5 }'
}

# One server-local tmux user option per interface. tmux replaces the whole
# value atomically, so concurrent writers leave a complete sample.
function netspeed_state_option() {
  local LC_ALL=C interface="$1" key="" char escaped i
  # Keep punctuation distinct even in interface names that look like escapes.
  for ((i = 0; i < ${#interface}; i++)); do
    char=${interface:i:1}
    if [[ $char == [A-Za-z0-9] ]]; then
      key+=$char
    else
      printf -v escaped '_%02x' "'$char"
      key+=$escaped
    fi
  done
  printf '@monokai-tmux_netspeed_state_%s' "$key"
}

function netspeed_state_get() {
  tmux show-option -gqv "$1" 2>/dev/null || true
}

function netspeed_state_set() {
  tmux set-option -gq "$1" "$2" >/dev/null 2>&1 || true
}

# Return "rx_rate tx_rate" in bytes per second, reading the counters at most
# once and only when a new sample is accepted. refresh_ms is the minimum
# sampling interval; earlier calls reuse the cached rates. The state record is
# "<timestamp_ms> <rx> <tx> <rx_rate> <tx_rate>".
function netspeed_current_rates() {
  local interface="$1"
  local refresh_ms="${2:-1000}"
  local option state now_ms elapsed rx tx
  local prev_ts="" prev_rx="" prev_tx="" prev_rx_rate=0 prev_tx_rate=0
  local rx_rate=0 tx_rate=0 is_fresh=0

  [[ $refresh_ms =~ ^[0-9]+$ ]] || refresh_ms=1000

  option="$(netspeed_state_option "$interface")"
  state="$(netspeed_state_get "$option" 2>/dev/null)" || state=""
  if [[ -n $state ]]; then
    read -r prev_ts prev_rx prev_tx prev_rx_rate prev_tx_rate <<<"$state" || true
  fi
  if [[ ! $prev_ts =~ ^[0-9]+$ ]] || [[ ! $prev_rx =~ ^[0-9]+$ ]] || [[ ! $prev_tx =~ ^[0-9]+$ ]]; then
    is_fresh=1
    prev_ts=0
    prev_rx=0
    prev_tx=0
  fi
  [[ $prev_rx_rate =~ ^[0-9]+$ ]] || prev_rx_rate=0
  [[ $prev_tx_rate =~ ^[0-9]+$ ]] || prev_tx_rate=0

  now_ms="$(netspeed_now_ms)"
  [[ $now_ms =~ ^[0-9]+$ ]] || now_ms=0

  if [[ $is_fresh -eq 0 ]]; then
    elapsed=$((now_ms - prev_ts))
    if [[ $elapsed -eq 0 ]] || [[ $elapsed -gt 0 && $elapsed -lt $refresh_ms ]]; then
      printf '%s %s\n' "$prev_rx_rate" "$prev_tx_rate"
      return 0
    fi
    # A backwards clock (or a monotonic clock reset after reboot) cannot be
    # measured against the old timestamp; start a fresh baseline instead.
    if [[ $elapsed -lt 0 ]]; then
      is_fresh=1
    fi
  fi

  read -r rx tx < <(get_bytes "$interface") 2>/dev/null || true
  if [[ ! $rx =~ ^[0-9]+$ ]] || [[ ! $tx =~ ^[0-9]+$ ]]; then
    if [[ $is_fresh -eq 0 ]]; then
      printf '%s %s\n' "$prev_rx_rate" "$prev_tx_rate"
    else
      printf '0 0\n'
    fi
    return 0
  fi

  if [[ $is_fresh -eq 0 ]]; then
    # A counter that went backwards was reset; report zero rather than a
    # bogus spike and use the new value as the next baseline.
    if [[ $rx -ge $prev_rx ]]; then
      rx_rate=$(((rx - prev_rx) * 1000 / elapsed))
    fi
    if [[ $tx -ge $prev_tx ]]; then
      tx_rate=$(((tx - prev_tx) * 1000 / elapsed))
    fi
  fi

  netspeed_state_set "$option" "$now_ms $rx $tx $rx_rate $tx_rate"
  printf '%s %s\n' "$rx_rate" "$tx_rate"
}

# Detect interface IPv4 and status
function interface_ipv4() {
  local interface="$1"
  local ipv4_addr
  local status="up" # Default assumption
  if [[ $(uname) == "Darwin" ]]; then
    # Check for an IPv4 on macOS
    ipv4_addr=$(ipconfig getifaddr "$interface")
    [[ -z $ipv4_addr ]] && status="down"
  elif [[ $(uname) == "Linux" ]]; then
    # Use 'ip' command to check for IPv4 address
    if command -v ip >/dev/null 2>&1; then
      ipv4_addr=$(ip addr show dev "$interface" 2>/dev/null | grep "inet\b" | awk '{sub("/.*", "", $2); print $2}')
      [[ -z $ipv4_addr ]] && status="down"
    # Use 'ifconfig' command to check for IPv4 address
    elif command -v ifconfig >/dev/null 2>&1; then
      ipv4_addr=$(ifconfig "$interface" 2>/dev/null | grep "inet\b" | awk '{print $2}')
      [[ -z $ipv4_addr ]] && status="down"
    # Fallback to operstate on Linux
    elif [[ $(cat "/sys/class/net/$interface/operstate" 2>/dev/null) != "up" ]]; then
      status="down"
    fi
  fi
  echo "$ipv4_addr"
  [[ $status == "up" ]] && return 0 || return 1
}
