#!/usr/bin/env bash
# Run `depatlas check` for a pull request. Inputs arrive as environment
# variables (never interpolated into the script text).
set -uo pipefail

graph="${GRAPH:-}"
if [ -z "$graph" ] || [ ! -s "$graph" ]; then
  echo "::error title=DepAtlas::The org graph '$graph' does not exist or is empty. Build it with 'depatlas scan-all --export' and pass it as 'graph', or set 'graph-repo'."
  exit 1
fi

base="${BASE:-}"
if [ -z "$base" ]; then
  if [ -n "${GITHUB_BASE_REF:-}" ]; then
    base="origin/${GITHUB_BASE_REF}"
  else
    echo "::error title=DepAtlas::No base ref: this is not a pull_request run, so set the 'base' input."
    exit 1
  fi
fi

if ! git -C "${SERVICE_PATH:-.}" rev-parse --verify --quiet "${base}^{commit}" > /dev/null; then
  echo "::error title=DepAtlas::The base ref '$base' is not in this checkout. Use actions/checkout with 'fetch-depth: 0' so the merge-base can be found."
  exit 1
fi

args=(check --base "$base" --graph "$graph" --repo "${SERVICE_PATH:-.}")
[ -n "${FAIL_ON:-}" ] && args+=(--fail-on "$FAIL_ON")
[ -n "${SERVICE_NAME:-}" ] && args+=(--name "$SERVICE_NAME")

while IFS= read -r line; do
  line="${line%$'\r'}"
  if [ -n "${line//[[:space:]]/}" ]; then
    args+=(--exclude "$line")
  fi
done <<< "${EXCLUDE:-}"

out="$(mktemp)"
depatlas "${args[@]}" 2>&1 | tee "$out"
code="${PIPESTATUS[0]}"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### DepAtlas check"
    echo
    echo '```'
    cat "$out"
    echo '```'
  } >> "$GITHUB_STEP_SUMMARY"
fi

if [ "$code" -eq 3 ]; then
  echo "::error title=DepAtlas::An alert reached the '${FAIL_ON}' threshold. See the output above."
elif [ "$code" -ne 0 ]; then
  echo "::error title=DepAtlas::depatlas could not complete the check (exit status $code)."
fi
exit "$code"
