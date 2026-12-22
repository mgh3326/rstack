# rstack

Fleet skills, their tests and the adapter for pinned upstream pstack methods.

Clone outside all scanned skill roots (recommended: `~/.agents/rstack`):

```sh
git clone https://github.com/mgh3326/rstack.git ~/.agents/rstack
cd ~/.agents/rstack
./install.sh --dry-run
./install.sh
./scripts/check-harness-skills.sh --list
```

Python 3.9+ and Git are required. `--dry-run` writes nothing. The installer refuses
foreign symlinks, prints their old targets, and requires `--force` to replace them.
Regular files and directories are never overwritten. Re-running converges on the
manifest; removed selections lose only rstack-owned links.

`install/sets.json` is the single set and harness manifest. Lead harnesses Claude,
Codex and OMP receive the full core + pstack INSTALL allowlist. CommandCode and
the Antigravity (`agy`) root receives the worker subset. Devin reads Claude's
root and therefore receives the full set: this is a known scoping limit, covered
by robin-mode's adapter and wake's worker authority rules. No second set is
installed into Devin's native or compatibility roots. OpenCode likewise reuses
the Claude root rather than installing duplicates. Extra user-configured discovery
roots and project skills must be audited separately on each host.

`~/.agents/skills` is a shared discovery root, not the repository location.
Existing unrelated content is not removed. The checker reports filesystem discovery against the
manifest, including excluded names, distinct source directories for duplicate
names, missing skills and extra names. It does not prove a running session's
loaded catalog; restart and inspect each harness after a rollout.

The two former release and revision tools are removed, and the installer no longer links them. rob-lookup is retired: archived issues
now live in handoffkeep docs and the archive job reports the active issue count.
Arbiter is retired, replaced by `panewire jobs list` (hk 2718). Rollout waits for
that panewire release, sequenced by the desk. `bin/pr-trailers` (not linked) prints the Mergewake trailer block for a PR opened without a worker job; `tests/test-pr-trailers.sh` covers it. `bin/rollout-notice FROM TO` (not linked) prints the one-line rollout notice naming the changed skill files and sections for the post-merge install step (hk 7351); `tests/test-rollout-notice.sh` covers it.

First-party skills are in `skills/`: robin-mode, wake, ops, lead, desk, fleet-policy and fleet-review.
`skills/robin-mode/SKILL.md` owns the work boundary and fleet adapter. Upstream
pstack lives in `third_party/pstack`, outside discovery; only INSTALL names are
linked. The vendor tree is under its own MIT licenses and notices: see PINNED,
NOTICE.md, NOTICE-skills.md and LICENSE* there. It is copied from a pinned commit,
never auto-updated. Excluded skills remain readable as upstream reference files.

Run the changed installer checks with `python3 tests/test-install.py` and
`python3 tests/test-adapter.py`. `tests/run-all.sh` is the one suite entry point; the
workflows call it, so a new `tests/test-*.py` or `tests/test-*.sh` needs no CI edit.
Contract tests share `tests/lib/contract.py` (section scoping, row deletion and
mutant checks). On pull requests, CI runs the moved contracts and retained tool tests on hosted
Linux, with `ci-ok` gating merge. After pushes to main the light main tier (`post-ci.yml`, Linux
only) posts `post-ok`; when it passes, `deploy.yml` runs the heavy tier for the same commit
(macOS suite plus an install smoke) and posts `deploy-ok` without cancelling a running deploy.
`post-ok` therefore covers Linux only: a macOS break on main shows on `deploy-ok`, which is not in
`watch_checks` yet, so until mergewake adds deploy checks the PR's maintainer must watch the deploy
run itself.
`ci-any-ref.yml` runs either tier on any one commit (`workflow_dispatch` with a 40-hex `ref` and
`suite` `main` or `deploy`) and posts the matching status, so a watcher can bisect a red main
whose intermediate runs were cancelled and can re-run a deploy for a head the queue replaced.
