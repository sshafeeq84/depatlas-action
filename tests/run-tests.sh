#!/usr/bin/env bash
# Tests the action's scripts against real git repos and a real `depatlas`.
# Needs: git, python with depatlas installed. Run: bash tests/run-tests.sh
# shellcheck disable=SC2015,SC2164
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0

g() { git -c user.email=t@e.st -c user.name=test "$@"; }
ok()   { echo "ok   - $1"; }
bad()  { echo "FAIL - $1"; fail=1; }
expect_code() { # name expected actual
  if [ "$2" -eq "$3" ]; then ok "$1"; else bad "$1 (expected exit $2, got $3)"; fi
}

# ---- two services, their org graph and two branches ----
bash "$here/tests/make-demo.sh" "$tmp" || { echo "could not build the demo"; exit 1; }
cd "$tmp/payments"

run_check() { # runs scripts/check.sh with the given env assignments
  env -u GITHUB_BASE_REF -u GITHUB_EVENT_NAME -u GITHUB_HEAD_REF "$@" bash "$here/scripts/check.sh" > "$tmp/out.txt" 2>&1
  return $?
}

run_check GRAPH="$tmp/org-graph.json" BASE=main FAIL_ON=high; expect_code "a breaking change fails the job" 3 $?
grep -q "BREAKING_CHANGE" "$tmp/out.txt" && ok "the alert is printed" || bad "the alert is printed"

run_check GRAPH="$tmp/org-graph.json" BASE=main FAIL_ON=""; expect_code "empty fail-on reports but passes" 0 $?
grep -q "BREAKING_CHANGE" "$tmp/out.txt" && ok "empty fail-on still prints the alert" || bad "empty fail-on still prints the alert"

run_check GRAPH="$tmp/org-graph.json" BASE=main FAIL_ON=high EXCLUDE=$'payments/api.py\n'; expect_code "exclude leaves the file out" 0 $?

run_check GRAPH="$tmp/org-graph.json" BASE=main FAIL_ON=high EXCLUDE=$'\n  \n'; expect_code "blank exclude lines are ignored" 3 $?

run_check GRAPH="$tmp/org-graph.json" BASE=main FAIL_ON=high SERVICE_NAME=payments; expect_code "an explicit name works" 3 $?

# base defaults to origin/<base ref> on pull requests
git remote add origin "$tmp/payments" 2>/dev/null; git fetch -q origin 2>/dev/null
run_check GRAPH="$tmp/org-graph.json" GITHUB_BASE_REF=main FAIL_ON=high; expect_code "base defaults from GITHUB_BASE_REF" 3 $?

g checkout -q harmless
run_check GRAPH="$tmp/org-graph.json" BASE=main FAIL_ON=high; expect_code "a harmless change passes" 0 $?
g checkout -q breaking

# the service path can be elsewhere than the current directory (monorepo, or a job started from another folder)
( cd "$tmp" && env GRAPH="$tmp/org-graph.json" BASE=main FAIL_ON=high SERVICE_PATH="$tmp/payments" bash "$here/scripts/check.sh" > "$tmp/out.txt" 2>&1 ); expect_code "service-path outside the current directory" 3 $?

run_check GRAPH="$tmp/nope.json" BASE=main FAIL_ON=high; expect_code "a missing graph is an error" 1 $?
grep -q "::error" "$tmp/out.txt" && ok "the missing graph error is annotated" || bad "the missing graph error is annotated"

run_check GRAPH="$tmp/org-graph.json" BASE=no-such-ref FAIL_ON=high; expect_code "an unknown base is an error" 1 $?
grep -q "fetch-depth" "$tmp/out.txt" && ok "the unknown base error says how to fix it" || bad "the unknown base error says how to fix it"

run_check GRAPH="$tmp/org-graph.json" FAIL_ON=high; expect_code "no base outside a pull request is an error" 1 $?

# step summary
sum="$tmp/summary.md"; : > "$sum"
run_check GRAPH="$tmp/org-graph.json" BASE=main FAIL_ON=high GITHUB_STEP_SUMMARY="$sum"
grep -q "BREAKING_CHANGE" "$sum" && ok "the step summary carries the output" || bad "the step summary carries the output"

# ---- gate ----
gate() { rm -f "$tmp/gh_out"; env GITHUB_OUTPUT="$tmp/gh_out" "$@" bash "$here/scripts/gate.sh" > "$tmp/gate.txt" 2>&1; cat "$tmp/gh_out"; }
[ "$(gate IS_FORK=true SKIP_FORKS=true)" = "skip=true" ] && ok "a fork PR is skipped" || bad "a fork PR is skipped"
grep -q "::notice" "$tmp/gate.txt" && ok "the skip is announced" || bad "the skip is announced"
[ "$(gate IS_FORK=false SKIP_FORKS=true)" = "skip=false" ] && ok "a same-repo PR runs" || bad "a same-repo PR runs"
[ "$(gate IS_FORK=true SKIP_FORKS=false)" = "skip=false" ] && ok "skip-forks=false runs fork PRs" || bad "skip-forks=false runs fork PRs"
[ "$(gate IS_FORK= SKIP_FORKS=true)" = "skip=false" ] && ok "a non-PR event runs" || bad "a non-PR event runs"

# ---- fetch-graph, with a stub `gh` ----
mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "$*" > "$GH_ARGS_FILE"
[ "${GH_STUB_FAIL:-}" = "1" ] && exit 1
dir=""; pat=""
while [ $# -gt 0 ]; do
  case "$1" in --dir) dir="$2"; shift;; --pattern) pat="$2"; shift;; esac
  shift
done
if [ "${GH_STUB_EMPTY:-}" = "1" ]; then
  : > "$dir/$pat"
else
  echo '{"nodes":[],"edges":[]}' > "$dir/$pat"
fi
exit 0
STUB
chmod +x "$tmp/bin/gh"
fetch() { rm -f "$tmp/gh_out"; env PATH="$tmp/bin:$PATH" GH_ARGS_FILE="$tmp/gh_args" GITHUB_OUTPUT="$tmp/gh_out" RUNNER_TEMP="$tmp/rt" "$@" bash "$here/scripts/fetch-graph.sh" > "$tmp/fetch.txt" 2>&1; }

fetch GRAPH_REPO=acme/cfg GRAPH_ASSET=org-graph.json GRAPH_TOKEN=x GRAPH_RELEASE=latest; expect_code "fetch: latest release" 0 $?
grep -q "^release download --repo acme/cfg" "$tmp/gh_args" && ok "fetch: no tag argument for latest" || bad "fetch: no tag argument for latest ($(cat "$tmp/gh_args"))"
grep -q "^path=$tmp/rt/depatlas-graph/org-graph.json" "$tmp/gh_out" && ok "fetch: path is returned" || bad "fetch: path is returned"

fetch GRAPH_REPO=acme/cfg GRAPH_ASSET=org-graph.json GRAPH_TOKEN=x GRAPH_RELEASE=v12; expect_code "fetch: a specific tag" 0 $?
grep -q "^release download v12 --repo acme/cfg" "$tmp/gh_args" && ok "fetch: the tag is passed" || bad "fetch: the tag is passed"

fetch GRAPH_REPO=acme/cfg GRAPH_ASSET=org-graph.json GRAPH_TOKEN=x GH_STUB_FAIL=1; expect_code "fetch: a failed download fails" 1 $?
grep -q "::error" "$tmp/fetch.txt" && ok "fetch: the failure is annotated" || bad "fetch: the failure is annotated"

fetch GRAPH_REPO=acme/cfg GRAPH_ASSET=org-graph.json GRAPH_TOKEN=x GH_STUB_EMPTY=1; expect_code "fetch: an empty file fails" 1 $?
fetch GRAPH_REPO=acme/cfg GRAPH_ASSET=org-graph.json; expect_code "fetch: a missing token fails" 1 $?
fetch GRAPH_ASSET=org-graph.json GRAPH_TOKEN=x; expect_code "fetch: a missing repo fails" 1 $?

[ "$fail" -eq 0 ] && echo "all passed" || { echo "SOME TESTS FAILED"; exit 1; }
