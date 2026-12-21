"""P05-C isolated native contract verification of existing queue/recovery invariants.

Reuses the verified disposable R3 Firebird infrastructure and active 001-012.
No Delphi mock-backend execution is claimed; no shared/production DB input.
"""
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import sys

HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('r3',HERE/'qualify_p05a_r3.py')
r=importlib.util.module_from_spec(spec);spec.loader.exec_module(r)
h=r.h
catalog=json.loads((h.ROOT/'database/baseline-p05b-r2.json').read_text())
checks=[]

def ok(name,condition=True):
    h.require(condition,name);checks.append(name);print('P05C_NATIVE_OK',name,flush=True)

def script_for(version):
    row=catalog['migrations'][version-1]
    source=h.ROOT/row['active_file']
    digest=row['active_sha256']
    h.require(hashlib.sha256(source.read_bytes()).hexdigest()==digest,f'{version:03} checksum')
    return ('set term ^;\n'+'\n'.join(stmt+'^' for stmt in h.blocks(source))+'\nset term ;^\n'
            +f"insert into schema_migration values({version},'{digest}',localtimestamp);\n")

def apply_version(db,version,ending='commit;'):
    h.call(db,script_for(version)+ending)

def base(name):
    db=r.create(name);h.migrate(db,1,9);r.apply_forward(db)
    apply_version(db,11);apply_version(db,12);h.ready(db)
    return db

def state(db,attempt=98001):
    return h.query(db,f'(select state_code from print_attempt where id={attempt})')

def gate(db):
    return h.query(db,'(select on_hold from rl_queue_gate where id=1)')

def receipt_state(db,job=98000):
    return h.query(db,f"(select state_code from print_job where id={job})")

def qualify():
    # 1. Unclaimed request available, full submit path, physical proof remains separate.
    db=base('c_submit')
    ok('fresh_001_012',h.query(db,'(select count(*) from schema_migration)')=='12')
    h.call(db,h.beat+'commit;',h.A)
    out=h.call(db,'execute procedure RL_NEXT_ATTEMPT(7); rollback;',h.A)
    ok('unclaimed_available',h.value(out,'ATTEMPT_ID')=='98001')
    ok('prepared_before_claim',state(db)=='PREPARED')
    fc=h.call(db,h.claim(98001)+'commit;',h.A);fence="'"+h.value(fc,'FENCE_TOKEN')+"'"
    ok('claim_commits_submitting',state(db)=='SUBMITTING')
    ok('claim_has_no_arm',h.query(db,'(select count(*) from rl_submission s join print_attempt a on a.id=s.attempt_id where a.id=98001 and s.arm_tx is not null)')=='0')
    auth=h.call(db,h.arm(98001,fence)+'commit;',h.A);tag=h.value(auth,'DOCUMENT_TAG')
    ok('arm_commits_document_tag',state(db)=='SUBMITTING' and h.query(db,'(select count(*) from rl_submission s join print_attempt a on a.id=s.attempt_id where a.id=98001 and s.arm_tx is not null and s.doc_name=\''+tag+'\')')=='1')
    h.call(db,h.finish(98001,fence,"'"+tag+"'",'SUBMITTED')+'commit;',h.A)
    ok('accepted_submits_without_physical',state(db)=='SUBMITTED' and h.query(db,'(select count(*) from print_observation where attempt_id=98001)')=='0')
    ok('job_completes',receipt_state(db)=='COMPLETE')

    # 2. Queue hold prevents claim/authorization; release after review.
    db=base('c_hold')
    h.call(db,'execute procedure RL_HOLD_QUEUE; commit;',h.SUP)
    h.call(db,h.beat+'commit;',h.A)
    h.call(db,h.claim(98001)+'commit;',h.A,error='RL_ACCESS_DENIED')
    ok('hold_blocks_claim',state(db)=='PREPARED' and gate(db)=='1')
    h.call(db,h.op('RELEASE',h.E,7,"'reviewed'")+'commit;',h.SUP)
    ok('release_after_review',gate(db)=='0' and state(db)=='PREPARED')

    # 3. Claim committed, no authorization/external call; recovery makes UNKNOWN and gates release.
    db=base('c_after_claim')
    h.call(db,h.beat+'commit;',h.A)
    fc=h.call(db,h.claim(98001)+'commit;',h.A);fence="'"+h.value(fc,'FENCE_TOKEN')+"'"
    ok('claimed_unarmed_submitting',state(db)=='SUBMITTING')
    h.call(db,'execute procedure RL_HOLD_QUEUE; commit;',h.SUP)
    h.call(db,h.op('RECOVER',98001,h.E,fence,7,0,"'not isolated'")+'commit;',h.SUP,error='RL_INVALID_INPUT')
    h.call(db,h.op('RECOVER',98001,h.E,fence,7,1,"'isolated'")+'commit;',h.SUP)
    ok('unarmed_stale_becomes_unknown',state(db)=='UNKNOWN' and gate(db)=='1' and h.query(db,'(select generation_no from print_agent where id=900)')=='8')
    h.call(db,h.finish(98001,fence,'null','SUBMITTED')+'commit;',h.A,error='RL_ACCESS_DENIED')
    ok('old_generation_cannot_finish',state(db)=='UNKNOWN')
    h.call(db,'execute procedure RL_PRINT_RELEASE(:E,8,\'premature\'); commit;'.replace(':E',h.E),h.SUP,error='RL_CONFLICT')
    ok('unresolved_unknown_blocks_release',gate(db)=='1')
    h.call(db,h.op('RECONCILE',98001,h.E,"'NO_REPRINT'","'reviewed'")+'commit;',h.SUP)
    h.call(db,h.op('RELEASE',h.E,8,"'reviewed'")+'commit;',h.SUP)
    ok('reconcile_allows_release',gate(db)=='0' and state(db)=='UNKNOWN'
       and h.query(db,'(select disposition from rl_print_decision where attempt_id=98001)')=='NO_REPRINT')

    # 4. Authorization already committed; interruption retains tag and needs supervisor disposition.
    db=base('c_after_arm')
    h.call(db,h.beat+'commit;',h.A)
    fc=h.call(db,h.claim(98001)+'commit;',h.A);fence="'"+h.value(fc,'FENCE_TOKEN')+"'"
    auth=h.call(db,h.arm(98001,fence)+'commit;',h.A);tag=h.value(auth,'DOCUMENT_TAG')
    h.call(db,'execute procedure RL_HOLD_QUEUE; commit;',h.SUP)
    h.call(db,h.op('RECOVER',98001,h.E,fence,7,1,"'isolated armed'")+'commit;',h.SUP)
    ok('armed_interruption_unknown',state(db)=='UNKNOWN' and gate(db)=='1')
    status=h.call(db,'select * from RL_PRINT_STATUS(98000,0); rollback;',h.SUP)
    ok('armed_document_tag_preserved',bool(re.search(r'(?m)^DOCUMENT_TAG\s+'+re.escape(tag)+r'\s*$',status)))
    h.call(db,h.op('RECONCILE',98001,h.E,"'NO_REPRINT'","'retained evidence'")+'commit;',h.SUP)
    h.call(db,h.op('RELEASE',h.E,8,"'reviewed'")+'commit;',h.SUP)
    ok('armed_recovery_releases_after_decision',gate(db)=='0' and state(db)=='UNKNOWN')

    # 5. Lost acknowledgement UNKNOWN, REPLACE decision, linked supervisor replacement, no automatic replay.
    db=base('c_lost_ack')
    h.call(db,h.beat+'commit;',h.A)
    fc=h.call(db,h.claim(98001)+'commit;',h.A);fence="'"+h.value(fc,'FENCE_TOKEN')+"'"
    auth=h.call(db,h.arm(98001,fence)+'commit;',h.A);tag=h.value(auth,'DOCUMENT_TAG')
    h.call(db,h.finish(98001,fence,"'"+tag+"'",'UNKNOWN')+'commit;',h.A)
    ok('unknown_holds_queue',state(db)=='UNKNOWN' and gate(db)=='1')
    h.call(db,h.finish(98001,fence,"'"+tag+"'",'SUBMITTED')+'commit;',h.A,error='RL_CONFLICT')
    ok('unknown_not_replayed',state(db)=='UNKNOWN')
    h.call(db,h.op('RECONCILE',98001,h.E,"'REPLACE'","'missing label'")+'commit;',h.SUP)
    h.call(db,h.op('RELEASE',h.E,7,"'reviewed'")+'commit;',h.SUP)
    out=h.call(db,h.enqueue(41,900,1,1,98001,'damage')+'commit;',h.SUP)
    new_job=h.value(out,'JOB_ID')
    ok('replacement_retains_prior_link',h.query(db,f'(select count(*) from print_attempt a join print_job_item i on i.id=a.job_item_id where i.job_id={new_job} and a.prior_attempt_id=98001)')=='1')

    # 6. Proven pre-arm rejection is FAILED_SAFE; no physical observation.
    db=base('c_failed_safe')
    h.call(db,h.beat+'commit;',h.A)
    fc=h.call(db,h.claim(98001)+'commit;',h.A);fence="'"+h.value(fc,'FENCE_TOKEN')+"'"
    h.call(db,h.finish(98001,fence,'null','FAILED_SAFE')+'commit;',h.A)
    ok('failed_safe_before_arm',state(db)=='FAILED_SAFE' and receipt_state(db)=='ATTENTION'
       and h.query(db,'(select count(*) from print_observation where attempt_id=98001)')=='0')

    # 7. Cancellation before submission wins and blocks claim.
    db=base('c_cancel')
    h.call(db,'execute procedure RL_PRINT_CANCEL(98000,:E,\'operator cancel\'); commit;'.replace(':E',h.E),h.SUP)
    h.call(db,h.beat+'commit;',h.A)
    h.call(db,h.claim(98001)+'commit;',h.A,error='RL_CONFLICT')
    ok('cancel_before_submission_blocks_claim',state(db)=='CANCELLED' and receipt_state(db)=='CANCELLED')

    # 8. Already-authorized external work is conservative across dispatch supersession.
    db=base('c_supersede_armed')
    h.call(db,h.beat+'commit;',h.A)
    fc=h.call(db,h.claim(98001)+'commit;',h.A);fence="'"+h.value(fc,'FENCE_TOKEN')+"'"
    auth=h.call(db,h.arm(98001,fence)+'commit;',h.A);tag=h.value(auth,'DOCUMENT_TAG')
    h.call(db,"""insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,DISPATCH_DATE,STATE_CODE,REVISION,SUPERSEDES_ID,CREATED_UTC,CREATED_BY) values(5101,'SUCCESSOR','70000000-0000-4000-8000-000000005101',900,900,'T',current_date,current_date,'ISSUED',2,900,localtimestamp,901);
    insert into ISSUE_OPERATION(ID,OP_UUID,DISPATCH_ID,ISSUED_BY,ISSUED_UTC) values(5101,uuid_to_char(gen_uuid()),5101,901,localtimestamp); commit;""")
    h.call(db,h.finish(98001,fence,"'"+tag+"'",'SUBMITTED')+'commit;',h.A)
    ok('armed_external_work_not_recalled',state(db)=='SUBMITTED')

    # 9. Wrong fence cannot finalize and leaves current work unchanged.
    db=base('c_wrong_fence')
    h.call(db,h.beat+'commit;',h.A)
    fc=h.call(db,h.claim(98001)+'commit;',h.A);fence="'"+h.value(fc,'FENCE_TOKEN')+"'"
    auth=h.call(db,h.arm(98001,fence)+'commit;',h.A);tag=h.value(auth,'DOCUMENT_TAG')
    wrong="'20000000-0000-4000-8000-000000000099'"
    h.call(db,h.finish(98001,wrong,"'"+tag+"'",'SUBMITTED')+'commit;',h.A,error='RL_CONFLICT')
    ok('wrong_fence_rejected',state(db)=='SUBMITTING')
    h.call(db,h.finish(98001,fence,"'wrong-tag'",'SUBMITTED')+'commit;',h.A,error='RL_INVALID_INPUT')
    ok('wrong_document_tag_rejected',state(db)=='SUBMITTING')

    # 10. Restore epoch rotation invalidates old ownership; cancel old pending and release new epoch.
    db=base('c_restore')
    h.call(db,'execute procedure RL_HOLD_QUEUE; commit;',h.SUP)
    h.call(db,h.op('ROTATE',h.E2,7)+'commit;','ADMIN')
    ok('rotation_holds_new_epoch',gate(db)=='1' and h.query(db,'(select restore_epoch from rl_queue_gate where id=1)')==h.E2.strip("'") and h.query(db,'(select generation_no from print_agent where id=900)')=='8')
    h.call(db,h.beat+'commit;',h.A,error='RL_ACCESS_DENIED')
    h.call(db,h.op('CANCEL',98000,h.E2,"'historical'")+'commit;',h.SUP)
    h.call(db,h.op('RELEASE',h.E2,8,"'reviewed'")+'commit;',h.SUP)
    ok('rotated_old_work_cancelled',state(db)=='CANCELLED' and gate(db)=='0')

    print('P05C NATIVE COMPLETE',len(checks),'outcomes',flush=True)

if __name__=='__main__':
    try:
        r.setup(Path(sys.argv[1]))
        qualify()
    finally:
        r.cleanup()
