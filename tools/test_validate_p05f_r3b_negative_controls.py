"""Isolated negative controls for P05-F-R3/R3B static validators.

Copies the working tree to a disposable directory, verifies the genuine
baseline, then mutates one defect at a time and requires the owning validator
to fail with a meaningful reason. The active working tree is never modified.
No compiler, DUnitX, database, printer or spooler is executed.
"""
from pathlib import Path
import hashlib
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run_validator(tree, name):
    p = subprocess.run([sys.executable, '-X', 'utf8', '-B', str(tree / 'tools' / name)],
                       cwd=tree, capture_output=True, text=True, timeout=120)
    return p.returncode, (p.stdout or '') + (p.stderr or '')


def main():
    active_before = {
        p: digest(p) for p in [
            ROOT / 'database/015_protected_print_operational_status.sql',
            ROOT / 'tests/unit/RL.PrintCenterRemediationTests.pas',
            ROOT / 'src/application/RL.PrintCenterController.pas',
        ]
    }
    tmp = Path(tempfile.mkdtemp(prefix='RL_R3B_NEG_')).resolve()
    if tmp.is_relative_to(ROOT):
        raise RuntimeError('Disposable negative-control root must be outside the repository.')
    tree = tmp / 'repo'
    print('DISPOSABLE', tmp, flush=True)
    try:
        shutil.copytree(ROOT, tree, ignore=shutil.ignore_patterns(
            '.git', '.venv', '__pycache__', '*.pyc', 'Win64', 'dist', 'logs'))
        for validator in ('validate_p05f_r3.py', 'validate_p05f_r2.py', 'validate_p05f_r3b.py'):
            rc, out = run_validator(tree, validator)
            if rc != 0:
                raise AssertionError(f'Genuine baseline rejected by {validator}:\n{out}')
            print(f'BASELINE PASS {validator}', flush=True)

        cases = [
            ('NEG-01 altered migration checksum',
             'database/015_protected_print_operational_status.sql',
             lambda t: t + '\n-- negative-control checksum mutation\n',
             'validate_p05f_r3.py', '015_protected_print_operational_status.sql'),
            ('NEG-02 missing registered test fixture',
             'tests/unit/RadheFoundationTests.dpr',
             lambda t: t.replace('    TDUnitX.RegisterTestFixture(TPrintCenterRemediationTests);\n', ''),
             'validate_p05f_r3.py', 'missing remediation fixture registration'),
            ('NEG-03 missing project reference',
             'tests/unit/RadheFoundationTests.dpr',
             lambda t: t.replace("  RL.PrintCenterRemediationTests in 'RL.PrintCenterRemediationTests.pas',\n", ''),
             'validate_p05f_r3.py', 'missing remediation project reference'),
            ('NEG-04 incorrect migration package mapping',
             'src/infrastructure/RL.PackagedMigrationSource.pas',
             lambda t: t.replace('15: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, OperationalStatusMigrationFile));',
                                 '14: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, OperationalStatusMigrationFile));'),
             'validate_p05f_r2.py', 'OperationalStatusMigrationFile'),
            ('NEG-05 production mock dependency',
             'src/application/RL.PrintCenterController.pas',
             lambda t: t + '\n// MockPrintQueue negative-control injection\n',
             'validate_p05f_r3.py', 'MockPrintQueue'),
            ('NEG-06 production policy accidentally enabled',
             'src/application/RL.PrintCenterModels.pas',
             lambda t: t.replace('  Result := Default(TPrintCenterProductionPolicy);\nend;',
                                 '  Result := Default(TPrintCenterProductionPolicy);\n  Result.SubmissionQualified := True;\nend;'),
             'validate_p05f_r3.py', 'SubmissionQualified := True'),
            ('NEG-07 incorrect test inventory',
             'tests/unit/RL.PrintCenterRemediationTests.pas',
             lambda t: t.replace('    [Test] procedure SameAuthorizationKeepsPreparedRequest;\n',
                                 '    [Test] procedure SameAuthorizationKeepsPreparedRequest;\n'
                                 '    [Test] procedure NegativeControlExtra;\n'),
             'validate_p05f_r3.py', 'NegativeControlExtra'),
            ('NEG-08 broken evidence link',
             'docs/evidence/P05F-R3-exit-review.md',
             lambda t: t + '\n[broken negative-control link](missing-negative-control.md)\n',
             'validate_p05f_r3.py', 'broken evidence link'),
        ]

        for label, rel, mutate, validator, reason_token in cases:
            target = tree / rel
            original = target.read_bytes()
            try:
                old_text = original.decode('utf-8-sig').replace('\r\n', '\n')
                new_text = mutate(old_text)
                if new_text == old_text:
                    raise AssertionError(f'{label}: mutation did not change {rel}')
                target.write_text(new_text, encoding='utf-8')
                rc, out = run_validator(tree, validator)
                if rc == 0:
                    raise AssertionError(f'{label}: {validator} accepted defective tree')
                if reason_token not in out:
                    raise AssertionError(
                        f'{label}: expected reason token {reason_token!r}, got exit {rc}:\n{out}')
                if 'ModuleNotFoundError' in out or 'FileNotFoundError' in out:
                    raise AssertionError(f'{label}: unrelated dependency failure:\n{out}')
                print(f'PASS {label} -> {validator} exit {rc}; reason={reason_token}', flush=True)
            finally:
                target.write_bytes(original)

        for p, expected in active_before.items():
            if digest(p) != expected:
                raise AssertionError(f'Active working tree changed during negative controls: {p}')
        print('PASS 8/8 isolated negative controls; active working tree unchanged', flush=True)
    finally:
        shutil.rmtree(tmp, ignore_errors=False)


if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        print(type(exc).__name__ + ': ' + str(exc), flush=True)
        sys.exit(1)
