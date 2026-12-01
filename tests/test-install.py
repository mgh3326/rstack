import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parent.parent
M = json.loads((ROOT / 'install/sets.json').read_text())

def install_list():
    return [n for n in (ROOT / 'third_party/pstack/INSTALL').read_text().splitlines()
            if n and not n.startswith('#')]


# Operator decision 224 (hk 4424): these names leave every install set. Their files stay vendored in
# third_party/pstack, so they remain in INSTALL; the full set is the core skills plus INSTALL minus these.
REMOVED_FROM_SETS = [
    'teach', 'unslop', 'technical-writing', 'sharpen', 'in-your-own-words', 'correct',
    'typescript-best-practices', 'create-verification-skill', 'maintain-verification-skill',
    'create-formal-verification-skill', 'maintain-formal-verification-skill',
    'no-comments', 'recall', 'reflect', 'statechart',
]


def assert_removed_names_stay_out(sets):
    for setname, names in sets.items():
        leaked = set(REMOVED_FROM_SETS) & set(names)
        assert not leaked, f'{setname} set still names removed skills: {sorted(leaked)}'


class Manifest(unittest.TestCase):
    """INSTALL is the pstack allowlist; sets.json must not drift from it."""

    def test_full_set_is_core_plus_install(self):
        core = sorted(p.name for p in (ROOT / 'skills').iterdir() if (p / 'SKILL.md').is_file())
        full = M['sets']['full']
        self.assertEqual(len(full), len(set(full)), 'duplicate names in the full set')
        self.assertEqual(set(full), set(core) | (set(install_list()) - set(REMOVED_FROM_SETS)))

    def test_removed_names_stay_out_of_every_set(self):
        assert_removed_names_stay_out(M['sets'])
        self.assertLessEqual(set(REMOVED_FROM_SETS), set(install_list()))

    def test_readded_removed_name_goes_red(self):
        mutated = {name: list(names) for name, names in M['sets'].items()}
        mutated['full'].append('teach')
        with self.assertRaises(AssertionError):
            assert_removed_names_stay_out(mutated)

    def test_worker_set_is_a_subset_of_full(self):
        worker = M['sets']['worker']
        self.assertEqual(len(worker), len(set(worker)), 'duplicate names in the worker set')
        self.assertLessEqual(set(worker), set(M['sets']['full']))

    def test_every_harness_names_a_known_set(self):
        for name, harness in M['harnesses'].items():
            self.assertIn(harness['set'], M['sets'], name)

    def test_retired_gemini_harness_is_absent(self):
        self.assertNotIn('gemini', M['harnesses'])
        self.assertIn('agy', M['harnesses'])


class Install(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.home = Path(self.tmp.name)

    def run_install(self, *args, ok=True):
        r = subprocess.run([str(ROOT / 'install.sh'), *args], env={**os.environ, 'HOME': str(self.home)}, text=True, capture_output=True)
        self.assertEqual(r.returncode == 0, ok, r.stderr)
        return r

    def test_catalogs_and_idempotence(self):
        self.run_install('--dry-run')
        self.assertEqual(list(self.home.iterdir()), [])
        self.run_install()
        r = subprocess.run([str(ROOT / 'scripts/check-harness-skills.sh')], env={**os.environ, 'HOME': str(self.home)}, text=True, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        for h in M['harnesses'].values():
            self.assertEqual({p.name for p in (self.home / h['install_dir']).iterdir()}, set(M['sets'][h['set']]))
        self.assertFalse((self.home / '.agents/skills').exists())
        self.assertEqual(self.run_install().stdout, '')
        self.assertFalse((self.home / '.local/bin/fleet-rev').exists())
        self.assertFalse((self.home / '.local/bin/fleet-install').exists())
        self.assertFalse((self.home / '.local/bin/arbiter').is_symlink())

    def test_foreign_link_refusal_and_force(self):
        link = self.home / '.codex/skills/wake'
        link.parent.mkdir(parents=True)
        link.symlink_to('/foreign/missing')
        r = self.run_install(ok=False)
        self.assertIn('/foreign/missing', r.stderr)
        self.assertFalse((self.home / '.claude').exists())
        self.run_install('--force')
        self.assertEqual(link.resolve(), ROOT / 'skills/wake')

    def test_prune_old_flag_is_retired(self):
        # Built from fragments so this file never spells the retired flag (retired-name contract).
        retired_flag = '--prune' + '-old'
        r = self.run_install(retired_flag, ok=False)
        self.assertIn('unrecognized arguments', r.stderr)
        self.assertFalse((self.home / ('.agents/agent-skills' + '-backup')).exists())

    def test_regular_content_never_overwritten(self):
        link = self.home / '.codex/skills/wake'
        link.mkdir(parents=True)
        self.run_install('--force', ok=False)
        self.assertTrue(link.is_dir())

    def test_catalog_detects_duplicate_and_excluded(self):
        self.run_install()
        duplicate = self.home / '.agents/skills/wake'
        duplicate.mkdir(parents=True)
        (duplicate / 'SKILL.md').write_text('---\nname: wake\n---\n')
        excluded = self.home / '.agents/skills/arena'
        excluded.mkdir()
        (excluded / 'SKILL.md').write_text('---\nname: arena\n---\n')
        r = subprocess.run([str(ROOT / 'scripts/check-harness-skills.sh')], env={**os.environ, 'HOME': str(self.home)}, capture_output=True)
        self.assertNotEqual(r.returncode, 0)

class SymlinkedRoot(unittest.TestCase):
    """hk 7811 (consult 7709, verdict B): the panewire executor switches ~/.agents/rstack between
    exported versions by symlink. Links must be written and owned through that stable path, so the
    real dir -> A -> B (adds bin/newtool) -> C -> B -> A sequence exits 0 at every step."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        base = Path(self.tmp.name)
        self.home = base / 'home'
        self.stable = self.home / '.agents/rstack'
        self.versions = base / 'store/versions'
        ignore = shutil.ignore_patterns('.git', '__pycache__')
        for v in 'ABC':
            shutil.copytree(ROOT, self.versions / v, ignore=ignore, symlinks=True)
        for v in 'BC':
            tool = self.versions / v / 'bin/newtool'
            tool.write_text('#!/bin/sh\n')
            tool.chmod(0o755)
        self.stable.parent.mkdir(parents=True)
        shutil.copytree(self.versions / 'A', self.stable, symlinks=True)

    def switch(self, version):
        tmp = self.stable.with_name('rstack.next')
        tmp.symlink_to(self.versions / version, target_is_directory=True)
        os.replace(tmp, self.stable)

    def run_install(self, *, executor=True, artifact_dir=None, ok=True):
        env = {**os.environ, 'HOME': str(self.home)}
        env.pop('PANEWIRE_ARTIFACT_DIR', None)
        env.pop('RSTACK_ROOT', None)
        cwd = None
        if executor:
            # The executor runs the hook with cwd at the physical version, a stale PWD and the stable path.
            cwd = self.stable.resolve()
            env['PWD'] = '/nonexistent/stale'
            env['PANEWIRE_ARTIFACT_DIR'] = str(artifact_dir or self.stable)
        r = subprocess.run(['sh', str(self.stable / 'install.sh')], env=env, cwd=cwd, text=True, capture_output=True)
        self.assertEqual(r.returncode == 0, ok, r.stdout + r.stderr)
        return r

    def links(self):
        out = {}
        for h in M['harnesses'].values():
            d = self.home / h['install_dir']
            for link in d.iterdir():
                out[link] = os.readlink(link)
        bin_dir = self.home / '.local/bin'
        if bin_dir.is_dir():
            for link in bin_dir.iterdir():
                if link.is_symlink():
                    out[link] = os.readlink(link)
        return out

    def assert_all_links_stable(self):
        links = self.links()
        self.assertTrue(links)
        for link, target in links.items():
            self.assertTrue(target.startswith(str(self.stable) + os.sep), f'{link} -> {target}')

    def test_switch_sequence(self):
        self.run_install(executor=False)
        self.assert_all_links_stable()
        real = self.stable.with_name('rstack.legacy')
        self.stable.rename(real)
        self.switch('A')
        self.assertEqual(self.run_install().stdout, '')
        self.switch('B')
        r = self.run_install()
        newtool = self.home / '.local/bin/newtool'
        self.assertEqual(os.readlink(newtool), str(self.stable / 'bin/newtool'), r.stdout)
        self.switch('C')
        self.assertEqual(self.run_install().stdout, '')
        self.switch('B')
        self.assertEqual(self.run_install().stdout, '')
        self.switch('A')
        r = self.run_install()
        self.assertIn('prune', r.stdout)
        self.assertFalse(newtool.is_symlink())
        self.assert_all_links_stable()
        # A hand run through the link writes the same stable text.
        self.assertEqual(self.run_install(executor=False).stdout, '')
        self.assert_all_links_stable()

    def test_upgrade_from_links_written_by_the_previous_installer(self):
        # The field state at adoption: links written by the previous installer (physical root, no
        # RSTACK_ROOT) in a real directory, then the directory is renamed and the link switched.
        env = {**os.environ, 'HOME': str(self.home)}
        env.pop('RSTACK_ROOT', None)
        env.pop('PANEWIRE_ARTIFACT_DIR', None)
        r = subprocess.run(['python3', str(self.stable.resolve() / 'scripts/install-skills.py')],
                           env=env, text=True, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.stable.rename(self.stable.with_name('rstack.legacy'))
        for v in 'ABA':
            self.switch(v)
            self.run_install()
        self.assert_all_links_stable()

    def test_upgrade_from_links_to_a_prior_export(self):
        # Links the previous installer would write through a switched link: the physical path of
        # export B (incl. bin/newtool). After the switch to C and then A they are migrated or pruned.
        self.stable.rename(self.stable.with_name('rstack.legacy'))
        self.switch('B')
        env = {**os.environ, 'HOME': str(self.home)}
        env.pop('RSTACK_ROOT', None)
        env.pop('PANEWIRE_ARTIFACT_DIR', None)
        r = subprocess.run(['python3', str(self.versions / 'B/scripts/install-skills.py')],
                           env=env, text=True, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        newtool = self.home / '.local/bin/newtool'
        self.assertTrue(os.readlink(newtool).startswith(str(self.versions.resolve() / 'B')))
        self.switch('C')
        self.run_install()
        self.assert_all_links_stable()
        self.switch('A')
        self.run_install()
        self.assertFalse(newtool.is_symlink())
        self.assert_all_links_stable()

    def test_text_through_a_symlinked_component_is_not_owned(self):
        # ROOT/retired is a symlink out of the checkout; a link to ROOT/retired/skill is textually under
        # ROOT but is not a path the installer emits, so it is neither pruned nor rewritten.
        self.stable.rename(self.stable.with_name('rstack.legacy'))
        outside = Path(self.tmp.name) / 'outside/skill'
        outside.mkdir(parents=True)
        (self.versions / 'A/retired').symlink_to(outside.parent, target_is_directory=True)
        self.switch('A')
        link = self.home / '.claude/skills/qqq'
        link.parent.mkdir(parents=True)
        link.symlink_to(f'{self.stable}/retired/skill', target_is_directory=True)
        self.run_install()
        self.assertTrue(link.is_symlink(), 'pruned a link through a symlinked component')
        self.assertEqual(os.readlink(link), f'{self.stable}/retired/skill')

    def test_dotdot_target_that_resolves_outside_is_not_owned(self):
        # '<stable>/../rstack/skills/zzz' normalizes under the stable path but resolves through the
        # switched link into a foreign sibling directory. It must be neither pruned nor rewritten.
        self.stable.rename(self.stable.with_name('rstack.legacy'))
        self.switch('A')
        foreign = self.versions / 'rstack/skills/zzz'
        foreign.mkdir(parents=True)
        link = self.home / '.claude/skills/zzz'
        link.parent.mkdir(parents=True)
        link.symlink_to(f'{self.stable}/../rstack/skills/zzz', target_is_directory=True)
        self.run_install()
        self.assertTrue(link.is_symlink())
        self.assertEqual(os.readlink(link), f'{self.stable}/../rstack/skills/zzz')

    def test_foreign_link_still_refused_through_the_link(self):
        self.stable.rename(self.stable.with_name('rstack.legacy'))
        self.switch('A')
        desk = self.home / '.claude/skills/desk'
        desk.parent.mkdir(parents=True)
        desk.symlink_to('/foreign/missing')
        r = self.run_install(ok=False)
        self.assertIn('foreign symlink refused', r.stderr)
        self.assertEqual(os.readlink(desk), '/foreign/missing')

    def test_artifact_dir_must_name_this_checkout(self):
        self.stable.rename(self.stable.with_name('rstack.legacy'))
        self.switch('A')
        r = self.run_install(artifact_dir=self.versions / 'B', ok=False)
        self.assertIn('does not name this checkout', r.stderr)
        self.assertFalse((self.home / '.claude').exists())


if __name__ == '__main__':
    unittest.main()
