# reap — 끝난 pane 의 회수

## 6. 누가 거두나

### 6-0. 끝난 pane 은 노드 스윕이 닫는다 — 이 표가 정본

노드 스윕은 노드마다 5분 간격으로 돈다. pane 을 닫기 전에 마지막 화면을 hk 문서 `screens/<job>/pane-screen.txt` 에 먼저 남긴다. 스윕의 동작은 panewire 저장소 `docs/pane-sweep.md`(panewire@bb1a946c)가 정본이고, 이 표는 그 `Which rule closes a pane` 의 요약이다. **mergewake 는 pane 을 닫지 않는다.** 머지되면 hk task 를 `merged` 로 바꿔 구현 워커를 스윕 대상으로 만들고, 머지 뒤 main 의 CI 가 green 이면 worktree 와 branch 를 지운다(`reap.worktree_after` 는 그 위에 더하는 선택 지연이고 기본값은 0 이다).

| Pane | 누가 닫고, 언제 |
|---|---|
| 구현 워커: hk task 가 merged·completed·dropped 이거나, 잡이 handoff·revoke 됐거나 쿼타 인계로 lost 됐다 | 노드 스윕: 10분 유휴 뒤. 늦어도 1시간이 지난 뒤 첫 회차 |
| 구현 워커가 끝났고 PR 이 없거나, task 가 다른 잡을 가리킨다 | 노드 스윕: 끝난 뒤 1시간 |
| 살아 있거나 lost 인 구현 워커: task 가 다른 잡을 가리킨다 | 노드 스윕: 활동 없이 1시간, 유휴일 때 |
| 완료한 작성자: PR 이 열려 있거나, task 가 열려 있고 그 잡에 묶여 있다 (PR 이 없음이 확인된 잡과 `--keep` 은 제 행을 따른다) | 닫지 않는다. 아직 그 PR 의 작성자다 |
| 구현 워커와 `lead` 가 아닌 역할(리뷰어·자문 등)의 끝난 잡 | 노드 스윕: 끝난 뒤 1시간, 유휴면 더 일찍 |
| 다른 잡으로 교체된 잡 | 노드 스윕: working 이 아닌 첫 회차 |
| `--keep` pane (구현 워커·리뷰어·자문) | 노드 스윕: 끝난 뒤 하루. PR 이 열려 있어도 닫으므로, PR 보다 오래 남아야 하는 작성자에는 `--keep` 을 주지 않는다 |
| 스폰 실패 (`job.spawned` 없음). 뒤에 revoke·handoff·lost 된 것도 같다 | 노드 스윕: 마지막 이벤트 뒤 24시간 |
| 조용한 구현 워커 (`--keep` 제외): 살아 있거나 lost 이고, 열린 task 가 여전히 그 잡을 가리킨다. task 가 `reviewing` 이 아니고, 열린 PR 도 `job.joined` 도 없다 | 24시간 활동이 없으면 주인 레인에 닫을 시각과 함께 한 번 알린다 (아래). 노드 스윕: 마지막 활동 뒤 48시간, 그 알림 뒤 24시간보다 이르지 않게, 유휴일 때. 답을 못 받은 질문이 있어도 닫는다 |
| 그 밖에 끝나지 않은 잡: task 가 `reviewing` 이거나, PR 이 열려 있거나, `job.joined` 가 있거나, 구현 워커가 아니거나, `--keep` 이다 | 시각으로는 닫지 않는다. 24시간 활동이 없으면 주인 레인에 한 번 알린다 (아래). 리뷰어·자문은 제한 시간이 지나면 스윕이 잡을 끝내고, 그 뒤는 끝난 잡의 행을 따른다 |
| `lead` pane | 닫지 않는다. 스폰 실패만 위 행을 따른다 |
| panewire 가 띄우지 않은 pane (셸, 디자인 세션, 손으로 띄운 뒤 죽은 탭) | 도구 없음. 주인이 닫거나, 운영자 요청 시 스윕 (§6-5) |

**낡은 pane 알림(`stale-pane-<job>-…`, type `findings`)을 받으면** 스윕이 스스로 판단하지 못한 잡이라는 뜻이다. 주인 레인은 pane 이 아니라 잡과 task 를 사실대로 만든다. 하루 넘게 유휴인 pane 의 목록은 호스트마다 hk 문서 `ops/stale-panes/<machine id>` 하나다.

| 잡의 사실 | 할 일 |
|---|---|
| 연결된 PR 이 OPEN 이다, 또는 PR 의 state 를 읽을 수 없다 | 없다. 작성자 pane 이므로 남긴다. 사유 `task_bound` 만으로는 이 행이 아니다: PR 이 닫혔거나 머지됐거나 없으면 아래 행에서 고른다 |
| 일이 남았고 이 잡이 계속한다 | 알림에 적힌 닫을 시각 전에 답이나 지시를 그 pane 에 보낸다 (`relay.md` §3-3). 보내면 48시간을 처음부터 다시 센다 |
| 일이 끝났다 | 워커가 `panewire done` 으로 끝내게 하거나 hk task 를 사실대로 전이한다. 닫는 것은 스윕이다 |
| 버린 일이다 | `panewire jobs close --lane <주인 레인> --job <잡>`. 연결된 PR 이 없거나 `gh pr view <n> --json state` 가 OPEN 이 아니어야 하며(조회가 실패하거나 판독할 수 없으면 남긴다), 답을 기다리는 결정이 없어야 한다 |
| 알림이 손으로 닫으라고 한다 (주인 레인 없음, `--keep`) | 알림이 손으로 닫으라고 해도 pane 을 남긴다. `--keep` 은 잡이 끝나면 하루 뒤 스윕이 닫는다. 주인 레인이 없는 잡은 도구 결함으로 올린다 |

**닫은 알림(`silent-close-<job>-…`, type `findings`)을 받으면** 스윕이 조용한 구현 워커의 pane 을 이미 닫은 것이다. task 는 열린 채이고 그 task 에서 일하는 잡은 없다. worktree 와 branch 는 커밋하지 않은 변경까지 남아 있고, 알림에 화면 문서와 worktree 경로가 있다. 주인 레인이 하나를 고른다: 일이 남았으면 후속 작업자를 띄우고(`wake` §BLOCKED), 아니면 hk task 를 사실대로 전이한다.

세션은 끝난 pane 을 손으로 닫지 않는다. `panewire reap --apply` 를 일상 회수로 돌리지도 않는다. 세션이 할 일은 잡이나 task 를 사실대로 끝내는 것이다(`panewire done`, hk 전이). 닫는 것은 도구다. 표의 시각을 넘기고도 열려 있는 pane 은 도구의 결함이다: 증거와 함께 panewire 설계 레인에 올리고, pane 은 그대로 둔다.

### 6-1. 닫지 않는 pane 과 이름 있는 예외

- 열린 PR 의 작성자 pane 은 **절대 회수하지 않는다.** 세션에 예외는 없다. 노드 스윕의 예외는 `--keep` 작성자 하나다(§6-0).
- 표의 마지막 행(panewire 가 띄우지 않은 pane)과 스윕이 닫지 못한 잡은 세션이 손으로 닫지 않는다. 남는 길은 버린 일의 `panewire jobs close`(§6-0 알림 표), 운영자 요청 시 스윕(§6-5), 이름 있는 예외 한 건(§6-6)뿐이다.
- 이름 있는 예외를 찾을 때도 세션 기억으로 목록을 만들지 않는다:

```bash
panewire jobs list --lane <내 레인> --json     # 내 job 목록 (세션 기억 아님)
# 각 job → jobs/<job_id>/events/*job.claim.json 의 agent_label
#   (hk 에 이 값을 돌려주는 조회가 없다 — handoffkeep jobs 는 skills-report 뿐이다 — 그래서 로컬 파일을 읽는다)
panewire find <agent_label>                  # → pane_id · status
herdr pane close <pane_id>                   # 예외 한 건을 닫을 때만 (§6-2, §6-4)
```
**세션 기억으로 목록을 만들지 마라.** compact 되면 사라진다. 정본은 panewire hub + job 이벤트다. 산출물의 정본은 hk 다: job 기록(state·`report_doc`·`report_sha256`·`result`)과 hk 문서(`reports/<job>/…`, `screens/<job>/pane-screen.txt`). `~/work/herdr-inbox/jobs/` 의 job 디렉터리는 scratch 이며, hk 가 산출물을 확인한 뒤 약 3일 지나면 TTL 패스(`panewire reap --apply --expire-job-dirs` 또는 노드 설정 `[reap] job_dir_ttl` 로 켤 때만)가 지울 수 있다. 손으로 지우지 않는다 — job 디렉터리가 있으면 fleet job 이라는 계약이 그대로다.

### 6-2. 이름 있는 예외의 회수 조건 — 모두 만족할 때만

1. **job 이 terminal** — 머지·close·escalation **완료**. 이건 네 판단이다.
2. **산출물이 hk 에 확보** — job 기록의 `report_doc` 이 채워졌고 `handoffkeep doc list --prefix reports/<job>/`
   가 문서를 하나 이상 보여 준다(basename 은 `report.md`·`answer.md`·`-rN` 무엇이든 된다)(상속 스폰이면 부모 잡의 문서일 수 있다). 화면과 로컬 파일에만 있으면 닫는 순간
   증거가 소실된다.
3. **pane 이 비-working**.

### 6-3. 비-working 은 회수 사유가 아니다

**라운드가 끝났을 뿐 결정을 기다리는 중일 수 있다.** 그 세션에 재주입할 예정이면 남겨라.
2026-08-02 실사례: `uber-elig-worker` 가 `NEEDS_INFO` 로 정지해 idle 이었는데, 운영자 결정이
나온 뒤 **같은 세션에 재주입**해 이어갔다. 컨텍스트가 자산이었다.

### 6-4. `pane close` 만 쓴다

`herdr tab close` 는 쓰지 마라 — 같은 탭에 분할된 다른 pane 이 함께 죽는다
(2026-07-20 실사고: 수동 스폰한 pane 동반 사망). `pane close` 는 그 pane 만 닫는다.

### 6-5. 죽은 탭 스윕 — 운영자 요청 시에만

**`herdr agent list` 는 살아 있는 에이전트만 보여준다.** 스폰이 실패했거나 에이전트가
종료된 탭은 거기 없다. 운영자가 요청하면 **`herdr pane list` 에서 시작한다**:

```
herdr pane list → 해당 workspace pane 전수
분류:
  ① 살아 있는 에이전트 pane (agent list 와 대조)     → §6-0 표대로 (닫지 않는다)
  ② terminal_title 이 셸 프롬프트(<user>@…)          → 죽은 탭 후보. 그 pane 의 job 이 terminal 이고
                                                         보고서가 hk 에 올라가 있을 때(`report_doc`)만 닫는다. 아니면 둔다
  ③ 그 외 (판별 불가)                                 → 화면을 읽고 판단
```
- ②를 닫아도 잃는 것은 종료된 에이전트의 스크롤백뿐이다 — 산출물 정본은 hk 문서(`reports/<id>/…`)다.
- worktree 는 pane 과 별개다 — pane 을 닫아도 worktree 는 남는다.

### 6-6. `panewire reap` — 이름 있는 예외만

```bash
panewire reap --lane <내 레인> --job <잡>            # 미리보기: job=… action=reap|keep reason=…
panewire reap --lane <내 레인> --job <잡> --apply    # 이름 있는 예외 한 건의 실제 회수
```

- 후보는 terminal 잡이고, 그 뒤에 새 claim·reclaim·spawn 이 없고, `--grace`(기본 10m)가 지났고, `--keep` 영수증이 없고(`protected`), pane 이 working 이 아니며 이름·탭이 영수증과 같을 때다(`pane-working-or-mismatch`). close 직전에 잡 기록과 pane 을 다시 읽는다 — 잡이 되살아났으면 건너뛰고, pane 이 바뀌었으면 rc 75 로 멈춘다.
- `--apply` 전에 미리보기의 각 job 에 연결된 PR 번호로 `gh pr view <n> --json state` 를 확인한다. PR 이 `OPEN` 이면 그 job 을 적용 대상에서 빼고 pane 을 회수하지 않는다. PR 이 `MERGED` 또는 `CLOSED` 인 job 만 계속 검토한다.
- 연결된 PR 이 없는 job 은 기존 회수 조건으로 계속 검토한다.
- 조회가 실패하거나 state 를 판독할 수 없으면 해당 job 을 적용 대상에서 빼고 pane 을 남긴다.
- 열린 PR 의 작성자 pane 은 언제나 제외한다.
- panewire 는 `--apply` 에 `--lane` 을 강제하지 않는다 — 전역 회수는 금지이므로 항상 `--lane <내 레인>` 을 준다.
- `panewire reap` 은 §6-4 의 예외가 아니다 — 닫는 것은 panewire 가 그 잡을 위해 만든 pane 뿐이다. §6-2 의 1번(job 이 terminal 인가)도 대신 판단하지 않는다.

### 6-7. 백스톱

표의 시각을 넘기고도 열려 있는 pane 은 도구 결함이다(§6-0). **운영자 요청 시 스윕**은 이 규칙과 별개로 유지한다 — 자동화가 아니라 이중화다.
