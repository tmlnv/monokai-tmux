#!/usr/bin/env bats

REAL_GIT="$(command -v git)"
ORIGINAL_PATH="$PATH"

setup() {
  TEST_TMP="${BATS_TEST_TMPDIR:-$(mktemp -d)}"
  TEST_BIN="$TEST_TMP/bin"
  mkdir -p "$TEST_BIN" "$TEST_TMP/home"

  export HOME="$TEST_TMP/home"
  export PATH="$TEST_BIN:$ORIGINAL_PATH"
  export GIT_NETWORK_LOG="$TEST_TMP/git-network.log"
  export API_LOG="$TEST_TMP/api.log"

  cat > "$TEST_BIN/git" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
  case "\$arg" in
    fetch|pull|push)
      printf '%s\n' "\$*" >> "\${GIT_NETWORK_LOG:-/dev/null}"
      exit 1
      ;;
  esac
done
exec "$REAL_GIT" "\$@"
EOF
  chmod +x "$TEST_BIN/git"

  cat > "$TEST_BIN/tmux" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  show-option)
    case "${3:-}" in
      @monokai-tmux_show_git) printf '%s\n' "${TEST_SHOW_GIT:-}" ;;
      @monokai-tmux_show_wbg) printf '%s\n' "${TEST_SHOW_WBG:-}" ;;
      @monokai-tmux_theme) printf '%s\n' "${TEST_THEME:-}" ;;
      @monokai-tmux_transparent) printf '%s\n' "${TEST_TRANSPARENT:-}" ;;
      *) printf '\n' ;;
    esac
    ;;
  display)
    printf '%s\n' "${TEST_STATUS_INTERVAL:-20}"
    ;;
esac
EOF
  chmod +x "$TEST_BIN/tmux"

  cat > "$TEST_BIN/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >> "${API_LOG:-/dev/null}"
exit 1
EOF
  chmod +x "$TEST_BIN/gh"

  cat > "$TEST_BIN/glab" <<'EOF'
#!/usr/bin/env bash
printf 'glab %s\n' "$*" >> "${API_LOG:-/dev/null}"
exit 1
EOF
  chmod +x "$TEST_BIN/glab"

  cat > "$TEST_BIN/brew" <<EOF
#!/usr/bin/env bash
printf '%s\n' "$TEST_TMP/homebrew"
EOF
  chmod +x "$TEST_BIN/brew"

  unset TEST_SHOW_GIT TEST_SHOW_WBG TEST_THEME TEST_TRANSPARENT TEST_STATUS_INTERVAL
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
  SCRIPT="$BATS_TEST_DIRNAME/../src/git-status.sh"
  WB_SCRIPT="$BATS_TEST_DIRNAME/../src/wb-git-status.sh"
}

init_repo() {
  local dir="$1"
  mkdir -p "$dir"
  git -C "$dir" init -q
  git -C "$dir" config user.email "test@example.com"
  git -C "$dir" config user.name "Test User"
  printf 'one\n' > "$dir/file.txt"
  git -C "$dir" add file.txt
  git -C "$dir" commit -qm initial
  git -C "$dir" symbolic-ref --short HEAD
}

assert_no_network() {
  [[ ! -s "$GIT_NETWORK_LOG" ]]
}

assert_no_api() {
  [[ ! -s "$API_LOG" ]]
}

@test "clean repository with no upstream renders locally without fetching" {
  local repo="$TEST_TMP/clean repo"
  local branch
  branch="$(init_repo "$repo")"

  run bash "$SCRIPT" "$repo"

  [ "$status" -eq 0 ]
  [[ $output == *"$branch"* ]]
  [[ $output == *"#A6E22E"* ]]
  [[ $output == *"▒"* ]]
  assert_no_network
}

@test "diverged upstream is read from local tracking refs without fetching" {
  local repo="$TEST_TMP/diverged"
  local branch base tree upstream
  branch="$(init_repo "$repo")"

  git -C "$repo" remote add origin "$TEST_TMP/remote.git"
  git -C "$repo" update-ref "refs/remotes/origin/$branch" "$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" config "branch.$branch.remote" origin
  git -C "$repo" config "branch.$branch.merge" "refs/heads/$branch"

  printf 'local\n' >> "$repo/file.txt"
  git -C "$repo" commit -qam local
  base="$(git -C "$repo" rev-parse HEAD~1)"
  tree="$(git -C "$repo" rev-parse "$base^{tree}")"
  upstream="$(printf 'remote\n' | git -C "$repo" commit-tree "$tree" -p "$base")"
  git -C "$repo" update-ref "refs/remotes/origin/$branch" "$upstream"

  run bash "$SCRIPT" "$repo"

  [ "$status" -eq 0 ]
  [[ $output == *"$branch"* ]]
  [[ $output == *"#AE81FF"* ]]
  [[ $output == *"󰛀"* ]]
  assert_no_network
}

@test "dirty, staged, and untracked files are counted" {
  local repo="$TEST_TMP/dirty"
  local branch
  branch="$(init_repo "$repo")"

  printf 'two\n' >> "$repo/file.txt"
  printf 'new\n' > "$repo/staged.txt"
  git -C "$repo" add staged.txt
  printf 'other\n' > "$repo/untracked.txt"

  run bash "$SCRIPT" "$repo"

  [ "$status" -eq 0 ]
  [[ $output == *"$branch"* ]]
  [[ $output == *"#F92672"* ]]
  [[ $output == *" 2"* ]]
  [[ $output == *" 2"* ]]
  [[ $output == *" 1"* ]]
  assert_no_network
}

@test "non-worktree directories render nothing" {
  local plain="$TEST_TMP/plain"
  mkdir -p "$plain"

  run bash "$SCRIPT" "$plain"
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  local bare="$TEST_TMP/bare.git"
  git init -q --bare "$bare"

  run bash "$SCRIPT" "$bare"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "explicit show_git=0 disables the widget" {
  local repo="$TEST_TMP/disabled"
  init_repo "$repo" >/dev/null

  run env TEST_SHOW_GIT=0 bash "$SCRIPT" "$repo"

  [ "$status" -eq 0 ]
  [ -z "$output" ]
  assert_no_network
}

@test "flat style joins a cyan badge to a black body without unstyled gaps" {
  local repo="$TEST_TMP/flat repo"
  local branch
  branch="$(init_repo "$repo")"

  run bash "$SCRIPT" "$repo" flat

  [ "$status" -eq 0 ]
  [[ ${output:0:10} == "#[default]" ]]
  [[ $output == *"fg=#272822,bg=#66D9EF"* ]]
  [[ $output == *"fg=#F8F8F2,bg=#49483E"* ]]
  [[ $output == *"bg=#49483E"*"bg=#272822"* ]]
  [[ $output == *"$branch"* ]]
  [[ $output != *"▒"* ]]
  [[ ${output: -1} == "]" ]]
  assert_no_network
}

@test "repositories and linked worktrees with spaces in the path render" {
  local repo="$TEST_TMP/repo with spaces"
  local branch wt
  branch="$(init_repo "$repo")"

  run bash "$SCRIPT" "$repo"
  [ "$status" -eq 0 ]
  [[ $output == *"$branch"* ]]

  wt="$TEST_TMP/linked worktree"
  git -C "$repo" worktree add -q -b worktree-branch "$wt"

  run bash "$SCRIPT" "$wt"
  [ "$status" -eq 0 ]
  [[ $output == *"worktree-branch"* ]]
  assert_no_network
}

@test "long branch names are truncated without breaking sync lookups" {
  local repo="$TEST_TMP/long"
  local branch
  init_repo "$repo" >/dev/null
  branch="feature/$(printf 'x%.0s' {1..40})"
  git -C "$repo" checkout -q -b "$branch"

  git -C "$repo" remote add origin "$TEST_TMP/long-remote.git"
  git -C "$repo" update-ref "refs/remotes/origin/$branch" "$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" config "branch.$branch.remote" origin
  git -C "$repo" config "branch.$branch.merge" "refs/heads/$branch"
  printf 'local\n' >> "$repo/file.txt"
  git -C "$repo" commit -qam local

  run bash "$SCRIPT" "$repo"

  [ "$status" -eq 0 ]
  [[ $output == *"${branch:0:25}…"* ]]
  [[ $output != *"$branch"* ]]
  [[ $output == *"󰛃"* ]]
  assert_no_network
}

@test "branch names cannot inject tmux formats" {
  local repo="$TEST_TMP/hash"
  init_repo "$repo" >/dev/null
  git -C "$repo" checkout -q -b 'feat#1'

  run bash "$SCRIPT" "$repo"

  [ "$status" -eq 0 ]
  [[ $output == *"feat##1"* ]]
  assert_no_network
}

@test "detached HEAD renders a readable label" {
  local repo="$TEST_TMP/detached"
  local sha
  init_repo "$repo" >/dev/null
  git -C "$repo" checkout -q --detach HEAD
  sha="$(git -C "$repo" rev-parse --short=7 HEAD)"

  run bash "$SCRIPT" "$repo"

  [ "$status" -eq 0 ]
  [[ $output == *"(detached $sha)"* ]]
  assert_no_network
}

@test "unborn branch renders without a HEAD lookup" {
  local repo="$TEST_TMP/unborn"
  local branch
  mkdir -p "$repo"
  git -C "$repo" init -q
  branch="$(git -C "$repo" symbolic-ref --short HEAD)"

  run bash "$SCRIPT" "$repo"

  [ "$status" -eq 0 ]
  [[ $output == *"$branch"* ]]
  [[ $output == *"#A6E22E"* ]]
  assert_no_network
}

@test "web Git polling is off unless show_wbg is exactly 1" {
  local repo="$TEST_TMP/web"
  init_repo "$repo" >/dev/null

  run env TEST_SHOW_WBG= bash "$WB_SCRIPT" "$repo"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  assert_no_api

  run env TEST_SHOW_WBG=0 bash "$WB_SCRIPT" "$repo"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  assert_no_api

  run env TEST_SHOW_WBG=1 bash "$WB_SCRIPT" "$repo"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  assert_no_api

  local plain="$TEST_TMP/plain-web"
  mkdir -p "$plain"
  run env TEST_SHOW_WBG=1 bash "$WB_SCRIPT" "$plain"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  assert_no_api
  assert_no_network
}
