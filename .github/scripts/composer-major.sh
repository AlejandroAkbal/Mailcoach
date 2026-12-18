#!/usr/bin/env bash
# Usage:
#   composer-major.sh select <outdated.json> <composer.json> [now-epoch]
#     Prints "<package>:<constraint>" lines for direct ^ dependencies whose latest major
#     is a stable tagged release published at least 3 days ago.
#   composer-major.sh verify-lock <composer.lock> <now-epoch|now> <package>...
#     Verifies that every listed package in composer.lock is locked to a stable tagged
#     release published at least 3 days ago. Fails closed on missing or invalid metadata.
set -euo pipefail

COOLDOWN_SECONDS=$((3 * 86400))
STABLE_TAG_RE='^v?[0-9]+\.[0-9]+(\.[0-9]+){0,2}$'

parse_cutoff() {
  local now_arg=${1:-now} now_epoch
  if [ "$now_arg" = now ]; then
    now_epoch=$(date -u +%s)
  elif [[ "$now_arg" =~ ^[0-9]+$ ]]; then
    now_epoch=$now_arg
  else
    echo "composer-major.sh: invalid now-epoch '$now_arg'" >&2
    exit 2
  fi
  echo $((now_epoch - COOLDOWN_SECONDS))
}

cmd=${1:?usage: composer-major.sh <select|verify-lock> ...}
shift

case "$cmd" in
  select)
    outdated_json=${1:?missing outdated.json}
    composer_json=${2:?missing composer.json}
    cutoff=$(parse_cutoff "${3:-now}")

    # ^11 for 10.x -> 11.y; ^0.6 for 0.5 -> 0.6; ^0.0.5 for 0.0.4 -> 0.0.5. Only ^ constraints
    # are raised: one written otherwise (1.2.*, 1.2.3) holds the package back on purpose.
    jq -r --slurpfile json "$composer_json" '
      (.locked // .installed // [])[]
      | select(($json[0].require + ($json[0]["require-dev"] // {}))[.name] // "" | startswith("^"))
      | [(.name // ""), (.latest // ""), (.["latest-status"] // ""), (.["latest-release-date"] // "")]
      | join("\u001f")
    ' "$outdated_json" | while IFS=$'\x1f' read -r name latest status release_date; do
      [ -n "$name" ] || continue
      if [[ ! "$latest" =~ $STABLE_TAG_RE ]]; then
        echo "Skipping $name: latest '$latest' is not a stable tagged release" >&2
        continue
      fi
      if [ "$status" = "cooldown" ]; then
        echo "Skipping $name ($latest): marked in cooldown by Composer" >&2
        continue
      fi
      if [ -z "$release_date" ] || ! release_epoch=$(date -u -d "$release_date" +%s 2>/dev/null); then
        echo "Skipping $name ($latest): missing or unparseable release date '$release_date'" >&2
        continue
      fi
      if [ "$release_epoch" -gt "$cutoff" ]; then
        echo "Skipping $name ($latest): released $release_date (within 3-day cooldown)" >&2
        continue
      fi
      ver=${latest#v}
      IFS=. read -r major minor patch _ <<< "$ver"
      if [ "$major" = "0" ] && [ "$minor" = "0" ] && [ -n "$patch" ]; then
        printf '%s:^0.0.%s\n' "$name" "$patch"
      elif [ "$major" = "0" ]; then
        printf '%s:^0.%s\n' "$name" "$minor"
      else
        printf '%s:^%s\n' "$name" "$major"
      fi
    done
    ;;

  verify-lock)
    lock_file=${1:?missing composer.lock}
    cutoff=$(parse_cutoff "${2:?missing now-epoch}")
    shift 2
    if [ "$#" -eq 0 ]; then
      echo "composer-major.sh verify-lock: at least one package name is required" >&2
      exit 2
    fi

    for pkg in "$@"; do
      row=$(jq -r --arg n "$pkg" '
        ((.packages // []) + (.["packages-dev"] // []))
        | map(select(.name == $n))
        | first
        | if . == null then "" else [(.version // ""), (.time // "")] | join("\u001f") end
      ' "$lock_file")
      if [ -z "$row" ]; then
        echo "Refusing $pkg: not found in $lock_file" >&2
        exit 1
      fi
      IFS=$'\x1f' read -r version release_date <<< "$row"
      if [[ ! "$version" =~ $STABLE_TAG_RE ]]; then
        echo "Refusing $pkg: locked version '$version' is not a stable tagged release" >&2
        exit 1
      fi
      if [ -z "$release_date" ] || ! release_epoch=$(date -u -d "$release_date" +%s 2>/dev/null); then
        echo "Refusing $pkg ($version): missing or unparseable release time '$release_date' in $lock_file" >&2
        exit 1
      fi
      if [ "$release_epoch" -gt "$cutoff" ]; then
        echo "Refusing $pkg ($version): released $release_date (within 3-day cooldown)" >&2
        exit 1
      fi
    done
    ;;

  *)
    echo "composer-major.sh: unknown command '$cmd' (expected select or verify-lock)" >&2
    exit 2
    ;;
esac
