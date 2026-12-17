#!/usr/bin/env bash
# Usage: open-pr.sh <bot branch> <PR title>
# Commits the work tree's changes (if the job did not commit them itself) and pushes them to the
# bot branch, opens the PR if none is open, and starts CI on the branch: pushes and PRs made
# with GITHUB_TOKEN start no workflows. CI merges the PR once the production image passes.
# With nothing new compared with main, it closes the branch's open PR instead.
set -euo pipefail
branch=$1 title=$2

git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
git diff --quiet || git commit -qam "$title"

open=$(gh pr list --head "$branch" --base "$MAIN" --state open --json number --jq '.[0].number // empty')
if [ "$(git rev-parse HEAD)" = "$GITHUB_SHA" ]; then
  echo "Nothing new for $branch"
  if [ -n "$open" ]; then gh pr close "$open" --comment "$MAIN already has these updates."; fi
  exit 0
fi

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
if [ -z "$open" ]; then
  gh pr create --base "$MAIN" --head "$branch" --title "$title" \
    --body "Opened by the Auto-update workflow. CI merges it when the production image builds and boots; if CI fails, it stays open for a human (see FORK.md)."
fi
gh workflow run ci.yml --ref "$branch"
