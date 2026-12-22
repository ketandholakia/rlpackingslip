"""Synthetic Python checks for P05-F-R3B runtime orchestration helpers.

No Delphi compiler, MSBuild, DUnitX, Firebird, spooler or printer is invoked.
"""
from pathlib import Path
import hashlib
import json
import shutil
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import qualify_p05f_r3b_runtime as pkg


def make_pe64(path):
    data = bytearray(0x100)
    data[0:2] = b'MZ'
    data[0x3c:0x40] = (0x40).to_bytes(4, 'little')
    data[0x40:0x44] = b'PE\0\0'
    data[0x44:0x46] = (0x8664).to_bytes(2, 'little')
    Path(path).write_bytes(bytes(data))


class RuntimePackageTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix='RL_R3B_PYTEST_')).resolve()

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_source_inventory_and_migrations(self):
        inv = pkg.source_inventory()
        self.assertEqual(len(inv['targets']), 10)
        self.assertEqual(inv['authored'], 790)
        self.assertEqual(inv['p05a_authored'], 67)
        self.assertEqual(sum(pkg.REQUIRED_SCENARIOS.values()), 57)
        rows = pkg.verify_migrations()
        self.assertEqual(len(rows), 15)
        self.assertEqual(rows[-1]['active_sha256'], pkg.MIGRATION_015_SHA256)

    def test_altered_migration_checksum_rejected(self):
        mirror = self.tmp / 'repo'
        (mirror / 'database').mkdir(parents=True)
        baseline = json.loads((ROOT / 'database/baseline-p05f-r2.json').read_text(encoding='utf-8-sig'))
        shutil.copy2(ROOT / 'database/baseline-p05f-r2.json', mirror / 'database/baseline-p05f-r2.json')
        for row in baseline['migrations']:
            src = ROOT / row['active_file']
            dst = mirror / row['active_file']
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
        pkg.verify_migrations(mirror)
        (mirror / 'database/015_protected_print_operational_status.sql').write_text('tampered', encoding='utf-8')
        with self.assertRaisesRegex(RuntimeError, 'Migration checksum mismatch'):
            pkg.verify_migrations(mirror)

    def test_no_implicit_bds_or_path_fallback(self):
        with self.assertRaisesRegex(RuntimeError, 'PATH fallback is forbidden'):
            pkg.runtime_environment(None, None, None)

    def test_zero_test_and_missing_fixture_report_rejected(self):
        valid = self.tmp / 'valid.xml'
        valid.write_text(
            '<test-results errors="0" failures="0" ignored="0" not-run="0" skipped="0" '
            'invalid="0" inconclusive="0">'
            '<test-suite><test-case name="Fixture.Alpha" executed="true" success="true"/>'
            '<test-case name="Fixture.Beta" executed="true" success="true"/></test-suite>'
            '</test-results>', encoding='utf-8')
        self.assertEqual(pkg.validate_nunit_report(valid, 2, ['Alpha', 'Beta']), 2)
        zero = self.tmp / 'zero.xml'
        zero.write_text('<test-results><test-suite></test-suite></test-results>', encoding='utf-8')
        with self.assertRaisesRegex(RuntimeError, 'Zero discovered tests'):
            pkg.validate_nunit_report(zero, 2)
        with self.assertRaisesRegex(RuntimeError, 'Missing or unexpected named tests'):
            pkg.validate_nunit_report(valid, 2, ['Alpha', 'MissingFixture'])
        failed = self.tmp / 'failed.xml'
        failed.write_text(
            '<test-results errors="0" failures="0" ignored="0" not-run="0" skipped="0" '
            'invalid="0" inconclusive="0">'
            '<test-case name="Fixture.Alpha" executed="true" success="false"/>'
            '</test-results>', encoding='utf-8')
        with self.assertRaisesRegex(RuntimeError, 'Failed, errored, skipped or excluded'):
            pkg.validate_nunit_report(failed, 1, ['Alpha'])

    def test_compiler_inventory(self):
        text = '\n'.join([
            '[dcc64 Warning] Foo.pas(10): W1010 method hides',
            '[dcc64 Error] Foo.pas(20): E2003 undeclared',
            '[dcc64 Hint] Foo.pas(30): H2164 variable unused',
            'Fatal: internal compiler issue',
        ])
        counts, lines = pkg.inventory_compiler_log(text)
        self.assertEqual(counts, {'warning': 1, 'error': 1, 'hint': 1, 'fatal': 1})
        self.assertEqual(len(lines), 4)

    def _make_scenario_set(self, root):
        fake_client = root / 'fbclient.dll'
        make_pe64(fake_client)
        profile = root / 'profile.ini'
        profile.write_text(
            '[Database]\nHost=127.0.0.1\nPort=50999\nAlias=RL_R3B_TEST\n'
            'DatabaseGuid={12345678-1234-4234-8234-123456789012}\n'
            f'VendorLib={fake_client}\nCredentialKey=RL_R3B_TEST_CRED\nRoleName=RL_OPERATOR\n'
            'RestoreEpoch=10000000-0000-4000-8000-000000000001\n'
            'ConnectTimeoutSeconds=5\nCommandTimeoutSeconds=10\n', encoding='utf-8')
        mapping = {}
        for stem in pkg.REQUIRED_SCENARIOS:
            scenario = root / (stem + '.ini')
            scenario.write_text(f'[{stem[:3]}]\nOperator={profile}\n', encoding='utf-8')
            mapping[stem] = str(scenario)
        map_path = root / 'map.json'
        map_path.write_text(json.dumps(mapping), encoding='utf-8')
        return map_path, profile, mapping

    def test_scenario_safeguards(self):
        root = self.tmp / 'scenarios'
        root.mkdir()
        map_path, profile, mapping = self._make_scenario_set(root)
        fake_digest = hashlib.sha256((root / 'fbclient.dll').read_bytes()).hexdigest()
        with mock.patch.object(pkg, 'EXPECTED_FBCLIENT_SHA256', fake_digest):
            result = pkg.validate_scenarios(map_path)
            self.assertEqual(len(result['scenarios']), 4)
            self.assertEqual(len(result['profiles']), 1)
            bad = root / 'bad.ini'
            bad.write_text('[Database]\nPassword=plain\n', encoding='utf-8')
            Path(mapping['RadheT01Integration']).write_text(f'[T01]\nOperator={bad}\n', encoding='utf-8')
            with self.assertRaisesRegex(RuntimeError, 'plaintext password'):
                pkg.validate_scenarios(map_path)
        # restore scenario and test non-loopback + timeout + client validation
        map_path, profile, mapping = self._make_scenario_set(root)
        profile.write_text(profile.read_text(encoding='utf-8').replace('127.0.0.1', '192.0.2.1'), encoding='utf-8')
        with mock.patch.object(pkg, 'EXPECTED_FBCLIENT_SHA256', fake_digest):
            with self.assertRaisesRegex(RuntimeError, 'loopback only'):
                pkg.validate_scenarios(map_path)
        profile.write_text(profile.read_text(encoding='utf-8').replace('192.0.2.1', '127.0.0.1')
                           .replace('CommandTimeoutSeconds=10', 'CommandTimeoutSeconds=0'), encoding='utf-8')
        with mock.patch.object(pkg, 'EXPECTED_FBCLIENT_SHA256', fake_digest):
            with self.assertRaisesRegex(RuntimeError, 'bounded connect/command timeouts'):
                pkg.validate_scenarios(map_path)
        broken = json.loads(map_path.read_text(encoding='utf-8'))
        broken.pop('RadheT03Integration')
        map_path.write_text(json.dumps(broken), encoding='utf-8')
        with self.assertRaisesRegex(RuntimeError, 'must contain exactly'):
            pkg.validate_scenarios(map_path)

    def test_artifact_manifest_hash_and_pe(self):
        exe = self.tmp / 'RadheFoundationTests.exe'
        make_pe64(exe)
        arts = [{'project': 'tests/unit/RadheFoundationTests.dpr', 'config': 'Debug',
                 'exe': str(exe), 'sha256': hashlib.sha256(exe.read_bytes()).hexdigest()}]
        self.assertEqual(pkg.artifact_for(arts, 'RadheFoundationTests')['project'],
                         'tests/unit/RadheFoundationTests.dpr')
        arts[0]['sha256'] = '0' * 64
        with self.assertRaisesRegex(RuntimeError, 'Artifact hash mismatch'):
            pkg.artifact_for(arts, 'RadheFoundationTests')

    def test_safe_cleanup_boundaries(self):
        sandbox = self.tmp / 'temp'
        sandbox.mkdir()
        target = sandbox / (pkg.EVIDENCE_PREFIX + 'ok')
        target.mkdir()
        self.assertTrue(pkg.safe_cleanup(target, temp_root=sandbox))
        self.assertFalse(target.exists())
        nested = sandbox / 'nested' / (pkg.EVIDENCE_PREFIX + 'x')
        nested.mkdir(parents=True)
        with self.assertRaisesRegex(RuntimeError, 'immediate'):
            pkg.safe_cleanup(nested, temp_root=sandbox)
        with self.assertRaisesRegex(RuntimeError, 'inside the repository'):
            pkg.safe_cleanup(ROOT, temp_root=sandbox)
        wrong = sandbox / 'OtherDir'
        wrong.mkdir()
        with self.assertRaisesRegex(RuntimeError, 'Cleanup only accepts'):
            pkg.safe_cleanup(wrong, temp_root=sandbox)


if __name__ == '__main__':
    unittest.main(verbosity=2)
