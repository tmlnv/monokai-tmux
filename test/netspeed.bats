#!/usr/bin/env bats

setup() {
  if [[ $(uname) == "Darwin" ]]; then
    HOMEBREW_PREFIX=$(brew --prefix)
    load "${HOMEBREW_PREFIX}/lib/bats-mock/stub.bash"
  else
    load /usr/lib/bats-mock/stub.bash
  fi
  # shellcheck source=lib/netspeed.sh
  source "${BATS_TEST_DIRNAME}/../lib/netspeed.sh"

  # macOS stubs
  if [[ $(uname) == "Darwin" ]]; then
    stub route \
      "get default : echo -e '    gateway: 192.168.0.1\n  interface: en0\n      flags: <UP,GATEWAY,DONE,STATIC,PRCLONING,GLOBAL>'" \
      "get default : echo -e '    gateway: 192.168.1.1\n  interface: en1\n      flags: <UP,GATEWAY,DONE,STATIC,PRCLONING,GLOBAL>'" \
      "get default : echo -e '    gateway: 10.23.45.67\n  interface: utun4\n      flags: <UP,GATEWAY,DONE,STATIC,PRCLONING,GLOBAL>'"
    stub ipconfig \
      "getifaddr en0 : echo 172.17.0.2"
    stub netstat \
      "-ib : echo -e 'en0        1500  <Link#15>   49:2f:d3:60:03:33 79545944     0 67521187295 39466094     0 14135888609     0\nen0        1500  fake-host. fe80:f::123:beef: 79545944     - 67521187295 39466094     - 14135888609     -'"
  elif [[ $(uname) == "Linux" ]]; then
    stub ip \
      "addr show dev eth0 : echo -e '18: eth0@if19: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 65535 qdisc noqueue state UP group default\n    link/ether 49:2f:d3:60:03:33 brd ff:ff:ff:ff:ff:ff link-netnsid 0\n    inet 172.17.0.2/16 brd 172.17.255.255 scope global eth0\n       valid_lft forever preferred_lft forever\n    inet6 fe80::b576:50dc:d0a6:8d9a/64 scope link\n       valid_lft forever preferred_lft forever'"
    stub ifconfig \
      "eth0 : echo -e 'eth0: flags=4163<UP,BROADCAST,RUNNING,MULTICAST>  mtu 65535\n        inet 172.17.0.2  netmask 255.255.0.0  broadcast 172.17.255.255\n        inet6 fe80::b576:50dc:d0a6:8d9a prefixlen 64  scopeid 0x20<link>\n        ether 49:2f:d3:60:03:33  txqueuelen 0  (Ethernet)\n        RX packets 3609  bytes 11565908 (11.0 MiB)\n        RX errors 0  dropped 0  overruns 0  frame 0\n        TX packets 2716  bytes 182918 (178.6 KiB)\n        TX errors 0  dropped 0 overruns 0  carrier 0  collisions 0'"
  fi
}

teardown() {
  if [[ $(uname) == "Darwin" ]]; then
    run unstub route
    run unstub ipconfig
    run unstub netstat
  elif [[ $(uname) == "Linux" ]]; then
    run unstub ip
    run unstub ifconfig
  fi
}

@test "Test get_bytes (macOS)" {
  # Skip test if not on macOS
  if [[ $(uname) != "Darwin" ]]; then
    skip
  fi
  run get_bytes en0
  [[ $output == "67521187295 14135888609" ]]
}

@test "Test readable_format" {
  run readable_format 1024
  [[ $output == "1.0KB/s" ]]
  run readable_format 1048576
  [[ $output == "1.0MB/s" ]]
  run readable_format 34829287
  [[ $output == "33.2MB/s" ]]
}

@test "Test readable_format with delay" {
  run readable_format 34829287 1.0
  [[ $output == "33.2MB/s" ]]
  run readable_format 19578465 3
  [[ $output == "6.2MB/s" ]]
  run readable_format 29584754 2.5
  [[ $output == "11.2MB/s" ]]
}

@test "Test find_interface (macOS)" {
  # Skip test if not on macOS
  if [[ $(uname) != "Darwin" ]]; then
    skip
  fi

  # en0 wifi
  run find_interface
  [[ $output == "en0" ]]
  # en1 wired
  run find_interface
  [[ $output == "en1" ]]
  # utun4 vpn
  run find_interface
  [[ $output == "en0" ]] # should fallback to en0
}

@test "Test interface_ipv4 (Linux)" {
  # Skip test if not on Linux
  if [[ $(uname) != "Linux" ]]; then
    skip
  fi

  # Test docker local IP
  run interface_ipv4 eth0
  [[ $output == "172.17.0.2" ]]
  [[ $status == 0 ]]

  # Test non-existing interface
  run interface_ipv4 eth69
  [[ $output == "" ]]
  [[ $status == 1 ]]
}

@test "Test interface_ipv4 (macOS)" {
  # Skip test if not on Linux
  if [[ $(uname) != "Darwin" ]]; then
    skip
  fi

  # Test docker local IP
  run interface_ipv4 en0
  [[ $output == "172.17.0.2" ]]
  [[ $status == 0 ]]

  # Test non-existing interface
  run interface_ipv4 en69
  [[ $output == "" ]]
  [[ $status == 1 ]]
}

@test "Test netspeed_refresh_ms keeps fractional seconds" {
  run netspeed_refresh_ms 1
  [[ $output == "1000" ]]
  run netspeed_refresh_ms 0.5
  [[ $output == "500" ]]
  run netspeed_refresh_ms 2.5
  [[ $output == "2500" ]]
  run netspeed_refresh_ms 0
  [[ $output == "0" ]]
  run netspeed_refresh_ms ""
  [[ $output == "1000" ]]
  run netspeed_refresh_ms not-a-number
  [[ $output == "1000" ]]
}

@test "Test netspeed samples once per interval and reuses cached rates" {
  local tmp="${BATS_TEST_TMPDIR:-$(mktemp -d)}"
  local calls
  mkdir -p "$tmp"
  calls="$tmp/calls"
  : > "$calls"
  export TEST_STATE_DIR="$tmp/server-a"
  mkdir -p "$TEST_STATE_DIR"

  # Deterministic counters and clock; no network or sleep. The state
  # functions stand in for server-local tmux user options.
  get_bytes() {
    printf 'call\n' >> "$calls"
    printf '%s %s\n' "$TEST_RX" "$TEST_TX"
  }
  netspeed_now_ms() {
    printf '%s\n' "$TEST_NOW"
  }
  netspeed_state_get() {
    local file="$TEST_STATE_DIR/${1//[^A-Za-z0-9_]/_}"
    cat "$file" 2>/dev/null || true
  }
  netspeed_state_set() {
    local file="$TEST_STATE_DIR/${1//[^A-Za-z0-9_]/_}"
    printf '%s\n' "$2" > "$file"
  }

  # First sample is a baseline and reports no measured rate.
  TEST_NOW=100000
  TEST_RX=1000
  TEST_TX=500
  run netspeed_current_rates eth0.1 1000
  [[ $output == "0 0" ]]
  [[ $(grep -c '^' "$calls") -eq 1 ]]

  # Another interface on the same server has its own baseline.
  run netspeed_current_rates eth0_1 1000
  [[ $output == "0 0" ]]
  [[ $(grep -c '^' "$calls") -eq 2 ]]

  # A full interval produces a real rate: 1024 bytes over 1 second.
  TEST_NOW=101000
  TEST_RX=2024
  TEST_TX=1524
  run netspeed_current_rates eth0.1 1000
  [[ $output == "1024 1024" ]]
  [[ $(grep -c '^' "$calls") -eq 3 ]]

  # eth0_1 is measured against its own counters, not eth0.1's.
  TEST_RX=5000
  TEST_TX=5000
  run netspeed_current_rates eth0_1 1000
  [[ $output == "4000 4500" ]]
  [[ $(grep -c '^' "$calls") -eq 4 ]]

  # Redraw before the minimum interval reuses the cached rate.
  TEST_NOW=101500
  TEST_RX=999999
  TEST_TX=999999
  run netspeed_current_rates eth0.1 1000
  [[ $output == "1024 1024" ]]
  [[ $(grep -c '^' "$calls") -eq 4 ]]

  # The same timestamp is not a new sample either.
  TEST_NOW=101000
  TEST_RX=888888
  TEST_TX=888888
  run netspeed_current_rates eth0.1 1000
  [[ $output == "1024 1024" ]]
  [[ $(grep -c '^' "$calls") -eq 4 ]]

  # A counter reset reports zero and becomes the next baseline.
  TEST_NOW=103000
  TEST_RX=1000
  TEST_TX=1524
  run netspeed_current_rates eth0.1 1000
  [[ $output == "0 0" ]]
  [[ $(grep -c '^' "$calls") -eq 5 ]]

  TEST_NOW=104000
  TEST_RX=2024
  TEST_TX=2548
  run netspeed_current_rates eth0.1 1000
  [[ $output == "1024 1024" ]]
  [[ $(grep -c '^' "$calls") -eq 6 ]]

  # A different tmux server has different options and starts fresh.
  export TEST_STATE_DIR="$tmp/server-b"
  mkdir -p "$TEST_STATE_DIR"
  TEST_NOW=105000
  TEST_RX=999999
  TEST_TX=999999
  run netspeed_current_rates eth0.1 1000
  [[ $output == "0 0" ]]
  [[ $(grep -c '^' "$calls") -eq 7 ]]
}

@test "Test netspeed backwards clock starts a fresh baseline" {
  local tmp="${BATS_TEST_TMPDIR:-$(mktemp -d)}"
  local calls
  mkdir -p "$tmp"
  calls="$tmp/calls"
  : > "$calls"
  export TEST_STATE_DIR="$tmp/server"
  mkdir -p "$TEST_STATE_DIR"

  get_bytes() {
    printf 'call\n' >> "$calls"
    printf '%s %s\n' "$TEST_RX" "$TEST_TX"
  }
  netspeed_now_ms() {
    printf '%s\n' "$TEST_NOW"
  }
  netspeed_state_get() {
    local file="$TEST_STATE_DIR/${1//[^A-Za-z0-9_]/_}"
    cat "$file" 2>/dev/null || true
  }
  netspeed_state_set() {
    local file="$TEST_STATE_DIR/${1//[^A-Za-z0-9_]/_}"
    printf '%s\n' "$2" > "$file"
  }

  TEST_NOW=200000
  TEST_RX=1000
  TEST_TX=1000
  run netspeed_current_rates eth0 1000
  [[ $output == "0 0" ]]

  TEST_NOW=201000
  TEST_RX=2024
  TEST_TX=2024
  run netspeed_current_rates eth0 1000
  [[ $output == "1024 1024" ]]
  [[ $(grep -c '^' "$calls") -eq 2 ]]

  # Clock moved backwards: read once, use as baseline, do not report a spike.
  TEST_NOW=100000
  TEST_RX=9000
  TEST_TX=9000
  run netspeed_current_rates eth0 1000
  [[ $output == "0 0" ]]
  [[ $(grep -c '^' "$calls") -eq 3 ]]

  TEST_NOW=101000
  TEST_RX=10024
  TEST_TX=10024
  run netspeed_current_rates eth0 1000
  [[ $output == "1024 1024" ]]
  [[ $(grep -c '^' "$calls") -eq 4 ]]
}
