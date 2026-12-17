#!/usr/bin/env bash
# Usage: open-pr.sh <bot branch> <PR title>
# Pushes HEAD to the bot branch, opens the PR if none is open, and starts CI on the branch.
# Pushes and PRs made with GITHUB_TOKEN start no workflows, so CI is started with
# workflow_dispatch; CI merges the PR once the smoke test passes.
set -euo pipefail
branch=$1 title=$2

gh auth setup-git
remote=$(git ls-remote origin "refs/heads/$branch" | cut -f1)
if [ -n "$remote" ]; then
  git fetch -q origin "$branch"
  author=$(git log -1 --format=%an FETCH_HEAD)
  if [ "$author" != 'github-actions[bot]' ]; then
    echo "::error::$branch has a commit by $author. Merge or delete that branch to resume updates."
    exit 1
  fi
fi

git push -q --force-with-lease="refs/heads/$branch:$remote" origin "HEAD:refs/heads/$branch"
if [ "$(gh pr list --head "$branch" --state open --json number --jq length)" = 0 ]; then
  gh pr create --base main --head "$branch" --title "$title" \
    --body "Opened by the Auto-update workflow. CI merges it when the production image builds and boots; if CI fails, it stays open for a human."
fi
gh workflow run ci.yml --ref "$branch"
