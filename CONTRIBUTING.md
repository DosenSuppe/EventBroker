# Contributing

## Branches

| Branch | Holds | On every merge |
| --- | --- | --- |
| `main` | Released code | Publishes a new version to Wally and creates a GitHub release |
| `dev` | The next release | Creates a prerelease tag such as `v2.4.0-dev.3` and a GitHub prerelease |
| `feat/...`, `fix/...` | One change | Nothing |

| Change | Branch from | Pull request into | Merge with |
| --- | --- | --- | --- |
| Feature or fix | `dev` | `dev` | **Squash** |
| Release | | `dev` → `main` | **Merge commit**, never squash |
| Hotfix | `main` | `main` | **Squash** |

After every push to `main`, a workflow merges `main` back into `dev`, so hotfixes and
releases reach `dev`. If that merge has conflicts, the workflow fails and says how to merge by hand.

## 3.0

From the first breaking change (`feat!:`) on `dev`, prereleases become `v3.0.0-dev.N`,
and `dev` is merged into `main` only to release 3.0.0. 2.x gets no fixes after that.

## PR titles decide the version

A squash merge turns the PR title into the commit message, and the release workflow
reads those messages to pick the next version. Titles must follow
[Conventional Commits](https://www.conventionalcommits.org), and a check enforces it:

| Title | Release |
| --- | --- |
| `fix: ...`, `perf: ...` | Patch: 2.3.5 → 2.3.6 |
| `feat: ...` | Minor: 2.3.5 → 2.4.0 |
| `feat!: ...` (or `BREAKING CHANGE:` in the description) | Major: 2.3.5 → 3.0.0 |
| `docs:`, `refactor:`, `test:`, `ci:`, `chore:`, `build:`, `style:` | No release |

A scope is optional: `fix(validator): accept Any parameters`.

## Checks

Install the tools once with `aftman install` (or `rokit install`), then run the same checks as CI:

```sh
bash scripts/check.sh
```

They install the Wally dependencies, check the formatting (StyLua), lint (selene) and
type-check (luau-lsp) `src/`, build the package and the dev place, check what the Wally
package would contain, check that every `require` path resolves in a layout that matches
a Wally install, and run the unit tests.

Format `src/` with `stylua src` before you commit. `tests/` isn't formatted or linted. To work in Studio, run `rojo serve dev.project.json`.
EventBroker is then at `ReplicatedStorage.Packages.EventBroker`, as it would be in a game.

Before a release, also run the Studio smoke test. It checks EventBroker with a real
server and client:

1. Run `rojo serve smoke.project.json` and connect from Studio.
2. Press Play. The Output shows a PASS or FAIL line for each check, then
   `[SmokeTest] done: N passed, M failed`.
3. Press Stop. One last check runs when the player leaves.

The scripts are in `tests/smoke/`.

## Rules

- Don't change `version` in `wally.toml`. CI sets it from the git tag at release time.
- Don't run `wally publish` locally. Releases come only from `main` through CI, except
  to recover a failed release (see below).
- Require Wally dependencies only in `src/Dependencies.luau`.

## If a release fails

The Wally publish runs before the tag is created. If publishing fails, no tag or GitHub
release exists yet. Fix the cause and re-run the failed workflow.

The most likely cause is the `WALLY_AUTH_TOKEN` secret. It must be the token that
`wally login` stores in `~/.wally/auth.toml`. The Wally registry only accepts tokens
from its own GitHub login, so a GitHub personal access token is rejected.

If a version is tagged but missing on Wally, publish it by hand from the tag.
Re-running the workflow won't help, because the tag already exists:

```sh
git switch --detach v<version>
# set version = "<version>" in wally.toml
wally publish            # must print "Package published successfully!"
git checkout -- wally.toml
git switch dev
```
