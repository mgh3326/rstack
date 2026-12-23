#!/usr/bin/env bash
# hk is the record for fleet job artifacts (hk 3630, unit 6-5): the brief goes to
# hk and is spawned with `-p hk:doc/...`; the report is uploaded by
# `panewire done --report` under `reports/<job>/sha256/<S>.md` (hk 10074); job
# dirs are scratch. Pins the skill text, proves each pinned rule with a mutant
# that must go RED, and runs the reader selection of wake loop step 8 on fixture
# key lists.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$ROOT" <<'PY'
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
sys.path.insert(0, str(root / "tests/lib"))
from contract import expect_red, flat, section  # noqa: E402


def read(rel):
    return (root / rel).read_text(encoding="utf-8")


docs = {
    "wake": read("skills/wake/SKILL.md"),
    "reap": read("skills/ops/references/reap.md"),
    "consult": read("skills/ops/references/consult.md"),
}

# Step 8's anchor in the worker brief's Done section: a mutant injects text here.
DONE_ANCHOR = "Readers pick the key by the newest-round rule in `wake` loop step 8."


def check(d):
    wake, reap, consult = d["wake"], d["reap"], d["consult"]

    # Step 3 (Brief) runs up to step 4.
    loop = section(wake, "## The loop")
    m = re.search(r"(?s)\n3\. \*\*Brief\.\*\*.*?\n4\. \*\*Model and host", loop)
    assert m, "wake step 3 (Brief) missing"
    step3 = m.group(0)
    put = step3.find("handoffkeep doc put --key brief/<date>/<job> --kind brief")
    assert put >= 0, "step 3 must put the brief with `handoffkeep doc put --key brief/<date>/<job> --kind brief`"
    assert "--task <id>" in step3[put:], "step 3 doc put must link the task with --task <id>"
    assert "--kind note" not in step3, "the brief kind is `brief`, not `note`"

    # The spawn dry-run (step 5) comes after the put and reads the hk doc.
    step5 = re.search(r"(?s)\n5\. \*\*Preview, then spawn\*\*.*?\n6\. ", loop)
    assert step5, "wake step 5 missing"
    spawn = step5.group(0)
    assert re.search(r"panewire spawn [^\n]*\\?\n?[^\n]*-p hk:doc/brief/<date>/<job>", spawn), (
        "step 5 spawn must use -p hk:doc/brief/<date>/<job>")

    # Worker Done: the writer proves the sha256 key, then names it exactly.
    done = flat(section(wake, "## Done"))
    key_check = "`handoffkeep doc get reports/<job>/sha256/$S.md > $T`"
    assert "--text '[<job>] READY | <pr> | hk:doc/reports/<job>/sha256/<S>.md'" in done, (
        "READY must name the exact key hk:doc/reports/<job>/sha256/<S>.md")
    assert key_check in done, "Done must prove the sha256 key with doc get (no listing)"
    assert "`S=$(shasum -a 256 ~/work/herdr-inbox/jobs/<job>/report.md | cut -d' ' -f1)`" in done, "Done must compute S"
    assert "hk:doc/reports/<job>/sha256/<S>.md" in done and "hk:doc/reports/<job>/'" not in done, (
        "READY must not name the prefix-only form hk:doc/reports/<job>/")
    assert done.find("`S=$(shasum") < done.find(key_check) < done.find("--type ready"), (
        "the key check must come after S is computed and before the READY emit")
    assert "hk:doc/reports/<job>/sha256/<S>.md" not in done[:done.find("`S=$(shasum")], "no READY text before the key check"
    assert "Never name a key that did not prove." in done
    assert "`jq -r .body $T | jq -r '.schema, .job_id, .report_sha256, .attachment_sha256'`" in done, "a manifest is proven by its fields"
    assert "`handoffkeep attach get $S -o $A` followed by `shasum -a 256 $A` prints $S." in done, "a manifest is proven by its attachment's sha256"
    assert "in place of `sha256/<S>.md`" in done, "the READY names the proven legacy key on the fallback branch"
    assert "The document is one of two forms; prove the form you got." in done, "Done states both forms"
    assert "prove that key the same way, with $S in place of the report digest" in done, (
        "the writer fallback names only a key that proves")
    assert "doc list --prefix reports/<job>/" in done and done.find("doc list --prefix reports/<job>/") < done.find("--type ready"), (
        "the fallback listing comes before the READY emit")
    assert "pick the newest round by the newest-round rule, and compare" not in done, (
        "the writer never picks the newest round among all keys: it proves its own sha256 key")
    assert "(hk upload failed)" in done and "local path" in done, "READY must name the local-path fallback with (hk upload failed)"
    assert "jq -r '.sha256, .job' $T" in done and "shasum -a 256" in done, "the inline form is proven by sha256 and job"
    assert done.find("shasum -a 256") < done.find("--type ready"), "the sha256 comparison must come before the READY emit"
    assert not re.search(r"report= path|from the printed|basename of the", done), "no report= derivation rule may remain in Done"
    assert "panewire done <job> --report" in done, "the worker must end with panewire done <job> --report"
    assert not re.search(r"READY \| <pr> \| ~/work/herdr-inbox/jobs", done), "READY must not name the local report path"

    # reap.md: job dirs are scratch; the hk job record is the record.
    r = flat(reap)
    assert re.search(r"job 디렉터리는 scratch|job dir[^.]*scratch|scratch", r), "reap.md must say job dirs are scratch"
    assert "doc list --prefix reports/<job>/" in r, "reap.md must check uploads with doc list --prefix reports/<job>/"
    assert "doc get reports/<job>/report.md" not in r, "reap.md must not require a literal report.md"
    assert "report_doc" in r and "screens/<job>/pane-screen.txt" in r, (
        "reap.md must name the hk job record (report_doc) and the hk pane-screen doc")

    # consult.md: the answer is read back from hk.
    assert "reports/consult-<" not in flat(consult), "consult.md must read by the consult job id, not a label path"
    assert "doc list --prefix reports/<consult job>/" in flat(consult)
    assert "doc get reports/consult-" not in flat(consult), "consult.md must not read a fixed answer.md"
    assert "doc list --prefix reports/<job>/" in flat(wake), "wake readers must list uploads by prefix"
    assert "doc get reports/<job>/report.md" not in flat(wake), "wake must not read a fixed report.md"
    fw = flat(wake)
    assert "start with the literal `reports/<job>/`" in fw and "no further `/`" in fw, "wake step 8 must state the literal-prefix filter"
    # Reader with no key: the sha256 branch wins by newest created_at, the old rule is the fallback.
    assert "if any is under `reports/<job>/sha256/`, take the one with the newest `created_at`" in fw, (
        "wake step 8: a reader with no key takes the newest sha256 key first")
    assert "SQL LIKE" in fw and "take the highest `-rN` among the keys with no further `/`" in fw, (
        "wake step 8 keeps the old rule as the fallback and the LIKE caveat")
    assert "a list of exactly 100 rows may be cut short" in flat(loop), "wake step 8 must cap the listing: doc list has no cursor"
    assert "`handoffkeep attach get <attachment_sha256> -o <file>`" in fw, "wake step 8 must read a manifest through its attachment"
    fc = flat(consult)
    i = fc.find("Confirm the sha before `[consult-done]`")
    assert i >= 0, "consult must have a sha-confirm step before [consult-done]"
    cn = fc[i:fc.find("The asking session reads", i)]
    assert "`.sha256, .job`" in cn and "manifest" in cn and "shasum -a 256" in cn, "consult sha step must name both proofs"
    assert "(hk upload failed)" in cn and "local answer path" in cn, "consult sha step must name the (hk upload failed) fallback"
    assert "writer in `wake` §Done" in cn, "consult sha step must point to the writer check in wake §Done"
    # Every consult reader must name wake step 8's literal-prefix filter (LIKE `_` also matches `consult-api`).
    readers = [l for l in consult.splitlines() if "doc list --prefix reports/<consult job>/" in l]
    assert readers, "consult.md must have doc list readers"
    for l in readers:
        assert ("literal" in l or "리터럴" in l) and "step 8" in l, "consult reader must point to wake step 8 and its literal-prefix filter: " + l.strip()
    # Failure marker: readers must honor "(hk upload failed)" before selecting from hk (step 8 is the one statement).
    i8 = fw.find("Newest-round rule")
    r8 = fw[i8:i8 + 2400]
    assert "(hk upload failed)" in r8 and "older" in r8, "step 8 must make readers honor (hk upload failed) and never substitute an older round"
    cl = consult.splitlines()
    for n, l in enumerate(cl):
        if "doc list --prefix reports/<consult job>/" in l and "reports/<consult job>/` (" in l or "정본은 hk" in l:
            w = " ".join(cl[max(0, n - 1):n + 4])
            assert "failure-marker" in w or "실패 표지" in w, "consult reader must mention the failure marker check: " + l.strip()


def check_no_job_dir_brief():
    for path in sorted((root / "skills").rglob("*.md")):
        text = path.read_text(encoding="utf-8")
        assert "-p ~/work/herdr-inbox/jobs/" not in text, f"{path}: -p still names a job-dir brief"


check(docs)
check_no_job_dir_brief()
print("PASS hk brief/report paths")

# Required raw texts (single lines in the skill files): each must be present once, and deleting it must go RED.
REQUIRED = [
    ("wake", "--text '[<job>] READY | <pr> | hk:doc/reports/<job>/sha256/<S>.md'", "ready-names-exact-key"),
    ("wake", "`handoffkeep doc get reports/<job>/sha256/$S.md > $T`", "writer-fetches-sha256-key"),
    ("wake", "`jq -r '.sha256, .job' $T` prints $S and <job>.", "writer-inline-proof"),
    ("wake", "`jq -r .body $T | jq -r '.schema, .job_id, .report_sha256, .attachment_sha256'`", "writer-manifest-fields"),
    ("wake", "`handoffkeep attach get $S -o $A` followed by `shasum -a 256 $A` prints $S.", "writer-manifest-attachment"),
    ("wake", "The document is one of two forms; prove the form you got.", "writer-two-forms"),
    ("wake", "in place of `sha256/<S>.md`", "ready-legacy-key-named"),
    ("wake", "a list of exactly 100 rows may be cut short, so select nothing from it", "reader-listing-cap"),
    ("wake", "`handoffkeep attach get <attachment_sha256> -o <file>`", "reader-manifest-attachment"),
    ("wake", "`S=$(shasum -a 256 ~/work/herdr-inbox/jobs/<job>/report.md | cut -d' ' -f1)`", "writer-computes-S"),
    ("wake", "Never name a key that did not prove.", "never-name-unproven-key"),
    ("wake", "prove that key the same way, with $S in place of the report digest.", "writer-fallback-old-rule"),
    ("wake", "if any is under `reports/<job>/sha256/`, take the one with the newest `created_at`", "reader-sha256-newest-created-at"),
    ("consult", "`handoffkeep doc get reports/<consult job>/sha256/$S.md` must prove $S, inline (`.sha256, .job`) or as a manifest with its attachment", "consult-proves-sha256-key"),
    ("consult", "`S=$(shasum -a 256 <answer file> | cut -d' ' -f1)`", "consult-computes-S"),
]
count = 0
for doc, text, label in REQUIRED:
    assert docs[doc].count(text) == 1, f"fixture: {label}: {text!r} must occur once in {doc}"
    expect_red(f"required-{label}-deleted", check, {**docs, doc: docs[doc].replace(text, "", 1)})
    count += 1

# Forbidden: the prefix-only READY and the writer that picks the newest round among all keys.
assert docs["wake"].count(DONE_ANCHOR) == 1, "fixture: Done anchor not unique"
PREFIX_READY = "\npanewire emit --kind lane.event --lane <parent-lane> --type ready --event-id <job>-ready --text '[<job>] READY | <pr> | hk:doc/reports/<job>/'\n"
SKIPS_SHA = "\nlist `handoffkeep doc list --prefix reports/<job>/`, pick the newest round by the newest-round rule, and compare\n"
for label, injected in (("forbidden-prefix-only-ready-injected", PREFIX_READY),
                        ("forbidden-writer-newest-round-injected", SKIPS_SHA)):
    expect_red(label, check, {**docs, "wake": docs["wake"].replace(DONE_ANCHOR, DONE_ANCHOR + injected, 1)})
    count += 1

# A reader rule that drops the sha256-first branch is RED.
expect_red("reader-newest-round-substituted", check, {
    **docs,
    "wake": docs["wake"].replace(
        "if any is under `reports/<job>/sha256/`, take the one with the newest `created_at`",
        "take the highest `-rN`", 1),
})
count += 1

# ---- Reader selection (wake loop step 8, no-key branch), executed on fixture key lists. ----
# rows: (key, created_at). The LIKE match is the SQL pattern of `doc list --prefix`: `_` matches any one character.


def like_match(prefix, key):
    rx = "".join("." if c == "_" else re.escape(c) for c in prefix)
    return re.match(rx, key) is not None


def round_of(key):
    m = re.search(r"-r(\d+)\.md$", key)
    return int(m.group(1)) if m else -1


def select_reader_key(job, rows):
    prefix = f"reports/{job}/"
    if sum(1 for k, _ in rows if like_match(prefix, k)) >= 100:
        return None  # doc list returns at most 100 rows by key and has no cursor: a full page may be cut short
    keys = [(k, t) for k, t in rows if like_match(prefix, k) and k.startswith(prefix)]  # literal filter
    sha = [(k, t) for k, t in keys if k.startswith(prefix + "sha256/")]
    if sha:
        return max(sha, key=lambda kt: kt[1])[0]
    old = [k for k, _ in keys if "/" not in k[len(prefix):]]
    rounds = [k for k in old if round_of(k) >= 0]
    if rounds:
        return max(rounds, key=round_of)
    return old[0] if old else None


JOB = "pw-9994-evidence-process"
FIXTURES = [
    ("only sha256 keys: newest created_at wins", JOB, [
        (f"reports/{JOB}/sha256/{'a' * 64}.md", 1),
        (f"reports/{JOB}/sha256/{'b' * 64}.md", 3),
    ], f"reports/{JOB}/sha256/{'b' * 64}.md"),
    ("only old keys: highest -rN wins", JOB, [
        (f"reports/{JOB}/report.md", 0),
        (f"reports/{JOB}/report-r2.md", 5),
        (f"reports/{JOB}/report-r10.md", 4),
    ], f"reports/{JOB}/report-r10.md"),
    ("both: sha256 key wins over a newer old key", JOB, [
        (f"reports/{JOB}/report-r9.md", 9),
        (f"reports/{JOB}/sha256/{'a' * 64}.md", 1),
    ], f"reports/{JOB}/sha256/{'a' * 64}.md"),
    ("look-alike job matched by LIKE _ is excluded", "pw_9994", [
        (f"reports/pw-9994/sha256/{'c' * 64}.md", 9),
        ("reports/pw_9994/report.md", 1),
    ], "reports/pw_9994/report.md"),
    ("a full 100-row listing may be cut short: select nothing", JOB,
     [(f"reports/{JOB}/sha256/{i:064x}.md", i) for i in range(100)], None),
]
for label, job, rows, want in FIXTURES:
    got = select_reader_key(job, rows)
    assert got == want, f"reader fixture '{label}': got {got!r}, want {want!r}"
print(f"PASS reader selection cases={len(FIXTURES)}/{len(FIXTURES)}")

print(f"PASS mutants assertion-red={count}/{count}")
PY
