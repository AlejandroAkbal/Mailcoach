#!/usr/bin/env bash
# Usage: check-bot-commits.sh <branch> <base-sha> <head-sha>
# Exits 0 if every first-parent commit in <base-sha>..<head-sha> may be merged automatically:
#   - Any commit authored by github-actions[bot] or dependabot[bot].
#   - On auto/* branches only, any single-parent commit authored by the fixed migration-fix
#     identity whose touched paths are all under database/migrations/ or are
#     .github/mailcoach-migrations.sha256.
# Any other author, merge/root commit by that identity, or disallowed path fails closed (exit 1).
set -euo pipefail

branch=${1:?missing branch}
base=${2:?missing base-sha}
head=${3:?missing head-sha}
MIGRATION_AUTHOR='Mailcoach migration fix <migration-fix@users.noreply.github.com>'

rev_list=$(git rev-list --first-parent "$base..$head")
if [ -z "$rev_list" ]; then
  echo "$branch has no commits ahead of $base"
  exit 1
fi
mapfile -t commits <<< "$rev_list"

for sha in "${commits[@]}"; do
  an=$(git show -s --format=%an "$sha")
  ae=$(git show -s --format=%ae "$sha")
  identity="$an <$ae>"

  case "$an" in
    'github-actions[bot]'|'dependabot[bot]')
      continue
      ;;
  esac

  if [[ "$branch" == auto/* ]] && [ "$identity" = "$MIGRATION_AUTHOR" ]; then
    # Fail closed on merge or root commits from the migration-fix identity.
    read -r -a parents <<< "$(git show -s --format=%P "$sha")"
    if [ "${#parents[@]}" -ne 1 ]; then
      echo "$branch has non-regular commit $sha by $identity: it is merged by hand"
      exit 1
    fi

    git diff-tree --no-commit-id --name-only --no-renames -r -z "$sha" | {
      file_count=0
      while IFS= read -r -d '' path; do
        file_count=$((file_count + 1))
        case "$path" in
          .github/mailcoach-migrations.sha256) ;;
          database/migrations/*)
            if [[ "$path" == */../* || "$path" == */.. || "$path" == ../* ]]; then
              echo "$branch commit $sha by $identity touches disallowed path '$path': it is merged by hand"
              exit 1
            fi
            ;;
          *)
            echo "$branch commit $sha by $identity touches disallowed path '$path': it is merged by hand"
            exit 1
            ;;
        esac
      done
      if [ "$file_count" -eq 0 ]; then
        echo "$branch commit $sha by $identity touches no files: it is merged by hand"
        exit 1
      fi
    }
    continue
  fi

  echo "$branch has commits by $identity: it is merged by hand"
  exit 1
done
