"""Disposable Windows Firebird 5 native rehearsal. No existing database argument."""
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
FIX = Path(__file__).resolve().parent
SHA = 'e46747ee167fb0b305bf2a7cec70964fa2499f58a7e5f89e64ff0ebac8f4768a'
TX = 'set transaction read committed record_version no wait;'
OWNER = 'R1_OWNER'
roles = dict(OPERATOR='OPERATOR', SUPERVISOR='SUPERVISOR', ADMIN='ADMIN',
             AGENT='AGENT', OTHER='AGENT', DISABLED='OPERATOR')
identity = {}
sequence = 0


def require(ok, detail):
    if not ok:
        raise RuntimeError(detail)


def init(archive):
    global work, env, exe
    import io
    payload = archive.read_bytes()
    require(os.name == 'nt' and hashlib.sha256(payload).hexdigest() == SHA, 'Wrong official ZIP')
    work = Path(tempfile.mkdtemp(prefix='RLqueue_R2B_')).resolve()
    require(re.fullmatch(r"[A-Za-z]:\\[a-zA-Z0-9_. \\-]+", str(work)), 'Unsafe temporary directory')
    print(work, flush=True)
    with zipfile.ZipFile(io.BytesIO(payload)) as z:
        for name in z.namelist():
            if name in ('isql.exe', 'gbak.exe', 'plugins/engine13.dll', 'plugins.conf', 'firebird.msg',
                        'icudt63l.dat') or ('/' not in name and name.endswith('.dll')) or name.startswith(('intl/', 'tzdata/')):
                z.extract(name, work)
    (work/'firebird.conf').write_text('Providers = Engine13\nServerMode = Classic\nDatabaseAccess = Restrict ' + str(work) + '\n')
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith(('ISC_', 'FIREBIRD'))}
    env.update(FIREBIRD=str(work), FIREBIRD_TMP=str(work))
    exe = work/'isql.exe'


def command(db, actor):
    args = [str(exe), '-bail', '-m', '-q', '-n', '-ch', 'UTF8', '-user',
            'T05_'+actor if actor else OWNER]
    if actor in roles:
        args += ['-role', 'RL_'+roles[actor]]
    if db:
        require(db.parent == work and db.is_file() and db.resolve() == db, 'Non-disposable path')
        args.append(str(db))
    return args


def guard(db, actor):
    guid = identity[db]
    role = 'RL_'+roles[actor] if actor in roles else 'NONE'
    name = 'T05_'+actor if actor else OWNER
    return f"""set list on;
set bail on;
set autoddl off;
commit;
{TX}
select 1/iif(rdb$get_context('SYSTEM','DB_GUID')='{guid}' and current_user='{name}'
  and current_role='{role}' and mon$remote_protocol is null,1,0) as checked,
  current_connection as attachment from mon$attachments where mon$attachment_id=current_connection;
"""


def call(db, sql, actor='', error=None):
    global sequence
    sequence += 1
    prefix = guard(db, actor) if db in identity else ''
    path = work/f'{sequence:03}.sql'
    path.write_bytes((prefix+sql+'\n').encode())
    args = command(db, actor) + ['-i', str(path)]
    result = subprocess.run(args, cwd=work, env=env, text=True, errors='replace',
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
    out = result.stdout.strip()
    with (work/'run.log').open('a',encoding='utf8') as f:
        print(subprocess.list2cmdline(args), result.returncode, out, sep='\n', file=f)
    if prefix:
        require(re.search(r'CHECKED\s+1\b',out),out)
    ok = (result.returncode == 0 and 'SQLSTATE' not in out and 'Statement failed' not in out)
    if error:
        print('EXPECTED',sequence,result.returncode,error, re.findall(r'SQLSTATE = (\w+)',out),flush=True)
        ok = result.returncode != 0 and re.search(error, out, re.I) and 'SQLSTATE' in out
    if not ok:
        print(path, 'exit',result.returncode, out[-1300:],flush=True)
        raise RuntimeError(error or 'Unexpected native failure')
    return out


def value(out, key):
    m = re.search(r'(?mi)^'+key+r'[ \t]+(.+)$',out)
    require(m, (key,out[-500:]))
    return m[1].strip()


def register(db):
    out = call(db, """set list on;
select rdb$get_context('SYSTEM','DB_GUID') as guid, rdb$get_context('SYSTEM','ENGINE_VERSION') as engine,
  mon$database_name as dbpath, mon$sql_dialect as dialect, current_user as principal,
  (select trim(rdb$character_set_name) from rdb$database) as charset from mon$database;
rollback;""")
    guid = value(out,'GUID')
    require(re.fullmatch(r'\{?[0-9A-Fa-f-]{36}\}?',guid) and Path(value(out,'DBPATH')) == db
            and value(out,'PRINCIPAL') == OWNER and value(out,'DIALECT') == '3'
            and value(out,'CHARSET') == 'UTF8' and value(out,'ENGINE').startswith('5.0.4'),out)
    identity[db] = guid
    print(db.name, guid, value(out,'ENGINE'), flush=True)
    return db


def create(name):
    db = work/(name+'.fdb')
    require(db.parent == work and not db.exists(),db)
    call(None,f"set sql dialect 3;\ncreate database '{db}' user '{OWNER}' default character set UTF8;\ncommit;")
    register(db)
    call(db, (ROOT/'database/000_migration_ledger.sql').read_text()+'\ncommit;')
    return db


def blocks(path):
    text = path.read_text()
    chunks = text.split('-- @statement')[1:] if '-- @statement' in text else text.splitlines()
    for chunk in chunks:
        s = '\n'.join(l for l in chunk.splitlines() if l.strip() and not l.strip().startswith('--')).strip()
        if s:
            require(s.endswith(';') and '^' not in s, s[:80])
            yield s[:-1]


import json
CATALOG = json.loads((ROOT/'database/baseline-active.json').read_text())
files = [ROOT/row['active_file'] for row in CATALOG['migrations']]
hashes = [row['active_sha256'] for row in CATALOG['migrations']]

def check_package(package=None):
    package = package or {p: p.read_bytes() for p in files}
    require(len(files)==9, 'Missing migration')
    for name,h in CATALOG['stage_sources'].items():
        require(hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==h,'Stage source checksum')
    manifest=(ROOT/'src/application/RL.MigrationManifest.pas').read_text()
    require(all(h in manifest for h in hashes), 'Compiled manifest mismatch')
    for p,h in zip(files,hashes):
        require(hashlib.sha256(package[p]).hexdigest()==h, 'Checksum mismatch '+p.name)

check_package()


def inspect_stage(db, allow_incomplete=True, actor=''):
    count=int(query(db,'(select count(*) from schema_migration)'))
    has=query(db,"(select count(*) from rdb$relations where rdb$relation_name='RL_MIGRATION_STAGE')")
    if has=='0':
        require(count<5,'Missing stage for applied 005')
        return 'ABSENT'
    out=call(db,'select version_no as ver,package_hash as digest,backfill_hash as bh,stage_code as stage from rl_migration_stage; rollback;',actor)
    versions=re.findall(r'(?m)^VER\s+(\d+)',out)
    if not versions:
        require(count==4 and allow_incomplete,'Incomplete migration provisioning')
        return 'PROVISIONED'
    require(versions==['5'],'Unexpected stage identity')
    bh=CATALOG['stage_sources']['database/stages/005_backfill.sql']
    require(value(out,'DIGEST')==hashes[4] and value(out,'BH')==bh,'Stage checksum mismatch')
    code=value(out,'STAGE')
    require((code=='DDL_COMMITTED' and count==4 and allow_incomplete) or
            (code=='COMPLETE' and count>=5),'Incomplete or inconsistent migration')
    return code


def migrate(db, first, last, error=None, commit=True):
    verify(db,first-1)
    check_package()
    inspect_stage(db)
    for n in range(first,last+1):
        if n == 5:
            staged_five(db, commit)
            continue
        script = ['set time zone \'UTC\';','set term ^;']
        for stmt in blocks(files[n-1]):
            script.append(stmt+'^')
        script.append(f"insert into schema_migration values ({n},'{hashes[n-1]}',localtimestamp)^")
        script += ['set term ;^', 'commit;' if commit else 'rollback;']
        call(db,'\n'.join(script),error=error)
        if error:
            return
        verify(db,n if commit else n-1)


def staged_five(db, commit=True, interrupt=False):
    stage = ROOT/'database/stages/000_stage_ledger.sql'
    backfill = ROOT/'database/stages/005_backfill.sql'
    for p in (stage,backfill):
        require(hashlib.sha256(p.read_bytes()).hexdigest()==CATALOG['stage_sources'][p.relative_to(ROOT).as_posix()], 'Stage checksum')
    bh = hashlib.sha256(backfill.read_bytes()).hexdigest()
    has = query(db,"(select count(*) from rdb$relations where rdb$relation_name='RL_MIGRATION_STAGE')")
    if has == '0':
        call(db,stage.read_text()+'\n'+(ROOT/'database/stages/005_stage_access.sql').read_text()+'\ncommit;')
    inspect_stage(db)
    out = call(db,'select stage_code as stage,package_hash as digest,backfill_hash as bh from rl_migration_stage where version_no=5; rollback;')
    if 'STAGE ' not in out:
        script = ['set term ^;']+[stmt+'^' for stmt in blocks(files[4])]
        script += [f"insert into rl_migration_stage values (5,'{hashes[4]}','{bh}','DDL_COMMITTED')^", 'set term ;^','commit;' if commit else 'rollback;']
        call(db,'\n'.join(script))
        if not commit:
            return
    else:
        require(value(out,'DIGEST')==hashes[4] and value(out,'BH')==bh and value(out,'STAGE')=='DDL_COMMITTED','Unrecognized stage')
    if interrupt:
        print('005 durable DDL_COMMITTED interruption',flush=True)
        return
    call(db,backfill.read_text()+f"\ninsert into schema_migration values (5,'{hashes[4]}',localtimestamp);\nupdate rl_migration_stage set stage_code='COMPLETE' where version_no=5;\ncommit;")
    verify(db,5)


def verify(db,last,diagnostic_only=False):
    out = call(db,"select version_no as ver, checksum as digest from schema_migration order by version_no;\nrollback;")
    require(re.findall(r'VER\s+(\d+)\s+DIGEST\s+(\w+)',out)==
            [(str(i+1),h) for i,h in enumerate(hashes[:last])],out)
    print(db.name, 'ledger', last, 'verified',flush=True)



E = "'10000000-0000-4000-8000-000000000001'"
E2 = "'10000000-0000-4000-8000-000000000002'"
B = "'" + 'a'*64 + "'"
OP, SUP, A = 'OPERATOR','SUPERVISOR','AGENT'


def seed(db, name):
    block = (FIX/f'T05A-{name}.sql').read_text()
    call(db,'set term ^;\n'+block.strip()[:-1]+'^\nset term ;^\ncommit;')


def grant_roles(db):
    call(db,'\n'.join(f'grant RL_{r} to user T05_{a};' for a,r in roles.items())+'\ncommit;')


def op(proc, *params):
    return 'execute procedure RL_PRINT_'+proc+'('+','.join(map(str,params))+');\n'


def enqueue(n,label=901,copies=1,confirm=0,prior=None,reason='fixture',binding=B):
    uuid = f"'30000000-0000-4000-8000-{n:012}'"
    purpose = "'REPRINT'" if prior else "'ORIGINAL'"
    return (f"insert into RL_PRINT_SELECTION values ({label},{copies},{prior or 'null'});\n"
            + op('ENQUEUE',uuid,E,900,2,900,1,binding,purpose,f"'{reason}'",confirm))


def ready(db):
    seed(db,'issue')
    seed(db,'ready')
    grant_roles(db)


DENY = 'no permission'
CONFLICT = 'RL_CONFLICT'
INVALID = 'RL_INVALID_INPUT'
ACCESS = 'RL_ACCESS_DENIED'
hold = 'execute procedure RL_HOLD_QUEUE;\n'
beat = op('HEARTBEAT',7,E)
release = op('RELEASE',E,7,"'inspected'")
rotate = op('ROTATE',E2,7)
token = "'20000000-0000-4000-8000-000000000001'"
cases = []


def test(db, name, actor, sql, err=None, expected=None, persist=False):
    out = call(db, sql + ('\ncommit;' if persist else '\nrollback;'), actor, err)
    for key, val in (expected or {}).items():
        require(value(out,key) == str(val), (name,out))
    cases.append(name)
    print('OK',name,sequence,flush=True)
    return out


def query(db, expr):
    return value(call(db,'select '+expr+' as result from rdb$database;\nrollback;'),'RESULT')


def claim(i, gen=7):
    return op('CLAIM',i,gen,E)


def arm(i, fence):
    return op('ARM',i,7,E,fence,B)


def finish(i, fence, tag='null', state='UNKNOWN', gen=7):
    spool = 123 if state == 'SUBMITTED' else 'null'
    return op('FINISH', i, gen, E, fence, f"'{state}'", "'SYNTHETIC'", tag, spool, 0, "'fixture'")


def contract(db):
    out = test(db,'original',OP,enqueue(1),persist=True)
    job, fp = value(out,'JOB_ID'),value(out,'FINGERPRINT')
    require(re.fullmatch('[a-f0-9]{64}',fp),fp)
    test(db,'idempotent',OP,enqueue(1),expected={'JOB_ID':job,'FINGERPRINT':fp})
    test(db,'changed',OP,enqueue(1,reason='changed'),CONFLICT)
    test(db,'new_uuid',OP,enqueue(2),CONFLICT)
    test(db,'count0',OP,enqueue(2,902,0),'check constraint')
    test(db,'count101',OP,enqueue(2,902,101),'check constraint')
    test(db,'consent',OP,enqueue(2,902,2),INVALID)
    extra = test(db,'confirmed',OP,enqueue(2,902,2,1),persist=True)
    j = value(extra,'JOB_ID')
    require(query(db,f'(select count(*) from print_job_item where job_id={j})')=='2',j)
    test(db,'cancel',SUP,op('CANCEL',j,E,"'stop'"),persist=True)
    require(query(db,f"(select state_code from print_job where id={j})")=='CANCELLED',j)
    test(db,'expanded',OP,"insert into rl_print_selection(label_id,copies) select first 100 row_number() over()+1000,100 from rdb$relation_fields;\n"+enqueue(3,903,1,1),INVALID)
    for label, why in [(920,'missing'),(921,'bad_header'),(922,'bad_hash'),(9999,'foreign_label')]:
        test(db,why,OP,enqueue(3,label),INVALID)
    test(db,'unqualified',OP,enqueue(3,903,binding="'wrong'"),CONFLICT)
    test(db,'rollback',OP,enqueue(3,903))
    require(query(db,'(select count(*) from print_job_item where label_id=903)')=='0','rollback')
    test(db,'disabled','DISABLED',enqueue(3,903),ACCESS)
    test(db,'wrong_agent','OTHER',beat,ACCESS)
    test(db,'wrong_generation',A,claim(98001,6),ACCESS)
    test(db,'wrong_epoch',A,op('HEARTBEAT',7,E2),CONFLICT)
    test(db,'agent_cannot_enqueue',A,enqueue(3,903),DENY)
    test(db,'operator_reconcile',OP,op('RECONCILE',98001,E,"'REPLACE'","'check'"),DENY)
    test(db,'ordinary','NONE',op('LOOKUP',token),DENY)
    test(db,'admin_no_release','ADMIN',release,DENY)
    test(db,'operator_no_job_dml',OP,"update print_job set state_code='RUNNING';",DENY)
    test(db,'supervisor_no_history_dml',SUP,"delete from print_attempt;",DENY)
    test(db,'agent_no_proof_dml',A,"update issued_label set proof_hash=null;",DENY)
    test(db,'admin_no_gate_dml','ADMIN',"update rl_queue_gate set on_hold=0;",DENY)
    test(db,'owner_immutable','',"delete from issued_label where id=901;",'RL_IMMUTABLE')
    test(db,'private_helper',A,op('GATE',E,0),DENY)
    for stmt in ['RL_AGENT_HEARTBEAT(7)','RL_CLAIM_ATTEMPT(98001,7)',
                 'RL_READ_CLAIM(98001,7,null)',"RL_FINISH_ATTEMPT(98001,7,null,'UNKNOWN',null,null,null,null,null)"]:
        test(db,stmt.split('(')[0],A,'execute procedure '+stmt+';',DENY)
    i = 98001
    fc = test(db,'claim',A,beat+claim(i),persist=True)
    f = "'"+value(fc,'FENCE_TOKEN')+"'"
    test(db,'stale_fence',A,arm(i,token),CONFLICT)
    test(db,'wrong_finish_generation',A,finish(i,f,gen=6),ACCESS)
    test(db,'prearm_receipt',A,finish(i,f,state='SUBMITTED'),INVALID)
    test(db,'proof_read',A,op('READ',i,7,E,f))
    tag = "'"+value(test(db,'arm',A,arm(i,f),persist=True),'DOCUMENT_TAG')+"'"
    test(db,'double_arm',A,arm(i,f),CONFLICT)
    test(db,'unknown',A,finish(i,f,tag),persist=True)
    require(query(db,'(select on_hold from rl_queue_gate)')=='1','hold missing')
    test(db,'early_release',SUP,release,CONFLICT)
    test(db,'held',OP,enqueue(3,903),CONFLICT)
    test(db,'held_lookup',OP,op('LOOKUP',"'30000000-0000-4000-8000-000000000001'"),expected={'FINGERPRINT':fp})
    test(db,'decision',SUP,op('RECONCILE',i,E,"'REPLACE'","'missing'")+release,persist=True)
    test(db,'late_finish',A,finish(i,f,tag,'SUBMITTED'),CONFLICT)
    test(db,'unknown_original',OP,enqueue(3,900),CONFLICT)
    test(db,'operator_reprint',OP,enqueue(3,900,1,1,i),ACCESS)
    test(db,'no_reason',SUP,enqueue(3,900,1,1,i,' '),ACCESS)
    test(db,'replacement',SUP,enqueue(3,900,1,1,i),persist=True)
    test(db,'duplicate_replacement',SUP,enqueue(4,900,1,1,i),CONFLICT)
    require(query(db,f'(select count(*) from print_attempt where prior_attempt_id={i})')=='1','replacement')
    test(db,'status',SUP,'select * from RL_PRINT_STATUS(98000,0);',expected={'OUTCOME':'UNKNOWN','ON_HOLD':0})
    test(db,'receipt',A,op('RECEIPT',i,7,E,f),expected={'OUTCOME':'UNKNOWN','DOCUMENT_TAG':tag.strip("'")})
    test(db,'wrong_owner', 'OTHER', finish(i,f,tag),ACCESS)
    test(db,'no_issue',OP, "execute procedure RL_ISSUE_DISPATCH(null,1,null,1);",DENY)
    test(db,'operator_helper',OP,op('VALIDATE',901,900,2,900,1,B),DENY)
    test(db,'no_selection',OP,enqueue(9).splitlines()[1],INVALID)
    test(db,'bad_uuid',OP,enqueue(9,903).replace("30000000-","!0000000-"),INVALID)
    test(db,'immutable_decision','',"delete from rl_print_decision where attempt_id=98001;",'RL_IMMUTABLE')
    call(db, "update print_agent set heartbeat_utc=timestamp '2000-01-01 00:00:00';commit;")
    test(db,'expired_claim',A,claim(1),ACCESS)
    fc = test(db,'active_claim',A,beat+claim(1),persist=True)
    f = "'"+value(fc,'FENCE_TOKEN')+"'"
    test(db,'no_fake_acceptance',A,finish(1,f,state='SUBMITTED'),INVALID)
    tag = "'"+value(test(db,'valid_arm',A,arm(1,f),persist=True),'DOCUMENT_TAG')+"'"
    test(db,'submitted',A,finish(1,f,tag,'SUBMITTED'),persist=True)
    require(query(db,"(select count(*) from print_observation where attempt_id=1)")=='0','physical inferred')
    test(db,'physical',OP,op('OBSERVE',1,"'CONFIRMED_PHYSICAL'","'synthetic'"),persist=True)
    require(query(db,"(select state_code from print_attempt where id=1)")=='SUBMITTED','physical rewrote')
    test(db,'not_rewritable','',"update print_attempt set state_code='UNKNOWN' where id=1;",'RL_IMMUTABLE')
    a = int(query(db,'(select id from print_attempt where prior_attempt_id=98001)'))
    fc = test(db,'replacement_claim',A,beat+claim(a),persist=True)
    f = "'"+value(fc,'FENCE_TOKEN')+"'"
    call(db,"update print_agent set heartbeat_utc=timestamp '2000-01-01 00:00:00';commit;")
    test(db,'no_revive',A,beat,ACCESS)
    test(db,'expired_arm',A,arm(a,f),ACCESS)
    test(db,'expired_finish',A,finish(a,f),ACCESS)
    require(query(db,f"(select state_code from print_attempt where id={a})")=='SUBMITTING','blind replay')
    print('CONTRACT',len(cases),flush=True)


def catalog(db):
    src = files[8].read_text()
    actual = call(db, """select trim(rdb$relation_name)||'|'||trim(rdb$user)||'|'||
      trim(rdb$privilege)||'|'||coalesce(trim(rdb$field_name),'-') as edge
      from rdb$user_privileges where rdb$user in ('RL_OPERATOR','RL_SUPERVISOR','RL_AGENT',
      'RL_ADMIN','PUBLIC','RL_REQUIRE_AGENT','RL_REQUIRE_ACTOR','RL_OBSERVATION_FIXED',
      'RL_DECISION_FIXED','RL_APPROVAL_FIXED') or rdb$user starting with 'RL_PRINT_';
    select trim(rdb$procedure_name) as procname from rdb$procedures where rdb$valid_blr=1;
    select trim(rdb$trigger_name) as trigname from rdb$triggers where rdb$valid_blr=1 and rdb$trigger_inactive=0;
    select trim(rdb$index_name) as idx from rdb$indices where coalesce(rdb$index_inactive,0)=0
      and rdb$unique_flag=1 and rdb$expression_blr is not null;
    select count(*) as broken from rdb$dependencies d where d.rdb$dependent_name starting with 'RL_'
      and ((d.rdb$depended_on_type=0 and not exists(select 1 from rdb$relations r where
        r.rdb$relation_name=d.rdb$depended_on_name)) or (d.rdb$depended_on_type=5 and not exists(
        select 1 from rdb$procedures p where p.rdb$procedure_name=d.rdb$depended_on_name)));
    select count(*) as invalids from rdb$procedures where rdb$valid_blr=0;
    select count(*) as badtrigs from rdb$triggers where rdb$valid_blr=0;
    rollback;""")
    edges = set(re.findall(r'(?m)^EDGE\s+(\S+)',actual))
    require(value(actual,'BROKEN') == value(actual,'INVALIDS') == value(actual,'BADTRIGS') == '0',actual[-500:])
    expected = set()
    count = 0
    for action,cols,obj,grantees in re.findall(
            r'GRANT (\w+)(?: \(([^)]+)\))? ON (?:(?:PROCEDURE|FUNCTION|EXCEPTION) )?(\w+) TO ([^;]+);',src):
        for target in grantees.split(','):
            count += 1
            who = target.split()[-1]
            priv = dict(USAGE='G',UPDATE='U',SELECT='S',INSERT='I',EXECUTE='X')[action]
            for col in (cols or '-').split(','):
                expected.add('|'.join([obj,who,priv,col.strip()]))
    require(not expected-edges,('missing',sorted(expected-edges)[:8],sorted(edges)[:5]))
    for old in re.findall('REVOKE EXECUTE ON PROCEDURE (\\w+)',src):
        require(old+'|RL_AGENT|X|-' not in edges,old)
    for kind,col in [('PROCEDURE','PROCNAME'),('TRIGGER','TRIGNAME'),('UNIQUE INDEX','IDX')]:
        missing = set(re.findall('CREATE '+kind+' (\\w+)',src))-set(re.findall('(?m)^'+col+r'\s+(\S+)',actual))
        require(not missing,missing)
    surface = re.compile(r'^(?:PRINT_|RL_PRINT_|RL_SUBMISSION|RL_QUEUE_GATE|RL_ATTEMPT_FENCE|ISSUED_LABEL|RL_ISSUE_|RL_STAGE_ISSUE|RL_CLAIM_|RL_AGENT_|RL_FINISH_|RL_READ_CLAIM|RL_REQUIRE_|RL_HOLD_QUEUE|RL_NEXT_ATTEMPT)')
    excess = {e for e in edges-expected if (surface.match(e) or '|M|' in e)
              and e.split('|')[1] in {'PUBLIC','RL_AGENT','RL_ADMIN','RL_SUPERVISOR','RL_OPERATOR'}}
    require(excess == {'RL_HOLD_QUEUE|RL_SUPERVISOR|X|-','RL_NEXT_ATTEMPT|RL_AGENT|X|-'},excess)
    print('CATALOG',count,len(expected),'edges, revocations, dependencies, PUBLIC and role inheritance checked',flush=True)


def overlap(db, name, winner, sql, loser, other, check, expected):
    import time
    flag = work/(name+'.barrier')
    transcript = work/(name+'.txt')
    args = command(db,winner)
    # OUTPUT closes the previous file only after the preceding DSQL returns.
    source = work/(name+'.input')
    probe = work/(name+'.probe')
    probe.write_bytes(guard(db,winner).encode())
    verified = work/(name+'.verified')
    source.write_text(sql+"\nselect 1 as ready from rdb$database;\n")
    check_id = f"output '{verified}';\ninput '{probe}';\noutput '{transcript}';\n"
    start = f"input '{source}';\noutput '{flag}';\n"
    with (work/(name+'.sql')).open('w') as log:
        log.write(subprocess.list2cmdline(args)+'\n'+check_id+start+'commit;\nquit;\n')
    with subprocess.Popen(args, env=env, cwd=work, text=True, stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as p:
        try:
            p.stdin.write(check_id)
            p.stdin.flush()
            end = time.monotonic()+10
            while not transcript.exists() and p.poll() is None and time.monotonic()<end:
                time.sleep(.025)
            info = verified.read_text()
            require(value(info,'CHECKED')=='1' and 'SQLSTATE' not in info, info)
            p.stdin.write(start)
            p.stdin.flush()
            end = time.monotonic()+10
            while not flag.exists() and p.poll() is None and time.monotonic()<end:
                time.sleep(.025)
            log = info+transcript.read_text() if transcript.exists() else ''
            require(flag.exists() and value(log,'CHECKED')=='1' and value(log,'READY')=='1'
                    and 'SQLSTATE' not in log, (name,log))
            result = call(db,other+'\nrollback;',loser,'lock conflict|deadlock|update conflict')
            # Repeat the losing statement in a rollback-only PSQL exception probe
            # to capture the numeric engine code that isql omits.
            outputs = {'ENQUEUE': ':x,:y','CLAIM': ':x,:y,:z','ARM': ':x'}
            probe_sql = other.strip()
            for proc, targets in outputs.items():
                if 'RL_PRINT_'+proc+'(' in probe_sql:
                    probe_sql = probe_sql[:-1]+' returning_values '+targets+';'
            native = call(db, """set term ^;
execute block returns (native_code integer, sql_code integer) as
declare x varchar(255); declare y varchar(255); declare z varchar(255);
begin
  begin
    """+probe_sql+"""
    native_code=0;
    when any do begin native_code=gdscode; sql_code=sqlcode; end
  end
  suspend;
end^
set term ;^
rollback;""",loser)
            code = value(native,'NATIVE_CODE')
            require(code in ('335544336','335544345','335544451'),native)
            ids = (value(log,'ATTACHMENT'),value(result,'ATTACHMENT'))
            require(ids[0]!=ids[1] and p.poll() is None,ids)
            out = p.communicate('commit;\nquit;\n', timeout=10)[0]+flag.read_text()
            require(p.returncode==0 and 'SQLSTATE' not in out,out)
        finally:
            if p.poll() is None:
                p.kill()
    actual = query(db,check)
    require(actual==expected,(name,expected,actual))
    print('RACE',name,ids,code,value(native,'SQL_CODE'),re.findall(r'SQLSTATE = (\w+)',result),actual,flush=True)
    return log


def races(db):
    def totals(label):
        return ("(select count(distinct i.job_id)||'/'||count(*) from print_job_item i "
                f"join print_attempt a on a.job_item_id=i.id where i.label_id={label})")
    def state(i):
        return f"(select state_code from print_attempt where id={i})"
    def armed(i):
        return f"(select count(*) from rl_submission where attempt_id={i} and arm_tx is not null)"
    def attempt(label):
        return int(query(db,f'(select a.id from print_attempt a join print_job_item i on a.job_item_id=i.id where i.label_id={label})'))
    overlap(db,'original',OP,enqueue(21,910),SUP,enqueue(22,910),totals(910),'1/1')
    out = overlap(db,'same_uuid',OP,enqueue(23,911),OP,enqueue(23,911),totals(911),'1/1')
    require(value(call(db,enqueue(23,911)+'rollback;',OP),'JOB_ID')==value(out,'JOB_ID'),'lost receipt')
    i = attempt(910)
    j = value(out,'JOB_ID')
    k = attempt(911)
    call(db,beat+'commit;',A)
    overlap(db,'cancel_claim',SUP,op('CANCEL',j,E,"'stop'"),A,claim(k),state(k),'CANCELLED')
    overlap(db,'replacement',SUP,enqueue(24,911,1,1,k),SUP,enqueue(25,911,1,1,k),totals(911),'2/2')
    f = "'"+value(overlap(db,'claim',A,claim(i),A,claim(i),state(i),'SUBMITTING'),'FENCE_TOKEN')+"'"
    overlap(db,'hold_arm',SUP,hold,A,arm(i,f),'(select on_hold from rl_queue_gate)||\'/\'||'+armed(i),'1/0')
    call(db,arm(i,f),A,ACCESS)
    # Resolve this abandoned unarmed copy before the next scenario.
    call(db,finish(i,f)+'commit;',A)
    overlap(db,'reconcile_late',SUP,op('RECONCILE',i,E,"'NO_REPRINT'","'seen'"),A,finish(i,f),
            state(i)+"||'/'||(select disposition from rl_print_decision where attempt_id="+str(i)+")",'UNKNOWN/NO_REPRINT')
    call(db,release+'commit;',SUP)
    batch = value(call(db,enqueue(26,912,2,1)+'commit;',OP),'JOB_ID')
    a = int(query(db,f'(select a.id from print_attempt a join print_job_item i on a.job_item_id=i.id where i.job_id={batch} and i.copy_no=1)'))
    fence = "'"+value(call(db,beat+claim(a)+'commit;',A),'FENCE_TOKEN')+"'"
    cancel = op('CANCEL',batch,E,"'stop'")
    overlap(db,'cancel_arm',SUP,cancel,A,arm(a,fence),armed(a)+
            f"||'/'||(select count(*) from print_attempt a join print_job_item i on i.id=a.job_item_id where i.job_id={batch} and a.state_code='CANCELLED')",'0/1')
    tag = "'"+value(call(db,arm(a,fence)+'commit;',A),'DOCUMENT_TAG')+"'"
    call(db,hold+'commit;',SUP)
    late = finish(a,fence,tag,'SUBMITTED')
    overlap(db,'generation','ADMIN',rotate,A,late,
            "(select generation_no from print_agent where id=900)||'/'||"+state(a),'8/SUBMITTING')
    call(db,late,A,ACCESS)
    call(db,op('RECOVER',a,E2,fence,8,1,"'isolated'")+'commit;',SUP)
    require(query(db,state(a))=='UNKNOWN','stale recovery')


def gbak(source, target, backup):
    if backup:
        call(source,'rollback;')
    require(source.parent == target.parent == work and not target.exists(), target)
    args = [str(work/'gbak.exe'),'-b' if backup else '-c','-user',OWNER,str(source),str(target)]
    p = subprocess.run(args,cwd=work,env=env,timeout=45,capture_output=True,text=True)
    with (work/'run.log').open('a') as f:
        print(subprocess.list2cmdline(args),p.returncode,p.stdout,p.stderr,file=f)
    require(p.returncode==0 and target.is_file(),p.stderr)
    if not backup:
        register(target)


def fingerprint(db):
    sql = """select c.customer_code||p.product_code||d.dispatch_no||d.state_code||i.id||b.box_no||
        l.id||l.content_hash||coalesce(l.proof_hash,'missing')||
        coalesce(hex_encode(crypt_hash(l.proof_bytes using sha256)),'missing')||
        hex_encode(crypt_hash(l.snapshot_json using sha256)) as evidence
      from customer c join dispatch d on d.customer_id=c.id join dispatch_item i on i.dispatch_id=d.id
      join product p on p.id=i.product_id join dispatch_box b on b.item_id=i.id
      join issued_label l on l.box_id=b.id order by l.id;
    select j.request_uuid||j.state_code||i.label_id||a.id||a.state_code||o.event_code||o.reason_text||
      p.host_name||p.generation_no as evidence from print_job j join print_job_item i on i.job_id=j.id
      join print_attempt a on a.job_item_id=i.id join print_observation o on o.attempt_id=a.id
      cross join print_agent p;
    rollback;"""
    rows = re.findall(r'(?m)^EVIDENCE[ \t]+(.+)$',call(db,sql))
    require(len(rows)==24,len(rows))
    return hashlib.sha256('\n'.join(x.strip() for x in rows).encode()).hexdigest()


def upgrade():
    old = create('active8')
    migrate(old,1,8)
    seed(old,'issue')
    call(old,"""insert into print_observation(attempt_id,actor_id,event_code,reason_text,event_utc)
      values(98001,902,'HOLD_RELEASED','r1 sentinel',localtimestamp);
    commit;""")
    before = fingerprint(old)
    backup = work/'snapshot.fbk'
    gbak(old,backup,True)
    print('BACKUP',hashlib.sha256(backup.read_bytes()).hexdigest(),before,flush=True)
    copy = work/'upgrade.fdb'
    gbak(backup,copy,False)
    verify(copy,8)
    require(fingerprint(copy)==before,'backup mismatch')
    migrate(copy,9,9)
    catalog(copy)
    require(fingerprint(copy)==before,'changed after upgrade')
    require(query(copy,"(select on_hold from rl_queue_gate where restore_epoch is null)")=='1','upgrade gate')
    grant_roles(copy)
    call(copy,rotate+'commit;','ADMIN')
    rel = op('RELEASE',E2,8,"'review'")
    call(copy,rel,SUP,CONFLICT)
    call(copy,op('CANCEL',98000,E2,"'legacy'")+rel+'commit;',SUP)
    call(copy,op('HEARTBEAT',8,E2)+op('CLAIM',98001,8,E2),A,CONFLICT)
    print('UPGRADE',before,'preserved, legacy blocked',flush=True)
    bad = work/'failure.fdb'
    gbak(backup,bad,False)
    call(bad,"""insert into print_job(request_uuid,requested_by,requested_utc,profile_json,state_code)
      values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',901,localtimestamp,'{}','PREPARED');
    insert into print_job(request_uuid,requested_by,requested_utc,profile_json,state_code)
      values ('AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA',901,localtimestamp,'{}','PREPARED');
    commit;""")
    migrate(bad,9,9,'RL_JOB_UUID_CANON')
    verify(bad,8)
    require(query(bad,"(select count(*) from rdb$relation_fields where rdb$relation_name='PRINT_JOB' and rdb$field_name='REQUEST_HASH')")=='0','DDL leaked')
    recovered = work/'recovered.fdb'
    gbak(backup,recovered,False)
    verify(recovered,8)
    require(fingerprint(recovered)==before,'recovery changed data')
    print('RECOVERY clean corrected prefix restored',flush=True)


def restore_open_queue():
    source = create('open9')
    migrate(source,1,9)
    ready(source)
    backup, restored = work/'open9.fbk', work/'restored9.fdb'
    gbak(source,backup,True)
    gbak(backup,restored,False)
    verify(restored,9)
    # Runtime access is still physically isolated. Only approved control attachments here.
    require(query(restored,'(select on_hold from rl_queue_gate)')=='0','expected historical open gate')
    call(restored,hold+'commit;',SUP)
    require(query(restored,'(select on_hold from rl_queue_gate)')=='1','hold failed')
    call(restored,rotate+'commit;','ADMIN')
    require(query(restored,f'(select on_hold from rl_queue_gate where restore_epoch={E2})')=='1','epoch')
    call(restored,beat,A,ACCESS)
    call(restored,op('HEARTBEAT',8,E),A,CONFLICT)
    rel = op('RELEASE',E2,8,"'checked'")
    call(restored,rel,SUP,CONFLICT)
    call(restored,op('CANCEL',98000,E2,"'prior evidence'")+rel+'commit;',SUP)
    call(restored,op('HEARTBEAT',8,E2)+op('CLAIM',98001,8,E2),A,CONFLICT)
    require(query(restored,"(select state_code from print_attempt where id=98001)")=='CANCELLED','replay')
    out = call(restored,(FIX/'fixtures/t05a-r1-catalog.sql').read_text())
    for key, n in dict(QUEUE_FK=5,QUEUE_PK=4,QUEUE_CHECKS=11,ORPHAN_FK=0,BAD_LINK=0,BAD_COPY=0,
                       BAD_PRIVILEGES=0,INVOKER_COUNT=20,GRANTS_TO_PUBLIC=0).items():
        require(value(out,key)==str(n),out)
    print('RESTORE verified historic open -> hold -> rotation -> cancel -> release; catalog verified')


def kill_before_commit(db, name, sql):
    import time
    source, transcript, flag = [work/(name+x) for x in ('.input','.out','.barrier')]
    source.write_text(guard(db,'')+sql+"\nselect 1 as ready from rdb$database;\n")
    args=command(db,'')
    p=subprocess.Popen(args,env=env,cwd=work,text=True,stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    try:
        p.stdin.write(f"output '{transcript}';\ninput '{source}';\noutput '{flag}';\n")
        p.stdin.flush()
        end=time.monotonic()+10
        while not flag.exists() and p.poll() is None and time.monotonic()<end:
            time.sleep(.025)
        out=transcript.read_text()
        require(flag.exists() and value(out,'CHECKED')=='1' and value(out,'READY')=='1' and 'SQLSTATE' not in out,out)
        p.kill()
        p.communicate(timeout=10)
        print('KILLED',name,p.returncode,flush=True)
    finally:
        if p.poll() is None: p.kill();p.wait(timeout=10)


def interruption():
    db=create('interrupt5')
    migrate(db,1,4)
    call(db,(FIX/'fixtures/t05a-r2-legacy.sql').read_text()+'commit;')
    backup=work/'before5.fbk';gbak(db,backup,True)
    call(db,(ROOT/'database/stages/000_stage_ledger.sql').read_text()+'commit;')
    sql='set term ^;\n'+'\n'.join(x+'^' for x in blocks(files[4]))+'\nset term ;^'
    kill_before_commit(db,'ddl_disconnect',sql)
    verify(db,4)
    require(query(db,"(select count(*) from rdb$relation_fields where rdb$relation_name='DISPATCH_ITEM' and rdb$field_name='LINE_UUID')")=='0','partial DDL')
    staged_five(db,interrupt=True)
    verify(db,4)
    require(query(db,"(select stage_code from rl_migration_stage where version_no=5)")=='DDL_COMMITTED','stage')
    require(query(db,"(select count(*) from dispatch_item where line_uuid is null)")=='1','backfill premature')
    backfill=(ROOT/'database/stages/005_backfill.sql').read_text()
    kill_before_commit(db,'backfill_disconnect',backfill+f"insert into schema_migration values(5,'{hashes[4]}',localtimestamp); update rl_migration_stage set stage_code='COMPLETE' where version_no=5;")
    verify(db,4)
    require(query(db,"(select count(*) from dispatch_item where line_uuid is null)")=='1','backfill leaked')
    staged_five(db)
    frozen=query(db,"(select line_uuid from dispatch_item where id=9901)")
    require(len(frozen)==36,'missing uuid')
    require(query(db,"(select stage_code from rl_migration_stage where version_no=5)")=='COMPLETE','complete')
    verify(db,5)
    require(query(db,"(select line_uuid from dispatch_item where id=9901)")==frozen,'replay changed id')
    migrate(db,6,9)
    # An active manifest cannot accept the proposed candidate ledger.
    old_hash=CATALOG['migrations'][1]['original_sha256']
    require(old_hash!=hashes[1], 'missing baseline distinction')
    for n in (2,3,5):
        package={p:p.read_bytes() for p in files};package[files[n-1]]+=b'-- tampered\n'
        try:check_package(package)
        except RuntimeError as e: print('CHECKSUM_REJECT',n,str(e),flush=True)
        else:raise RuntimeError('checksum accepted')
    clean=work/'rollback4.fdb';gbak(backup,clean,False);verify(clean,4)
    require(query(clean,"(select count(*) from rdb$relation_fields where rdb$relation_name='DISPATCH_ITEM' and rdb$field_name='LINE_UUID')")=='0','backup contaminated')
    print('INTERRUPTION and checksum checks complete',flush=True)


def stage_regressions():
    db=create('stage_checks')
    migrate(db,1,4)
    staged_five(db,interrupt=True)
    grant_roles(db)
    def rejected(name, actor=''):
        try: inspect_stage(db,False,actor)
        except RuntimeError: print('STAGE_OK',name,flush=True)
        else: raise RuntimeError('Stage accepted '+name)
    rejected('operator_incomplete','OPERATOR')
    rejected('agent_incomplete','AGENT')
    call(db,"update rl_migration_stage set package_hash='"+'0'*64+"'; commit;")
    try:inspect_stage(db)
    except RuntimeError:print('STAGE_OK bad_package_hash',flush=True)
    else:raise RuntimeError('Bad hash accepted')
    call(db,"update rl_migration_stage set package_hash='"+hashes[4]+"'; commit;")
    call(db,"update rl_migration_stage set stage_code='COMPLETE'; commit;")
    rejected('premature_complete')
    call(db,"update rl_migration_stage set stage_code='DDL_COMMITTED'; commit;")
    call(db,"update rl_migration_stage set version_no=6; commit;")
    rejected('unexpected_version')
    call(db,"update rl_migration_stage set version_no=5; commit;")
    call(db,"update rl_migration_stage set stage_code='OTHER';",error='check constraint')
    print('STAGE_OK unknown_stage_constraint',flush=True)
    staged_five(db)
    require(inspect_stage(db,False,'OPERATOR')=='COMPLETE','operator startup')
    require(inspect_stage(db,False,'AGENT')=='COMPLETE','agent startup')
    print('STAGE_OK completed_startup',flush=True)
    verify(db,5)
    inspect_stage(db)
    print('STAGE_OK repeated_recovery',flush=True)
    migrate(db,6,9)
    catalog(db)


if __name__ == "__main__":
    init(Path(sys.argv[1]))
    if sys.argv[2:] == ['--interruption-only']:
        interruption()
        sys.exit(0)
    if sys.argv[2:] == ['--stage-only']:
        stage_regressions()
        sys.exit(0)
    fresh = create('fresh')
    migrate(fresh,1,9)
    catalog(fresh)
    upgrade()
    db = create('contracts')
    migrate(db,1,9)
    ready(db)
    catalog(db)
    contract(db)
    race_db = create('races')
    migrate(race_db,1,9)
    ready(race_db)
    races(race_db)
    restore_open_queue()
    interruption()
    stage_regressions()
    print('R2B ACTIVE QUALIFICATION COMPLETE',flush=True)
