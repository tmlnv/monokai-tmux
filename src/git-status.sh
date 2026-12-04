#!/usr/bin/env bash

# Git status is enabled by default; only an explicit 0 turns it off.
is_git_shown="$(tmux show-option -gqv @monokai-tmux_show_git)"
if [[ $is_git_shown == 0 ]]; then
  exit 0
fi

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$CURRENT_DIR/themes.sh"

TARGET_DIR="${1:-.}"
RIGHT_STYLE="${2:-}"

cd -- "$TARGET_DIR" 2>/dev/null || exit 1

# Render nothing for directories that are not Git worktrees (including bare
# repositories and missing directories).
if [[ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" != "true" ]]; then
  exit 0
fi

# Never touch the network and never take an optional index lock.
export GIT_OPTIONAL_LOCKS=0 GIT_NO_LAZY_FETCH=1

BRANCH=""
OID=""
UPSTREAM=""
AHEAD=0
BEHIND=0
is_detached=0
is_unborn=0
CHANGED_FILES=0
UNTRACKED_FILES=0

while IFS= read -r line; do
  case "$line" in
  "# branch.oid "*)
    OID="${line#\# branch.oid }"
    [[ $OID == "(initial)" ]] && is_unborn=1
    ;;
  "# branch.head "*)
    branch_head="${line#\# branch.head }"
    if [[ $branch_head == "(detached)" ]]; then
      is_detached=1
    else
      BRANCH="$branch_head"
    fi
    ;;
  "# branch.upstream "*)
    UPSTREAM="${line#\# branch.upstream }"
    ;;
  "# branch.ab "*)
    ahead_behind="${line#\# branch.ab }"
    AHEAD="${ahead_behind%% *}"
    AHEAD="${AHEAD#+}"
    BEHIND="${ahead_behind##* }"
    BEHIND="${BEHIND#-}"
    ;;
  "? "*)
    UNTRACKED_FILES=$((UNTRACKED_FILES + 1))
    ;;
  [12u]" "*)
    xy="${line:2:2}"
    if [[ ${xy:0:1} != "." || ${xy:1:1} != "." ]]; then
      CHANGED_FILES=$((CHANGED_FILES + 1))
    fi
    ;;
  esac
done < <(git status --porcelain=v2 --branch --untracked-files=normal 2>/dev/null)

if [[ $is_detached -eq 1 ]]; then
  BRANCH="(detached ${OID:0:7})"
fi

# A worktree always has a branch, even when the branch is unborn. If Git
# somehow reports neither, stay silent rather than printing a stray icon.
if [[ -z $BRANCH ]]; then
  exit 0
fi

# Truncate only the rendered name; all lookups above use Git's full ref.
BRANCH_DISPLAY="$BRANCH"
if [[ ${#BRANCH_DISPLAY} -gt 25 ]]; then
  BRANCH_DISPLAY="${BRANCH_DISPLAY:0:25}…"
fi
# The branch is inserted into a tmux format string, so a literal # must be
# escaped to keep it from being interpreted as a format.
BRANCH_DISPLAY="${BRANCH_DISPLAY//#/##}"

INSERTIONS=0
DELETIONS=0
if [[ $CHANGED_FILES -gt 0 ]]; then
  if [[ $is_unborn -eq 1 ]]; then
    DIFF_STATS="$(git diff --cached --numstat --no-ext-diff --no-textconv 2>/dev/null)"
  else
    DIFF_STATS="$(git diff HEAD --numstat --no-ext-diff --no-textconv 2>/dev/null)"
  fi
  while IFS=$'\t' read -r added removed _path; do
    [[ $added =~ ^[0-9]+$ ]] && INSERTIONS=$((INSERTIONS + added))
    [[ $removed =~ ^[0-9]+$ ]] && DELETIONS=$((DELETIONS + removed))
  done <<<"$DIFF_STATS"
fi

STATUS_CHANGED=""
STATUS_INSERTIONS=""
STATUS_DELETIONS=""
STATUS_UNTRACKED=""

if [[ $CHANGED_FILES -gt 0 ]]; then
  STATUS_CHANGED="${RESET}#[fg=${THEME[yellow]},bg=${THEME[background]},bold] ${CHANGED_FILES} "
fi

if [[ $INSERTIONS -gt 0 ]]; then
  STATUS_INSERTIONS="${RESET}#[fg=${THEME[green]},bg=${THEME[background]},bold] ${INSERTIONS} "
fi

if [[ $DELETIONS -gt 0 ]]; then
  STATUS_DELETIONS="${RESET}#[fg=${THEME[red]},bg=${THEME[background]},bold] ${DELETIONS} "
fi

if [[ $UNTRACKED_FILES -gt 0 ]]; then
  STATUS_UNTRACKED="${RESET}#[fg=${THEME[black]},bg=${THEME[background]},bold] ${UNTRACKED_FILES} "
fi

# Compare against the locally cached upstream ref. No fetch is performed.
if [[ $CHANGED_FILES -gt 0 || $UNTRACKED_FILES -gt 0 ]]; then
  SYNC_COLOR="${THEME[bred]}"
  SYNC_ICON="󱓎"
elif [[ -n $UPSTREAM && $BEHIND -gt 0 ]]; then
  SYNC_COLOR="${THEME[magenta]}"
  SYNC_ICON="󰛀"
elif [[ -n $UPSTREAM && $AHEAD -gt 0 ]]; then
  SYNC_COLOR="${THEME[red]}"
  SYNC_ICON="󰛃"
else
  SYNC_COLOR="${THEME[green]}"
  SYNC_ICON=""
fi

if [[ $RIGHT_STYLE == "flat" ]]; then
  FLAT_BADGE="#[fg=${THEME[solid_background]},bg=${THEME[cyan]},bold] ${SYNC_ICON} "
  FLAT_BODY="#[fg=${THEME[foreground]},bg=${THEME[black]},nobold]${BRANCH_DISPLAY} "
  FLAT_STATUS=""
  if [[ $CHANGED_FILES -gt 0 ]]; then
    FLAT_STATUS+="#[fg=${THEME[yellow]},bg=${THEME[black]},bold] ${CHANGED_FILES} "
  fi
  if [[ $INSERTIONS -gt 0 ]]; then
    FLAT_STATUS+="#[fg=${THEME[green]},bg=${THEME[black]},bold] ${INSERTIONS} "
  fi
  if [[ $DELETIONS -gt 0 ]]; then
    FLAT_STATUS+="#[fg=${THEME[red]},bg=${THEME[black]},bold] ${DELETIONS} "
  fi
  if [[ $UNTRACKED_FILES -gt 0 ]]; then
    FLAT_STATUS+="#[fg=${THEME[bblack]},bg=${THEME[black]},bold] ${UNTRACKED_FILES} "
  fi
  printf '#[default]%s%s%s%s\n' "$FLAT_BADGE" "$FLAT_BODY" "$FLAT_STATUS" "$RESET"
  exit 0
fi

echo "$RESET#[bg=${THEME[background]},fg=${SYNC_COLOR},bold]▒ ${SYNC_ICON} $RESET$BRANCH_DISPLAY $STATUS_CHANGED$STATUS_INSERTIONS$STATUS_DELETIONS$STATUS_UNTRACKED"
