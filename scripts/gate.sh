#!/usr/bin/env bash
# Decide whether the check runs. Pull requests from forks have no access to
# secrets, so by default they are skipped (with a notice) instead of failing.
set -uo pipefail

if [ "${SKIP_FORKS:-true}" = "true" ] && [ "${IS_FORK:-false}" = "true" ]; then
  echo "::notice title=DepAtlas::Skipped: this pull request comes from a fork, which has no access to the secrets the check needs."
  echo "skip=true" >> "${GITHUB_OUTPUT:-/dev/null}"
else
  echo "skip=false" >> "${GITHUB_OUTPUT:-/dev/null}"
fi
