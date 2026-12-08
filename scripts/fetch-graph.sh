#!/usr/bin/env bash
# Download the org graph from a release of another repo and print its path as
# the step output `path`. Needs the GitHub CLI (present on GitHub-hosted runners).
set -euo pipefail

: "${GRAPH_REPO:?graph-repo is required}"
: "${GRAPH_ASSET:?graph-asset is required}"
: "${GRAPH_TOKEN:?graph-token is required when graph-repo is set (a read-only token for that repo)}"

dest="${RUNNER_TEMP:-/tmp}/depatlas-graph"
mkdir -p "$dest"

tag=()
if [ -n "${GRAPH_RELEASE:-}" ] && [ "$GRAPH_RELEASE" != "latest" ]; then
  tag=("$GRAPH_RELEASE")
fi

if ! GH_TOKEN="$GRAPH_TOKEN" gh release download ${tag[@]+"${tag[@]}"} \
      --repo "$GRAPH_REPO" --pattern "$GRAPH_ASSET" --dir "$dest" --clobber; then
  echo "::error title=DepAtlas::Could not download '$GRAPH_ASSET' from the ${GRAPH_RELEASE:-latest} release of $GRAPH_REPO. Check the repo name, the asset name and that the token can read that repo's releases."
  exit 1
fi

if [ ! -s "$dest/$GRAPH_ASSET" ]; then
  echo "::error title=DepAtlas::The downloaded graph '$GRAPH_ASSET' is missing or empty."
  exit 1
fi

echo "path=$dest/$GRAPH_ASSET" >> "${GITHUB_OUTPUT:-/dev/null}"
