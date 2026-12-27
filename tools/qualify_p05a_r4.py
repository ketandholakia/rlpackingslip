"""Read-only inventory by default. Runtime actions require reviewed toolchain evidence.

No native SQL result is used as a Delphi result. No app/agent executable is run.
All outputs use fresh directories outside the repository; nothing is recursively deleted.
"""
import argparse
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]


def read(p):
    return p.read_text(encoding='utf-8-sig')


def source_inventory():
    targets=[]
    fixtures={}
    missing=[]
    for p in sorted(ROOT.rglob('*.dpr')):
        text=read(p)
        refs=re.findall(r"\bin\s+'([^']+\.(?:pas|dfm|res))'",text,re.I)
        for ref in refs:
            if not (p.parent/ref.replace('\\','/')).is_file():missing.append([str(p.relative_to(ROOT)),ref])
        proj=p.with_suffix('.dproj')
        if proj.exists():
            xml=ET.fromstring(read(proj))
            assert xml.find('.//{*}MainSource').text==p.name,'DPROJ MainSource mismatch'
        targets.append(dict(dpr=p.relative_to(ROOT).as_posix(),dproj=proj.relative_to(ROOT).as_posix() if proj.exists() else None,
            configurations=['Debug','Release'] if proj.exists() else ['direct compiler; explicit Debug/Release flags'],
            registrations=re.findall(r'RegisterTestFixture\((\w+)\)',text)))
    for p in sorted((ROOT/'tests').rglob('*.pas')):
        text=read(p)
        methods=re.findall(r'\[Test\]\s*procedure\s+(\w+)',text,re.I)
        if methods:fixtures[p.relative_to(ROOT).as_posix()]=methods
    assert not missing,missing
    scoped=sum(len(v) for k,v in fixtures.items() if k.endswith(('RL.PrintQueueTests.pas','RL.StagedMigrationTests.pas','RL.T05AFirebirdTests.pas')))+2
    assert scoped==67
    unit_count=sum(len(v) for k,v in fixtures.items() if k.startswith('tests/unit/'))
    assert unit_count==1007
    assert 'Results.PassCount <> 1007' in read(ROOT/'tests/unit/RadheFoundationTests.dpr')
    assert 'Results.PassCount <> 12' in read(ROOT/'tests/integration/RadheT03Integration.dpr')
    for p in (ROOT/'tests').rglob('*.pas'):
        text=read(p)
        classes=re.findall(r'\[TestFixture\]\s*(\w+)\s*=\s*class',text,re.I)
        for name in classes:
            assert any(name in t['registrations'] for t in targets),name+' is not registered'
    return dict(targets=targets,fixtures=fixtures,authored=sum(map(len,fixtures.values())),p05a_authored=scoped,
        dfm_files=[str(p.relative_to(ROOT)) for p in ROOT.rglob('*.dfm')],missing_references=missing)


def environment(bds):
    env=dict(os.environ,RL_R4_BDS=str(bds))
    code=r'''
    $ErrorActionPreference='Stop'; $r=$env:RL_R4_BDS
    $files=@('bin\bds.exe','bin64\bds.exe','bin\dcc64.exe','bin\dcc64290.dll','bin\rsvars.bat','bin\CodeGear.Delphi.Targets')
    $binary=@(foreach($n in $files){$p=Join-Path $r $n;if(Test-Path -LiteralPath $p){$f=Get-Item -LiteralPath $p;$s=Get-AuthenticodeSignature -LiteralPath $p;@{relative=$n;path=$p;version=$f.VersionInfo.FileVersion;size=$f.Length;signature=$s.Status.ToString();sha256=(Get-FileHash -LiteralPath $p).Hash}}})
    $deps=@(foreach($n in @('source\data\firedac\FireDAC.Comp.Client.pas','source\vcl\Vcl.Forms.pas','lib\win64\release\System.dcu','lib\win64\release\FireDAC.Comp.Client.dcu','source\DunitX\DUnitX.TestFramework.pas','source\DunitX\DUnitX.Loggers.XML.NUnit.pas','bin\default_app.manifest')){@{relative=$n;exists=(Test-Path -LiteralPath (Join-Path $r $n))}})
    @{root=$r;binary=$binary;dependencies=$deps;keygen_present=(Test-Path -LiteralPath (Join-Path $r 'Keygen'));studio37_present=(Test-Path -LiteralPath 'C:\Program Files (x86)\Embarcadero\Studio\37.0');path_entries=@($env:PATH -split ';');resolved_dcc=@(Get-Command dcc64.exe -All -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source);license_directory_count=@(Get-ChildItem -LiteralPath (Join-Path $r 'License') -File -ErrorAction SilentlyContinue).Count} | ConvertTo-Json -Depth 8
    '''
    p=subprocess.run(['pwsh','-NoProfile','-Command',code],env=env,capture_output=True,text=True,timeout=60)
    if p.returncode:raise RuntimeError('Read-only inventory failed: '+p.stderr)
    return json.loads(p.stdout)


def require_verified(info,review):
    if info['keygen_present']:raise RuntimeError('BLOCKED: installation retains Keygen directory; provenance review unresolved')
    for row in info['binary']:
        if row['path'].lower().endswith(('.exe','.dll')) and row['signature']!='Valid':
            raise RuntimeError('BLOCKED: invalid executable signature: '+row['relative'])
    if not all(x['exists'] for x in info['dependencies']):raise RuntimeError('Required Win64 dependency missing')
    if not review or not review.is_file():raise RuntimeError('BLOCKED: official installation, edition and entitlement review required')
    evidence=json.loads(read(review))
    for key in ('official_installation_reference','licensed_edition','entitlement_review_reference'):
        if not evidence.get(key):raise RuntimeError('Missing toolchain review field '+key)
    for row in info['binary']:
        if evidence.get('sha256',{}).get(row['relative'],'').lower()!=row['sha256'].lower():
            raise RuntimeError('Toolchain review hash mismatch: '+row['relative'])
    compiler=next(x for x in info['binary'] if x['relative']==r'bin\dcc64.exe')
    if not (compiler['version'] or '').startswith('29.'):raise RuntimeError('Delphi 12 compiler metadata required')


def pe64(path):
    with path.open('rb') as f:
        assert f.read(2)==b'MZ','Not PE executable'
        f.seek(0x3c);offset=struct.unpack('<I',f.read(4))[0];f.seek(offset)
        assert f.read(4)==b'PE\0\0' and struct.unpack('<H',f.read(2))[0]==0x8664,'Not AMD64'


def run_logged(args,cwd,env,log,timeout=300):
    with log.open('w',encoding='utf-8') as f:
        f.write(subprocess.list2cmdline(list(map(str,args)))+'\n')
        p=subprocess.run(list(map(str,args)),cwd=cwd,env=env,stdout=f,stderr=subprocess.STDOUT,timeout=timeout)
        f.write('\nEXIT='+str(p.returncode)+'\n')
    if p.returncode:raise RuntimeError('Command failed; see '+str(log))


def build(args,info,out,inventory):
    require_verified(info,args.review)
    bds=args.bds.resolve()
    if not args.msbuild or not args.msbuild.is_file():raise RuntimeError('Explicit verified MSBuild path required')
    review=json.loads(read(args.review))
    if hashlib.sha256(args.msbuild.read_bytes()).hexdigest()!=review.get('msbuild_sha256','').lower():
        raise RuntimeError('MSBuild does not match independently reviewed hash')
    env=dict(os.environ,BDS=str(bds),BDSINCLUDE=str(bds/'include'),BDSCOMMONDIR=str(Path(os.environ['PUBLIC'])/'Documents/Embarcadero/Studio/23.0'),
        FrameworkDir=str(Path(os.environ['WINDIR'])/'Microsoft.NET/Framework/v4.0.30319'),FrameworkVersion='v4.5',LANGDIR='EN',PLATFORM='Win64')
    env['PATH']=os.pathsep.join([str(bds/'bin'),str(args.msbuild.parent),str(Path(os.environ['WINDIR'])/'System32'),os.environ['WINDIR']])
    paths=[bds/'lib/win64/release',bds/'source/DunitX',ROOT/'src/application',ROOT/'src/domain',ROOT/'src/infrastructure',ROOT/'src/presentation']
    unitpath=';'.join(str(p) for p in paths if p.is_dir())
    artifacts=[]
    run_logged([bds/'bin/dcc64.exe'],out,env,out/'compiler-version.log')
    for config in ['Debug','Release']:
        for target in inventory['targets']:
            if target['dpr'].startswith('spikes/'):continue  # Historical P00 probes, not application qualification.
            dpr=ROOT/target['dpr']; dest=out/config/dpr.stem;dest.mkdir(parents=True)
            dcu=dest/'dcu';dcu.mkdir()
            if target['dproj']:
                cmd=[args.msbuild,ROOT/target['dproj'],'/t:Build','/p:Platform=Win64',f'/p:Config={config}',
                    '/p:DCC_BuildAllUnits=true',f'/p:DCC_ExeOutput={dest}',f'/p:DCC_DcuOutput={dcu}',
                    '/p:DCC_UnitSearchPath='+unitpath.replace(';','%3B'),'/p:DCC_IncludePath='+str(bds/'source/DunitX'),
                    '/p:DCC_DebugInformation='+str(config=='Debug').lower(),
                    '/p:DCC_LocalDebugSymbols='+str(config=='Debug').lower(),
                    '/p:DCC_Optimize='+str(config=='Release').lower()]
            else:
                cmd=[bds/'bin/dcc64.exe','-B','-Q','-E'+str(dest),'-N0'+str(dcu),'-U'+unitpath,
                    '-I'+str(bds/'source/DunitX'),'-NSSystem;Winapi;Vcl;Data;Xml;System.Win',
                    '-$D+' if config=='Debug' else '-$D-','-$O-' if config=='Debug' else '-$O+',dpr]
            run_logged(cmd,dpr.parent,env,dest/'build.log')
            exe=dest/(dpr.stem+'.exe');pe64(exe)
            artifacts.append(dict(project=target['dpr'],config=config,exe=str(exe),bytes=exe.stat().st_size,sha256=hashlib.sha256(exe.read_bytes()).hexdigest()))
    (out/'artifacts.json').write_text(json.dumps(artifacts,indent=2))


def test(args,info,out):
    require_verified(info,args.review)
    if not args.artifacts:raise RuntimeError('Build artifacts manifest required; no stale binary discovery')
    artifacts=json.loads(read(args.artifacts))
    selected=[x for x in artifacts if x['config']=='Debug' and Path(x['project']).name=='RadheFoundationTests.dpr']
    if len(selected)!=1:raise RuntimeError('Exactly one Debug foundation artifact required')
    for x in selected:
        exe=Path(x['exe']);pe64(exe)
        assert hashlib.sha256(exe.read_bytes()).hexdigest()==x['sha256'],'Artifact hash mismatch'
        report=out/(exe.stem+'.xml')
        run_logged([exe,report],out,dict(os.environ),out/(exe.stem+'.log'))
        expected=[n for k,v in source_inventory()['fixtures'].items() if k.startswith('tests/unit/') for n in v]
        validate_report(report,1007,expected)
    if args.mode in ('integration','combined'):
        if not args.scenarios:raise RuntimeError('Disposable scenario map required; credentials must be Credential Manager references')
        scenarios=json.loads(read(args.scenarios))
        for name,count in [('RadheT01Integration',6),('RadheT02Integration',6),('RadheT03Integration',9),('RadheT05AIntegration',36)]:
            matches=[x for x in artifacts if x['config']=='Debug' and Path(x['project']).stem==name]
            if len(matches)!=1 or name not in scenarios:raise RuntimeError('Missing artifact/scenario '+name)
            exe=Path(matches[0]['exe']);pe64(exe)
            assert hashlib.sha256(exe.read_bytes()).hexdigest()==matches[0]['sha256']
            report=out/(name+'.xml')
            run_logged([exe,'--disposable',Path(scenarios[name]).resolve(),report],out,dict(os.environ),out/(name+'.log'))
            fixture={'RadheT01Integration':'RL.T01FirebirdTests.pas','RadheT02Integration':'RL.T02FirebirdTests.pas',
                'RadheT03Integration':'RL.T03FirebirdTests.pas','RadheT05AIntegration':'RL.T05AFirebirdTests.pas'}[name]
            expected=source_inventory()['fixtures']['tests/integration/'+fixture]
            validate_report(report,count,expected)


def validate_report(path,expected,names=None):
    xml=ET.parse(path).getroot();cases=list(xml.iter('test-case'))
    if len(cases)!=expected or not cases:raise RuntimeError('Missing or unexpected test discovery count')
    for attr in ('errors','failures','ignored','not-run','skipped','invalid','inconclusive'):
        if int(xml.get(attr,'0')):raise RuntimeError('Nonzero NUnit '+attr)
    if names is not None and Counter(c.get('name','').rsplit('.',1)[-1] for c in cases)!=Counter(names):
        raise RuntimeError('Missing or unexpected named tests')
    for case in cases:
        if case.get('executed','').lower()!='true' or case.get('success','').lower()!='true':
            raise RuntimeError('Failed, errored, skipped or excluded test in '+str(path))
    return len(cases)


if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('mode',choices=['inventory','source','build','test','integration','combined'])
    ap.add_argument('--bds',type=Path,default=Path(r'C:\Program Files (x86)\Embarcadero\Studio\23.0'))
    ap.add_argument('--review',type=Path);ap.add_argument('--msbuild',type=Path)
    ap.add_argument('--artifacts',type=Path);ap.add_argument('--scenarios',type=Path)
    args=ap.parse_args()
    out=Path(tempfile.mkdtemp(prefix='RL_R4_')).resolve()
    assert not out.is_relative_to(ROOT),'Evidence must stay outside repository'
    print('EVIDENCE',out,flush=True)
    try:
        inv=source_inventory();(out/'source.json').write_text(json.dumps(inv,indent=2))
        print('SOURCE',len(inv['targets']),'DPR targets;',inv['authored'],'authored tests;',inv['p05a_authored'],'P05-A',flush=True)
        if args.mode!='source':
            info=environment(args.bds);(out/'environment.json').write_text(json.dumps(info,indent=2))
            if args.mode=='inventory':require_verified(info,args.review)
            if args.mode in ('build','combined'):
                build(args,info,out,inv);args.artifacts=out/'artifacts.json'
            if args.mode in ('test','integration','combined'):test(args,info,out)
    except Exception as e:
        print(type(e).__name__+': '+str(e),flush=True)
        sys.exit(3)
