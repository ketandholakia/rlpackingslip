"""Disposable authenticated loopback qualification. Never accepts an existing DB.

Uses the hash-pinned R2B archive and SQL contracts, not embedded identities.
Passwords exist only in process memory and child environment / stdin, never logs.
"""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import secrets
import socket
import subprocess
import sys
import tempfile
import time
import zipfile

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('r2b', HERE/'qualify_p05a_r2b.py')
h = importlib.util.module_from_spec(spec)
spec.loader.exec_module(h)
root = None
server = None
passwords = {}


def ps(code):
    p = subprocess.run(['pwsh', '-NoProfile', '-Command', code], capture_output=True,
                       text=True, timeout=30)
    h.require(p.returncode == 0, 'Read-only environment inspection failed: '+p.stderr)
    return p.stdout.strip()


def shared_snapshot():
    return json.loads(ps(r"""
    $sv = @(Get-CimInstance Win32_Service | Where-Object { $_.Name -match 'Firebird' -or $_.PathName -match 'firebird' } | Select-Object Name,State,ProcessId,PathName)
    $tcp = @(Get-NetTCPConnection -State Listen | Where-Object LocalPort -eq 3050 | Select-Object LocalAddress,LocalPort,OwningProcess)
    $paths = @($sv | ForEach-Object { if ($_.PathName -match '^\"([^\"]+)\"') { Split-Path $Matches[1] } elseif ($_.PathName -match '^(.*?\.exe)') { Split-Path $Matches[1] } })
    foreach ($t in $tcp) { $p = Get-Process -Id $t.OwningProcess -ErrorAction Stop; $paths += Split-Path $p.Path }
    $hashes = @($paths | Select-Object -Unique | ForEach-Object { foreach ($f in @('firebird.conf','databases.conf','plugins.conf')) { $q=Join-Path $_ $f; if (Test-Path -LiteralPath $q) { Get-FileHash -Algorithm SHA256 -LiteralPath $q | Select-Object Path,Hash } } })
    @{ services=$sv; port3050=$tcp; configuration=$hashes } | ConvertTo-Json -Depth 6 -Compress
    """))


def raw_sql(sql, actor='SYSDBA', db=None, embedded=False, bad_password=False):
    env = dict(h.env)
    env['ISC_USER'] = actor
    env['ISC_PASSWORD'] = secrets.token_urlsafe(24) if bad_password else passwords[actor]
    args = [str(h.exe), '-bail', '-m', '-q', '-n', '-ch', 'UTF8', '-user', actor]
    if db is not None:
        args.append(str(db) if embedded else remote(db))
    return subprocess.run(args, input=sql, env=env, cwd=root, text=True,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)


def remote(db):
    h.require(db.parent == h.work and db.resolve() == db, 'Target outside disposable database root')
    return f'127.0.0.1/{port}:{db}'


def command(db, actor):
    user = 'T05_'+actor if actor else h.OWNER
    h.env['ISC_USER'] = user
    h.env['ISC_PASSWORD'] = passwords[user]
    args = [str(h.exe), '-bail', '-m', '-q', '-n', '-ch', 'UTF8', '-user', user]
    if actor in h.roles:
        args += ['-role', 'RL_'+h.roles[actor]]
    if db:
        args.append(remote(db))
    return args


def guard(db, actor):
    role = 'RL_'+h.roles[actor] if actor in h.roles else 'NONE'
    user = 'T05_'+actor if actor else h.OWNER
    return f"""set list on;
set bail on;
set autoddl off;
commit;
{h.TX}
select 1/iif(rdb$get_context('SYSTEM','DB_GUID')='{h.identity[db]}' and current_user='{user}'
and current_role='{role}' and mon$remote_protocol='TCPv4' and mon$remote_address starting with '127.0.0.1'
and mon$auth_method='Srp256' and mon$wire_encrypted is true,1,0) as checked,
current_connection as attachment from mon$attachments where mon$attachment_id=current_connection;
"""


def create(name):
    db = h.work/(name+'.fdb')
    h.require(not db.exists(), 'Refusing existing database')
    p = raw_sql(f"create database '{remote(db)}' default character set UTF8;\ncommit;\n", h.OWNER)
    h.require(p.returncode == 0 and 'SQLSTATE' not in p.stdout, p.stdout)
    # Capture identity using an authenticated TCP attachment before any fixture.
    p = raw_sql("set list on; select rdb$get_context('SYSTEM','DB_GUID') as guid, "
                "rdb$get_context('SYSTEM','ENGINE_VERSION') as engine, mon$database_name as dbpath "
                "from mon$database; rollback;", h.OWNER, db)
    h.require(p.returncode == 0, p.stdout)
    h.identity[db] = h.value(p.stdout, 'GUID')
    h.require(Path(h.value(p.stdout, 'DBPATH')) == db, 'Database path mismatch')
    print('DATABASE', name, h.identity[db], h.value(p.stdout, 'ENGINE'), flush=True)
    h.call(db, (h.ROOT/'database/000_migration_ledger.sql').read_text()+'\ncommit;')
    return db


def setup(archive):
    global root, port, server, before
    payload = archive.read_bytes()
    h.require(hashlib.sha256(payload).hexdigest() == h.SHA and os.name == 'nt', 'Wrong runtime archive/platform')
    before = shared_snapshot()
    root = Path(tempfile.mkdtemp(prefix='RLqueue_R3_')).resolve()
    print('ROOT', root, flush=True)
    sid = ps('([System.Security.Principal.WindowsIdentity]::GetCurrent()).User.Value')
    acl = subprocess.run(['icacls', str(root), '/inheritance:r', '/grant:r', f'*{sid}:(OI)(CI)F'],
                         capture_output=True, text=True, timeout=20)
    h.require(acl.returncode == 0, 'Cannot restrict temporary root ACL')
    with zipfile.ZipFile(archive) as z:
        for item in z.infolist():
            target = (root/item.filename).resolve()
            h.require(target.is_relative_to(root), 'Unsafe archive member')
        z.extractall(root)
    h.work = root/'db'
    h.work.mkdir()
    h.exe = root/'isql.exe'
    h.env = {k:v for k,v in os.environ.items() if not k.upper().startswith(('ISC_', 'FIREBIRD'))}
    h.env.update(FIREBIRD=str(root), FIREBIRD_TMP=str(root))
    with socket.socket() as s:
        s.bind(('127.0.0.1', 0))
        port = s.getsockname()[1]
    h.require(port != 3050, 'Shared port prohibited')
    security = root/'SECURITY5.FDB'
    h.require(security.is_file() and security.resolve().is_relative_to(root), 'Missing private security database')
    config = (f'SecurityDatabase = {security}\nDatabaseAccess = Restrict {h.work}\n'
              f'RemoteBindAddress = 127.0.0.1\nRemoteServicePort = {port}\n'
              f'IpcName = RL_R3_{root.name}\nServerMode = Super\nAuthServer = Srp256\n'
              'AuthClient = Srp256\nUserManager = Srp\nWireCrypt = Required\nWireCryptPlugin = ChaCha64\n')
    (root/'databases.conf').write_text('')
    (root/'firebird.conf').write_text(config+'Providers = Engine13\n')
    h.require(shared_snapshot() == before, 'Shared environment changed before account creation')
    # No server exists yet. Bootstrap only the independently extracted empty security DB.
    names = ['SYSDBA', h.OWNER]+['T05_'+x for x in list(h.roles)+['ORDINARY','INVALID','NONE']]
    passwords.update({name: secrets.token_urlsafe(23) for name in names})
    bootstrap = h.work/'bootstrap.fdb'
    sql = f"create database '{bootstrap}' user 'SYSDBA' default character set UTF8;\ncommit;\n"
    sql += '\n'.join(f"create user {name} password '{passwords[name]}' using plugin Srp;" for name in names)
    p = raw_sql(sql+f'\ngrant create database to user {h.OWNER};\ncommit;\n', embedded=True)
    h.require(p.returncode == 0 and 'SQLSTATE' not in p.stdout, 'Private account bootstrap failed')
    (root/'firebird.conf').write_text(config+'Providers = Remote,Engine13\n')
    (root/'isolation-before.json').write_text(json.dumps(before, indent=2))
    startup = subprocess.STARTUPINFO()
    startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow = 0
    server = subprocess.Popen([str(root/'firebird.exe'), '-a'], cwd=root, env=h.env,
                              startupinfo=startup, creationflags=subprocess.CREATE_NO_WINDOW,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    end = time.monotonic()+15
    while time.monotonic() < end:
        h.require(server.poll() is None, 'Isolated server exited')
        with socket.socket() as s:
            if s.connect_ex(('127.0.0.1', port)) == 0:
                break
        time.sleep(.1)
    else:
        raise RuntimeError('Isolated server did not listen')
    listeners = json.loads(ps(f"@(Get-NetTCPConnection -State Listen | Where-Object OwningProcess -eq {server.pid} | Select-Object LocalAddress,LocalPort,OwningProcess) | ConvertTo-Json -AsArray -Compress"))
    h.require(len(listeners) == 1 and listeners[0]['LocalAddress'] == '127.0.0.1'
              and listeners[0]['LocalPort'] == port, 'Listener isolation failed')
    h.require(shared_snapshot() == before, 'Shared service changed during launch')
    (root/'isolation.json').write_text(json.dumps(dict(root=str(root), port=port, pid=server.pid,
        listeners=listeners, security=str(security), archive_sha256=h.SHA,
        config_sha256=hashlib.sha256((root/'firebird.conf').read_bytes()).hexdigest()), indent=2))
    print('ISOLATED', server.pid, '127.0.0.1', port, flush=True)
    h.command, h.guard, h.create = command, guard, create


def authentication(db):
    for actor in ['', *h.roles, 'ORDINARY', 'INVALID']:
        out = h.call(db, """select mon$auth_method as auth, mon$wire_encrypted as encrypted,
        mon$wire_crypt_plugin as plugin, mon$remote_protocol as protocol,
        current_user as principal, current_role as effective_role,
        rdb$get_context('SYSTEM','DB_GUID') as guid from mon$attachments
        where mon$attachment_id=current_connection; rollback;""", actor)
        h.require(h.value(out,'AUTH') == 'Srp256' and h.value(out,'ENCRYPTED').upper() == '<TRUE>'
                  and h.value(out,'PLUGIN') == 'ChaCha64', 'Authentication/encryption mismatch')
        print('AUTHENTICATED', actor or 'OWNER', h.value(out,'PRINCIPAL'),
              h.value(out,'EFFECTIVE_ROLE'), 'Srp256 ChaCha64 encrypted TCPv4', flush=True)
    p = raw_sql('quit;', 'T05_OPERATOR', db, bad_password=True)
    h.require(p.returncode != 0 and 'SQLSTATE = 28000' in p.stdout, 'Invalid password accepted')
    print('SECURITY_OK invalid_password', flush=True)
    p = raw_sql('quit;', 'T05_OPERATOR', h.work/'nonexistent.fdb')
    h.require(p.returncode != 0, 'Unknown database accepted')
    print('SECURITY_OK unknown_database', flush=True)
    print('CLIENT', subprocess.run([str(h.exe), '-z'], input='quit;\n', env=h.env,
          capture_output=True, text=True, timeout=10).stdout.strip(), flush=True)


def extra_security(db):
    for actor in ['OPERATOR','SUPERVISOR','ADMIN','AGENT','ORDINARY']:
        for table, column in [('ISSUED_LABEL','BMP_BYTES'), ('PRINT_JOB','STATE_CODE'),
            ('RL_ATTEMPT_FENCE','GENERATION_NO'), ('PRINT_ATTEMPT','FENCE_TOKEN'),
            ('PRINT_OBSERVATION','NOTE_TEXT'), ('SCHEMA_MIGRATION','CHECKSUM'),
            ('AUDIT_EVENT','CORRELATION_ID')]:
            # DELETE also proves absence of durable table DML without assuming column spelling.
            h.test(db, 'direct_delete_'+actor+'_'+table, actor,
                   'delete from '+table+' where 1=0;', h.DENY)
    h.test(db,'unmapped_actor','INVALID',h.enqueue(101,914),h.DENY)
    h.call(db,'grant RL_OPERATOR to user T05_INVALID; commit;')
    h.roles['INVALID']='OPERATOR'
    h.test(db,'unmapped_role_member','INVALID',h.enqueue(101,914),h.ACCESS)
    # Real inherited membership must not bypass APP_USER's declared role.
    h.call(db,'create role RL_R3_PARENT; grant RL_ADMIN to role RL_R3_PARENT; grant RL_R3_PARENT to user T05_OPERATOR; commit;')
    previous = h.roles['OPERATOR']
    h.roles['OPERATOR']='R3_PARENT'
    h.test(db,'inherited_admin_actor_mismatch','OPERATOR',
           "execute procedure RL_SAVE_CUSTOMER(null,null,'DENIED','DENIED',1);",h.ACCESS)
    h.roles['OPERATOR']=previous
    h.test(db,'operator_master_mutation','OPERATOR',
           "execute procedure RL_SAVE_CUSTOMER(null,null,'DENIED','DENIED',1);",h.DENY)
    h.test(db,'admin_customer','ADMIN',
           "execute procedure RL_SAVE_CUSTOMER(null,null,'R3','R3',1);")
    h.test(db,'operator_master_read','OPERATOR',
           "select * from RL_SEARCH_CUSTOMERS('TEST',0,0);")
    profile = h.value(h.test(db,'admin_packing_profile','ADMIN',
        "execute procedure RL_SAVE_PACKING_PROFILE(null,null,'R3',10,1,1);",persist=True),'PROFILE_ID')
    product_sql = f"execute procedure RL_SAVE_PRODUCT(null,null,'R3','R3','PCS',{profile},1);"
    try:
        product = h.value(h.test(db,'admin_product','ADMIN',product_sql,persist=True),'PRODUCT_ID')
    except RuntimeError:
        if '--continuation' not in sys.argv[2:]:
            raise
        print('FINDING R3-01 permitted product save failed; baseline remains unchanged',flush=True)
        product = '900'
    h.test(db,'operator_product_denial','OPERATOR',
        f"execute procedure RL_SAVE_PRODUCT(null,null,'DENIED','DENIED','PCS',{profile},1);",h.DENY)
    h.call(db,'update or insert into RL_DISPATCH_LIMITS values(1,10,1000,10,10) matching(ID); commit;')
    uuid = '40000000-0000-4000-8000-000000000001'
    line = '40000000-0000-4000-8000-000000000002'
    draft = (f"insert into RL_STAGE_LINE values('{line}',1,{product},1,10,0);\n"
        f"insert into RL_STAGE_BOX values('{line}',1,10);\n"
        f"insert into RL_STAGE_COMPONENT values('{line}',1,1,1,10,'R3',0);\n"
        f"execute procedure RL_SAVE_DISPATCH_DRAFT('{uuid}',0,'',900,900,'R3',null,current_date,'','','','');")
    try:
        h.test(db,'operator_draft_save','OPERATOR',draft,persist=True)
        h.test(db,'operator_draft_load','OPERATOR',f"select * from RL_LOAD_DISPATCH_DRAFT('{uuid}');")
    except RuntimeError:
        if '--continuation' not in sys.argv[2:]:
            raise
        print('FINDING R3-02 permitted draft operation failed; baseline remains unchanged',flush=True)
    # Registration remains an owner provisioning operation, not an application API.
    for actor in ['ADMIN','SUPERVISOR','OPERATOR','AGENT','ORDINARY']:
        h.test(db,'agent_registration_denial_'+actor,actor,
               "insert into PRINT_AGENT(ID,PRINCIPAL_ID,HOST_NAME,ACTIVE,GENERATION_NO) values(9900,904,'R3',1,1);",h.DENY)
    h.call(db,"insert into PRINT_AGENT(ID,PRINCIPAL_ID,HOST_NAME,ACTIVE,GENERATION_NO) values(9900,905,'R3',1,1); commit;")
    h.require(h.query(db,'(select generation_no from print_agent where id=9900)')=='1','Registration not persisted')
    print('SECURITY_OK owner_agent_registration',flush=True)


def register(db):
    p = raw_sql("set list on; select rdb$get_context('SYSTEM','DB_GUID') as guid from rdb$database; rollback;",h.OWNER,db)
    h.require(p.returncode == 0,p.stdout)
    h.identity[db] = h.value(p.stdout,'GUID')


def gbak(source,target,backup):
    h.require(source.parent == target.parent == h.work and not target.exists(),'Non-disposable backup target')
    env = dict(h.env,ISC_USER=h.OWNER,ISC_PASSWORD=passwords[h.OWNER])
    args = [str(root/'gbak.exe'),'-b' if backup else '-c','-user',h.OWNER,
            remote(source) if backup else str(source),str(target) if backup else remote(target)]
    p = subprocess.run(args,cwd=root,env=env,capture_output=True,text=True,timeout=45)
    with (h.work/'run.log').open('a',encoding='utf-8') as f:
        print(subprocess.list2cmdline(args),p.returncode,p.stdout,p.stderr,file=f)
    h.require(p.returncode == 0 and target.is_file(),p.stderr)
    if not backup: register(target)


def extra_races(db):
    # Same UUID with a changed canonical request must contend, then conflict on replay.
    h.call(db,h.beat+'commit;',h.A)
    sql = h.enqueue(81,914)
    changed = h.enqueue(81,914,2,1)
    h.overlap(db,'fingerprint',h.OP,sql,h.OP,changed,
        '(select count(*) from print_job_item where label_id=914)','1')
    h.test(db,'changed_fingerprint_after_commit',h.OP,changed,h.CONFLICT)
    print('SECURITY_OK fingerprint_persisted_once',flush=True)


def supplementary_security(db):
    protected = ['ISSUED_LABEL','PRINT_JOB','RL_ATTEMPT_FENCE','PRINT_ATTEMPT',
                 'PRINT_OBSERVATION','SCHEMA_MIGRATION','AUDIT_EVENT','APP_USER','PRINT_AGENT']
    for actor in ['ADMIN','SUPERVISOR','OPERATOR','AGENT','ORDINARY']:
        for table in protected:
            # Resolve an existing column from catalog; SQL identifiers are fixed fixture constants.
            col = h.query(db,f"(select first 1 trim(rdb$field_name) from rdb$relation_fields where rdb$relation_name='{table}' order by rdb$field_position)")
            h.require(re.fullmatch('[A-Z_0-9]+',col),'Invalid catalog identifier')
            h.test(db,'direct_update_'+actor+'_'+table,actor,
                   f'update {table} set {col}={col} where 1=0;',h.DENY)
        for proc,n in [('GATE',2),('VALIDATE',6),('ELIGIBLE',2),('AGENT_CHECK',3),('REFRESH',1)]:
            h.test(db,'helper_'+actor+'_'+proc,actor,h.op(proc,*(['null']*n)),h.DENY)
    targets=','.join("'"+x+"'" for x in protected)
    grantees=','.join("'"+x+"'" for x in ['PUBLIC',*['RL_'+r for r in set(h.roles.values())],
        *['T05_'+x for x in list(h.roles)+['ORDINARY','NONE']]])
    h.require(h.query(db,f"(select count(*) from rdb$user_privileges where rdb$relation_name in ({targets}) and rdb$user in ({grantees}) and rdb$privilege in ('I','U','D'))")=='0','Unexpected durable DML grant')
    h.test(db,'session_context_cannot_substitute_actor','OPERATOR',
        "select rdb$set_context('USER_SESSION','CURRENT_USER','T05_SUPERVISOR') from rdb$database;\n"+
        h.op('RECONCILE',98001,h.E,"'NO_REPRINT'","'forged'"),h.DENY)
    print('SECURITY_OK effective_durable_grants_absent',flush=True)


def remediation(db, active=False):
    """Rehearse a separately identified forward proposal on a verified backup copy."""
    source = h.ROOT/('database/010_module_lock_privileges.sql' if active else 'database/candidate-r3/010_module_lock_privileges.sql')
    catalog = json.loads((h.ROOT/'database/candidate-r3/manifest.json').read_text())
    if active:
        catalog = {'sha256':json.loads((h.ROOT/'database/baseline-r3.json').read_text())['migrations'][-1]['active_sha256']}
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    h.require(digest == catalog['sha256'],'Remediation checksum mismatch')
    backup, copy = h.work/'pre10.fbk', h.work/'remediation.fdb'
    gbak(db,backup,True)
    gbak(backup,copy,False)
    h.verify(copy,9)
    text = source.read_text()
    ledger = f"insert into schema_migration values(10,'{digest}',localtimestamp);"
    # A rollback rehearsal verifies no ledger entry or module grant escapes failure.
    h.call(copy,text+'\n'+ledger+'\nrollback;')
    h.require(h.query(copy,'(select count(*) from schema_migration where version_no=10)')=='0','010 rollback leaked')
    h.call(copy,text+'\n'+ledger+'\ncommit;')
    h.require(h.query(copy,'(select checksum from schema_migration where version_no=10)')==digest,'010 ledger mismatch')
    h.test(copy,'r10_admin_delivery_address','ADMIN',
           "execute procedure RL_SAVE_DELIVERY_ADDRESS(null,null,900,'R3',1);")
    profile = h.value(h.test(copy,'r10_admin_profile','ADMIN',
        "execute procedure RL_SAVE_PACKING_PROFILE(null,null,'R10',10,1,1);",persist=True),'PROFILE_ID')
    product = h.value(h.test(copy,'r10_admin_product','ADMIN',
        f"execute procedure RL_SAVE_PRODUCT(null,null,'R10','R10','PCS',{profile},1);",persist=True),'PRODUCT_ID')
    h.call(copy,'insert into RL_DISPATCH_LIMITS values(1,10,1000,100,10); commit;')
    uuid,line = '50000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000002'
    draft = (f"insert into RL_STAGE_LINE values('{line}',1,{product},1,10,0);\n"
        f"insert into RL_STAGE_BOX values('{line}',1,10);\n"
        f"insert into RL_STAGE_COMPONENT values('{line}',1,1,1,10,'R10',0);\n"
        f"execute procedure RL_SAVE_DISPATCH_DRAFT('{uuid}',0,'',900,900,'R10',null,current_date,'','','','');")
    h.test(copy,'r10_operator_draft_save','OPERATOR',draft,persist=True)
    h.test(copy,'r10_operator_draft_load','OPERATOR',f"select * from RL_LOAD_DISPATCH_DRAFT('{uuid}');")
    source_uuid = h.query(copy,'(select request_uuid from dispatch where id=900)')
    h.test(copy,'r10_operator_correction','OPERATOR',
        f"execute procedure RL_CREATE_DISPATCH_CORRECTION('{source_uuid}','50000000-0000-4000-8000-000000000003','R10');")
    for actor in ['ADMIN','SUPERVISOR','OPERATOR','AGENT','ORDINARY']:
        for table in ['PACKING_PROFILE','CUSTOMER','DELIVERY_ADDRESS','PRODUCT','DISPATCH']:
            h.test(copy,'r10_no_direct_update_'+actor+'_'+table,actor,
                   f'update {table} set REVISION=REVISION where 1=0;',h.DENY)
    # Recover a new copy of the pre-change backup; the original accepted ledger survives.
    recovered = h.work/'recovered9.fdb'
    gbak(backup,recovered,False)
    h.verify(recovered,9)
    print('REMEDIATION copy-only 010 rollback, atomic ledger, permitted operations, direct-DML denials and backup recovery verified',flush=True)
    return copy


def apply_forward(db):
    row=json.loads((h.ROOT/'database/baseline-r3.json').read_text())['migrations'][-1]
    source=h.ROOT/row['active_file']
    digest=hashlib.sha256(source.read_bytes()).hexdigest()
    h.require(digest==row['active_sha256'] and digest in (h.ROOT/'src/application/RL.MigrationManifest.pas').read_text(),'010 package hash mismatch')
    h.call(db,source.read_text()+f"\ninsert into schema_migration values(10,'{digest}',localtimestamp); commit;")
    h.require(h.query(db,'(select checksum from schema_migration where version_no=10)')==digest,'010 ledger verification')
    print('ACTIVE010 fresh atomic extension verified',flush=True)


def ownership(db):
    """Actual server exclusion, independent of the unexecuted FireDAC adapter."""
    env=dict(h.env,ISC_USER=h.OWNER,ISC_PASSWORD=passwords[h.OWNER])
    def gfix(*options):
        p=subprocess.run([str(root/'gfix.exe'),*options,'-user',h.OWNER,remote(db)],
            env=env,cwd=root,capture_output=True,text=True,timeout=15)
        h.require(p.returncode==0,p.stdout+p.stderr)
    gfix('-shut','single','-force','0')
    p=None
    try:
        flag=h.work/'exclusive.ready'
        args=command(db,'')
        p=subprocess.Popen(args,env=h.env,cwd=root,text=True,stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        p.stdin.write(guard(db,'')+f"select 1 as owner_ready from rdb$database;\noutput '{flag}';\n")
        p.stdin.flush()
        end=time.monotonic()+10
        while not flag.exists() and p.poll() is None and time.monotonic()<end:
            time.sleep(.05)
        h.require(flag.exists() and p.poll() is None,'Owner barrier failed')
        for actor in [h.OWNER,'T05_OPERATOR']:
            denied=raw_sql('select 1 from rdb$database; quit;',actor,db)
            h.require(denied.returncode!=0 and 'shutdown' in denied.stdout.lower(),denied.stdout)
            print('OWNERSHIP_OK exclusive_denial',actor,flush=True)
        out=p.communicate('rollback; quit;\n',timeout=10)[0]
        h.require(p.returncode==0 and h.value(out,'CHECKED')=='1' and h.value(out,'OWNER_READY')=='1','Owner identity failed')
    finally:
        if p is not None and p.poll() is None:
            p.kill(); p.wait(timeout=10)
        gfix('-online','normal')
    h.require(h.query(db,'(select count(*) from schema_migration)')=='9','Ownership test changed ledger')
    print('OWNERSHIP_OK restored_normal_and_ledger',flush=True)


def cleanup():
    if root is None:
        return
    if server is not None and server.poll() is None:
        server.terminate()
        server.wait(timeout=15)
    if server is not None:
        remaining = ps(f"@(Get-NetTCPConnection -State Listen | Where-Object {{ $_.OwningProcess -eq {server.pid} -or $_.LocalPort -eq {port} }}).Count")
        h.require(remaining == '0','Private listener survived cleanup')
    # Restrict deletion to artifacts below this exact generated root; keep sanitized evidence.
    removed = []
    for p in root.rglob('*'):
        if p.is_file() and p.suffix.lower() in ('.fdb','.fbk'):
            h.require(p.resolve().is_relative_to(root), 'Unsafe cleanup path')
            p.unlink()
            removed.append(p.relative_to(root).as_posix())
    passwords.clear()
    getattr(h,'env',{}).pop('ISC_PASSWORD', None)
    after = shared_snapshot()
    h.require(after == before, 'Shared environment differs after cleanup')
    h.require(not list(root.rglob('*.fdb')) and not list(root.rglob('*.FDB')), 'Database artifact remains')
    (root/'cleanup.json').write_text(json.dumps(dict(server_stopped=server is None or server.poll() is not None,
        shared_unchanged=after == before, removed=removed), indent=2))
    print('CLEANUP server stopped; private databases/security removed; shared snapshot unchanged', flush=True)


if __name__ == '__main__':
    try:
        setup(Path(sys.argv[1]))
        db = create('contracts')
        h.migrate(db,1,9)
        h.ready(db)
        authentication(db)
        h.catalog(db)
        if '--ownership-only' in sys.argv[2:]:
            ownership(db)
            print('R3 SERVER OWNERSHIP COMPLETE',flush=True)
            sys.exit(0)
        if '--remediation-only' in sys.argv[2:]:
            remediation(db)
            print('R3 REMEDIATION REHEARSAL COMPLETE',flush=True)
            sys.exit(0)
        if '--security-only' in sys.argv[2:]:
            supplementary_security(db)
            print('R3 SUPPLEMENTARY SECURITY COMPLETE',flush=True)
            sys.exit(0)
        if '--continuation' not in sys.argv[2:]:
            db=remediation(db,active=True)
        if '--continuation' not in sys.argv[2:]:
            h.contract(db)
        extra_security(db)
        supplementary_security(db)
        race = create('races')
        h.migrate(race,1,9)
        if '--continuation' not in sys.argv[2:]:
            apply_forward(race)
        h.ready(race)
        extra_races(race)
        h.races(race)
        h.gbak, h.register = gbak, register
        h.restore_open_queue()
        print('R3 AUTHENTICATED QUALIFICATION COMPLETE', flush=True)
    finally:
        cleanup()
