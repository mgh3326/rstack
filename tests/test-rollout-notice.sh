#!/usr/bin/env bash
# bin/rollout-notice names changed skills and the sections they changed; rc 1 when no skill changed.
set -euo pipefail
cd "$(dirname "$0")/.."
bin=$PWD/bin/rollout-notice

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
r=$tmp/repo
git init -q "$r"
g() { git -C "$r" -c user.name=t -c user.email=t@example.invalid "$@"; }

mkdir -p "$r/skills/wake/references" "$r/skills/ops" "$r/docs"
printf '# wake\n\nintro\n\n## The loop\n\nstep one\n\n## Merge gate\n\ngate text\n\n```sh\n# not a heading\n```\n' > "$r/skills/wake/SKILL.md"
printf '# ops\n\n## Routing\n\nrow\n' > "$r/skills/ops/SKILL.md"
printf 'readme\n' > "$r/docs/README.md"
g add -A && g commit -qm base
base=$(g rev-parse HEAD)

# Change: one line in wake "The loop", a new reference file, ops removed, a non-skill file.
sed -i.bak 's/step one/step one, without --wait/' "$r/skills/wake/SKILL.md" && rm "$r/skills/wake/SKILL.md.bak"
printf '# spawn\n' > "$r/skills/wake/references/spawn.md"
g rm -q "$r/skills/ops/SKILL.md"
printf 'readme 2\n' > "$r/docs/README.md"
g add -A && g commit -qm change
head=$(g rev-parse HEAD)

fails=0
ok() { echo "PASS $1"; }
bad() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

out=$("$bin" "$base" "$head" --repo "$r") || bad "rc 0 on a skill change" "rc $?"
want="[rstack] ROLLOUT ${base:0:7}..${head:0:7} | changed: ops (SKILL.md: removed); wake (SKILL.md: The loop | references/spawn.md: new file) | call Skill wake again before its next use; the text you loaded is older | ops removed: stop using it"
if [[ "$out" == "$want" ]]; then ok "notice names skills, files and sections"; else bad "notice" "got: $out"; fi
case "$out" in *"Merge gate"*|*"not a heading"*|*docs*) bad "only changed sections" "$out" ;; *) ok "unchanged sections and non-skill files left out" ;; esac

# No skill change: rc 1, empty stdout.
printf 'readme 3\n' > "$r/docs/README.md"
g add -A && g commit -qm docs-only
rc=0; out=$("$bin" "$head" HEAD --repo "$r" 2>/dev/null) || rc=$?
if [[ $rc -eq 1 && -z "$out" ]]; then ok "rc 1 and no output without a skill change"; else bad "no-skill range" "rc $rc out '$out'"; fi

# Bad revision: rc 2.
rc=0; "$bin" nope HEAD --repo "$r" >/dev/null 2>&1 || rc=$?
if [[ $rc -eq 2 ]]; then ok "rc 2 on a bad revision"; else bad "bad revision" "rc $rc"; fi

# B: deleting a whole section names the removed heading and no neighbour: the
# deleted blank line above "## Merge gate" sits in "The loop", and a blank old-side
# line must not attribute the section above.
b_before=$(g rev-parse HEAD)
python3 - "$r/skills/wake/SKILL.md" <<'EOF'
import sys
p = sys.argv[1]
text = open(p).read()
text = text.replace('\n## Merge gate\n\ngate text\n\n', '', 1)
open(p, 'w').write(text)
EOF
g add -A && g commit -qm "drop merge gate"
b_after=$(g rev-parse HEAD)
rc=0; out=$("$bin" "$b_before" "$b_after" --repo "$r") || rc=$?
if [[ $rc -eq 0 && "$out" == *"Merge gate (removed)"* && "$out" != *"The loop"* ]]; then ok "deleted section names the removed heading only"; else bad "removed section" "rc $rc out '$out'"; fi

# D: a mixed hunk that removes a whole section and adds a line in its place still
# names the removed heading.
d_before=$(g rev-parse HEAD)
python3 - "$r/skills/wake/SKILL.md" <<'EOF'
import sys
p = sys.argv[1]
text = open(p).read()
text = text.replace('## The loop\n\nstep one, without --wait\n', 'loop notes inline\n', 1)
open(p, 'w').write(text)
EOF
g add -A && g commit -qm "fold the loop"
d_after=$(g rev-parse HEAD)
rc=0; out=$("$bin" "$d_before" "$d_after" --repo "$r") || rc=$?
if [[ $rc -eq 0 && "$out" == *"The loop (removed)"* ]]; then ok "mixed hunk names the removed section"; else bad "mixed hunk removed section" "rc $rc out '$out'"; fi

# C: a vendored skill listed in INSTALL counts; one outside it is ignored.
mkdir -p "$r/third_party/pstack/skills/vlisted" "$r/third_party/pstack/skills/vunlisted"
printf '# listed\n' > "$r/third_party/pstack/skills/vlisted/SKILL.md"
printf '# unlisted\n' > "$r/third_party/pstack/skills/vunlisted/SKILL.md"
printf '# comment\n\nvlisted\n' > "$r/third_party/pstack/INSTALL"
g add -A && g commit -qm "vendored fixture"
v_base=$(g rev-parse HEAD)
printf '# listed\n\nmore\n' > "$r/third_party/pstack/skills/vlisted/SKILL.md"
g add -A && g commit -qm "change listed vendored skill"
v_head=$(g rev-parse HEAD)
rc=0; out=$("$bin" "$v_base" "$v_head" --repo "$r") || rc=$?
if [[ $rc -eq 0 && "$out" == *"vlisted"* ]]; then ok "installed vendored skill is named"; else bad "vendored installed" "rc $rc out '$out'"; fi
u_base=$(g rev-parse HEAD)
printf '# unlisted\n\nmore\n' > "$r/third_party/pstack/skills/vunlisted/SKILL.md"
g add -A && g commit -qm "change unlisted vendored skill"
rc=0; out=$("$bin" "$u_base" HEAD --repo "$r" 2>/dev/null) || rc=$?
if [[ $rc -eq 1 && -z "$out" ]]; then ok "vendored skill outside INSTALL is ignored"; else bad "vendored unlisted" "rc $rc out '$out'"; fi

[[ $fails -eq 0 ]] || { echo "$fails failure(s)"; exit 1; }
echo "all rollout-notice checks passed"
