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

# Installs at once, without the cooldown, the fix of every locked package with a security
# advisory. Run after each `composer update`: the cooldown can otherwise move a package back
# below a fix released less than 3 days ago. Advisory blocking is off (above) so that such a
# package does not fail the update itself.
security_fixes() {
  local vulnerable
  composer audit --locked --format=json > "$RUNNER_TEMP/audit.json" || true
  jq -e .advisories "$RUNNER_TEMP/audit.json" > /dev/null # fail if the audit did not run
  mapfile -t vulnerable < <(jq -r '.advisories | keys[]' "$RUNNER_TEMP/audit.json")
  if [ "${#vulnerable[@]}" -gt 0 ]; then
    echo "Security fixes without the cooldown: ${vulnerable[*]}"
    if ! composer update "${vulnerable[@]}" --with-dependencies --no-cooldown "${opts[@]}"; then
      echo "::error::The security fixes for ${vulnerable[*]} do not install within composer.json's constraints: fix by hand"
      return 1
    fi
    composer audit --locked || echo '::warning::Advisories remain that have no fixed release yet'
  fi
}
