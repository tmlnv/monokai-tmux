#!/usr/bin/env bash

# GitHub/GitLab API polling is opt-in. Anything other than 1 means the
# widget is not invoked at all.
is_web_git_shown="$(tmux show-option -gqv @monokai-tmux_show_wbg)"
if [[ $is_web_git_shown != 1 ]]; then
  exit 0
fi

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$CURRENT_DIR/../lib/coreutils-compat.sh"
source "$CURRENT_DIR/themes.sh"

TARGET_DIR="${1:-.}"
cd -- "$TARGET_DIR" 2>/dev/null || exit 1

# This widget only makes sense inside a Git worktree.
if [[ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" != "true" ]]; then
  exit 0
fi

BRANCH="$(git symbolic-ref --short -q HEAD 2>/dev/null)"
if [[ -z $BRANCH ]]; then
  BRANCH="$(git rev-parse --short HEAD 2>/dev/null)"
fi
if [[ -z $BRANCH ]]; then
  exit 0
fi

# Do not assume the remote is named origin.
REMOTE_URL="$(git config --get remote.origin.url 2>/dev/null)"
if [[ -z $REMOTE_URL ]]; then
  REMOTES="$(git remote 2>/dev/null)"
  REMOTE_NAME="${REMOTES%%$'\n'*}"
  if [[ -n $REMOTE_NAME ]]; then
    REMOTE_URL="$(git config --get "remote.${REMOTE_NAME}.url" 2>/dev/null)"
  fi
fi

PROVIDER=""
case "$REMOTE_URL" in
*github.com[:/]*) PROVIDER="github.com" ;;
*gitlab.com[:/]*) PROVIDER="gitlab.com" ;;
esac

PROVIDER_ICON=""

PR_COUNT=0
REVIEW_COUNT=0
ISSUE_COUNT=0
BUG_COUNT=0

PR_STATUS=""
REVIEW_STATUS=""
ISSUE_STATUS=""
BUG_STATUS=""

if [[ $PROVIDER == "github.com" ]]; then
  if ! command -v gh &>/dev/null; then
    exit 1
  fi
  PROVIDER_ICON="$RESET#[fg=${THEME[foreground]}] "
  PR_COUNT=$(gh pr list --json number --jq 'length' | bc)
  REVIEW_COUNT=$(gh pr status --json reviewRequests --jq '.needsReview | length' | bc)
  RES=$(gh issue list --json "assignees,labels" --assignee @me)
  ISSUE_COUNT=$(echo "$RES" | jq 'length' | bc)
  BUG_COUNT=$(echo "$RES" | jq 'map(select(.labels[].name == "bug")) | length' | bc)
  ISSUE_COUNT=$((ISSUE_COUNT - BUG_COUNT))
elif [[ $PROVIDER == "gitlab.com" ]]; then
  if ! command -v glab &>/dev/null; then
    exit 1
  fi
  PROVIDER_ICON="$RESET#[fg=#fc6d26] "
  PR_COUNT=$(glab mr list | grep -cE "^\!")
  REVIEW_COUNT=$(glab mr list --reviewer=@me | grep -cE "^\!")
  ISSUE_COUNT=$(glab issue list | grep -cE "^\#")
else
  exit 0
fi

if [[ $PR_COUNT -gt 0 ]]; then
  PR_STATUS="#[fg=${THEME[ghgreen]},bg=${THEME[background]},bold] ${RESET}${PR_COUNT} "
fi

if [[ $REVIEW_COUNT -gt 0 ]]; then
  REVIEW_STATUS="#[fg=${THEME[ghyellow]},bg=${THEME[background]},bold] ${RESET}${REVIEW_COUNT} "
fi

if [[ $ISSUE_COUNT -gt 0 ]]; then
  ISSUE_STATUS="#[fg=${THEME[ghgreen]},bg=${THEME[background]},bold] ${RESET}${ISSUE_COUNT} "
fi

if [[ $BUG_COUNT -gt 0 ]]; then
  BUG_STATUS="#[fg=${THEME[ghred]},bg=${THEME[background]},bold] ${RESET}${BUG_COUNT} "
fi

WB_STATUS="#[fg=${THEME[black]},bg=${THEME[background]},bold] $RESET$PROVIDER_ICON $RESET$PR_STATUS$REVIEW_STATUS$ISSUE_STATUS$BUG_STATUS"

echo "$WB_STATUS"

# Wait extra time if status-interval is less than 30 seconds to
# avoid to overload GitHub API
INTERVAL="$(tmux display -p '#{status-interval}' 2>/dev/null)"
[[ $INTERVAL =~ ^[0-9]+$ ]] || INTERVAL=20
if [[ $INTERVAL -lt 20 ]]; then
  sleep 20
fi
