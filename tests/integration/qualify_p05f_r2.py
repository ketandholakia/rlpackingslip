"""P05-F-R2 isolated Firebird qualification through forward migration 015.

Reuses the verified disposable authenticated loopback infrastructure. No shared
or production database, no Delphi/FireDAC execution, no printer/spooler or
physical print. New migration-015 outcomes and repeated affected P05-B/P05-D
regression outcomes are reported separately.
"""
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('r3', HERE / 'qualify_p05a_r3.py')
r = importlib.util.module_from_spec(spec)
spec.loader.exec_module(r)
h = r.h
catalog = json.loads((h.ROOT / 'database/baseline-p05f-r2.json').read_text())
new_checks = []
reg_checks = []


def ok(name, condition=True):
    h.require(condition, name)
    new_checks.append(name)
    print('P05F_R2_NEW_OK', name, flush=True)


def ok_reg(name, condition=True):
    h.require(condition, name)
    reg_checks.append(name)
    print('P05F_R2_REG_OK', name, flush=True)


def script_for(version):
    row = catalog['migrations'][version - 1]
    source = h.ROOT / row['active_file']
    digest = row['active_sha256']
    h.require(hashlib.sha256(source.read_bytes()).hexdigest() == digest,
              f'{version:03} checksum')
    blocks = list(h.blocks(source))
    return ('set term ^;\n' + '\n'.join(stmt + '^' for stmt in blocks) +
            '\nset term ;^\n' +
            f"insert into schema_migration values({version},'{digest}',localtimestamp);\n")


def apply_version(db, version, ending='commit;'):
    h.call(db, script_for(version) + ending)


def base(name, version=15, seed=True):
    db = r.create(name)
    h.migrate(db, 1, 9)
    r.apply_forward(db)
    for value in range(11, version + 1):
        apply_version(db, value)
    if seed:
        h.ready(db)
    return db


def sql_str(value):
    return "'" + value.replace("'", "''") + "'"


def result_rows(out, key):
    return [m.strip() for m in re.findall(r'(?mi)^' + re.escape(key) + r'[ \t]+(.+)$', out)]


def result_values(out, key, count):
    vals = result_rows(out, key)
    h.require(len(vals) == count, (key, count, vals))
    return vals


def status(db, actor='OPERATOR', binding=None, epoch=None):
    b = h.B if binding is None else binding
    e = h.E if epoch is None else epoch
    return h.call(db, f"select * from RL_PRINT_OPERATIONAL_STATUS_V1({b},{e});\nrollback;", actor)



def utc_now_sql():
    return ("DATEADD(SECOND, DATEDIFF(SECOND FROM CAST('1970-01-01 00:00:00 UTC' AS TIMESTAMP WITH TIME ZONE) "
            "TO CURRENT_TIMESTAMP), TIMESTAMP '1970-01-01 00:00:00')")

def grant_rows(db):
    out = h.call(db, "select trim(rdb$user)||'|'||trim(rdb$relation_name)||'|'||"
                     "trim(rdb$privilege)||'|'||coalesce(trim(rdb$field_name),'-') as g "
                     "from rdb$user_privileges order by 1; rollback;")
    return result_rows(out, 'G')


def db_fingerprint(db):
    out = h.call(db, """select l.id||'|'||l.content_hash||'|'||coalesce(l.proof_hash,'null')||'|'||
      coalesce(lower(hex_encode(crypt_hash(l.proof_bytes using sha256))),'null')||'|'||
      lower(hex_encode(crypt_hash(l.snapshot_json using sha256)))||'|'||i.id||'|'||
      coalesce(i.product_code_snapshot,'null')||'|'||coalesce(i.label_name_snapshot,'null') as evidence
      from issued_label l join dispatch_box b on b.id=l.box_id
      join dispatch_item i on i.id=b.item_id order by l.id;
    select j.id||'|'||trim(j.request_uuid)||'|'||trim(j.state_code)||'|'||coalesce(trim(j.restore_epoch),'null')||
      '|'||coalesce(trim(j.binding_hash),'null')||'|'||coalesce(j.dispatch_rev,0) as evidence
      from print_job j order by j.id;
    select a.id||'|'||trim(a.state_code)||'|'||coalesce(a.agent_id,0)||'|'||coalesce(trim(a.fence_token),'null') as evidence
      from print_attempt a order by a.id;
    select o.id||'|'||o.event_code||'|'||o.reason_text||'|'||o.actor_id as evidence
      from print_observation o order by o.id;
    select g.id||'|'||g.on_hold||'|'||coalesce(trim(g.restore_epoch),'null')||'|'||g.designated_agent_id as evidence
      from rl_queue_gate g;
    select q.binding_hash||'|'||q.context_id||'|'||q.revoked||'|'||trim(q.queue_name) as evidence
      from rl_print_approval q order by q.binding_hash;
    select p.id||'|'||p.host_name||'|'||p.active||'|'||coalesce(trim(p.heartbeat_utc),'null')||
      '|'||p.generation_no as evidence from print_agent p order by p.id;
    rollback;""")
    rows = result_rows(out, 'EVIDENCE')
    h.require(len(rows) > 20, len(rows))
    return hashlib.sha256('\n'.join(rows).encode()).hexdigest(), len(rows)


def enqueue_job(db, n, labels, actor='OPERATOR', binding=None, epoch=None,
                dispatch=900, rev=2, profile=900, profile_rev=1, reason='fixture'):
    uuid = f"'30000000-0000-4000-8000-{n:012}'"
    binding_sql = h.B if binding is None else binding
    epoch_sql = h.E if epoch is None else epoch
    selection = ''.join(
        f"insert into RL_PRINT_SELECTION(LABEL_ID,COPIES,PRIOR_ID) values({label},1,null);\n"
        for label in labels)
    out = h.call(db, selection +
                 f"execute procedure RL_PRINT_ENQUEUE({uuid},{epoch_sql},{dispatch},{rev},{profile},{profile_rev},"
                 f"{binding_sql},'ORIGINAL',{sql_str(reason)},0);\ncommit;", actor)
    return int(h.value(out, 'JOB_ID')), h.value(out, 'FINGERPRINT')


def job_attempts(db, job):
    out = h.call(db, f"select a.id as attempt_id from print_attempt a "
                     f"join print_job_item i on i.id=a.job_item_id "
                     f"where i.job_id={job} order by a.id; rollback;")
    return [int(x) for x in result_rows(out, 'ATTEMPT_ID')]


def claim_arm_finish(db, attempt, state='SUBMITTED', epoch=None, generation=7, binding=None):
    epoch_sql = h.E if epoch is None else epoch
    binding_sql = h.B if binding is None else binding
    beat = f"execute procedure RL_PRINT_HEARTBEAT({generation},{epoch_sql});\n"
    h.call(db, beat + 'commit;', h.A)
    claimed = h.call(db, f"execute procedure RL_PRINT_CLAIM({attempt},{generation},{epoch_sql});\ncommit;", h.A)
    fence = "'" + h.value(claimed, 'FENCE_TOKEN') + "'"
    if state == 'SUBMITTED':
        auth = h.call(db, f"execute procedure RL_PRINT_ARM({attempt},{generation},{epoch_sql},{fence},{binding_sql});\ncommit;", h.A)
        tag = "'" + h.value(auth, 'DOCUMENT_TAG') + "'"
        h.call(db, f"execute procedure RL_PRINT_FINISH({attempt},{generation},{epoch_sql},{fence},'SUBMITTED','SYNTHETIC',{tag},123,0,'fixture');\ncommit;", h.A)
    elif state == 'UNKNOWN':
        h.call(db, f"execute procedure RL_PRINT_FINISH({attempt},{generation},{epoch_sql},{fence},'UNKNOWN','SYNTHETIC',null,null,0,'fixture');\ncommit;", h.A)
    else:
        raise RuntimeError(state)
    return fence


def fresh_and_upgrade_checks():
    fresh = base('fresh15', 15)
    ok('fresh_001_015_ledger', h.query(fresh, '(select count(*) from schema_migration)') == '15')
    ok('migration_015_checksum_ledger',
       h.query(fresh, '(select checksum from schema_migration where version_no=15)') ==
       catalog['migrations'][-1]['active_sha256'])
    ok('migration_015_procedure_valid',
       h.query(fresh, "(select count(*) from rdb$procedures where rdb$procedure_name="
                      "'RL_PRINT_OPERATIONAL_STATUS_V1' and rdb$valid_blr=1)") == '1')
    ok('legacy_procedures_retained_valid',
       h.query(fresh, "(select count(*) from rdb$procedures where rdb$procedure_name in "
                      "('RL_PRINT_STATUS','RL_PRINT_CLAIM_V2','RL_PRINT_READ_V2',"
                      "'RL_PRINT_QUEUE_LIST_V1','RL_LIST_PRINT_BINDINGS_V1',"
                      "'RL_READ_PRINT_BINDING_V2','RL_SEARCH_DISPATCHES_V2') and rdb$valid_blr=1)") == '7')
    grants = grant_rows(fresh)
    proc = 'RL_PRINT_OPERATIONAL_STATUS_V1'
    ok('grant_role_operator_status', any(g == f'RL_OPERATOR|{proc}|X|-' for g in grants))
    ok('grant_role_supervisor_status', any(g == f'RL_SUPERVISOR|{proc}|X|-' for g in grants))
    ok('grant_no_agent_admin_public_status',
       not any(g.endswith(f'|{proc}|X|-') and
               g.startswith(('RL_AGENT|', 'RL_ADMIN|', 'PUBLIC|', 'T05_')) for g in grants))
    protected_tables = {'PRINT_AGENT', 'RL_QUEUE_GATE', 'APP_USER', 'AUDIT_EVENT',
                        'PRINT_ATTEMPT', 'RL_PRINT_DECISION', 'RL_PRINT_APPROVAL',
                        'RL_ISSUE_CONTEXT', 'PRINTER_PROFILE', 'PRINT_JOB'}
    ok('no_broad_base_table_role_dml',
       not any(g.startswith(('RL_AGENT|', 'RL_OPERATOR|', 'RL_SUPERVISOR|', 'RL_ADMIN|', 'PUBLIC|'))
               and g.split('|')[1] in protected_tables and g.split('|')[2] in ('S', 'I', 'U', 'D')
               for g in grants))
    proc_grants = [g for g in grants if g.startswith(f'{proc}|')]
    ok('status_procedure_scoped_grants_only',
       any(g.startswith(f'{proc}|RL_QUEUE_GATE|S|') for g in proc_grants) and
       any(g.startswith(f'{proc}|PRINT_AGENT|S|') for g in proc_grants) and
       not any(g.split('|')[2] in ('I', 'U', 'D') for g in proc_grants))

    up = base('upgrade14', 14)
    before_fp, before_rows = db_fingerprint(up)
    backup = h.work / 'pre15.fbk'
    copy = h.work / 'upgrade15.fdb'
    r.gbak(up, backup, True)
    r.gbak(backup, copy, False)
    h.require(h.query(copy, '(select count(*) from schema_migration)') == '14', '014 base')
    h.call(copy, script_for(15) + 'rollback;')
    ok('precommit_rollback_015',
       h.query(copy, '(select count(*) from schema_migration)') == '14' and
       h.query(copy, "(select count(*) from rdb$procedures where rdb$procedure_name="
                     "'RL_PRINT_OPERATIONAL_STATUS_V1')") == '0' and
       h.query(copy, "(select count(*) from rdb$procedures where rdb$procedure_name='RL_PRINT_STATUS' "
                     "and rdb$valid_blr=1)") == '1')
    h.call(copy, script_for(15) + "select 1/0 from rdb$database; commit;", error='divide by zero')
    ok('injected_failure_rollback_015',
       h.query(copy, '(select count(*) from schema_migration)') == '14' and
       h.query(copy, "(select count(*) from rdb$procedures where rdb$procedure_name="
                     "'RL_PRINT_OPERATIONAL_STATUS_V1')") == '0')
    apply_version(copy, 15)
    ok('upgrade_014_015_ledger',
       h.query(copy, '(select count(*) from schema_migration)') == '15' and
       h.query(copy, '(select checksum from schema_migration where version_no=15)') ==
       catalog['migrations'][-1]['active_sha256'])
    after_fp, after_rows = db_fingerprint(copy)
    ok('upgrade_preserves_immutable_and_queue_data', before_fp == after_fp and before_rows == after_rows)
    ok('upgrade_015_procedure_valid',
       h.query(copy, "(select count(*) from rdb$procedures where rdb$procedure_name="
                     "'RL_PRINT_OPERATIONAL_STATUS_V1' and rdb$valid_blr=1)") == '1')
    legacy = h.call(copy, "select * from RL_LIST_PRINT_BINDINGS_V1(0,'',100);\nrollback;", 'OPERATOR')
    ok('legacy_014_reader_compatible', len(result_rows(legacy, 'BINDING_HASH')) == 1)
    out = status(copy, 'OPERATOR')
    ok('upgrade_status_reader_callable',
       h.value(out, 'QUEUE_STATE') == 'OPEN' and h.value(out, 'BINDING_STATE') == 'APPROVED')
    return fresh


def authorization_checks():
    db = base('auth15', 15)
    for actor in ('AGENT', 'ADMIN', 'ORDINARY', 'NONE'):
        h.call(db, f"select * from RL_PRINT_OPERATIONAL_STATUS_V1({h.B},{h.E});\nrollback;",
               actor, error='no permission')
    ok('status_denies_agent_admin_ordinary_unmapped')
    h.call(db, f"select * from RL_PRINT_OPERATIONAL_STATUS_V1({h.B},{h.E});\nrollback;",
           'DISABLED', error='RL_ACCESS_DENIED')
    ok('status_disabled_operator_denied')
    op = status(db, 'OPERATOR')
    sup = status(db, 'SUPERVISOR')
    ok('status_operator_and_supervisor_allowed',
       h.value(op, 'QUEUE_STATE') == 'OPEN' and h.value(sup, 'QUEUE_STATE') == 'OPEN')
    for table in ('PRINT_AGENT', 'RL_QUEUE_GATE', 'AUDIT_EVENT', 'RL_PRINT_APPROVAL'):
        h.call(db, f"select count(*) from {table};\nrollback;", 'OPERATOR', error='no permission')
    ok('status_roles_have_no_direct_table_select')
    h.call(db, "delete from RL_QUEUE_GATE where 1=0;\nrollback;", 'SUPERVISOR', error='no permission')
    ok('status_roles_have_no_direct_table_dml')
    h.call(db, "select * from RL_PRINT_OPERATIONAL_STATUS_V1('bad'," + h.E + ");\nrollback;",
           'OPERATOR', error='RL_INVALID_INPUT')
    h.call(db, "select * from RL_PRINT_OPERATIONAL_STATUS_V1(" + h.B + ",'bad');\nrollback;",
           'OPERATOR', error='RL_INVALID_INPUT')
    ok('status_invalid_binding_and_epoch_rejected')
    nulls = h.call(db, "select * from RL_PRINT_OPERATIONAL_STATUS_V1(null,null);\nrollback;", 'OPERATOR')
    ok('status_null_parameters_treated_as_unset',
       h.value(nulls, 'BINDING_SELECTED') == '0' and
       h.value(nulls, 'BINDING_STATE') == 'MISSING' and
       h.value(nulls, 'QUEUE_STATE') == 'OPEN')
    return db


def semantics_checks():
    db = base('semantics15', 15)
    out = status(db, 'OPERATOR')
    ok('status_baseline_queue_open',
       h.value(out, 'QUEUE_GATE_AVAILABLE') == '1' and
       h.value(out, 'QUEUE_STATE') == 'OPEN' and
       h.value(out, 'QUEUE_ON_HOLD') == '0' and
       h.value(out, 'QUEUE_HOLD_CATEGORY') == 'NONE' and
       h.value(out, 'RECOVERY_REQUIRED') == '0')
    ok('status_baseline_restore_epoch_valid_match',
       h.value(out, 'RESTORE_EPOCH_PRESENT') == '1' and
       h.value(out, 'RESTORE_EPOCH_VALID') == '1' and
       h.value(out, 'RESTORE_EPOCH_MATCH') == '1')
    ok('status_baseline_agent_authorized_never_observed',
       h.value(out, 'AGENT_CONFIGURED') == '1' and
       h.value(out, 'AGENT_ACTIVE') == '1' and
       h.value(out, 'AGENT_PRINCIPAL_ACTIVE') == '1' and
       h.value(out, 'AGENT_ROLE_VALID') == '1' and
       h.value(out, 'AGENT_GENERATION_VALID') == '1' and
       h.value(out, 'AGENT_AUTHORIZATION_VALID') == '1' and
       h.value(out, 'AGENT_HOST_DISPLAY') == 'FIXTURE' and
       h.value(out, 'AGENT_HEARTBEAT_UTC') == '<null>' and
       h.value(out, 'AGENT_HEARTBEAT_AGE_SECONDS') == '<null>' and
       h.value(out, 'AGENT_STATE') == 'HEARTBEAT_NEVER_OBSERVED' and
       h.value(out, 'HEARTBEAT_TIMEOUT_SECONDS') == '20' and
       h.value(out, 'SAFE_REASON_CODE') == 'AGENT_HEARTBEAT_MISSING')
    ok('status_baseline_binding_and_profile_approved',
       h.value(out, 'APPROVED_BINDING_COUNT') == '1' and
       h.value(out, 'BINDING_SELECTED') == '1' and
       h.value(out, 'BINDING_STATE') == 'APPROVED' and
       h.value(out, 'BINDING_QUEUE_NAME') == 'SYNTHETIC' and
       h.value(out, 'BINDING_PROFILE_ID') == '900' and
       h.value(out, 'BINDING_PROFILE_REVISION') == '1' and
       h.value(out, 'PROFILE_APPROVED') == '1' and
       h.value(out, 'PROFILE_APPROVAL_STATE') == 'APPROVED')
    ok('status_process_only_qualification_not_inferred',
       h.value(out, 'STOCK_QUALIFICATION_AVAILABLE') == '0' and
       h.value(out, 'STOCK_QUALIFIED') == '<null>' and
       h.value(out, 'STOCK_QUALIFICATION_STATE') == 'UNKNOWN' and
       h.value(out, 'BACKEND_QUALIFICATION_AVAILABLE') == '0' and
       h.value(out, 'BACKEND_QUALIFIED') == '<null>' and
       h.value(out, 'BACKEND_STATE') == 'UNKNOWN' and
       h.value(out, 'PRINTER_AVAILABILITY_KNOWN') == '0' and
       h.value(out, 'PRINTER_VERIFIED_AVAILABLE') == '<null>' and
       h.value(out, 'PRINTER_STATE') == 'UNKNOWN' and
       'heartbeat does not imply printer readiness' in h.value(out, 'SAFE_DETAIL'))
    ok('status_no_secret_or_epoch_or_binding_hash_exposed',
       h.E.strip("'").upper() not in out.upper() and
       h.B.strip("'").lower() not in out.lower() and
       'FENCE' not in out.upper() and 'PASSWORD' not in out.upper() and
       'SESSION' not in out.upper())

    before = db_fingerprint(db)
    status(db, 'OPERATOR')
    status(db, 'SUPERVISOR')
    after = db_fingerprint(db)
    ok('status_read_only_does_not_mutate_state', before == after)

    h.call(db, h.beat + 'commit;', h.A)
    out = status(db, 'OPERATOR')
    age = int(h.value(out, 'AGENT_HEARTBEAT_AGE_SECONDS'))
    ok('heartbeat_current_observed_from_db_time',
       h.value(out, 'AGENT_STATE') == 'HEARTBEAT_CURRENT' and
       h.value(out, 'AGENT_HEARTBEAT_UTC') != '<null>' and
       0 <= age <= 20 and
       h.value(out, 'SAFE_REASON_CODE') == 'STATUS_OBSERVED')
    ok('heartbeat_current_does_not_imply_printer_ready',
       h.value(out, 'PRINTER_AVAILABILITY_KNOWN') == '0' and
       h.value(out, 'PRINTER_STATE') == 'UNKNOWN' and
       h.value(out, 'PRINTER_VERIFIED_AVAILABLE') == '<null>')

    h.call(db, "update PRINT_AGENT set HEARTBEAT_UTC=DATEADD(MINUTE,-2," + utc_now_sql() + ") where ID=900; commit;")
    out = status(db, 'OPERATOR')
    ok('heartbeat_stale_detected',
       h.value(out, 'AGENT_STATE') == 'HEARTBEAT_STALE' and
       int(h.value(out, 'AGENT_HEARTBEAT_AGE_SECONDS')) > 20 and
       h.value(out, 'SAFE_REASON_CODE') == 'AGENT_HEARTBEAT_STALE')
    h.call(db, "update PRINT_AGENT set HEARTBEAT_UTC=DATEADD(HOUR,1," + utc_now_sql() + ") where ID=900; commit;")
    out = status(db, 'OPERATOR')
    ok('heartbeat_future_clock_anomaly',
       h.value(out, 'AGENT_STATE') == 'CLOCK_ANOMALY' and
       h.value(out, 'AGENT_HEARTBEAT_AGE_SECONDS') == '<null>' and
       h.value(out, 'SAFE_REASON_CODE') == 'AGENT_HEARTBEAT_CLOCK_ANOMALY')
    h.call(db, "update PRINT_AGENT set ACTIVE=0, HEARTBEAT_UTC=NULL where ID=900; commit;")
    out = status(db, 'OPERATOR')
    ok('agent_unauthorized_when_inactive',
       h.value(out, 'AGENT_ACTIVE') == '0' and
       h.value(out, 'AGENT_AUTHORIZATION_VALID') == '0' and
       h.value(out, 'AGENT_STATE') == 'UNAUTHORIZED' and
       h.value(out, 'SAFE_REASON_CODE') == 'AGENT_UNAUTHORIZED')
    h.call(db, "update PRINT_AGENT set ACTIVE=1 where ID=900; commit;")
    h.call(db, h.beat + 'commit;', h.A)

    h.call(db, "execute procedure RL_HOLD_QUEUE; commit;", 'SUPERVISOR')
    out = status(db, 'OPERATOR')
    ok('queue_held_and_administrative_category',
       h.value(out, 'QUEUE_ON_HOLD') == '1' and
       h.value(out, 'QUEUE_STATE') == 'HELD' and
       h.value(out, 'QUEUE_HOLD_CATEGORY') == 'ADMINISTRATIVE' and
       h.value(out, 'RECOVERY_REQUIRED') == '0' and
       h.value(out, 'SAFE_REASON_CODE') == 'QUEUE_HELD')

    # Clear the prepared fixture job so the restore release path is admissible.
    h.call(db, h.op('CANCEL', 98000, h.E, "'cleanup before rotate'") + 'commit;', 'SUPERVISOR')
    h.call(db, h.op('ROTATE', h.E2, 7) + 'commit;', 'ADMIN')
    out = status(db, 'OPERATOR', epoch=h.E2)
    ok('restore_rotate_sets_restore_hold',
       h.value(out, 'RESTORE_EPOCH_PRESENT') == '1' and
       h.value(out, 'RESTORE_EPOCH_VALID') == '1' and
       h.value(out, 'RESTORE_EPOCH_MATCH') == '1' and
       h.value(out, 'QUEUE_STATE') == 'RESTORE_HOLD' and
       h.value(out, 'QUEUE_HOLD_CATEGORY') == 'RESTORE' and
       h.value(out, 'AGENT_GENERATION_VALID') == '1')
    mismatch = status(db, 'OPERATOR', epoch=h.E)
    ok('restore_epoch_mismatch_fails_valid_match',
       h.value(mismatch, 'RESTORE_EPOCH_PRESENT') == '1' and
       h.value(mismatch, 'RESTORE_EPOCH_VALID') == '0' and
       h.value(mismatch, 'RESTORE_EPOCH_MATCH') == '0')
    h.call(db, h.op('RELEASE', h.E2, 8, "'restore released'") + 'commit;', 'SUPERVISOR')
    released = status(db, 'OPERATOR', epoch=h.E2)
    ok('restore_release_opens_queue',
       h.value(released, 'QUEUE_STATE') == 'OPEN' and
       h.value(released, 'QUEUE_ON_HOLD') == '0' and
       h.value(released, 'QUEUE_HOLD_CATEGORY') == 'NONE')

    job, _ = enqueue_job(db, 801, [901], epoch=h.E2, reason='status recovery')
    attempt = job_attempts(db, job)[0]
    claim_arm_finish(db, attempt, 'UNKNOWN', epoch=h.E2, generation=8)
    recovered = status(db, 'OPERATOR', epoch=h.E2)
    ok('unresolved_unknown_requires_recovery',
       h.value(recovered, 'RECOVERY_REQUIRED') == '1' and
       h.value(recovered, 'QUEUE_STATE') == 'RECOVERY_REQUIRED' and
       h.value(recovered, 'QUEUE_ON_HOLD') == '1' and
       h.value(recovered, 'QUEUE_HOLD_CATEGORY') == 'RECOVERY' and
       h.value(recovered, 'SAFE_REASON_CODE') == 'QUEUE_RECOVERY_REQUIRED')
    h.call(db, h.op('RECONCILE', attempt, h.E2, "'NO_REPRINT'", "'reviewed'") + 'commit;', 'SUPERVISOR')
    h.call(db, h.op('RELEASE', h.E2, 8, "'reviewed'") + 'commit;', 'SUPERVISOR')
    resolved = status(db, 'OPERATOR', epoch=h.E2)
    ok('reconciled_release_clears_recovery',
       h.value(resolved, 'RECOVERY_REQUIRED') == '0' and
       h.value(resolved, 'QUEUE_STATE') == 'OPEN')

    missing = status(db, 'OPERATOR', binding=sql_str('b' * 64), epoch=h.E2)
    ok('unknown_binding_hash_returns_missing',
       h.value(missing, 'BINDING_SELECTED') == '1' and
       h.value(missing, 'BINDING_STATE') == 'MISSING' and
       h.value(missing, 'PROFILE_APPROVED') == '0' and
       h.value(missing, 'PROFILE_APPROVAL_STATE') == 'MISSING')
    return db


def binding_checks():
    db = base('binding15', 15)
    h.call(db, "update PRINTER_PROFILE set REVISION=2 where ID=900; commit;")
    mismatch = status(db, 'OPERATOR')
    ok('binding_profile_revision_mismatch',
       h.value(mismatch, 'BINDING_STATE') == 'MISMATCHED' and
       h.value(mismatch, 'PROFILE_APPROVED') == '0' and
       h.value(mismatch, 'PROFILE_APPROVAL_STATE') == 'MISMATCHED' and
       h.value(mismatch, 'APPROVED_BINDING_COUNT') == '0')
    h.call(db, "update PRINTER_PROFILE set REVISION=1, CONFIG_JSON='{\"changed\":true}' where ID=900; commit;")
    stale = status(db, 'OPERATOR')
    ok('binding_profile_hash_mismatch',
       h.value(stale, 'BINDING_STATE') == 'STALE' and
       h.value(stale, 'PROFILE_APPROVED') == '0' and
       h.value(stale, 'PROFILE_APPROVAL_STATE') == 'STALE' and
       h.value(stale, 'APPROVED_BINDING_COUNT') == '0')
    revoke_db = base('revoke15', 15)
    h.call(revoke_db, f"update RL_PRINT_APPROVAL set REVOKED=1 where BINDING_HASH={h.B}; commit;")
    revoked = status(revoke_db, 'OPERATOR')
    ok('binding_revoked_state',
       h.value(revoked, 'BINDING_STATE') == 'REVOKED' and
       h.value(revoked, 'PROFILE_APPROVED') == '0' and
       h.value(revoked, 'PROFILE_APPROVAL_STATE') == 'REVOKED' and
       h.value(revoked, 'APPROVED_BINDING_COUNT') == '0')


def affected_regressions():
    db = base('regression15', 15)
    q, fp = enqueue_job(db, 601, [901], actor='OPERATOR')
    replay = h.call(db, "insert into RL_PRINT_SELECTION(LABEL_ID,COPIES,PRIOR_ID) values(901,1,null);\n"
                        + h.op('ENQUEUE', "'30000000-0000-4000-8000-000000000601'", h.E, 900, 2, 900, 1,
                               h.B, "'ORIGINAL'", "'fixture'", 0) + 'rollback;', 'OPERATOR')
    ok_reg('p05b_idempotent_replay',
           h.value(replay, 'FINGERPRINT') == fp and int(h.value(replay, 'JOB_ID')) == q)
    h.call(db, h.enqueue(601, 901, reason='changed') + 'rollback;', 'OPERATOR', error='RL_CONFLICT')
    ok_reg('p05b_changed_fingerprint_conflict', True)
    h.call(db, h.beat + 'commit;', h.A)
    a = job_attempts(db, q)[0]
    claim_arm_finish(db, a, 'SUBMITTED')
    state = h.call(db, f"select * from RL_PRINT_STATUS({q},0); rollback;", 'SUPERVISOR')
    ok_reg('p05b_status_reader_compatible', h.value(state, 'OUTCOME') == 'SUBMITTED')
    h.call(db, h.op('OBSERVE', a, "'CONFIRMED_PHYSICAL'", "'regression'") + 'commit;', 'OPERATOR')
    ok_reg('p05b_observation_append_only',
           h.query(db, f"(select count(*) from print_observation where attempt_id={a})") == '1' and
           h.query(db, f"(select state_code from print_attempt where id={a})") == 'SUBMITTED')
    q2, _ = enqueue_job(db, 603, [903], actor='OPERATOR')
    a2 = job_attempts(db, q2)[0]
    h.call(db, h.beat + 'commit;', h.A)
    claim_v2 = h.call(db, f"execute procedure RL_PRINT_CLAIM_V2({a2},7,{h.E});\ncommit;", h.A)
    ok_reg('p05d_claim_v2_compatible', int(h.value(claim_v2, 'JOB_ID')) == q2)
    fence = "'" + h.value(claim_v2, 'FENCE_TOKEN') + "'"
    read_v2 = h.call(db, f"execute procedure RL_PRINT_READ_V2({a2},7,{h.E},{fence});\nrollback;", h.A)
    ok_reg('p05d_read_v2_compatible', h.value(read_v2, 'ISSUED_LABEL_ID') == '903')
    state_v2 = h.call(db, f"execute procedure RL_PRINT_ATTEMPT_STATE({a2},7,{h.E});\nrollback;", h.A)
    ok_reg('p05d_attempt_state_compatible', h.value(state_v2, 'STATE_CODE') == 'SUBMITTING')
    rec = h.call(db, f"select * from RL_PRINT_RECOVERY_LIST(7,{h.E},0,100);\nrollback;", h.A)
    ok_reg('p05d_recovery_list_compatible', len(result_rows(rec, 'RECORD_KIND')) >= 1)
    h.call(db, h.finish(a2, fence, 'null', 'UNKNOWN') + 'commit;', h.A)
    h.call(db, h.op('RECONCILE', a2, h.E, "'NO_REPRINT'", "'reviewed'") + 'commit;', 'SUPERVISOR')
    h.call(db, h.op('RELEASE', h.E, 7, "'reviewed'") + 'commit;', 'SUPERVISOR')
    ok_reg('p05d_unknown_reconcile_release_still_works',
           h.query(db, f"(select disposition from RL_PRINT_DECISION where attempt_id={a2})") == 'NO_REPRINT')


def qualify():
    fresh_and_upgrade_checks()
    authorization_checks()
    semantics_checks()
    binding_checks()
    affected_regressions()
    print('P05F_R2 NATIVE COMPLETE', flush=True)
    print('P05F_R2_SUMMARY new015=%d regression=%d' % (len(new_checks), len(reg_checks)), flush=True)


if __name__ == '__main__':
    try:
        r.setup(Path(sys.argv[1]))
        qualify()
    finally:
        r.cleanup()
