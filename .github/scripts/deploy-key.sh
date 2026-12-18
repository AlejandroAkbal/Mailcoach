# shellcheck shell=bash
# Sourced: lets git push over SSH with the deploy key "CI automerge" ($DEPLOY_KEY, from the
# secret AUTOMERGE_DEPLOY_KEY). Unlike GITHUB_TOKEN, it may push workflow changes, and its
# pushes start workflows (CI on main) like anyone's.
test -n "${DEPLOY_KEY:-}" || { echo '::error::Secret AUTOMERGE_DEPLOY_KEY is not set (Actions and Dependabot secrets); see FORK.md'; exit 1; }
install -m 600 /dev/null "$RUNNER_TEMP/deploy_key"
printf '%s\n' "$DEPLOY_KEY" > "$RUNNER_TEMP/deploy_key"
gh api meta --jq '.ssh_keys[] | "github.com " + .' > "$RUNNER_TEMP/known_hosts"
export GIT_SSH_COMMAND="ssh -i $RUNNER_TEMP/deploy_key -o IdentitiesOnly=yes -o UserKnownHostsFile=$RUNNER_TEMP/known_hosts"
# shellcheck disable=SC2034 # used by the sourcing script
push_url="git@github.com:$GH_REPO.git"
