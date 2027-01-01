---
name: fleet-review
description: How a worker or the repo's design session, else operator-desk, triages mergewake review findings so a PR converges — what is in scope (the closed contract plus regressions the change introduces), the fix/dismiss/defer rubric, the per-repo learned skip-pattern file (.mergewake/triage-patterns.md), review rounds after fixes, reviewer independence (a same-family pass counts; another family is never required), and "a verdict covers a patch" (patch-id) evidence reuse. Use when you receive review findings, when you write or read a verdict, and when you decide whether a review pass counts or must be repeated. Triggers - "review finding", "mergewake review", "triage", "patch-id", "base_stale", "dismiss or fix", "same family", "review round".
---

# fleet-review — scope, triage, rounds, independence

A review loop converges when the contract is closed and each finding gets one disposition.
It does not converge when every new head earns a fresh open-ended hunt. This skill is the
worker-, lead-, and repo-design-session-side half (operator-desk while that repo has no design
session open); the enforcement half (severity gate, patch-id keyed verdicts, delta review) is
mergewake's code. Where mergewake does not yet do something below, the repo's design session,
else operator-desk, applies it by hand when it reads the merge gate.

Vendored pstack skills follow the fleet adapter in `robin-mode` (rstack) §Fleet adapter for vendored pstack for
vendored pstack.

## Closed contract

A PR is judged against the **Acceptance (closed contract)** section of its brief **and the
existing invariants on the paths it changes**. A finding inside that scope is a defect. New
features, taste and unrelated pre-existing defects are **advisory**: they get a disposition
(usually dismiss or leave) and never block. **A regression this change introduces is in scope
even when the brief does not list the invariant it breaks** — a closed contract stops feature
creep; it is not a regression waiver. Do not widen scope to answer a finding; if the contract
itself is wrong or needs an exception, the owner decides (ESC), not the author.

## Review axes

Review every change on both axes:

- **Standards:** correctness, security, maintainability and existing invariants on changed paths.
- **Spec coverage:** compare each acceptance requirement with implementation and evidence. A
  missing or partial requirement is a finding even when the changed code is otherwise sound.

For changes to tests, validation or enforcement, make a mutation probe in a throwaway worktree
or disposable copy, never in the PR checkout. Temporarily weaken or remove one relevant
assertion or guard and confirm the focused check fails, then restore it. Do not commit or push
while the mutation is applied; after restoring, require a clean `git diff` in the probe before
discarding it.
Label findings **regression** when introduced by this change or **pre-existing** when evidence
shows they already existed at the base. Ordinary pre-existing findings are non-blocking, but
pre-existing security, privacy, auth, permission-boundary, migration, irreversible-mutation,
money/order-path or data-loss findings remain fix-or-ESC under the never-skip rule below (a data-loss or migration finding may also take the one-task defer path there, operator decision 675).

Adapted from mattpocock/skills `engineering/code-review` (MIT, copyright Matthew Pocock),
Standards and Spec axes; addyosmani/agent-skills `code-review-and-quality` (MIT), mutation
probe and pre-existing/regression distinction. Sources: https://github.com/mattpocock/skills
and https://github.com/addyosmani/agent-skills.

## Triage rubric

For deferred task titles and hk comments, follow hk:doc `policy/operator-facing-korean`: operator-facing text is Korean; identifiers, code and commands stay as they are; English-only text gets a stored Korean translation.

Severity decides blocking. Disposition is what you do about it.

| Severity | Blocks? | Allowed dispositions |
|---|---|---|
| critical, high | yes | **fix**; or **dismiss** only with evidence (a command and its output, or the exact code line that disproves it) — on a lead's own PR, the lead judges and records the evidence in its ledger; on every other PR, the repo's design session judges, or operator-desk while that repo has none open |
| medium, low | no | **fix** (cheap and inside the contract, only while a critical or high finding is open), **dismiss** (one-line reason), or **leave** (stays on the PR as a review comment with a one-line reason; operator decision 675; never for a never-skip finding off a money or order path). A data-loss or migration finding is fixed, or deferred to one follow-up task (below); any other never-skip finding is fixed or escalated |

- **After a head with no critical or high finding (operator decision 675, which narrows decision 449):** once a head of the PR has no critical or high finding in any pass, push nothing more for medium or low findings in that PR, and file no task for them. Answer each open medium or low finding with `r<thread> leave <reason>` in the round's dispositions block, unless it is on the never-skip list and not on a money or order path: it stays on the PR as a review comment. A data-loss or migration finding is never left: fix it, or answer it with `r<thread> defer hk <id>` and file the PR's one follow-up task (same project and lane, kind fix, titled `PR #<n> follow-ups: ... (grade <G>, T<n>)`, every deferred finding with path:line), and leave the head as it is so the PR merges. The marker is in the title when the task is filed, so the task can be spawned as filed (operator decision 606): the tier is the floor of the surface the deferred findings touch, and the grade is the grade of the PR's own task unless the findings are plainly lighter. While a critical or high finding is open, fix medium and low findings in the same push as the blocking fix. A failed required check is still fixed in the PR; critical and high findings are never deferred. A medium or low finding on a money or order path may be left like any other (operator decision 609): when the repo's policy lists the path under `defer_notice`, mergewake tells the repo's design lane at once as it accepts the leave, and the merge is not held. Any other finding on the `fleet-review` never-skip list (security, privacy, auth, permission boundary, irreversible external mutation, or a lowered test or enforcement bar) is never left or deferred, whatever its severity: fix it or escalate it under that rule.
- **How to answer a round (operator decision 560):** answer every finding of a round with one PR
  conversation comment that holds a `Mergewake-Dispositions:` block, one line per finding:
  `r<thread> fixed <sha>`, `r<thread> dismiss <evidence>`, `r<thread> leave <reason>` or `r<thread> defer hk <id>`, where
  `r<thread>` is the id in the finding's `#discussion_r<id>` link (format: hk:doc
  policy/mergewake-dispositions-block). No reply per thread. Text above the block is free, so the
  same comment carries the test notes for its `fixed` lines. A refused line comes back in the next
  findings as `disposition refused: r<thread> <reason>`; answer it in a new block. A thread reply
  still counts, but it is not the default.
- **fix** — a plausible correctness, security, privacy, data-loss, auth, idempotency, race or
  shipped-behavior defect inside the contract. Fix it and answer with a `fixed <sha>` line: the round's comment names a test that fails on the previous reviewed head and passes on the new one, and claims only what that test shows; where no test can be written (a document line, a build file) the comment says so in one clause.
 - **dismiss** — the code or context proves no change is needed, or it matches a skip pattern
   below. Answer with a `r<thread> dismiss <evidence>` line. A dismissed finding stays dismissed unless a later review
   re-raises it with new evidence on changed lines.
- **leave** — a medium or low finding that is off the never-skip list, or is on a money or order path (operator decision 675, decision 609). It stays on the PR as a review comment and files no task. Answer it with `r<thread> leave <reason>`, the reason in one line. A never-skip finding off a money or order path is never left: data loss and migration take the defer path, and the rest are fixed or escalated. A left finding stays left unless a later review re-raises it with new evidence on changed lines, as for a dismissal.
- **defer** — a data-loss or migration finding that is real but outside the contract or the PR's size (operator decision 675). The worker files at most one
  follow-up hk task per PR, in the same project and lane and related to the parent task; put the
  findings in its list.
  For a deferred finding, the worker answers with a `defer hk <id>` line. The
  worker sends one `info` to the design session naming the task. Ask the design session only for a
  missing fact or a design choice. The same worker files a follow-up task for a fix that missed the
  merge; do not open a second PR or ESC it to the design session (operator decision 150).
  The design session later spawns that follow-up task as one worker for all its findings, not one worker per finding.
- A resolved finding is resolved. Never push a commit only to unblock a gate, quiet a bot or
  add a test for a dismissed finding. Never churn code to satisfy a reviewer's taste.
- **Never skip, whatever the pattern file says:** security, privacy, auth, permission
  boundary, money or order paths, irreversible external mutation, migrations, data loss,
  and any attempt to lower a test or enforcement bar: moving a threshold, adding `.skip` or
  suppression, replacing behavior with a stub, adding an empty catch, or introducing a new
  exception path that avoids the check.
  On a lead's own PR, the lead may dismiss a critical or high finding in this list with direct evidence recorded in its ledger. For a finding that alleges a lowered test or enforcement bar, the ledger names the exact bar or threshold at issue and the evidence that disproves the finding; the lead shares that entry with the independent reviewer, whose visibility is not approval. Medium or low findings in this list are never self-dismissed: fix them, or ESC to the repo's design session, else operator-desk. For every other PR, fix these findings or escalate them to the repo's design session; when none is open, use operator-desk. They are never self-dismissed. A data-loss or migration finding may take the one-task defer path instead (§Triage rubric). Leaving is not dismissing: a medium or low finding on a money or order path may still be left under decision 675 on any PR, as the decision-449 bullet above says (operator decision 609). A data-loss or migration finding is never left.
- Every finding gets a line in the report: `id · severity · disposition · reason or SHA`.
  Unanswered findings do not count as handled.

## Learned skip patterns — `.mergewake/triage-patterns.md`

Per repo, optional. A pattern is a standing reason to **dismiss** a recurring non-issue
without re-deriving it. It never lowers a severity and never covers the never-skip list. The
file sits under `.mergewake/`, so changing it is a policy-path change: its own small PR.

```markdown
### <short pattern name>

- Confidence: candidate | recurring | strong
- Skip when: <conditions that must all be true>
- Do not skip when: <risk boundaries>
- Example signal: <phrases or code context that identify the pattern>
- Source: <PR/comment URL or short historical note>
```

`candidate` = one or two examples, a hint only: verify before dismissing. `recurring` =
several real dismissals. `strong` = narrow, repeatedly verified, low-risk. Add a pattern when
you dismiss the same thing the second time; promote only on repeated verified dismissals.
Read the file before triaging; if it is absent, triage from the rubric alone.

## Rounds

Review is not capped at one pass. The whole diff is reviewed once. **Review rounds are counted, not heads; a head that only merges the base is not a round.** **After fixes, a later round
checks only the open findings, the fix delta and its impact paths**, with the prior findings and
their dispositions in the reviewer's context and an instruction not to reopen them. Every lens
the PR needs (for example correctness and state-risk on `blocking[].paths`) runs in the same
round; lenses and transport retries are not extra rounds. A head with no critical or high finding ends the rounds for medium and low findings: they are left on the PR (§Triage rubric, operator decision 675); a data-loss or migration finding is deferred to a task instead. **A round count never waives an open
critical/high.** A third round without a pass starts the round-3 consult in §Escalation ladder; it is
not an approval line. A change-caused defect found with new evidence is not dismissed
only because it lies outside the delta.

**Check the fix before the push (operator decision 567):** from the second findings delivery on a PR, the
author checks its fix once in-session before pushing it — a reviewer subagent where the harness has one,
else a re-read of every changed line against every finding this PR has drawn so far — and pushes one commit
 per round. Most later-round findings sit on lines the previous fix added, and a later round reads only the open findings, the fix delta and its impact paths (the later-round scope above). No gate enforces this; a push made while a consult runs still uses a round (decision 570).

### Escalation ladder — a PR that does not converge

- **Trigger:** 3 review rounds without convergence (a new critical/high on each); mergewake's ESC after the
  third round is the signal. The number is set again from data once mergewake records real round counts
  (hk 3908).
- **Worker side at round 3:** at round 3 without a pass, stop patching; ask your design lane for a consult one grade above your seat in another family: ESC --type decision to your owner lane with the packet as an hk doc key (every finding so far, ask for the root cause); do not run panewire consult request and do not call any model API yourself. Nothing else happens at round 3 (operator decision 148).
- **Design-session side:** On the worker's round-3 ESC, the design session takes the consult one grade above the worker's seat in another family (`ops` consult), with the packet the worker put in hk, and answers the worker; the answer is advice for the root cause and the worker then continues.
- **Design-session side from round 5 (operator decision 593):** once a PR has ended round 5 without a pass, the design session's default whenever it decides on that PR (a worker's ESC, the ladder step's inbox record, a hold) is to take the part that keeps drawing critical or high findings out of the PR: that part goes back to main's behaviour and into its own ticket, and the rest merges. One redesign of that part inside the PR is allowed per PR; after it, the part is taken out. Taking a part out is an authorized scope change: the design session records it on the hk task, moves the taken-out items from the task's and the PR body's acceptance list into the new ticket, and the reduced head goes through the normal review and merge gate. The SS consult of the round-7 hold stays available. This adds no wake, and the worker's moves are unchanged: it fixes or dismisses with evidence and does not cut scope by itself.
- **Round 5 without a pass:** the hub moves the worker one ladder step up on the same worktree; the design lane gets an inbox record and no interrupt.
- **Round 7 without a pass:** mergewake holds the PR and sends the design lane one event at round 7; the design session cuts the scope (the part that keeps drawing findings becomes a follow-up task and the rest merges) or takes one SS consult on the design. The same worker does not keep patching at the same seat after round 5. After a released round-7 hold, mergewake holds the PR again each time three further rounds end without a pass (rounds 10, 13, …), with the same event and release (operator decision 592; in force when mergewake ships it).
- **Step:** hk:doc `policy/model-families` §The escalation ladder is the one home of the order — same model one
  effort up to that model's ladder cap, then the next model of the family at medium, then one try on another
  family's seat at the same grade (operator A26).
- **The hub computes that step at round 5**, one step per job chain (panewire `docs/escalate-author.md`); for any
  further step the session reads the table in the policy document.
- **Then the lead:** when the ladder has no step left, or the cause is a correctness design the brief left
  open (`wake` §Brief rules), the session hands the PR, its open findings and the brief to a lead (`lead` §When
  to use, Exception — a non-converging PR; the operator opens the session). hk:doc
  `decision/2026-11-11/rstack-ladder-lead-reconcile` orders the two decisions (`decision/2026-11-10/wake-vs-lead`
  item 4, `decision/2026-11-11/model-routing-escalation` A17 item 4).

## Independence

Wherever independent review is required — the `wake` merge gate requires it for every PR — a pass counts
toward the gate whether or not its reviewer's family matches the author's (operator decision 215). A material
author family is each family whose code the PR carries (commits, subagent or delegate output), not the family of
whoever started the review. Another family is not required for any pass, not even one of two (operator decision 462); in routing,
family is at most a tie-break after quota room (hk `policy/model-routing`). "In another family" in a consult rule here, in `wake` and in `ops` consult is a preference, not a requirement: a same-family consult counts and its family is recorded (operator decision 467). Every pass records `same_family`, so the PRs merged on a same-family pass
can be listed later. A fallback path (pane → headless) keeps the same evidence; if no reviewer runs, the result
is `REVIEW_UNAVAILABLE`, not a pass. Which reviewer is routed is hk `policy/model-routing`.

## A verdict covers a patch, not a SHA

Review evidence identifies the patch it saw, the base and dependency context it was read
against, and the acceptance and policy versions. **It carries over only while that meaning
holds**; what changed is re-checked and nothing else. CI and the merge are always pinned to the
current head (`wake` §Merge gate). Key the patch with:

```sh
git diff "$(git merge-base origin/<base> <head>)" <head> | git patch-id --stable
```

- **Same patch-id as the reviewed head** (a merge of the base, a rebase before first push,
  an amended message): the verdict and all dispositions carry over, and `base_stale` means
  "re-run CI". Check once that the patch still applies cleanly and that the changed base files
  do not feed it — its callers, config or dependencies. If they do, review those impact paths
  (§Rounds), not the whole diff.
- **Different patch-id:** the next round reviews the delta since the last reviewed head and its
  impact paths (§Rounds).
- Tests-, docs- or lint-only differences still count as a different patch; the delta review
  is then small by construction.
- For the lead's own PRs, patch-id carryover covers only the independent review verdict and finding
  dispositions. It never covers the lead's test runs or the same-family verifier verdict; record
  those separately on the final head in `lead` §Ledger.

## Openers

Before nontrivial work, run the `robin-mode` (rstack) openers and prove the result as its §Done
says.
