"""011-only authenticated qualification, reusing R3 isolation. No existing DB input."""
import hashlib
import importlib.util
import json
import inspect
from pathlib import Path
import re
import sys

HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('r3',HERE/'qualify_p05a_r3.py')
r=importlib.util.module_from_spec(spec);spec.loader.exec_module(r)
h=r.h
catalog=json.loads((h.ROOT/'database/baseline-p05b-r1.json').read_text())
source=h.ROOT/catalog['migrations'][-1]['active_file']
digest=catalog['migrations'][-1]['active_sha256']
checks=[]

# The R2B fixture had a fixed row count; 011 deliberately adds two labels.
_fp_source=inspect.getsource(h.fingerprint).replace("    require(len(rows)==24,len(rows))\n", "    require(len(rows)>0, 'empty preservation evidence')\n")
exec(_fp_source,h.__dict__)


def ok(name,condition=True):
    h.require(condition,name);checks.append(name);print('READER_OK',name,flush=True)


def apply(db,ending='commit;'):
    h.require(hashlib.sha256(source.read_bytes()).hexdigest()==digest,'011 checksum')
    h.call(db,script()+f"\ninsert into schema_migration values(11,'{digest}',localtimestamp);\n"+ending)


def script():
    return 'set term ^;\n'+'\n'.join(stmt+'^' for stmt in h.blocks(source))+'\nset term ;^\n'


def base(name,eleven=False):
    db=r.create(name);h.migrate(db,1,9);r.apply_forward(db)
    if eleven:apply(db)
    h.ready(db)
    return db


def cat(db,uuid,actor='OPERATOR',item='null',product='null',line=0,box=0):
    return h.call(db,f"select * from RL_READ_ISSUED_CATALOG_V1('{uuid}',{item},{product},{line},{box}); rollback;",actor)


def qualify():
    fresh=base('fresh11',True)
    ok('fresh_001_011',h.query(fresh,'(select count(*) from schema_migration)')=='11')
    r.authentication(fresh)
    db=base('upgrade10')
    uuid=h.query(db,'(select request_uuid from dispatch where id=900)')
    # Trusted owner synthetic relationships established before 011; no product master join in reader.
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
    backup=h.work/'pre11.fbk';copy=h.work/'upgrade11.fdb';r.gbak(db,backup,True);r.gbak(backup,copy,False)
    print('BACKUP11',hashlib.sha256(backup.read_bytes()).hexdigest(),flush=True)
    apply(copy,'rollback;')
    ok('rollback_ledger',h.query(copy,'(select count(*) from schema_migration)')=='10')
    ok('rollback_metadata',h.query(copy,"(select count(*) from rdb$procedures where rdb$procedure_name='RL_READ_ISSUED_CATALOG_V1')")=='0')
    h.call(copy,script()+"\nselect 1/0 from rdb$database; commit;",error='divide by zero')
    ok('failure_rollback',h.query(copy,"(select count(*) from rdb$triggers where rdb$trigger_name='RL_ISSUED_ITEM_FIXED')")=='0')
    apply(copy);db=copy
    ok('upgrade_010_011',h.query(db,'(select count(*) from schema_migration)')=='11')
    ok('checksum_ledger',h.query(db,'(select checksum from schema_migration where version_no=11)')==digest)
    ok('snapshot_bitmap_queue_preserved',h.fingerprint(db)==before)
    try:
        h.require(hashlib.sha256(source.read_bytes()+b'--tamper').hexdigest()==digest,'011 checksum')
    except RuntimeError:ok('checksum_rejection')
    else:raise RuntimeError('tamper accepted')
    output=cat(db,uuid)
    ids=re.findall(r'(?m)^LABEL_ID\s+(\d+)',output)
    ok('valid_catalog',len(ids)==25)
    ok('correct_product',len(re.findall(r'(?m)^PRODUCT_ID\s+900\b',output))==24)
    ok('correct_item',len(re.findall(r'(?m)^ITEM_ID\s+901\b',output))==1)
    ok('same_product_multiple_items',len(re.findall(r'(?m)^LABEL_ID\s+',cat(db,uuid,product='900')))==24)
    ok('same_box_number_distinct_items',len(re.findall(r'(?m)^BOX_NO\s+1\b',output))==3)
    ok('identical_descriptions',len(re.findall(r'(?m)^LABEL_ID\s+',cat(db,uuid,product='901')))==1)
    ok('deterministic_order',ids==[str(x) for x in range(900,923)]+['1000','1001'])
    page=cat(db,uuid,line=1,box=23)
    ok('keyset_cursor',re.findall(r'(?m)^LABEL_ID\s+(\d+)',page)==['1000','1001'])
    h.call(db,"update PRODUCT set LABEL_NAME='RENAMED',ACTIVE=0 where ID=900; commit;")
    ok('renamed_product',re.findall(r'(?m)^LABEL_ID\s+(\d+)',cat(db,uuid))==ids)
    ok('deactivated_product',len(re.findall(r'(?m)^LABEL_ID\s+',cat(db,uuid,product='900')))==24)
    ok('historical_snapshot_unchanged',h.fingerprint(db)==before)
    for name,sql in [('item_reassignment',"update DISPATCH_ITEM set PRODUCT_ID=901 where ID=900;"),
                     ('box_reassignment',"update DISPATCH_BOX set ITEM_ID=902 where ID=1000;"),
                     ('issued_item_delete',"delete from DISPATCH_ITEM where ID=901;")]:
        h.call(db,sql,error='RL_IMMUTABLE');ok(name)
    for actor in ['ORDINARY','AGENT','ADMIN']:
        h.call(db,f"select * from RL_READ_ISSUED_CATALOG_V1('{uuid}',null,null,0,0);",actor,error='no permission');ok('unauthorized_'+actor)
    h.call(db,f"select * from RL_READ_ISSUED_CATALOG_V1('{uuid}',null,null,0,0);",'DISABLED',error='RL_ACCESS_DENIED');ok('disabled_user')
    for name,u,item in [('invalid_dispatch','00000000-0000-4000-8000-000000000000','null'),('foreign_item',uuid,'999999')]:
        h.call(db,f"select * from RL_READ_ISSUED_CATALOG_V1('{u}',{item},null,0,0);",'OPERATOR',error='RL_INVALID_INPUT');ok(name)
    old=h.call(db,f"select * from RL_LIST_ISSUED_SLIP_ITEMS('{uuid}'); rollback;",'OPERATOR')
    ok('existing_reader_compatible',len(re.findall(r'(?m)^ITEM_ID\s+',old))==3)
    proof=h.call(db,f"select PROOF_HASH from RL_READ_ISSUED_SLIP('{uuid}',900,1); rollback;",'OPERATOR')
    ok('protected_proof_preserved',bool(re.search(r'PROOF_HASH\s+[0-9a-f]{64}',proof)))
    for table in ['DISPATCH_ITEM','DISPATCH_BOX','ISSUED_LABEL','RL_PRINT_APPROVAL']:
        h.call(db,'select * from '+table+';','OPERATOR',error='no permission');ok('direct_read_denied_'+table)
    h.call(db,"update DISPATCH set STATE_CODE='CANCELLED' where ID=900; commit;")
    ok('cancelled_historical_read',len(re.findall(r'(?m)^PRINT_ELIGIBLE\s+0\b',cat(db,uuid)))==25)
    h.call(db,"update DISPATCH set STATE_CODE='ISSUED' where ID=900; commit;")
    for n,state in [(910,'DRAFT'),(911,'ISSUED')]:
        u=f'70000000-0000-4000-8000-{n:012}'
        h.call(db,f"insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,DISPATCH_DATE,STATE_CODE,CREATED_UTC,CREATED_BY) values({n},'EMPTY{n}','{u}',900,900,'T',current_date,current_date,'{state}',localtimestamp,901); commit;")
        ok('draft_excluded' if state=='DRAFT' else 'empty_missing_relationship',not re.search(r'(?m)^LABEL_ID\s+',cat(db,u)))
    # A committed successor is historical data; it does not erase the original catalog.
    h.call(db,"insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,DISPATCH_DATE,STATE_CODE,SUPERSEDES_ID,CREATED_UTC,CREATED_BY) values(912,'SUCCESSOR','70000000-0000-4000-8000-000000000912',900,900,'T',current_date,current_date,'ISSUED',900,localtimestamp,901); insert into ISSUE_OPERATION(ID,OP_UUID,DISPATCH_ID,ISSUED_BY,ISSUED_UTC) values(912,uuid_to_char(gen_uuid()),912,901,localtimestamp); commit;")
    ok('superseded_historical_only',len(re.findall(r'(?m)^PRINT_ELIGIBLE\s+0\b',cat(db,uuid)))==25)
    binding=h.call(db,f"execute procedure RL_READ_PRINT_BINDING_V1('{uuid}',{h.B}); rollback;",'OPERATOR')
    ok('binding_read_authorized',bool(re.search(r'(?m)^ON_HOLD\s+0\s*$',binding))
       and bool(re.search(r'(?m)^BINDING_APPROVED\s+1\s*$',binding))
       and bool(re.search(r'(?m)^BMP_SIZE\s+66\s*$',binding))
       and bool(re.search(r'(?m)^BMP_HEADER\s+424D42[0-9A-F]+\s*$',binding)))
    ok('supervisor_catalog',len(re.findall(r'(?m)^LABEL_ID\s+',cat(db,uuid,'SUPERVISOR')))==25)
    receipt_uuid=h.query(db,'(select request_uuid from print_job where id=98000)')
    own=h.call(db,f"execute procedure RL_PRINT_LOOKUP_V1('{receipt_uuid}'); rollback;",'OPERATOR')
    other=h.call(db,f"execute procedure RL_PRINT_LOOKUP_V1('{receipt_uuid}'); rollback;",'SUPERVISOR')
    ok('receipt_requester',bool(re.search(r'(?m)^JOB_ID\s+98000\s*$',own))
       and bool(re.search(r'(?m)^FINGERPRINT\s+'+'c'*64+r'\s*$',own))
       and bool(re.search(r'(?m)^JOB_STATE\s+PREPARED\s*$',own))
       and bool(re.search(r'(?m)^JOB_EPOCH\s+10000000-0000-4000-8000-000000000001\s*$',own))
       and bool(re.search(r'(?m)^IS_REQUESTER\s+1\s*$',own)))
    ok('supervisor_not_requester',bool(re.search(r'(?m)^JOB_ID\s+98000\s*$',other))
       and bool(re.search(r'(?m)^JOB_STATE\s+PREPARED\s*$',other))
       and bool(re.search(r'(?m)^IS_REQUESTER\s+0\s*$',other)))
    for proc,args in [('RL_READ_PRINT_BINDING_V1',f"'{uuid}',{h.B}"),('RL_PRINT_LOOKUP_V1',f"'{receipt_uuid}'")]:
        for actor in ['ORDINARY','AGENT','ADMIN']:
            h.call(db,f'execute procedure {proc}({args});',actor,error='no permission');ok(proc+'_denied_'+actor)
        h.call(db,f'execute procedure {proc}({args});','DISABLED',error='RL_ACCESS_DENIED');ok(proc+'_disabled')
    ok('no_public_catalog_grant',h.query(db,"(select count(*) from rdb$user_privileges where rdb$relation_name='RL_READ_ISSUED_CATALOG_V1' and rdb$user='PUBLIC')")=='0')
    ok('no_new_agent_grants',h.query(db,"(select count(*) from rdb$user_privileges where rdb$relation_name in ('RL_READ_ISSUED_CATALOG_V1','RL_READ_PRINT_BINDING_V1','RL_PRINT_LOOKUP_V1') and rdb$user='RL_AGENT')")=='0')
    vector='Q1|00000000-0000-4000-8000-000000000001|10|1|1|1|'+'a'*64+'|ORIGINAL|0|\u00e9|copy'
    expected=hashlib.sha256(vector.encode('utf-8')).hexdigest()
    actual=h.query(db,"lower(hex_encode(crypt_hash('"+vector+"' using sha256)))")
    for label in (800,801,802):
        suffix=f'|{label}|1|0';expected=hashlib.sha256((expected+suffix).encode()).hexdigest()
        actual=h.query(db,"lower(hex_encode(crypt_hash('"+actual+suffix+"' using sha256)))")
    ok('q1_utf8_reference_vector',actual==expected)
    print('Q1_REFERENCE',expected,flush=True)
    recovered=h.work/'recovered10.fdb' ;r.gbak(backup,recovered,False)
    ok('backup_recovery',h.query(recovered,'(select count(*) from schema_migration)')=='10')
    # Repeat affected existing queue and concurrency contracts on clean 011 fixtures.
    h.contract(fresh)
    races=base('races11',True);h.races(races)
    print('011 READER QUALIFICATION COMPLETE',len(checks),'reader outcomes; 71 existing contracts; 9 overlaps',flush=True)



def draft_guards():
    db=base('draft_guards11',True)
    out=h.call(db,"execute procedure RL_SAVE_PACKING_PROFILE(null,null,'R11',10,1,1); commit;",'ADMIN')
    profile=h.value(out,'PROFILE_ID');ok('draft_admin_profile')
    out=h.call(db,f"execute procedure RL_SAVE_PRODUCT(null,null,'R11','R11','PCS',{profile},1); commit;",'ADMIN')
    product=h.value(out,'PRODUCT_ID');ok('draft_admin_product')
    h.call(db,'insert into RL_DISPATCH_LIMITS values(1,10,1000,100,10); commit;')
    uuid='60000000-0000-4000-8000-000000000001'
    for revision,line in [(0,2),(1,2),(2,3)]:
        lu=f'60000000-0000-4000-8000-{line:012}'
        sql=(f"insert into RL_STAGE_LINE values('{lu}',1,{product},1,10,0); "
             f"insert into RL_STAGE_BOX values('{lu}',1,10); "
             f"insert into RL_STAGE_COMPONENT values('{lu}',1,1,1,10,'R11',0); "
             f"execute procedure RL_SAVE_DISPATCH_DRAFT('{uuid}',{revision},'',900,900,'R11',null,current_date,'','','',''); commit;")
        h.call(db,sql,'OPERATOR');ok('draft_create' if revision==0 else 'draft_update' if revision==1 else 'draft_delete_replace')
    out=h.call(db,f"select * from RL_LOAD_DISPATCH_DRAFT('{uuid}'); rollback;",'OPERATOR')
    ok('draft_protected_load',bool(re.search(r'(?m)^ITEM_ID\s+',out)))
    issued=h.query(db,'(select request_uuid from dispatch where id=900)')
    h.call(db,f"execute procedure RL_CREATE_DISPATCH_CORRECTION('{issued}','60000000-0000-4000-8000-000000000004','R11'); rollback;",'OPERATOR');ok('draft_correction_compatibility')
    did=h.query(db,f"(select id from dispatch where request_uuid='{uuid}')")
    for name,sql in [('draft_to_issued_item',f'update dispatch_item set dispatch_id=900 where dispatch_id={did};'),
                     ('draft_to_issued_box',f'update dispatch_box set item_id=900 where item_id in (select id from dispatch_item where dispatch_id={did});'),
                     ('issued_box_delete','delete from dispatch_box where id=900;')]:
        h.call(db,sql,error='RL_IMMUTABLE');ok(name)
    print('011 DRAFT GUARD QUALIFICATION COMPLETE',len(checks),'outcomes',flush=True)

if __name__=='__main__':
    try:
        r.setup(Path(sys.argv[1]));draft_guards() if '--draft-guards' in sys.argv[2:] else qualify()
    finally:r.cleanup()
