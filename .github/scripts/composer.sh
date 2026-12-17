# shellcheck shell=bash disable=SC2034 # opts is used by the sourcing script
# Sourced by auto-update.yml: runs Composer in the production base image (same PHP and
# Composer as the deployed app), on the checked-out work tree.
image=$(sed -n 's/^FROM \(\S*\) AS base$/\1/p' Dockerfile)
composer() {
  docker run --rm -u "$(id -u):$(id -g)" -e COMPOSER_AUTH -e COMPOSER_HOME=/tmp \
    -e COMPOSER_POLICY_ADVISORIES_BLOCK=0 -v "$PWD:/app" -w /app --entrypoint composer "$image" "$@"
}
# Lock-file changes only; the image build installs them.
opts=(--no-install --no-scripts --no-plugins --no-interaction --no-progress '--ignore-platform-req=ext-*')
