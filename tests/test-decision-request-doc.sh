#!/usr/bin/env bash
# #618 AC5: ops/references/decision-request.md must keep the decision-request contract
# (hk:doc task/2026-09-24/console-req-1 수정 AC A2·A3·A6·A7):
#
#   1. the CLI line `handoffkeep tasks decision-request` with the separate
#      recommendation / no-response / deadline flags;
#   2. record first, then notify with the returned request_id, and never
#      claim console visibility when the record failed (A6);
#   3. recommendation and default action are separate (A2);
#   4. a passed deadline is not an application; applied needs a receipt (A3);
#   5. the label limit is 300 bytes, not 300 characters (A7);
#   6. mutants (each rule removed) go RED through an assertion.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$ROOT" <<'PY'
import os
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
sys.path.insert(0, str(root / "tests/lib"))
from contract import expect_red, flat, section  # noqa: E402
doc_path = Path(os.environ.get("DECISION_REQUEST_DOC", root / "skills/ops/references/decision-request.md"))
doc_text = doc_path.read_text(encoding="utf-8")

HEADING = "## 운영자 결정 요청"


def check(text: str) -> None:
    raw_section = section(text, HEADING)
    sec = flat(raw_section)
    assert "handoffkeep tasks decision-request" in sec, "decision-request CLI line missing"
    for flag in ("--question", "--option", "--recommended", "--default-action", "--due"):
        assert flag in sec, f"CLI line must carry {flag}"
    # Keep the safety flag in the CLI template itself; a mention in prose
    # must not mask its removal from the producer command.
    cli_lines = raw_section.splitlines()
    cli_start = next((i for i, line in enumerate(cli_lines) if "handoffkeep tasks decision-request" in line), None)
    assert cli_start is not None, "decision-request CLI line missing"
    cli_block = [cli_lines[cli_start]]
    while cli_block[-1].rstrip().endswith("\\"):
        next_line = cli_start + len(cli_block)
        assert next_line < len(cli_lines), "decision-request CLI continuation is incomplete"
        cli_block.append(cli_lines[next_line])
    assert "--human-only" in flat("\n".join(cli_block)), "decision-request CLI line must carry --human-only"
    # hk 5131 (operator decision 396 grounds, decision 339 list): --human-only is the operator-only list
    # of hk:doc policy/operator-not-a-gate, not every merge or deploy question.
    assert re.search(
        r"operator-only list of hk:doc `policy/operator-not-a-gate` §What stays the operator's alone \(decision 339\) MUST carry `--human-only`",
        sec,
    ), "human_only scope rule (decision 339 operator-only list) missing"
    assert "Any `decision-request` about merge, deploy" not in sec, "old merge/deploy human_only list still present"
    assert re.search(
        r"Merge, deploy and settings questions are not on that list: they may be answered from dots with the operator's quoted words",
        sec,
    ), "merge/deploy/settings not-human_only rule missing"
    assert re.search(r"assistant judgement must never answer these.{0,100}hk refuses `human_only`", sec), "human_only assistant refusal reason missing"
    assert re.search(r"If unsure.{0,40}`--human-only`", sec), "human_only default-when-unsure rule missing"
    assert re.search(r"`human_only` 요청은 콘솔에서 답한다", sec), "human_only console-answer rule missing"
    assert "태스크가 없는 질문은 요청 전에 먼저 질문하는 레인의 프로젝트에 `kind=decide` 태스크를 만든다" not in sec, "old hand-made kind=decide rule still present"
    assert "시도만 기록" not in sec, "removed session-resolve attempt-only claim still present"
    # hk 5206 (operator decisions 400, 417): a human-only pane answer closes with the session-channel
    # command; a no-task question uses decisions ask --new-task; the asking session closes the decide
    # task: since hk 5201 shipped, hk closes it with the answer.
    assert re.search(r"decisions ask --new-task", sec), "no-task decisions ask --new-task rule missing"
    assert re.search(r"decisions resolve request <dr-id> --channel session --quote", sec), "human-only session-channel close missing"
    assert re.search(r"human-only 가 아닌 요청은 `tasks decision-resolve` 로 닫아도 된다", sec), "non-human-only decision-resolve rule missing"
    sub = flat(section(text, "### human-only pane 답변 닫기"))
    assert "--responder operator" not in sub, "human-only close must not use --responder operator"
    assert re.search(r"요청이 닫히면 질문만 싣던 kind=decide 태스크는 hk 가 그 답과 함께 닫는다\(handoffkeep hk 5201\)", sub), "hk closes the decide task with the answer missing"
    assert "hk 5201 이 배포되기 전까지" not in sub, "expired hk 5201 temporary line still present"
    assert re.search(r"dots.{0,60}operator-only 요청에 답할 수 없다", sec), "dots operator-only refusal missing"
    assert "RefuseOperatorOnly" in sec, "hk refusal reason missing"
    assert "DecisionResultPendingConfirmation" in sec, "pending-confirmation fact missing"
    assert re.search(r"답이 오는 곳은 pane, 콘솔, dots 중 하나다", sec), "answer channels missing"
    assert re.search(r"pane 으로 받은 답은 같은 턴에 운영자의 말 그대로", sec), "pane-answer same-turn close missing"
    assert re.search(r"inbox 알림이 아니라 hk 기록", sec), "hk-record-over-notice rule missing"
    assert "GPT Dots may answer a `human_only` request only as `operator_decided`" not in sec, "removed GPT Dots sentence still present"
    assert "#580" not in sec, "removed #580 sentence still present"
    assert re.search(r"기록 먼저.{0,40}request_id", sec), "record-first-then-notify-with-request_id rule missing (A6)"
    assert re.search(r"NOT recorded.{0,80}통지하지 않는다", sec), "no console-visibility claim on a failed record (A6)"
    # M2 (#48): an unconfirmable write is UNKNOWN — check tasks show before
    # notifying, and claim neither recorded nor not recorded.
    assert re.search(r"UNKNOWN.{0,200}handoffkeep tasks show", sec), "UNKNOWN outcome must send the requester to tasks show first"
    assert re.search(r"알리기 전에.{0,120}tasks show", sec), "tasks show must come before any notification"
    assert re.search(r"\"기록됐다\"도\s*\"기록 안 됐다\"도 말하지 않는다", sec), "UNKNOWN must forbid both recorded and not-recorded claims"
    assert re.search(r"권고와 무응답 동작은 별개", sec), "recommendation/default separation missing (A2)"
    assert re.search(r"기한 경과는 적용이 아니다", sec) and "--receipt" in sec, "deadline != applied / receipt rule missing (A3)"
    assert re.search(r"300바이트.{0,40}300자가 아니다", sec), "300-byte (not character) label limit missing (A7)"
    assert "--supersedes" in sec and "decision-resolve" in sec, "supersede and resolve lines missing"
    # hk 12340: one matter is asked once, whichever session the operator settles it in.
    assert re.search(r"묻기 전에 열린 요청을 본다\.\*\* `handoffkeep decisions list --status open`", sec), "look at the open requests before asking missing"
    assert re.search(r"같은 문제를 묻는 요청이 이미 있으면 새 요청을 만들지 않고 운영자에게도 다시 묻지 않는다", sec), "no second request on one matter missing"
    other = flat(section(text, "### 다른 레인의 열린 요청이 이 세션에서 풀렸을 때"))
    assert re.search(r"어느 레인의 것이든 열린 요청이 묻는 문제를 정하면.{0,60}같은 턴에 그 요청에 기록한다", other), "settled-elsewhere request recorded in the same turn missing"
    assert re.search(r"고르지 않으면 요청은 열어 두고 그 태스크에 운영자 원문을 댓글로 남긴다", other), "words that choose no option become a comment missing"
    assert re.search(r"다시 꺼내기 전에 그 태스크의 최신 댓글을 읽는다", other), "read the newest comment before asking again missing"
    assert re.search(r"수치나 결과를 기다리는 요청은 선택지와 함께 다시 나열하지 않는다", other), "waiting request not listed again missing"
    assert re.search(r"기록된 요청의 답에만 쓴다\. 새 행동의 승인은 다른 세션이 대신 받아 전하지 않는다", other), "no approval by relay missing"


check(doc_text)
print("PASS decision-request.md contract")

mutants = [
    ("cli-line-removed", doc_text.replace("handoffkeep tasks decision-request", "handoffkeep tasks transition")),
    ("human-only-cli-flag-removed", doc_text.replace("[--block] [--human-only]", "[--block]", 1)),
    ("human-only-rule-removed", re.sub(r"(?m)^- A `decision-request` on the operator-only list.*\n", "", doc_text, count=1)),
    ("human-only-old-merge-deploy-list-readded", doc_text.replace(HEADING, HEADING + "\n- Any `decision-request` about merge, deploy, spend (money, paid quota, purchases), tokens/credentials/external access, host/security settings, or policy/gate/cap exceptions MUST carry `--human-only`.", 1)),
    ("merge-deploy-as-human-only-readded", doc_text.replace("Merge, deploy and settings questions are not on that list", "Merge, deploy and settings questions are on that list", 1)),
    ("human-only-console-answer-removed", doc_text.replace("`human_only` 요청은 콘솔에서 답한다", "`human_only` 요청도 dots 에서 답한다", 1)),
    ("old-hand-made-kind-decide-readded", doc_text.replace(HEADING, HEADING + "\n- 태스크가 없는 질문은 요청 전에 먼저 질문하는 레인의 프로젝트에 `kind=decide` 태스크를 만든다.", 1)),
    ("no-task-ask-new-task-removed", doc_text.replace("`handoffkeep decisions ask --new-task", "`handoffkeep tasks add", 1)),
    ("human-only-session-channel-removed", doc_text.replace(" --channel session --quote '<운영자 원문>'", "", 1)),
    ("non-human-only-resolve-removed", doc_text.replace("human-only 가 아닌 요청은 `tasks decision-resolve` 로 닫아도 된다", "human-only 가 아닌 요청도 세션 채널로 닫는다", 1)),
    ("decide-task-close-removed", doc_text.replace("요청이 닫히면 질문만 싣던 kind=decide 태스크는 hk 가 그 답과 함께 닫는다(handoffkeep hk 5201)", "요청이 닫히면 물은 세션이 kind=decide 태스크를 닫는다", 1)),
    ("hk-5201-temporary-line-readded", doc_text.replace("### human-only pane 답변 닫기\n", "### human-only pane 답변 닫기\nhandoffkeep hk 5201 이 배포되기 전까지는 hk 가 대신 닫지 않으므로 물은 세션이 닫는다.\n", 1)),
    ("human-only-responder-operator-injected", doc_text.replace("### human-only pane 답변 닫기\n", "### human-only pane 답변 닫기\n- human-only pane 답변은 `--responder operator` 로 닫는다.\n", 1)),
    ("removed-attempt-claim-injected", doc_text.replace(HEADING, HEADING + "\n- 세션의 `decision-resolve` 는 그 요청에 시도만 기록하고(`pending_confirmation`), 요청은 검증된 답을 기다린다.", 1)),
    ("record-first-removed", doc_text.replace("기록 먼저, 알림에 request_id", "알림")),
    ("failed-record-claim", doc_text.replace("통지하지 않는다", "통지한다")),
    ("default-merged-into-recommendation", doc_text.replace("권고와 무응답 동작은 별개다", "권고가 곧 기본값이다")),
    ("deadline-means-applied", doc_text.replace("기한 경과는 적용이 아니다", "기한이 지나면 적용된 것으로 본다")),
    ("label-300-chars", doc_text.replace("300바이트**(한글 300자가 아니다", "300자**(")),
    ("section-removed", doc_text.replace(HEADING, "## 기타")),
    ("unknown-line-removed", re.sub(r"(?m)^- \*\*결과 미확인.*?(?=^- \*\*권고와)", "", doc_text, flags=re.S)),
    ("unknown-claims-not-recorded", doc_text.replace("\"기록됐다\"도\n  \"기록 안 됐다\"도 말하지 않는다", "\"기록 안 됐다\"고 알린다")),
    ("unknown-notify-first", doc_text.replace("누구에게도 알리기 전에", "알린 뒤에")),
    ("dots-refusal-removed", re.sub(r"(?m)^- ChatGPT\(dots\) 채널은.*\n", "", doc_text, count=1)),
    ("refuse-token-removed", doc_text.replace("RefuseOperatorOnly", "Allowed", 1)),
    ("pending-token-removed", doc_text.replace("DecisionResultPendingConfirmation", "Confirmed", 1)),
    ("answer-channels-removed", re.sub(r"(?m)^- 답이 오는 곳은 pane.*\n", "", doc_text, count=1)),
    ("pane-close-removed", doc_text.replace("pane 으로 받은 답은 같은 턴에 운영자의 말 그대로", "pane 답은 나중에", 1)),
    ("hk-record-removed", doc_text.replace("inbox 알림이 아니라 hk 기록", "inbox 알림대로", 1)),
    ("dots-may-answer-human-only-readded", doc_text.replace(HEADING, HEADING + "\n- GPT Dots may answer a `human_only` request only as `operator_decided`, with the operator's verbatim quote and exact `request_id`; GPT Dots' own judgement never closes it.", 1)),
    ("open-requests-look-removed", doc_text.replace("`handoffkeep decisions list --status open`", "기억", 1)),
    ("second-request-allowed", doc_text.replace("새 요청을 만들지 않고 운영자에게도 다시 묻지 않는다", "새 요청을 만든다", 1)),
    ("settled-elsewhere-left-open", doc_text.replace("물은 레인이 다시 묻게 두지 않고 같은\n턴에 그 요청에 기록한다", "물은 레인이 다시 묻는다", 1)),
    ("no-option-words-dropped", doc_text.replace("그 태스크에 운영자 원문을 댓글로 남긴다", "지나간다", 1)),
    ("newest-comment-read-removed", doc_text.replace("그 태스크의 최신 댓글을 읽는다", "그대로 꺼낸다", 1)),
    ("waiting-request-listed-again", doc_text.replace("선택지와 함께 다시 나열하지 않는다", "선택지와 함께 다시 나열한다", 1)),
    ("approval-by-relay-allowed", doc_text.replace("새 행동의 승인은 다른 세션이 대신 받아 전하지 않는다", "새 행동의 승인도 전할 수 있다", 1)),
    ("console-button-580-readded", doc_text.replace(HEADING, HEADING + "\n- 콘솔의 답변 버튼은 #580 소관이다. 그 전까지 운영자는 pane 으로 답하고 요청한 레인이 기록한다.", 1)),
]
for label, text in mutants:
    assert text != doc_text, f"{label} mutant did not change the text"
    expect_red(label, lambda t=text: check(t))
print(f"PASS mutants assertion-red={len(mutants)}/{len(mutants)}")
PY
