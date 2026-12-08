# DepAtlas PR check

A GitHub Action that runs [DepAtlas](https://github.com/sshafeeq84/DepAtlas) on a
pull request and flags:

- a **breaking change** to a function other services call (for example a new
  required parameter), and
- a **new dependency on another team's service**.

It compares the pull request with its base branch and an org-wide dependency
graph that a nightly job builds. It runs in your own CI: no server, nothing
leaves your environment.

```yaml
name: depatlas
on: pull_request

permissions:
  contents: read

jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0 # the merge-base with the base branch is needed
      - uses: sshafeeq84/depatlas-action@v1
        with:
          graph-repo: your-org/depatlas-config # where the nightly job publishes the graph
          graph-token: ${{ secrets.DEPATLAS_GRAPH_TOKEN }}
          fail-on: high
```

The output is also written to the job summary. Exit status 3 (an alert reached
`fail-on`) fails the job.

## Before you use it

You need an **org graph**. The action only does the pull-request side. A nightly
job builds the graph with `depatlas scan-all` (see the
[DepAtlas README](https://github.com/sshafeeq84/DepAtlas#readme)) and uploads it
to a release, for example:

```bash
depatlas scan-all --config depatlas-org.yml --export org-graph.json
gh release create "graph-$(date +%Y%m%d)" org-graph.json --repo your-org/depatlas-config
```

Without a graph no alert can fire.

## Inputs

| Input | Default | What it does |
|---|---|---|
| `graph` | `org-graph.json` | Path to the graph file. Ignored when `graph-repo` is set. |
| `graph-repo` | | `OWNER/REPO` whose release holds the graph. The latest release is used unless `graph-release` is set. |
| `graph-release` | `latest` | Release tag to download from. |
| `graph-asset` | `org-graph.json` | File name of the graph in the release. Match what your nightly job uploads. |
| `graph-token` | | Token that can read `graph-repo`'s releases. Required with `graph-repo`. |
| `base` | `origin/<PR base branch>` | The ref to compare against. |
| `fail-on` | `high` | `low`, `medium` or `high`. Empty means report only, never fail. |
| `service-path` | `.` | The service's folder, for a monorepo. |
| `name` | inferred | The service's name in the graph. |
| `exclude` | | Path patterns to leave out, one per line. A `.depatlasignore` file is read too. |
| `version` | `0.4.5` | The `depatlas` version installed from PyPI. Pin it. |
| `python-version` | `3.12` | Python to set up. |
| `setup-python` | `true` | Set to `false` if the job already has Python 3.10+. |
| `skip-forks` | `true` | Skip pull requests from forks (they have no access to secrets). |

## Security notes

- **Use a narrow token.** `graph-token` only needs to read the releases of the
  one repo that holds the graph. Keep it in a secret, and don't reuse the token
  your nightly scan uses to read all your repos.
- **Fork pull requests are skipped by default**, because their runs can't read
  secrets. Don't switch this off with `pull_request_target` unless you understand
  the risks of running code from forks.
- Inputs reach the scripts as environment variables, never as part of the
  script text.
- Pin the action to a tag (`@v1`) or, for stricter control, a full commit SHA.

## Limits

DepAtlas is static analysis and an early, single-maintainer project. Calls routed
through a gateway or made dynamically aren't seen unless you add registry
entries, and team alerts need CODEOWNERS or a team in the scan config. See the
[DepAtlas README](https://github.com/sshafeeq84/DepAtlas#known-limitations).

## Development

`bash tests/run-tests.sh` runs the script tests against real git repos and a
real `depatlas`. The `test` workflow also runs the action itself on a demo with a
breaking change and a harmless one.

## License

Apache-2.0, as DepAtlas.
