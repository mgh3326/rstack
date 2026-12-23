---
name: desk
description: The desk session's method for coordinating the fleet with the operator — record a commitment in hk before promising it, rebuild state in a fixed resume order after a start or compaction, search before `tasks add`, delegate investigation, stop after one spawn-failure fix, resolve chat answers in hk in the same turn, and keep one stage and one waiting-on on every open task. Use in the desk or coordinator session, at every reply that promises future work, after a restart or compaction, before creating a task, on a spawn failure, and when an operator answer arrives. Triggers - "desk", "데스크", "commitment", "I will", "하겠습니다", "resume", "compaction", "컴팩션", "이어서", "tasks add", "spawn failed", "decision backlog", "결정 정리".
---

# desk — coordinating the fleet with the operator

The desk coordinates. It judges intent, runs gates, orders deploys and carries the operator's
decisions (`wake` §Authority). Its context window is a bounded cache; hk, panewire and GitHub are
the record.

## Intake

**Prevents:** 세션이 닫힌 뒤 해당 레인으로 들어온 일이 수신함에 쌓여 누락되는 문제.

A desk session uses its lane name as its Claude session name (`claude --name <lane>` or `/rename <lane>`), so others can address it.

The desk takes a project's ESC decisions, spawn failures, merge holds and deploys only while that
project has no design session open — with one open they are the session's (`wake` §Authority). It
receives a closing session's one-line hand-off; a session sends no notice before touching a target
several projects share. Lane routes stay with the desk. A closed session's jobs keep
its lane as owner (`wake` §The loop step 5). 세션이 열려 있지 않은 레인으로 온 주문, ESC, READY,
finding은 desk가 받아 직접 처리하거나, 일이 많으면 다시 레인으로 나눈다. 다시 나눌 때는 운영자에게
해당 레포의 디자인 세션을 열어 달라고 하고, 세션이 열리면 그 세션에 일을 넘긴다. 수신함에 남겨
다음 세션을 기다리지 않는다. 보낸 쪽은 계속 그 레포의 디자인 레인으로 보낸다.

**The desk lane is inbox-only** (panewire#352): ESCs, spawn failures and READYs arrive as inbox
items, and the pane gets only an `[inbox] <desk lane>: N unread …` wake line. Handle that line by
`ops` `watching.md` §Inbox wake line.

An hk-delivered order to a lane with no open session is handled the same way: read it from the task record, acknowledge it with a task comment that names the order id, then take it as `wake` §Escalation and notifications says. The message text is not the order.

These rules are method, not enforcement: you apply them at fixed points (the end of a reply,
resume, before `tasks add`, a spawn failure, an operator answer), and no hook applies them for you.
Each section names the failure it prevents.
`<desk lane>` below is the lane this session runs as.

## Commitments

A commitment is any sentence that makes you or another lane owe a future action: "I will",
"next", "after X", "retry", "later", "다음에", "하겠습니다". A review you are waiting for counts.
Work you finish in this turn does not.

**Before you say "I will X", record it in hk.** Use a task, or a sub-task of the task it belongs
to once hk sub-tasks exist. Until then, use a task comment on the parent:

```sh
handoffkeep tasks comment <parent-id> --body 'next: <one concrete action>
owner: <lane that will do it>
trigger: <event | PR state | resume check | date>'
```

**Put the hk id in the sentence:** "I will retry the experiment (hk 1234, trigger: node restart
done)." A commitment sentence with no id is a defect; fix it before you send the reply.

**Every reply that makes promises ends with a `Commitments:` line listing ids:**
`Commitments: hk 1234, hk 1240`.

**Prevents:** promises made only in chat were lost: a retry, a fix worker, and a review left waiting
for hours.

## Resume

After a start or compaction, read in this order before you act on anything you remember:

1. `date '+%F %T %Z'` — every later line is judged against this time.
2. hk tasks with a next action — `handoffkeep tasks export --state <state> --limit 5000 --lane <desk lane>`
   for each open state, and `handoffkeep tasks comments <id>` for the latest `next:` lines. `tasks export` returns an envelope; check its `complete` and `truncated` fields before treating the rows as exhaustive.
3. Open decisions — the console Decisions view, `handoffkeep tasks export --limit 5000` filtered on `awaiting_decision` (`jq -r '.tasks[] | select(.awaiting_decision)'`; check `complete` and `truncated` first),
   and decision items in the inbox (§Decisions).
4. Inbox READY/ESC — `panewire inbox list --lane <desk lane> --json`. Read every item since the last
   resume, not only unread ones: a READY can arrive during a long turn and go unnoticed.
*Temporary (operator 2026-11-12, hk 4152): ends when panewire wakes the desk for a lane with no live session (hk 4150).*
그때까지 desk는 resume할 때와 다음에 깨어날 때 세션이 없는 레인들의 수신함도 직접 확인하고, 도착한 일을 처리한다.
5. Live jobs — `panewire jobs list --lane <desk lane> --json`, then each live job's pane state.
6. PRs awaiting gate — each PR named on a task or a READY:
   `gh pr view <url> --json state,headRefOid,reviewDecision` and `gh pr checks <url>`.

Once hk serves the desk ledger (hk 2773), the order becomes `handoffkeep ledger`. That command does
not exist yet.

Local agent memory is not the source of truth; hk is (hk 2781). Do not repeat an outside action you
recall (spawn, merge, deploy, comment) until steps 2–6 show what happened to it. Keep operating rules
in this skill, not in a memory index.

**Prevents:** the desk lost context across compactions and continued from whatever its summary kept.
Its newest lessons also sat past the load limit of its memory index, so a lesson it had already
written down was repeated.

## Before `tasks add`

Search open and recent tasks first:

```sh
handoffkeep tasks search <words...> [--project P] [--open]
```

It matches titles, Korean title translations, translated bodies and comment bodies across every
state, ranked by relevance. `--limit` accepts 1..50 (default 20); no match exits 0 with an empty
`tasks` list; `--open` keeps only unfinished tasks and cannot be combined with `--state`. When a
full `--limit` of rows comes back, narrow with `--project` or more words before you claim the work
is absent.

- A match covers the work: comment on it (§Commitments). Do not create a task.
- A similar subject that is really different: create it, and name the other task and why it differs in
  the first comment.
- **A retry is a new attempt on the same task, never a new task.** The same holds for a re-spawn, a
  second host or a changed brief.

**Prevents:** duplicate tasks for one piece of work, and about a dozen junk tasks from retries.

## Delegation threshold

**Investigation that would keep the desk off its queue for more than about ten minutes, or that
needs reading across several files or logs, goes to a background subagent (or a worker when it needs
another host), with the result written to an hk doc** (`handoffkeep doc put --key research/<date>/<slug> --file <path>`).
Short lookups whose target is known stay with the desk. Read the doc, not the raw evidence, and judge
from there.

The desk keeps deploy orders, operator decisions and spawn-failure handling wherever no design
session is open for that project. The repo's design session merges its `watch` revert PR, or the desk
while that repo has none open. The lead merges its own PRs directly under `lead` §Ledger; do not send
those PRs to the desk or another merger. mergewake reviews and merges worker PRs, and design sessions
spawn their own workers (`wake`). If a problem is inside a tool, its fix belongs to that tool's task
(§Spawn failure).

**Prevents:** the desk debugged spawn failures itself for an hour, on guessed causes, while everything
else it owed waited.

## Spawn failure

On one `SPAWN_FAILED` — the request ended without landing (`failed`, `refused`, `given_up` or
`retryable`; `ops` spawn §4-2):

1. Read the request id, reason and saved pane screen in the job directory once, and comment the
   request id and reason on the task. A submission refused before `ACCEPTED` has no request id: a
   tool cause takes the same steps, and the comment records the exit code and reason.
2. **File a task against the tool and stop** when the cause is in the tool; put the evidence paths on
   that task, order the tool lane — the order asks it to send the owner lane an `order` naming the
   blocked task when the cause task reads `deployed` — then comment the blocked task: `next:` to
   resume it, `trigger: hk <tool task> deployed`, plus the edge
   `handoffkeep tasks relate <tool task> --kind blocks --other <task>`. For a job whose owner lane
   has no session open, or that the desk owns, the desk makes the same one respawn by `wake` §On
   spawn failure when the trigger holds.
3. **A cause that is not in the tool gets no tool task and no trigger** (a bad brief, a login screen
   the desk cannot fix): leave the blocked task a `next:` line naming the fix, and take it to the
   operator through `ops` decision-request (`desk` §Decisions) with the request id, reason and evidence
   paths. A design session does not bring a tool fault to the desk while the tool's design lane has a session:
   it files the task in the tool's project and orders that lane (operator decision 421, `wake` §On spawn failure).
   The desk takes a design session's tool fault only when the tool's lane has no session (decision 113).

**Never replay the request** — not with another flag, not under a new job id before the cause is
fixed — and never launch it by another route; the one exception is the way back in `wake` §On spawn
failure. The hub holds the job and task reservation until the request ends — except a
`retryable` attempt, which releases it while the request stays the hub's (`wake` §The loop step 6) —
and a caller-side attempt escapes its back-off, cross-attempt exclusions and time limit.

**No host or model hopping, and no new task per attempt.** Another host or model hides the failure.

**Prevents:** an hour of host and model changes against a login screen that no re-spawn could fix,
with a new task minted per attempt.

## Decisions

Follow hk:doc `policy/operator-facing-korean`: operator-facing text is Korean; identifiers, code and commands stay as they are; English-only text gets a stored Korean translation.

No plan step makes the operator's look or confirmation a step (hk:doc `policy/operator-not-a-gate`): a
reversible choice takes the recommended option, is recorded in hk with why and how to undo it, and work
goes on. The desk asks only what that policy keeps for the operator — numbered, with a recommendation,
once — then continues with what does not depend on the answer. The question goes out as plain text in the
desk's reply, never as a blocking question dialog (a chooser or a confirmation prompt), and the desk keeps
handling its inbox while it is open (operator decision 460).

The loop is `ops` decision-request §데스크 결정 루프. At the desk it comes down to three rules:

- **An answer given in chat is resolved in hk in the same turn**, before you act on it.
- **Asking again reuses the same request.** Never open a second one for the same question.
- **Open requests are reviewed at resume** (§Resume step 3), and each one gets a disposition.

**Prevents:** about 120 decision requests piled up, because questions went out as free text and
answers given in chat were never written back.

## Facts

Design sessions read only hk (`wake` §Settle before spawning), so a fact that is not in hk does not
exist for them.

**When the desk learns a fact that changes an hk task — a fix applied, a workaround, a respawn under a
new task — it comments the fact on every affected task in the same turn:**

```sh
handoffkeep tasks comment <id> --body '<the fact>'
```

For a respawn, name the new task id on the old task and the old task id on the new one.

§Before `tasks add` keeps a respawn on the same task; this covers one that already exists under a new task
(for example hk 2900 respawned as hk 2905): do not open another task for it, only record it on both.

**A brief the desk writes is put in hk at `brief/<date>/<job>` before the spawn**, as `wake` §The loop
step 3 does for a design session:

```sh
handoffkeep doc put --key brief/<date>/<job> --kind brief --task <id> --file <brief>
```

**Prevents:** design sessions read only hk, so a fix, workaround or respawn the desk knew of but did
not record was invisible to them.

## Task record

**Every open task has one stage and one waiting-on.** They live in the task's latest `next:` comment. Read the table top-down; the first match wins.

| Stage | Waiting on | The comment names |
|---|---|---|
| decision | the operator | `decision: <request_id>` |
| review | a reviewer or the gate | `pr: <url>` and `trigger: review posted` or `trigger: checks done` |
| working | a job | `job: <id>` and `owner: <lane>` |
| queued | a trigger | `trigger: <event, PR state or date>` |
| parked | nobody | `reason:` and `revisit: <date>` |

A task that fits no row gets fixed or dropped at the next resume. "Later" with no trigger is not a
stage.

**Prevents:** open tasks with no next action and nobody named to act, so nothing surfaced them again.

## Time

**Clock times in records come only from `date` or the server.** The command forms are in `ops`
§Invariants. If you do not have the time from one of those two sources, write `time unknown`.

**Prevents:** estimated clock times were written into records and later read as fact.

## Containment

A containment is an operational stopgap, such as disabling host acceptance, excluding a model or
profile, blocking a lane, forbidding a retry, or requiring a manual repeat step. Before applying it,
record its action and scope, a root-cause hk task id (an investigation task if the cause is unknown),
and a release condition in hk. A containment agreed only in chat is void. Whoever releases it records
the release on the same task.

Keep one row per containment in the fixed hk doc key `ops/workaround-ledger`:

```text
- <action and scope> | root: hk <id> | release: <condition> | status: active|released | record: hk <ids>
```

Run `bin/containment-check` before applying and before releasing, piping the body from
`handoffkeep doc get ops/workaround-ledger` into it. Run the pipeline under `set -o pipefail`. Correct any reported rows first.

**Prevents:** a model-profile exclusion from a grade on 2026-11-05 had no decision record or
root-cause task.

## Related rules

| When | Read |
|---|---|
| A worker stopped after its first turn | `ops` spawn §4-3 |
| Choosing a harness for a lead or implementer | `robin-mode` roles.md |
