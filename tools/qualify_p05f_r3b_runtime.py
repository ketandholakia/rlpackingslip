"""P05-F-R3B consolidated Windows runtime qualification package (PREPARED ONLY).

No Delphi compiler, DUnitX runner, Firebird server, spooler or printer is
executed by source/plan modes or by the repository's static validators.
Runtime modes require an explicit --bds installation root, a reviewed toolchain
JSON and an explicit MSBuild path; no PATH compiler fallback is permitted.
All output goes to a fresh directory outside the repository. Build/test helpers
are deliberately importable for synthetic Python tests without invoking Delphi.
"""
from pathlib import Path
import argparse
from collections import Counter
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import qualify_p05a_r4 as r4  # reuse reviewed source inventory/report helpers

MIGRATION_015_SHA256 = '96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694'
EXPECTED_FBCLIENT_SHA256 = '0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6'
REQUIRED_SCENARIOS = {
    'RadheT01Integration': 6,
    'RadheT02Integration': 6,
    'RadheT03Integration': 12,
    'RadheT05AIntegration': 36,
    'RadheT06Integration': 8,
}
PLAIN_PASSWORD_RE = re.compile(r'(?im)^\s*(?:password|passwd|pwd|secret)\s*=')
EVIDENCE_PREFIX = 'RL_R3B_'


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def read_json(path):
    return json.loads(Path(path).read_text(encoding='utf-8-sig'))


def verify_migrations(root=ROOT):
    baseline = read_json(root / 'database/baseline-p06.json')
    rows = baseline['migrations']
    if len(rows) != 18:
        raise RuntimeError('Migration baseline must contain exactly 001-018.')
    for n, row in enumerate(rows, 1):
        path = root / row['active_file']
        if not path.is_file() or path.name[:4] != f'{n:03}_':
            raise RuntimeError(f'Migration baseline path invalid: {row["active_file"]}')
        if digest(path) != row['active_sha256']:
            raise RuntimeError(f'Migration checksum mismatch: {row["active_file"]}')
    if rows[14]['active_sha256'] != MIGRATION_015_SHA256:
        raise RuntimeError('Migration 015 pinned checksum mismatch.')
    if list((root / 'database').glob('019_*.sql')):
        raise RuntimeError('Unexpected migration 019 exists.')
    return rows


def source_inventory(root=ROOT):
    inv = r4.source_inventory()
    if len(inv['targets']) != 11:
        raise RuntimeError(f'Expected all 11 DPR targets, found {len(inv["targets"])}')
    if inv['authored'] != 1070 or inv['p05a_authored'] != 67:
        raise RuntimeError('Authored test inventory is inconsistent with R3B baseline.')
    verify_migrations(root)
    return inv


def parse_ini(path):
    sections = {}
    section = ''
    for raw in Path(path).read_text(encoding='utf-8-sig').splitlines():
        line = raw.strip()
        if not line or line.startswith(';') or line.startswith('#'):
            continue
        if line.startswith('[') and line.endswith(']'):
            section = line[1:-1].strip().upper()
            sections.setdefault(section, {})
            continue
        if '=' in line:
            key, value = line.split('=', 1)
            sections.setdefault(section, {})[key.strip().upper()] = value.strip()
    return sections


def pe64(path):
    with Path(path).open('rb') as f:
        if f.read(2) != b'MZ':
            raise RuntimeError(f'Not a PE executable: {path}')
        f.seek(0x3c)
        offset = int.from_bytes(f.read(4), 'little')
        f.seek(offset)
        if f.read(4) != b'PE\0\0' or int.from_bytes(f.read(2), 'little') != 0x8664:
            raise RuntimeError(f'Not an AMD64 PE executable: {path}')


def validate_scenarios(path, root=ROOT):
    scenario_map = read_json(path)
    if set(scenario_map) != set(REQUIRED_SCENARIOS):
        raise RuntimeError('Scenario map must contain exactly: ' + ', '.join(sorted(REQUIRED_SCENARIOS)))
    root_resolved = Path(root).resolve()
    validated_profiles = set()
    validated_scenarios = []
    for stem in sorted(REQUIRED_SCENARIOS):
        scenario = Path(scenario_map[stem])
        if not scenario.is_absolute() or not scenario.is_file():
            raise RuntimeError(f'{stem} scenario must be an existing absolute local file.')
        resolved_scenario = scenario.resolve()
        if resolved_scenario.is_relative_to(root_resolved):
            raise RuntimeError(f'{stem} scenario must be outside the repository.')
        text = scenario.read_text(encoding='utf-8-sig')
        if PLAIN_PASSWORD_RE.search(text):
            raise RuntimeError(f'{stem} scenario contains a plaintext password field.')
        validated_scenarios.append(str(resolved_scenario))
        tree = parse_ini(scenario)
        seen_profiles = set()
        pending = []
        for section in tree.values():
            for key, value in section.items():
                if not value:
                    continue
                candidate = Path(value)
                if value.lower().endswith('.ini') and candidate.is_absolute() and candidate.is_file():
                    pending.append(candidate)
        while pending:
            profile = pending.pop()
            resolved = profile.resolve()
            if resolved in seen_profiles:
                continue
            seen_profiles.add(resolved)
            if resolved.is_relative_to(root_resolved):
                raise RuntimeError(f'{stem} fixture profile must be outside the repository: {resolved}')
            ptext = profile.read_text(encoding='utf-8-sig')
            if PLAIN_PASSWORD_RE.search(ptext):
                raise RuntimeError(f'{stem} fixture profile contains plaintext password: {profile}')
            sections = parse_ini(profile)
            if 'DATABASE' not in sections:
                continue
            db = sections['DATABASE']
            for key in ('HOST', 'PORT', 'ALIAS', 'DATABASEGUID', 'VENDORLIB',
                        'CREDENTIALKEY', 'ROLENAME', 'RESTOREEPOCH',
                        'CONNECTTIMEOUTSECONDS', 'COMMANDTIMEOUTSECONDS'):
                if not db.get(key):
                    raise RuntimeError(f'Fixture profile missing {key}: {profile}')
            if db['HOST'] != '127.0.0.1':
                raise RuntimeError(f'Fixture profile must target loopback only: {profile}')
            try:
                port = int(db['PORT'])
                connect_timeout = int(db['CONNECTTIMEOUTSECONDS'])
                command_timeout = int(db['COMMANDTIMEOUTSECONDS'])
            except ValueError as exc:
                raise RuntimeError(f'Fixture profile has non-numeric port/timeout: {profile}') from exc
            if port == 3050 or not (1 <= port <= 65535):
                raise RuntimeError(f'Fixture profile must use a non-3050 isolated port: {profile}')
            if connect_timeout <= 0 or command_timeout <= 0:
                raise RuntimeError(f'Fixture profile requires bounded connect/command timeouts: {profile}')
            client = Path(db['VENDORLIB'])
            if not client.is_file() or client.name.lower() != 'fbclient.dll':
                raise RuntimeError(f'Fixture profile VendorLib must be an existing local fbclient.dll: {profile}')
            pe64(client)
            if digest(client) != EXPECTED_FBCLIENT_SHA256:
                raise RuntimeError(f'Fixture profile must use the qualified x64 fbclient.dll: {client}')
            for section in sections.values():
                for key, value in section.items():
                    if value.lower().endswith('.ini') and Path(value).is_absolute() and Path(value).is_file():
                        pending.append(Path(value))
            validated_profiles.add(str(resolved))
    return {'scenarios': validated_scenarios, 'profiles': sorted(validated_profiles)}


def validate_nunit_report(path, expected_count, expected_names=None):
    path = Path(path)
    if not path.is_file():
        raise RuntimeError(f'Missing NUnit report: {path}')
    try:
        xml = ET.parse(path).getroot()
    except ET.ParseError as exc:
        raise RuntimeError(f'Malformed NUnit report: {path}: {exc}') from exc
    cases = list(xml.iter('test-case'))
    if expected_count <= 0:
        raise RuntimeError('Expected test count must be positive.')
    if not cases:
        raise RuntimeError(f'Zero discovered tests in {path}')
    if len(cases) != expected_count:
        raise RuntimeError(f'Expected {expected_count} tests but found {len(cases)} in {path}')
    for attr in ('errors', 'failures', 'ignored', 'not-run', 'skipped', 'invalid', 'inconclusive'):
        if int(xml.get(attr, '0')):
            raise RuntimeError(f'Nonzero NUnit {attr} in {path}')
    for case in cases:
        if case.get('executed', '').lower() != 'true' or case.get('success', '').lower() != 'true':
            raise RuntimeError(f'Failed, errored, skipped or excluded test in {path}')
    if expected_names is not None:
        expected = Counter(expected_names)
        actual = Counter(c.get('name', '').rsplit('.', 1)[-1] for c in cases)
        if actual != expected:
            missing = sorted((expected - actual).elements())[:5]
            extra = sorted((actual - expected).elements())[:5]
            raise RuntimeError(f'Missing or unexpected named tests in {path}: missing={missing} extra={extra}')
    return len(cases)


def inventory_compiler_log(text):
    counts = {'warning': 0, 'error': 0, 'hint': 0, 'fatal': 0}
    lines = []
    for line in text.splitlines():
        low = line.lower()
        category = None
        if re.search(r'\[[^\]]*\bwarning\b[^\]]*\]', low) or low.startswith('warning:'):
            category = 'warning'
        elif re.search(r'\[[^\]]*\berror\b[^\]]*\]', low) or low.startswith('error:'):
            category = 'error'
        elif re.search(r'\[[^\]]*\bfatal\b[^\]]*\]', low) or low.startswith('fatal:'):
            category = 'fatal'
        elif re.search(r'\[[^\]]*\bhint\b[^\]]*\]', low) or low.startswith('hint:'):
            category = 'hint'
        if category:
            counts[category] += 1
            lines.append({'category': category, 'text': line[:500]})
    return counts, lines


def run_logged(args, cwd, env, log_path, timeout=900, check=True):
    log_path = Path(log_path)
    with log_path.open('w', encoding='utf-8') as f:
        f.write(subprocess.list2cmdline(list(map(str, args))) + '\n')
        try:
            p = subprocess.run(list(map(str, args)), cwd=cwd, env=env,
                               stdout=f, stderr=subprocess.STDOUT, timeout=timeout)
            rc = p.returncode
        except subprocess.TimeoutExpired:
            f.write('\nTIMEOUT after ' + str(timeout) + ' seconds\n')
            rc = 124
        f.write('\nEXIT=' + str(rc) + '\n')
    if check and rc != 0:
        raise RuntimeError(f'Command failed with exit {rc}; see {log_path}')
    return rc


def runtime_environment(bds, review, msbuild):
    if bds is None or review is None or msbuild is None:
        raise RuntimeError('Explicit --bds, --review and --msbuild are required; PATH fallback is forbidden.')
    bds = Path(bds).resolve()
    msbuild = Path(msbuild).resolve()
    info = r4.environment(bds)
    r4.require_verified(info, Path(review))
    review_json = read_json(review)
    if not msbuild.is_file() or digest(msbuild) != review_json.get('msbuild_sha256', '').lower():
        raise RuntimeError('Explicit MSBuild path does not match reviewed hash.')
    dcc = bds / 'bin/dcc64.exe'
    if not dcc.is_file():
        raise RuntimeError('Explicit BDS root lacks bin/dcc64.exe; no PATH fallback is permitted.')
    env = dict(os.environ, BDS=str(bds), BDSINCLUDE=str(bds / 'include'),
               BDSCOMMONDIR=str(Path(os.environ['PUBLIC']) / 'Documents/Embarcadero/Studio/23.0'),
               FrameworkDir=str(Path(os.environ['WINDIR']) / 'Microsoft.NET/Framework/v4.0.30319'),
               FrameworkVersion='v4.5', LANGDIR='EN', PLATFORM='Win64')
    env['PATH'] = os.pathsep.join([str(bds / 'bin'), str(msbuild.parent),
                                   str(Path(os.environ['WINDIR']) / 'System32'), os.environ['WINDIR']])
    if env.get('BDS') != str(bds):
        raise RuntimeError('Explicit BDS environment selection failed.')
    return env


def build_all(bds, review, msbuild, out, inv=None):
    inv = inv or source_inventory()
    env = runtime_environment(bds, review, msbuild)
    bds = Path(bds).resolve()
    msbuild = Path(msbuild).resolve()
    paths = [bds / 'lib/win64/release', bds / 'source/DunitX', ROOT / 'src/application',
             ROOT / 'src/domain', ROOT / 'src/infrastructure', ROOT / 'src/presentation']
    unitpath = ';'.join(str(p) for p in paths if p.is_dir())
    artifacts = []
    inventory_rows = []
    for config in ('Debug', 'Release'):
        for target in inv['targets']:
            dpr = ROOT / target['dpr']
            dest = out / config / dpr.stem
            dcu = dest / 'dcu'
            dcu.mkdir(parents=True, exist_ok=False)
            log = dest / 'build.log'
            if target['dproj']:
                cmd = [msbuild, ROOT / target['dproj'], '/t:Rebuild', '/p:Platform=Win64',
                       f'/p:Config={config}', '/p:DCC_BuildAllUnits=true',
                       f'/p:DCC_ExeOutput={dest}', f'/p:DCC_DcuOutput={dcu}',
                       '/p:DCC_UnitSearchPath=' + unitpath.replace(';', '%3B'),
                       '/p:DCC_IncludePath=' + str(bds / 'source/DunitX'),
                       '/p:DCC_DebugInformation=' + str(config == 'Debug').lower(),
                       '/p:DCC_LocalDebugSymbols=' + str(config == 'Debug').lower(),
                       '/p:DCC_Optimize=' + str(config == 'Release').lower()]
            else:
                cmd = [bds / 'bin/dcc64.exe', '-B', '-Q', '-E' + str(dest), '-N0' + str(dcu),
                       '-U' + unitpath, '-I' + str(bds / 'source/DunitX'),
                       '-NSSystem;Winapi;Vcl;Data;Xml;System.Win',
                       '-$D+' if config == 'Debug' else '-$D-',
                       '-$O-' if config == 'Debug' else '-$O+', dpr]
            rc = run_logged(cmd, dpr.parent, env, log, timeout=1200, check=False)
            log_text = log.read_text(encoding='utf-8', errors='replace')
            counts, lines = inventory_compiler_log(log_text)
            inventory_rows.append({'project': target['dpr'], 'config': config,
                                   'log': str(log), 'exit': rc, 'counts': counts, 'diagnostics': lines})
            if rc != 0 or counts['error'] or counts['fatal']:
                (out / 'compiler-inventory.json').write_text(json.dumps(inventory_rows, indent=2))
                raise RuntimeError(f'Clean {config} build failed for {target["dpr"]}; see {log}')
            exe = dest / (dpr.stem + '.exe')
            if not exe.is_file():
                raise RuntimeError(f'Missing build output for {target["dpr"]}: {exe}')
            pe64(exe)
            artifacts.append({'project': target['dpr'], 'config': config, 'exe': str(exe),
                              'log': str(log), 'bytes': exe.stat().st_size,
                              'sha256': digest(exe)})
    (out / 'artifacts.json').write_text(json.dumps(artifacts, indent=2))
    (out / 'compiler-inventory.json').write_text(json.dumps(inventory_rows, indent=2))
    return artifacts, inventory_rows


def artifact_for(artifacts, name, config='Debug'):
    matches = [x for x in artifacts if x['config'] == config and Path(x['project']).stem == name]
    if len(matches) != 1:
        raise RuntimeError(f'Expected exactly one {config} artifact for {name}')
    exe = Path(matches[0]['exe'])
    if not exe.is_file():
        raise RuntimeError(f'Artifact is missing: {exe}')
    pe64(exe)
    if digest(exe) != matches[0]['sha256']:
        raise RuntimeError(f'Artifact hash mismatch: {exe}')
    return matches[0]


def run_unit_tests(artifacts, out, inv=None):
    inv = inv or source_inventory()
    art = artifact_for(artifacts, 'RadheFoundationTests')
    report = out / 'RadheFoundationTests.xml'
    log = out / 'RadheFoundationTests.log'
    rc = run_logged([art['exe'], report], out, dict(os.environ), log, check=False)
    if rc != 0:
        raise RuntimeError(f'Unit runner exited {rc}; see {log}')
    expected = [n for k, v in inv['fixtures'].items() if k.startswith('tests/unit/') for n in v]
    count = validate_nunit_report(report, len(expected), expected)
    return {'runner': 'RadheFoundationTests', 'report': str(report), 'count': count, 'exit': rc}


def run_integration_tests(artifacts, out, scenarios, inv=None):
    inv = inv or source_inventory()
    scenario_report = validate_scenarios(scenarios)
    results = [run_unit_tests(artifacts, out, inv)]
    fixtures = {
        'RadheT01Integration': 'RL.T01FirebirdTests.pas',
        'RadheT02Integration': 'RL.T02FirebirdTests.pas',
        'RadheT03Integration': 'RL.T03FirebirdTests.pas',
        'RadheT05AIntegration': 'RL.T05AFirebirdTests.pas',
        'RadheT06Integration': 'RL.T06PhysicalTestTests.pas',
    }
    mapping = read_json(scenarios)
    for name, expected_count in REQUIRED_SCENARIOS.items():
        art = artifact_for(artifacts, name)
        report = out / (name + '.xml')
        log = out / (name + '.log')
        scenario = Path(mapping[name]).resolve()
        rc = run_logged([art['exe'], '--disposable', scenario, report], out, dict(os.environ), log, check=False)
        if rc != 0:
            raise RuntimeError(f'{name} exited {rc}; see {log}')
        expected = inv['fixtures']['tests/integration/' + fixtures[name]]
        if len(expected) != expected_count:
            raise RuntimeError(f'Fixture {name} expected {expected_count} methods but source has {len(expected)}')
        count = validate_nunit_report(report, expected_count, expected)
        results.append({'runner': name, 'report': str(report), 'count': count, 'exit': rc})
    return {'scenarios': scenario_report, 'runs': results}


def safe_cleanup(target, temp_root=None):
    target = Path(target).resolve()
    temp_root = Path(temp_root or tempfile.gettempdir()).resolve()
    if target == ROOT.resolve() or target.is_relative_to(ROOT.resolve()):
        raise RuntimeError('Refusing cleanup inside the repository.')
    if target.parent != temp_root or not target.name.startswith(EVIDENCE_PREFIX):
        raise RuntimeError(f'Cleanup only accepts an immediate {EVIDENCE_PREFIX}* directory under the temp root.')
    if not target.is_dir():
        raise RuntimeError(f'Cleanup target is not a directory: {target}')
    shutil.rmtree(target)
    return True


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('mode', choices=['source', 'plan', 'build', 'test', 'integration',
                                     'combined', 'cleanup'])
    ap.add_argument('--bds', type=Path)
    ap.add_argument('--review', type=Path)
    ap.add_argument('--msbuild', type=Path)
    ap.add_argument('--artifacts', type=Path)
    ap.add_argument('--scenarios', type=Path)
    ap.add_argument('--cleanup-target', type=Path)
    args = ap.parse_args()
    if args.mode == 'cleanup':
        safe_cleanup(args.cleanup_target)
        print('CLEANUP OK')
        return
    out = Path(tempfile.mkdtemp(prefix=EVIDENCE_PREFIX)).resolve()
    if out.is_relative_to(ROOT):
        raise RuntimeError('Evidence root must be outside the repository.')
    print('EVIDENCE', out, flush=True)
    try:
        inv = source_inventory()
        print('SOURCE', len(inv['targets']), 'DPR targets;', inv['authored'],
              'authored tests;', inv['p05a_authored'], 'P05-A', flush=True)
        if args.mode == 'source':
            print('MIGRATIONS 001-018 verified; 1001 unit + 69 integration = 1070 authored; zero executed.')
            return
        if args.mode == 'plan':
            print('PLAN build: python -X utf8 -B tools/qualify_p05f_r3b_runtime.py build '
                  '--bds "<verified Delphi 12 root>" --review "<toolchain.json>" --msbuild "<MSBuild.exe>"')
            print('PLAN test: python -X utf8 -B tools/qualify_p05f_r3b_runtime.py test '
                  '--bds "<verified Delphi 12 root>" --review "<toolchain.json>" --artifacts "<artifacts.json>"')
            print('PLAN integration: add --scenarios "<disposable scenario map.json>"')
            return
        if args.mode in ('build', 'test', 'integration', 'combined'):
            if args.bds is None or args.review is None:
                raise RuntimeError('Explicit --bds and --review are required for runtime modes.')
        if args.mode in ('build', 'combined'):
            artifacts, _ = build_all(args.bds, args.review, args.msbuild, out, inv)
            args.artifacts = out / 'artifacts.json'
        if args.mode in ('test', 'integration', 'combined'):
            if not args.artifacts:
                raise RuntimeError('Explicit verified artifacts manifest required; no source-tree exe discovery.')
            artifacts = read_json(args.artifacts)
            if args.mode == 'test':
                result = run_unit_tests(artifacts, out, inv)
                print(json.dumps(result, indent=2))
            else:
                if not args.scenarios:
                    raise RuntimeError('Disposable scenario map required for integration tests.')
                result = run_integration_tests(artifacts, out, args.scenarios, inv)
                print(json.dumps(result, indent=2))
            (out / 'run-summary.json').write_text(json.dumps(result, indent=2))
    except Exception as exc:
        print(type(exc).__name__ + ': ' + str(exc), flush=True)
        sys.exit(3)


if __name__ == '__main__':
    main()
