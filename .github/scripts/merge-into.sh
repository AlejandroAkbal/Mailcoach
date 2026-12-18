#!/usr/bin/env bash
# Usage: merge-into.sh <branch> <commit>
# Checks out <branch> as it is on origin now and merges <commit> into it (a fast-forward when
# possible). CI tests the result; the merge job rebuilds it the same way and pushes it only if
# it is the same tree on the same base. Prints base=<sha> and tree=<sha>.
set -euo pipefail
branch=$1 commit=$2

git fetch -q --no-tags origin "+refs/heads/$branch:refs/remotes/origin/$branch"
base=$(git rev-parse "refs/remotes/origin/$branch")
git checkout -q --detach "$base"
if ! git -c user.name='github-actions[bot]' -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
  merge -q --no-edit -m "${MERGE_MESSAGE:-Merge $commit into $branch}" "$commit" >&2; then
  echo "::error::$commit conflicts with $branch: $(git diff --name-only --diff-filter=U | xargs)" >&2
  exit 1
fi
echo "base=$base"
echo "tree=$(git rev-parse 'HEAD^{tree}')"
