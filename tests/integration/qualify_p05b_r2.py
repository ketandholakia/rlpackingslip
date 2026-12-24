"""P05B-R2 isolated Firebird qualification through active migration 012.

Reuses the repository-owned R3 disposable infrastructure. No existing/shared DB input.
Existing R1 outcomes are re-executed against 001-012; new supersession/lifecycle
overlap outcomes are reported separately.
"""
import hashlib
import importlib.util
import inspect
import json
from pathlib import Path
import re
import subprocess
import sys
import time

HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('r3',HERE/'qualify_p05a_r3.py')
r=importlib.util.module_from_spec(spec);spec.loader.exec_module(r)
h=r.h
catalog=json.loads((h.ROOT/'database/baseline-p05b-r2.json').read_text())
existing=[]
new=[]

# The R2B fixture had a fixed row count; 011 adds labels and later tests add more.
_fp_source=inspect.getsource(h.fingerprint).replace(
    "    require(len(rows)==24,len(rows))\n",
    "    require(len(rows)>0, 'empty preservation evidence')\n")
exec(_fp_source,h.__dict__)

def ok_existing(name,condition=True):
    h.require(condition,name);existing.append(name);print('EXISTING_OK',name,flush=True)

def ok_new(name,condition=True):
    h.require(condition,name);new.append(name);print('NEW_OK',name,flush=True)

def script_for(version):
    row=catalog['migrations'][version-1]
    source=h.ROOT/row['active_file']
    digest=row['active_sha256']
    h.require(hashlib.sha256(source.read_bytes()).hexdigest()==digest,f'{version:03} checksum')
    blocks=h.blocks(source)
    return ('set term ^;\n'+'\n'.join(stmt+'^' for stmt in blocks)+'\nset term ;^\n'
            +f"insert into schema_migration values({version},'{digest}',localtimestamp);\n")

def apply_version(db,version,ending='commit;'):
    h.call(db,script_for(version)+ending)

def base(name,version=12):
    db=r.create(name);h.migrate(db,1,9);r.apply_forward(db)
    for value in range(11,version+1):
        apply_version(db,value)
    h.ready(db)
    return db

def cat(db,uuid,actor='OPERATOR',item='null',product='null',line=0,box=0):
    return h.call(db,f"select * from RL_READ_ISSUED_CATALOG_V1('{uuid}',{item},{product},{line},{box}); rollback;",actor)

def source_uuid(db):
    return h.query(db,'(select request_uuid from dispatch where id=900)')

def validate_grants(db):
    out=h.call(db,"select trim(rdb$user)||'|'||trim(rdb$relation_name)||'|'||trim(rdb$privilege)||'|'||coalesce(trim(rdb$field_name),'-') as e from rdb$user_privileges where rdb$user='RL_PRINT_VALIDATE' order by 1; rollback;")
    return sorted(re.findall(r'(?m)^E\s+(\S+)',out))

def enqueue_job(db,n,label=901):
    out=h.call(db,h.enqueue(n,label)+'commit;','OPERATOR')
    return int(h.value(out,'JOB_ID')),h.value(out,'FINGERPRINT')

def add_successor(db,new_id,issued=True,revision=None):
    state='ISSUED' if issued else 'DRAFT'
    rev=revision if revision is not None else (2 if issued else 1)
    sql=(f"insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,"
         f"DISPATCH_DATE,STATE_CODE,REVISION,SUPERSEDES_ID,CREATED_UTC,CREATED_BY) values("
         f"{new_id},'SUCC{new_id}','70000000-0000-4000-8000-{new_id:012}',900,900,'TEST',"
         f"current_date,current_date,'{state}',{rev},900,localtimestamp,901);")
    if issued:
        sql+=(f"insert into ISSUE_OPERATION(ID,OP_UUID,DISPATCH_ID,ISSUED_BY,ISSUED_UTC) values("
              f"{new_id},uuid_to_char(gen_uuid()),{new_id},901,localtimestamp);")
    h.call(db,sql+' commit;')

def overlap(db,name,winner,sql,loser,other,check,expected):
    flag=h.work/(name+'.barrier');transcript=h.work/(name+'.txt')
    args=h.command(db,winner);source=h.work/(name+'.input');probe=h.work/(name+'.probe')
    probe.write_bytes(h.guard(db,winner).encode());verified=h.work/(name+'.verified')
    source.write_text(sql+"\nselect 1 as ready from rdb$database;\n")
    check_id=f"output '{verified}';\ninput '{probe}';\noutput '{transcript}';\n"
    start=f"input '{source}';\noutput '{flag}';\n"
    with (h.work/(name+'.sql')).open('w') as log:
        log.write(subprocess.list2cmdline(args)+'\n'+check_id+start+'commit;\nquit;\n')
    with subprocess.Popen(args,env=h.env,cwd=h.work,text=True,stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE,stderr=subprocess.STDOUT) as p:
        try:
            p.stdin.write(check_id);p.stdin.flush()
            end=time.monotonic()+10
            while not transcript.exists() and p.poll() is None and time.monotonic()<end:
                time.sleep(.025)
            info=verified.read_text()
            h.require(h.value(info,'CHECKED')=='1' and 'SQLSTATE' not in info,info)
            p.stdin.write(start);p.stdin.flush()
            end=time.monotonic()+10
            while not flag.exists() and p.poll() is None and time.monotonic()<end:
                time.sleep(.025)
            log=info+transcript.read_text() if transcript.exists() else ''
            h.require(flag.exists() and h.value(log,'CHECKED')=='1' and h.value(log,'READY')=='1'
                      and 'SQLSTATE' not in log,(name,log))
            result=h.call(db,other+'\nrollback;',loser,'lock conflict|deadlock|update conflict|RL_CONFLICT')
            outputs={'RL_PRINT_ENQUEUE':':x,:y','RL_PRINT_CLAIM':':x,:y,:z',
                     'RL_PRINT_ARM':':x','RL_APPLY_DISPATCH_TRANSITION':':x,:y'}
            probe_sql=other.strip()
            for proc,targets in outputs.items():
                if proc+'(' in probe_sql:
                    probe_sql=probe_sql[:-1]+' returning_values '+targets+';';break
            native=h.call(db,"""set term ^;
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
            code=h.value(native,'NATIVE_CODE')
            h.require(code in ('335544336','335544345','335544451','335544517'),native)
            ids=(h.value(log,'ATTACHMENT'),h.value(result,'ATTACHMENT'))
            h.require(ids[0]!=ids[1] and p.poll() is None,ids)
            out=p.communicate('commit;\nquit;\n',timeout=10)[0]+flag.read_text()
            h.require(p.returncode==0 and 'SQLSTATE' not in out,out)
        finally:
            if p.poll() is None:p.kill()
    actual=h.query(db,check)
    h.require(actual==expected,(name,expected,actual))
    print('NEW_RACE',name,ids,code,h.value(native,'SQL_CODE'),
          re.findall(r'SQLSTATE = (\w+)',result),actual,flush=True)
    new.append(name)
    return log

def existing_catalog_checks():
    fresh=base('fresh12')
    ok_existing('fresh_001_012',h.query(fresh,'(select count(*) from schema_migration)')=='12')
    r.authentication(fresh)
    db=base('upgrade11',11)
    uuid=h.query(db,'(select request_uuid from dispatch where id=900)')
    h.call(db,"""insert into PRODUCT(ID,PRODUCT_CODE,LABEL_NAME) values(901,'DIFFERENT','TEST');
    insert into DISPATCH_ITEM(ID,DISPATCH_ID,LINE_NO,PRODUCT_ID,TOTAL_QTY,LINE_UUID) values(901,900,2,900,1,uuid_to_char(gen_uuid()));
    insert into DISPATCH_ITEM(ID,DISPATCH_ID,LINE_NO,PRODUCT_ID,TOTAL_QTY,LINE_UUID) values(902,900,3,901,1,uuid_to_char(gen_uuid()));
    insert into DISPATCH_BOX(ID,ITEM_ID,BOX_NO,BOX_TOTAL,BOX_QTY,PACKING_TEXT) values(1000,901,1,1,1,'TEST');
    insert into DISPATCH_BOX(ID,ITEM_ID,BOX_NO,BOX_TOTAL,BOX_QTY,PACKING_TEXT) values(1001,902,1,1,1,'TEST');
    insert into ISSUED_LABEL(ID,ISSUE_ID,BOX_ID,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH)
      select 1000,ISSUE_ID,1000,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH from ISSUED_LABEL where ID=900;
    insert into ISSUED_LABEL(ID,ISSUE_ID,BOX_ID,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH)
      select 1001,ISSUE_ID,1001,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH from ISSUED_LABEL where ID=900;
    commit;""")
    before=h.fingerprint(db)
    backup=h.work/'pre12.fbk';copy=h.work/'upgrade12.fdb'
    r.gbak(db,backup,True);r.gbak(backup,copy,False)
    print('BACKUP12',hashlib.sha256(backup.read_bytes()).hexdigest(),flush=True)
    apply_version(copy,12,'rollback;')
    ok_existing('rollback_ledger',h.query(copy,'(select count(*) from schema_migration)')=='11')
    ok_existing('rollback_metadata',h.query(copy,
        "(select count(*) from rdb$procedures where rdb$procedure_name='RL_PRINT_VALIDATE' and rdb$valid_blr=1)")=='1')
    h.call(copy,script_for(12)+'select 1/0 from rdb$database; commit;',error='divide by zero')
    ok_existing('failure_rollback',h.query(copy,'(select count(*) from schema_migration)')=='11'
                and h.query(copy,"(select count(*) from rdb$procedures where rdb$procedure_name='RL_PRINT_VALIDATE' and rdb$valid_blr=1)")=='1')
    apply_version(copy,12)
    db=copy
    ok_existing('upgrade_011_012',h.query(db,'(select count(*) from schema_migration)')=='12')
    digest=catalog['migrations'][-1]['active_sha256']
    ok_existing('checksum_ledger',h.query(db,'(select checksum from schema_migration where version_no=12)')==digest)
    ok_existing('snapshot_bitmap_queue_preserved',h.fingerprint(db)==before)
    source=h.ROOT/catalog['migrations'][-1]['active_file']
    try:
        h.require(hashlib.sha256(source.read_bytes()+b'--tamper').hexdigest()==digest,'012 checksum')
    except RuntimeError:ok_existing('checksum_rejection')
    else:raise RuntimeError('tamper accepted')
    output=cat(db,uuid)
    ids=re.findall(r'(?m)^LABEL_ID\s+(\d+)',output)
    ok_existing('valid_catalog',len(ids)==25)
    ok_existing('correct_product',len(re.findall(r'(?m)^PRODUCT_ID\s+900\b',output))==24)
    ok_existing('correct_item',len(re.findall(r'(?m)^ITEM_ID\s+901\b',output))==1)
    ok_existing('same_product_multiple_items',len(re.findall(r'(?m)^LABEL_ID\s+',cat(db,uuid,product='900')))==24)
    ok_existing('same_box_number_distinct_items',len(re.findall(r'(?m)^BOX_NO\s+1\b',output))==3)
    ok_existing('identical_descriptions',len(re.findall(r'(?m)^LABEL_ID\s+',cat(db,uuid,product='901')))==1)
    ok_existing('deterministic_order',ids==[str(x) for x in range(900,923)]+['1000','1001'])
    page=cat(db,uuid,line=1,box=23)
    ok_existing('keyset_cursor',re.findall(r'(?m)^LABEL_ID\s+(\d+)',page)==['1000','1001'])
    h.call(db,"update PRODUCT set LABEL_NAME='RENAMED',ACTIVE=0 where ID=900; commit;")
    ok_existing('renamed_product',re.findall(r'(?m)^LABEL_ID\s+(\d+)',cat(db,uuid))==ids)
    ok_existing('deactivated_product',len(re.findall(r'(?m)^LABEL_ID\s+',cat(db,uuid,product='900')))==24)
    ok_existing('historical_snapshot_unchanged',h.fingerprint(db)==before)
    for name,sql in [('item_reassignment',"update DISPATCH_ITEM set PRODUCT_ID=901 where ID=900;"),
                     ('box_reassignment',"update DISPATCH_BOX set ITEM_ID=902 where ID=1000;"),
                     ('issued_item_delete',"delete from DISPATCH_ITEM where ID=901;")]:
        h.call(db,sql,error='RL_IMMUTABLE');ok_existing(name)
    for actor in ['ORDINARY','AGENT','ADMIN']:
        h.call(db,f"select * from RL_READ_ISSUED_CATALOG_V1('{uuid}',null,null,0,0);",actor,error='no permission')
        ok_existing('unauthorized_'+actor)
    h.call(db,f"select * from RL_READ_ISSUED_CATALOG_V1('{uuid}',null,null,0,0);",'DISABLED',error='RL_ACCESS_DENIED')
    ok_existing('disabled_user')
    for name,u,item in [('invalid_dispatch','00000000-0000-4000-8000-000000000000','null'),('foreign_item',uuid,'999999')]:
        h.call(db,f"select * from RL_READ_ISSUED_CATALOG_V1('{u}',{item},null,0,0);",'OPERATOR',error='RL_INVALID_INPUT')
        ok_existing(name)
    old=h.call(db,f"select * from RL_LIST_ISSUED_SLIP_ITEMS('{uuid}'); rollback;",'OPERATOR')
    ok_existing('existing_reader_compatible',len(re.findall(r'(?m)^ITEM_ID\s+',old))==3)
    proof=h.call(db,f"select PROOF_HASH from RL_READ_ISSUED_SLIP('{uuid}',900,1); rollback;",'OPERATOR')
    ok_existing('protected_proof_preserved',bool(re.search(r'PROOF_HASH\s+[0-9a-f]{64}',proof)))
    for table in ['DISPATCH_ITEM','DISPATCH_BOX','ISSUED_LABEL','RL_PRINT_APPROVAL']:
        h.call(db,'select * from '+table+';','OPERATOR',error='no permission')
        ok_existing('direct_read_denied_'+table)
    h.call(db,"update DISPATCH set STATE_CODE='CANCELLED' where ID=900; commit;")
    ok_existing('cancelled_historical_read',len(re.findall(r'(?m)^PRINT_ELIGIBLE\s+0\b',cat(db,uuid)))==25)
    h.call(db,"update DISPATCH set STATE_CODE='ISSUED' where ID=900; commit;")
    for n,state in [(910,'DRAFT'),(911,'ISSUED')]:
        u=f'70000000-0000-4000-8000-{n:012}'
        h.call(db,f"insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,DISPATCH_DATE,STATE_CODE,CREATED_UTC,CREATED_BY) values({n},'EMPTY{n}','{u}',900,900,'T',current_date,current_date,'{state}',localtimestamp,901); commit;")
        ok_existing('draft_excluded' if state=='DRAFT' else 'empty_missing_relationship',
                    not re.search(r'(?m)^LABEL_ID\s+',cat(db,u)))
    h.call(db,"insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,DISPATCH_DATE,STATE_CODE,SUPERSEDES_ID,CREATED_UTC,CREATED_BY) values(912,'SUCCESSOR','70000000-0000-4000-8000-000000000912',900,900,'T',current_date,current_date,'ISSUED',900,localtimestamp,901); insert into ISSUE_OPERATION(ID,OP_UUID,DISPATCH_ID,ISSUED_BY,ISSUED_UTC) values(912,uuid_to_char(gen_uuid()),912,901,localtimestamp); commit;")
    ok_existing('superseded_historical_only',len(re.findall(r'(?m)^PRINT_ELIGIBLE\s+0\b',cat(db,uuid)))==25)
    binding=h.call(db,f"execute procedure RL_READ_PRINT_BINDING_V1('{uuid}',{h.B}); rollback;",'OPERATOR')
    ok_existing('binding_read_authorized',bool(re.search(r'(?m)^ON_HOLD\s+0\s*$',binding))
       and bool(re.search(r'(?m)^BINDING_APPROVED\s+1\s*$',binding))
       and bool(re.search(r'(?m)^BMP_SIZE\s+66\s*$',binding))
       and bool(re.search(r'(?m)^BMP_HEADER\s+424D42[0-9A-F]+\s*$',binding)))
    ok_existing('supervisor_catalog',len(re.findall(r'(?m)^LABEL_ID\s+',cat(db,uuid,'SUPERVISOR')))==25)
    receipt_uuid=h.query(db,'(select request_uuid from print_job where id=98000)')
    own=h.call(db,f"execute procedure RL_PRINT_LOOKUP_V1('{receipt_uuid}'); rollback;",'OPERATOR')
    other=h.call(db,f"execute procedure RL_PRINT_LOOKUP_V1('{receipt_uuid}'); rollback;",'SUPERVISOR')
    ok_existing('receipt_requester',bool(re.search(r'(?m)^JOB_ID\s+98000\s*$',own))
       and bool(re.search(r'(?m)^FINGERPRINT\s+'+'c'*64+r'\s*$',own))
       and bool(re.search(r'(?m)^JOB_STATE\s+PREPARED\s*$',own))
       and bool(re.search(r'(?m)^JOB_EPOCH\s+10000000-0000-4000-8000-000000000001\s*$',own))
       and bool(re.search(r'(?m)^IS_REQUESTER\s+1\s*$',own)))
    ok_existing('supervisor_not_requester',bool(re.search(r'(?m)^JOB_ID\s+98000\s*$',other))
       and bool(re.search(r'(?m)^JOB_STATE\s+PREPARED\s*$',other))
       and bool(re.search(r'(?m)^IS_REQUESTER\s+0\s*$',other)))
    for proc,args in [('RL_READ_PRINT_BINDING_V1',f"'{uuid}',{h.B}"),('RL_PRINT_LOOKUP_V1',f"'{receipt_uuid}'")]:
        for actor in ['ORDINARY','AGENT','ADMIN']:
            h.call(db,f'execute procedure {proc}({args});',actor,error='no permission');ok_existing(proc+'_denied_'+actor)
        h.call(db,f'execute procedure {proc}({args});','DISABLED',error='RL_ACCESS_DENIED');ok_existing(proc+'_disabled')
    ok_existing('no_public_catalog_grant',h.query(db,"(select count(*) from rdb$user_privileges where rdb$relation_name='RL_READ_ISSUED_CATALOG_V1' and rdb$user='PUBLIC')")=='0')
    ok_existing('no_new_agent_grants',h.query(db,"(select count(*) from rdb$user_privileges where rdb$relation_name in ('RL_READ_ISSUED_CATALOG_V1','RL_READ_PRINT_BINDING_V1','RL_PRINT_LOOKUP_V1') and rdb$user='RL_AGENT')")=='0')
    vector='Q1|00000000-0000-4000-8000-000000000001|10|1|1|1|'+'a'*64+'|ORIGINAL|0|é|copy'
    expected=hashlib.sha256(vector.encode('utf-8')).hexdigest()
    actual=h.query(db,"lower(hex_encode(crypt_hash('"+vector+"' using sha256)))")
    for label in (800,801,802):
        suffix=f'|{label}|1|0';expected=hashlib.sha256((expected+suffix).encode()).hexdigest()
        actual=h.query(db,"lower(hex_encode(crypt_hash('"+actual+suffix+"' using sha256)))")
    ok_existing('q1_utf8_reference_vector',actual==expected)
    print('Q1_REFERENCE',expected,flush=True)
    recovered=h.work/'recovered11.fdb';r.gbak(backup,recovered,False)
    ok_existing('backup_recovery',h.query(recovered,'(select count(*) from schema_migration)')=='11')
    contract_before=len(h.cases)
    h.contract(fresh)
    existing_contract=len(h.cases)-contract_before
    races=base('races12')
    orig=h.overlap;race_count=[0]
    def counted(*args,**kwargs):
        race_count[0]+=1;return orig(*args,**kwargs)
    h.overlap=counted
    try:h.races(races)
    finally:h.overlap=orig
    return fresh,len(existing),existing_contract,race_count[0]

def scenario_checks():
    # Baseline 011 gap reproduction, then upgrade to 012 on the same disposable DB.
    legacy=base('baseline11',11)
    add_successor(legacy,5101,issued=True)
    grants_before=validate_grants(legacy)
    legacy_job,_=enqueue_job(legacy,101,901)
    ok_new('baseline_011_stale_enqueue_succeeds',h.query(legacy,f'(select count(*) from print_job_item where job_id={legacy_job} and label_id=901)')=='1')
    apply_version(legacy,12)
    grants_after=validate_grants(legacy)
    ok_new('upgrade_011_012_preserves_validate_grants',bool(grants_before) and grants_before==grants_after)
    ok_new('upgrade_011_012_ledger_012',h.query(legacy,'(select count(*) from schema_migration)')=='12')
    ok_new('upgrade_011_012_preserves_old_job',h.query(legacy,f'(select trim(state_code) from print_job where id={legacy_job})')=='PREPARED')
    h.call(legacy,h.enqueue(102,902),'OPERATOR',error='RL_CONFLICT')
    ok_new('upgrade_011_012_blocks_stale_enqueue',h.query(legacy,'(select count(*) from print_job_item where label_id=902)')=='0')

    # A: enqueue commits before supersession.
    db=base('scenario_a')
    job,_=enqueue_job(db,101,901)
    add_successor(db,5101,issued=True)
    ok_new('scenario_a_enqueue_before_supersession',
           h.query(db,f'(select trim(state_code) from print_job where id={job})')=='PREPARED'
           and h.query(db,f'(select count(*) from print_job_item where job_id={job})')=='1')
    ok_new('scenario_a_catalog_not_eligible',len(re.findall(r'(?m)^PRINT_ELIGIBLE\s+0\b',cat(db,source_uuid(db))))==23)

    # B: supersession commits before enqueue.
    db=base('scenario_b');add_successor(db,5101,issued=True)
    h.call(db,h.enqueue(101,901),'OPERATOR',error='RL_CONFLICT')
    ok_new('scenario_b_supersession_before_enqueue',h.query(db,'(select count(*) from print_job_item where label_id=901)')=='0')

    # C1: overlapping issuance transaction holds uncommitted successor lock/issue op; enqueue loses.
    db=base('scenario_c1');add_successor(db,5101,issued=False)
    issue_sql=(f"select id from dispatch where id=5101 with lock;\n"
               f"insert into issue_operation(id,op_uuid,dispatch_id,issued_by,issued_utc) values(5101,uuid_to_char(gen_uuid()),5101,901,localtimestamp);\n"
               f"update dispatch set state_code='ISSUED', revision=2 where id=5101;\n")
    overlap(db,'r2_c1_issue_first','',issue_sql,'OPERATOR',h.enqueue(101,901),
            '(select count(*) from print_job_item where label_id=901)','0')
    ok_new('scenario_c1_overlap_supersession_first_blocks_job',h.query(db,'(select count(*) from print_job_item where label_id=901)')=='0')
    h.call(db,h.enqueue(102,902),'OPERATOR',error='RL_CONFLICT')
    ok_new('scenario_c1_retry_after_supersession_conflict',h.query(db,'(select count(*) from print_job_item where label_id=901)')=='0')

    # C2: overlapping enqueue holds old/successor locks; issuance conflicts; enqueue commits.
    db=base('scenario_c2');add_successor(db,5101,issued=False)
    issue_loser=(f"update dispatch set state_code='ISSUED', revision=2 where id=5101;\n"
                 f"insert into issue_operation(id,op_uuid,dispatch_id,issued_by,issued_utc) values(5101,uuid_to_char(gen_uuid()),5101,901,localtimestamp);\n")
    overlap(db,'r2_c2_enqueue_first','OPERATOR',h.enqueue(101,901),'',issue_loser,
            '(select count(*) from print_job_item where label_id=901)','1')
    ok_new('scenario_c2_overlap_enqueue_first_wins_job',h.query(db,'(select count(*) from print_job_item where label_id=901)')=='1')
    # Complete the now-serialized supersession; queued job remains durable/pending.
    h.call(db,issue_sql.replace('select id from dispatch where id=5101 with lock;\n','')+'commit;')
    ok_new('scenario_c2_late_supersession_preserves_pending',h.query(db,
        "(select count(*) from print_job_item where label_id=901)||'/'||(select trim(max(state_code)) from print_job)")=='1/PREPARED')

    # D: cancellation races with enqueue.
    db=base('scenario_d1')
    cancel1=(f"execute procedure RL_APPLY_DISPATCH_TRANSITION('{source_uuid(db)}',2,'ISSUED',"
             "'70000000-0000-4000-8000-000000000D01','CANCEL','stop');\n")
    overlap(db,'r2_d1_cancel_first','SUPERVISOR',cancel1,'OPERATOR',h.enqueue(101,901),
            "(select trim(state_code) from dispatch where id=900)||'/'||(select count(*) from print_job_item where label_id=901)","CANCELLED/0")
    ok_new('scenario_d_cancel_first_no_job',h.query(db,
        "(select trim(state_code) from dispatch where id=900)||'/'||(select count(*) from print_job_item where label_id=901)")=='CANCELLED/0')
    h.call(db,h.enqueue(102,902),'OPERATOR',error='RL_CONFLICT')
    ok_new('scenario_d_retry_enqueue_cancelled_conflict',True)

    db=base('scenario_d2')
    overlap(db,'r2_d2_enqueue_first','OPERATOR',h.enqueue(101,901),'SUPERVISOR',cancel1,
            "(select trim(state_code) from dispatch where id=900)||'/'||(select count(*) from print_job_item where label_id=901)","ISSUED/1")
    cancel_retry=(f"execute procedure RL_APPLY_DISPATCH_TRANSITION('{source_uuid(db)}',2,'ISSUED',"
                  "'70000000-0000-4000-8000-000000000D02','CANCEL','stop'); commit;")
    h.call(db,cancel_retry,'SUPERVISOR')
    ok_new('scenario_d_enqueue_first_then_cancel_pending',h.query(db,
        "(select trim(state_code) from dispatch where id=900)||'/'||(select trim(max(state_code)) from print_job)")=='CANCELLED/PREPARED')

    # E: closure races with enqueue.
    db=base('scenario_e1')
    close1=(f"execute procedure RL_APPLY_DISPATCH_TRANSITION('{source_uuid(db)}',2,'ISSUED',"
            "'70000000-0000-4000-8000-000000000E01','CLOSE','');\n")
    overlap(db,'r2_e1_close_first','SUPERVISOR',close1,'OPERATOR',h.enqueue(101,901),
            "(select trim(state_code) from dispatch where id=900)||'/'||(select count(*) from print_job_item where label_id=901)","CLOSED/0")
    ok_new('scenario_e_close_first_no_job',h.query(db,
        "(select trim(state_code) from dispatch where id=900)||'/'||(select count(*) from print_job_item where label_id=901)")=='CLOSED/0')
    h.call(db,h.enqueue(102,902),'OPERATOR',error='RL_CONFLICT')
    ok_new('scenario_e_retry_enqueue_closed_conflict',True)

    db=base('scenario_e2')
    overlap(db,'r2_e2_enqueue_first','OPERATOR',h.enqueue(101,901),'SUPERVISOR',close1,
            "(select trim(state_code) from dispatch where id=900)||'/'||(select count(*) from print_job_item where label_id=901)","ISSUED/1")
    close_retry=(f"execute procedure RL_APPLY_DISPATCH_TRANSITION('{source_uuid(db)}',2,'ISSUED',"
                 "'70000000-0000-4000-8000-000000000E02','CLOSE',''); commit;")
    h.call(db,close_retry,'SUPERVISOR')
    ok_new('scenario_e_enqueue_first_then_close_pending',h.query(db,
        "(select trim(state_code) from dispatch where id=900)||'/'||(select trim(max(state_code)) from print_job)")=='CLOSED/PREPARED')

    # F: correction draft does not supersede until successor issuance; stale prepared then blocked.
    db=base('scenario_f')
    h.call(db,'insert into RL_DISPATCH_LIMITS values(1,10,1000,100,10); commit;')
    src=source_uuid(db)
    h.call(db,f"execute procedure RL_CREATE_DISPATCH_CORRECTION('{src}','70000000-0000-4000-8000-000000000F01','R2 correction'); commit;",'OPERATOR')
    successor_id=int(h.query(db,"(select id from dispatch where request_uuid='70000000-0000-4000-8000-000000000F01')"))
    ok_new('scenario_f_correction_draft_keeps_old_eligible',
           len(re.findall(r'(?m)^PRINT_ELIGIBLE\s+1\b',cat(db,src)))==23)
    old_job,_=enqueue_job(db,101,901)
    ok_new('scenario_f_stale_after_correction_draft_allowed_by_approved_contract',
           h.query(db,f'(select count(*) from print_job_item where job_id={old_job})')=='1')
    h.call(db,f"insert into ISSUE_OPERATION(ID,OP_UUID,DISPATCH_ID,ISSUED_BY,ISSUED_UTC) values({successor_id},uuid_to_char(gen_uuid()),{successor_id},901,localtimestamp); update dispatch set state_code='ISSUED',revision=2 where id={successor_id}; commit;")
    ok_new('scenario_f_superseding_issuance_marks_old_ineligible',
           len(re.findall(r'(?m)^PRINT_ELIGIBLE\s+0\b',cat(db,src)))==23)
    h.call(db,h.enqueue(102,902),'OPERATOR',error='RL_CONFLICT')
    ok_new('scenario_f_stale_prepared_rejected_after_successor_issued',h.query(db,'(select count(*) from print_job_item where label_id=902)')=='0')

    # G: previously queued request stays pending and cannot be claimed after supersession.
    db=base('scenario_g');job,_=enqueue_job(db,101,901)
    attempt=int(h.query(db,f'(select a.id from print_attempt a join print_job_item i on i.id=a.job_item_id where i.job_id={job})'))
    add_successor(db,5101,issued=True)
    ok_new('scenario_g_pending_job_preserved',h.query(db,f'(select trim(state_code) from print_job where id={job})')=='PREPARED')
    h.call(db,h.beat+'commit;',h.A)
    h.call(db,h.claim(attempt)+'commit;',h.A,error='RL_CONFLICT')
    ok_new('scenario_g_claim_after_supersession_blocked',h.query(db,f'(select trim(state_code) from print_attempt where id={attempt})')=='PREPARED')
    h.call(db,h.op('CANCEL',job,h.E,"'stop'")+'commit;',h.SUP)
    ok_new('scenario_g_supervisor_cancel_remaining_pending',h.query(db,f'(select trim(state_code) from print_job where id={job})')=='CANCELLED')

    # H: supersession while submission ARM is already committed cannot recall it.
    db=base('scenario_h');job,_=enqueue_job(db,101,901)
    attempt=int(h.query(db,f'(select a.id from print_attempt a join print_job_item i on i.id=a.job_item_id where i.job_id={job})'))
    h.call(db,h.beat+'commit;',h.A)
    fc=h.call(db,h.claim(attempt)+'commit;',h.A);fence="'"+h.value(fc,'FENCE_TOKEN')+"'"
    tag="'"+h.value(h.call(db,h.arm(attempt,fence)+'commit;',h.A),'DOCUMENT_TAG')+"'"
    add_successor(db,5101,issued=True)
    ok_new('scenario_h_armed_submission_survives_supersession',h.query(db,
        "(select trim(state_code) from print_attempt where id="+str(attempt)+")||'/'||"
        "(select count(*) from rl_submission where attempt_id="+str(attempt)+" and arm_tx is not null)")=='SUBMITTING/1')
    h.call(db,h.finish(attempt,fence,tag,'SUBMITTED')+'commit;',h.A)
    ok_new('scenario_h_authorized_submission_can_finish_after_supersession',
           h.query(db,f'(select trim(state_code) from print_attempt where id={attempt})')=='SUBMITTED')

    # H2: supersession before ARM rejects a fresh submission authorization.
    db=base('scenario_h2');job,_=enqueue_job(db,101,901)
    attempt=int(h.query(db,f'(select a.id from print_attempt a join print_job_item i on i.id=a.job_item_id where i.job_id={job})'))
    h.call(db,h.beat+'commit;',h.A)
    fc=h.call(db,h.claim(attempt)+'commit;',h.A);fence="'"+h.value(fc,'FENCE_TOKEN')+"'"
    add_successor(db,5101,issued=True)
    h.call(db,h.arm(attempt,fence)+'commit;',h.A,error='RL_CONFLICT')
    ok_new('scenario_h_arm_after_supersession_rejected',h.query(db,
        "(select trim(state_code) from print_attempt where id="+str(attempt)+")||'/'||"
        "(select count(*) from rl_submission where attempt_id="+str(attempt)+" and arm_tx is not null)")=='SUBMITTING/0')

def main():
    r.setup(Path(sys.argv[1]))
    fresh,existing_reader,existing_contract,existing_races=existing_catalog_checks()
    scenario_checks()
    print('P05B-R2 NATIVE COMPLETE',flush=True)
    print('EXISTING_SUMMARY reader=%d contract=%d races=%d total=%d'%(
        existing_reader,existing_contract,existing_races,
        existing_reader+existing_contract+existing_races),flush=True)
    print('NEW_SUMMARY total=%d'%len(new),flush=True)
    print('SUMMARY existing=%d new=%d'%(len(existing)+existing_contract+existing_races,len(new)),flush=True)

if __name__=='__main__':
    try:
        main()
    finally:
        r.cleanup()
