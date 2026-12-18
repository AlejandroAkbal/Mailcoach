#!/usr/bin/env bash
# Usage: open-pr.sh <bot branch> <PR title>
# Commits the work tree's changes (if the job did not commit them itself), pushes them to the
# bot branch with the deploy key (GITHUB_TOKEN may not push workflow changes, which a rebuilt
# branch carries after an Actions update), opens the PR if none is open, and starts CI on the
# branch. CI merges the PR once the production image passes.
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

remote=$(git ls-remote origin "refs/heads/$branch" | cut -f1)
if [ -n "$remote" ]; then
  git fetch -q origin "$branch"
  author=$(git log -1 --format=%an FETCH_HEAD)
  # A branch already merged into main may be replaced, whoever wrote it.
  if [ "$author" != 'github-actions[bot]' ] && ! git merge-base --is-ancestor FETCH_HEAD "$GITHUB_SHA"; then
    echo "::error::$branch has an unmerged commit by $author. Merge it into $MAIN or delete the branch to resume this update."
    exit 1
  fi
fi

if [ -n "$remote" ] && [ "$(git rev-parse 'FETCH_HEAD^{tree}' 'FETCH_HEAD^1')" = "$(git rev-parse 'HEAD^{tree}' 'HEAD^1')" ]; then
  # Same update on the same main: keep the branch and its CI result (no new run to cancel).
  echo "$branch already has this update"
  [ -n "$open" ] && exit 0
else
  . "$(dirname "${BASH_SOURCE[0]}")/deploy-key.sh"
  git push -q --force-with-lease="refs/heads/$branch:$remote" "$push_url" "HEAD:refs/heads/$branch"
fi
if [ -z "$open" ]; then
  gh pr create --base "$MAIN" --head "$branch" --title "$title" \
    --body "Opened by the Auto-update workflow. CI merges it when the production image builds and boots; if CI fails, it stays open for a human (see FORK.md)."
fi
gh workflow run ci.yml --ref "$branch"
