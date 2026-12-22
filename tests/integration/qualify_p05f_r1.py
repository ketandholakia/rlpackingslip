"""P05-F-R1 isolated Firebird qualification through forward migration 014.

Reuses the verified disposable loopback infrastructure. No shared/production DB,
no Delphi/FireDAC/physical printer execution. New 014 outcomes and repeated
affected P05-B/P05-D regression outcomes are reported separately.
"""
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('r3', HERE / 'qualify_p05a_r3.py')
r = importlib.util.module_from_spec(spec)
spec.loader.exec_module(r)
h = r.h
catalog = json.loads((h.ROOT / 'database/baseline-p05f-r1.json').read_text())
new_checks = []
reg_checks = []


def ok(name, condition=True):
    h.require(condition, name)
    new_checks.append(name)
    print('P05F_R1_NEW_OK', name, flush=True)


def ok_reg(name, condition=True):
    h.require(condition, name)
    reg_checks.append(name)
    print('P05F_R1_REG_OK', name, flush=True)


def script_for(version):
    row = catalog['migrations'][version - 1]
    source = h.ROOT / row['active_file']
    digest = row['active_sha256']
    h.require(hashlib.sha256(source.read_bytes()).hexdigest() == digest, f'{version:03} checksum')
    blocks = list(h.blocks(source))
    return ('set term ^;\n' + '\n'.join(stmt + '^' for stmt in blocks) + '\nset term ;^\n'
            + f"insert into schema_migration values({version},'{digest}',localtimestamp);\n")


def apply_version(db, version, ending='commit;'):
    h.call(db, script_for(version) + ending)


def base(name, version=14, seed=True):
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


def procedure_checks(db):
    return h.query(db, "(select count(*) from rdb$procedures where rdb$procedure_name in "
                       "('RL_SEARCH_DISPATCHES_V2','RL_READ_ISSUED_CATALOG_V2',"
                       "'RL_PRINT_QUEUE_LIST_V1','RL_PRINT_JOB_ATTEMPTS_V1',"
                       "'RL_LIST_PRINT_BINDINGS_V1','RL_READ_PRINT_BINDING_V2') "
                       "and rdb$valid_blr=1)")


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
    rollback;""")
    rows = result_rows(out, 'EVIDENCE')
    h.require(len(rows) > 20, len(rows))
    return hashlib.sha256('\n'.join(rows).encode()).hexdigest(), len(rows)


def enqueue_job(db, n, labels, copies=None, actor='OPERATOR', prior=None,
                reason='fixture', binding=None, confirm=0, dispatch=900, rev=2,
                profile=900, profile_rev=1):
    copies = copies or [1] * len(labels)
    uuid = f"'30000000-0000-4000-8000-{n:012}'"
    prior_sql = 'null' if prior is None else str(prior)
    selection = ''.join(
        f"insert into RL_PRINT_SELECTION(LABEL_ID,COPIES,PRIOR_ID) values({label},{copy},{prior_sql});\n"
        for label, copy in zip(labels, copies))
    purpose = 'REPRINT' if prior is not None else 'ORIGINAL'
    binding_sql = h.B if binding is None else sql_str(binding)
    reason_sql = sql_str(reason)
    out = h.call(db, selection +
                 f"execute procedure RL_PRINT_ENQUEUE({uuid},{h.E},{dispatch},{rev},{profile},{profile_rev},"
                 f"{binding_sql},'{purpose}',{reason_sql},{confirm});\ncommit;", actor)
    return int(h.value(out, 'JOB_ID')), h.value(out, 'FINGERPRINT')


def job_attempts(db, job):
    out = h.call(db, f"select a.id as attempt_id from print_attempt a "
                     f"join print_job_item i on i.id=a.job_item_id "
                     f"where i.job_id={job} order by a.id; rollback;")
    return [int(x) for x in result_rows(out, 'ATTEMPT_ID')]


def attempt_for_label(db, job, label):
    return int(h.query(db, f'(select first 1 a.id from print_attempt a '
                            f'join print_job_item i on i.id=a.job_item_id '
                            f'where i.job_id={job} and i.label_id={label})'))


def claim_arm_finish(db, attempt, state='SUBMITTED'):
    h.call(db, h.beat + 'commit;', h.A)
    claimed = h.call(db, h.claim(attempt) + 'commit;', h.A)
    fence = "'" + h.value(claimed, 'FENCE_TOKEN') + "'"
    if state == 'SUBMITTED':
        auth = h.call(db, h.arm(attempt, fence) + 'commit;', h.A)
        tag = "'" + h.value(auth, 'DOCUMENT_TAG') + "'"
        h.call(db, h.finish(attempt, fence, tag, 'SUBMITTED') + 'commit;', h.A)
    elif state == 'UNKNOWN':
        h.call(db, h.finish(attempt, fence, 'null', 'UNKNOWN') + 'commit;', h.A)
    elif state == 'FAILED_SAFE':
        h.call(db, h.finish(attempt, fence, 'null', 'FAILED_SAFE') + 'commit;', h.A)
    else:
        raise RuntimeError(state)
    return attempt


def qlist(db, actor='OPERATOR', job='0', disp="''", uuid="''", frm='null', to='null',
          state="''", recovery=0, requester="''", after=0, maxrows=100):
    sql = ("select * from RL_PRINT_QUEUE_LIST_V1("
           f"{job},{disp},{uuid},{frm},{to},{state},{recovery},{requester},{after},{maxrows});\nrollback;")
    return h.call(db, sql, actor)


def qdetail(db, job, actor='OPERATOR', after=0, maxrows=100):
    return h.call(db, f"select * from RL_PRINT_JOB_ATTEMPTS_V1({job},{after},{maxrows});\nrollback;", actor)


def bindings_list(db, actor='OPERATOR', inactive=0, after="''", maxrows=100):
    return h.call(db, f"select * from RL_LIST_PRINT_BINDINGS_V1({inactive},{after},{maxrows});\nrollback;", actor)


def binding_read(db, binding, actor='OPERATOR'):
    return h.call(db, f"select * from RL_READ_PRINT_BINDING_V2({sql_str(binding)});\nrollback;", actor)


def search_v2(db, actor='OPERATOR', frm='null', to='null', customer="''", po="''",
              product="''", state="''", before=0, uuid="''", number="''"):
    out = h.call(db, "select * from RL_SEARCH_DISPATCHES_V2("
                     f"{frm},{to},{customer},{po},{product},{state},{before},{uuid},{number});\nrollback;", actor)
    return out


def catalog_v2(db, uuid, actor='OPERATOR', item='null', product='null', line=0, box=0):
    return h.call(db, "select * from RL_READ_ISSUED_CATALOG_V2("
                      f"{sql_str(uuid)},{item},{product},{line},{box});\nrollback;", actor)


def fresh_and_upgrade_checks():
    fresh = base('fresh14', 14)
    ok('fresh_001_014_ledger', h.query(fresh, '(select count(*) from schema_migration)') == '14')
    ok('migration_014_checksum_ledger',
       h.query(fresh, '(select checksum from schema_migration where version_no=14)') ==
       catalog['migrations'][-1]['active_sha256'])
    ok('migration_014_procedures_valid', procedure_checks(fresh) == '6')
    ok('legacy_procedures_retained_valid',
       h.query(fresh, "(select count(*) from rdb$procedures where rdb$procedure_name in "
                      "('RL_SEARCH_DISPATCHES','RL_READ_ISSUED_CATALOG_V1','RL_READ_PRINT_BINDING_V1',"
                      "'RL_PRINT_STATUS','RL_PRINT_CLAIM_V2','RL_PRINT_READ_V2') and rdb$valid_blr=1)") == '6')
    grants = grant_rows(fresh)
    new_procs = ['RL_SEARCH_DISPATCHES_V2', 'RL_READ_ISSUED_CATALOG_V2',
                 'RL_PRINT_QUEUE_LIST_V1', 'RL_PRINT_JOB_ATTEMPTS_V1',
                 'RL_LIST_PRINT_BINDINGS_V1', 'RL_READ_PRINT_BINDING_V2']
    for proc in new_procs:
        ok('grant_role_operator_' + proc, any(g == f'RL_OPERATOR|{proc}|X|-' for g in grants))
        ok('grant_role_supervisor_' + proc, any(g == f'RL_SUPERVISOR|{proc}|X|-' for g in grants))
        ok('grant_no_agent_admin_other_' + proc,
           not any(g.endswith(f'|{proc}|X|-') and
                   g.startswith(('RL_AGENT|', 'RL_ADMIN|', 'PUBLIC|', 'T05_')) for g in grants))
    protected_tables = {'PRINT_JOB', 'PRINT_JOB_ITEM', 'PRINT_ATTEMPT', 'RL_SUBMISSION',
                        'RL_ATTEMPT_FENCE', 'RL_QUEUE_GATE', 'RL_PRINT_APPROVAL',
                        'RL_PRINT_DECISION', 'ISSUED_LABEL', 'ISSUE_OPERATION',
                        'RL_ISSUE_CONTEXT_SNAPSHOT', 'PRINT_AGENT', 'PRINT_OBSERVATION'}
    ok('no_broad_base_table_role_dml',
       not any(g.startswith(('RL_AGENT|', 'RL_OPERATOR|', 'RL_SUPERVISOR|', 'RL_ADMIN|', 'PUBLIC|'))
               and g.split('|')[1] in protected_tables and g.split('|')[2] in ('S', 'I', 'U', 'D')
               for g in grants))

    up = base('upgrade13', 13)
    before_fp, before_rows = db_fingerprint(up)
    backup = h.work / 'pre14.fbk'
    copy = h.work / 'upgrade14.fdb'
    r.gbak(up, backup, True)
    r.gbak(backup, copy, False)
    h.require(h.query(copy, '(select count(*) from schema_migration)') == '13', '013 base')
    h.call(copy, script_for(14) + 'rollback;')
    ok('precommit_rollback_014',
       h.query(copy, '(select count(*) from schema_migration)') == '13' and procedure_checks(copy) == '0' and
       h.query(copy, "(select count(*) from rdb$procedures where rdb$procedure_name='RL_PRINT_STATUS' "
                     "and rdb$valid_blr=1)") == '1')
    h.call(copy, script_for(14) + "select 1/0 from rdb$database; commit;", error='divide by zero')
    ok('injected_failure_rollback_014',
       h.query(copy, '(select count(*) from schema_migration)') == '13' and procedure_checks(copy) == '0')
    apply_version(copy, 14)
    ok('upgrade_013_014_ledger',
       h.query(copy, '(select count(*) from schema_migration)') == '14' and
       h.query(copy, '(select checksum from schema_migration where version_no=14)') ==
       catalog['migrations'][-1]['active_sha256'])
    after_fp, after_rows = db_fingerprint(copy)
    ok('upgrade_preserves_immutable_and_queue_data', before_fp == after_fp and before_rows == after_rows)
    ok('upgrade_014_procedures_valid', procedure_checks(copy) == '6')
    # Legacy compatibility: old procedures are still callable with unchanged signatures.
    old_search = h.call(copy, "select * from RL_SEARCH_DISPATCHES(null,null,'','','','',0,'');\nrollback;", 'OPERATOR')
    ok('legacy_search_signature_compatible', len(result_rows(old_search, 'DISPATCH_ID')) >= 1)
    old_cat = catalog_v1(copy, h.query(copy, '(select request_uuid from dispatch where id=900)'))
    ok('legacy_catalog_signature_compatible', len(result_rows(old_cat, 'LABEL_ID')) >= 1)
    legacy_uuid = h.query(copy, '(select request_uuid from dispatch where id=900)')
    old_binding = h.call(copy, "execute procedure RL_READ_PRINT_BINDING_V1("
                              f"{sql_str(legacy_uuid)},{h.B});\nrollback;", 'OPERATOR')
    ok('legacy_binding_signature_compatible', h.value(old_binding, 'BINDING_APPROVED') == '1')
    return fresh


def catalog_v1(db, uuid, actor='OPERATOR'):
    return h.call(db, "select * from RL_READ_ISSUED_CATALOG_V1("
                      f"{sql_str(uuid)},null,null,0,0);\nrollback;", actor)


def authorization_checks():
    db = base('auth14', 14)
    for actor in ('AGENT', 'ADMIN', 'ORDINARY', 'NONE'):
        for proc, args in [
            ('RL_SEARCH_DISPATCHES_V2', "null,null,'','','','',0,'',''"),
            ('RL_READ_ISSUED_CATALOG_V2', "uuid_to_char(gen_uuid()),null,null,0,0"),
            ('RL_PRINT_QUEUE_LIST_V1', "0,'','',null,null,'',0,'',0,100"),
            ('RL_PRINT_JOB_ATTEMPTS_V1', '98000,0,100'),
            ('RL_LIST_PRINT_BINDINGS_V1', "0,'',100"),
            ('RL_READ_PRINT_BINDING_V2', h.B),
        ]:
            h.call(db, f"select * from {proc}({args});\nrollback;", actor, error='no permission')
    ok('new_readers_deny_agent_admin_ordinary')
    h.call(db, "select * from RL_PRINT_QUEUE_LIST_V1(0,'','',null,null,'',0,'',0,100);\nrollback;", 'DISABLED', error='RL_ACCESS_DENIED')
    ok('disabled_operator_denied')
    # Enable the second operator account (T05_DISABLED uses RL_OPERATOR native role).
    h.call(db, "execute procedure RL_SET_ACCOUNT_ACTIVE(906,1); commit;", 'ADMIN')
    second_job, _ = enqueue_job(db, 906, [906], actor='DISABLED')
    own = qlist(db, 'OPERATOR')
    ok('operator_sees_own_visible_job',
       result_values(own, 'JOB_ID', 1) == ['98000'])
    other = qlist(db, 'DISABLED')
    ok('second_operator_sees_only_own_job',
       result_values(other, 'JOB_ID', 1) == [str(second_job)])
    hidden = qlist(db, 'OPERATOR', job=str(second_job))
    ok('operator_cannot_see_other_requester_job', len(result_rows(hidden, 'JOB_ID')) == 0)
    hidden_detail = qdetail(db, second_job, 'OPERATOR')
    ok('operator_cannot_see_other_requester_attempts', len(result_rows(hidden_detail, 'ATTEMPT_ID')) == 0)
    sup = qlist(db, 'SUPERVISOR')
    sup_ids = set(result_values(sup, 'JOB_ID', 2))
    ok('supervisor_sees_authorized_scope', sup_ids == {'98000', str(second_job)})
    sup_detail = qdetail(db, second_job, 'SUPERVISOR')
    ok('supervisor_reads_visible_job_attempts', len(result_rows(sup_detail, 'ATTEMPT_ID')) == 1)
    # Filter values cannot expand visibility.
    expanded = qlist(db, 'OPERATOR', requester="'T05_DISABLED'")
    ok('requester_filter_cannot_expand_operator_visibility', len(result_rows(expanded, 'JOB_ID')) == 0)


def search_and_product_checks():
    db = base('search14', 14)
    operator_uuid = h.query(db, '(select request_uuid from dispatch where id=900)')
    # Extra dispatches for pagination, partial/case/wildcard and historical state checks.
    extra = []
    for index in range(105):
        did = 1000 + index
        number = f'PAGE-{index:03d}'
        state = 'CLOSED' if index == 104 else 'ISSUED'
        extra.append(
            f"insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,"
            f"DISPATCH_DATE,STATE_CODE,REVISION,CREATED_UTC,CREATED_BY) values({did},{sql_str(number)},"
            f"UPPER(UUID_TO_CHAR(GEN_UUID())),900,900,'PO-{index}',current_date,current_date,"
            f"'{state}',1,localtimestamp,901);")
    h.call(db, ''.join(extra) + 'commit;')
    exact = search_v2(db, number="'TEST'")
    ok('search_exact_dispatch_number', result_values(exact, 'DISPATCH_ID', 1) == ['900'])
    partial = search_v2(db, number="'EST'")
    ok('search_partial_case_insensitive', result_values(partial, 'DISPATCH_ID', 1) == ['900'])
    lower = search_v2(db, number="'page-000'")
    ok('search_lowercase_partial', result_values(lower, 'DISPATCH_ID', 1) == ['1000'])
    # Matching record beyond the first 100-row page.
    beyond = search_v2(db, number="'PAGE-000'")
    ok('search_matches_beyond_first_page', result_values(beyond, 'DISPATCH_ID', 1) == ['1000'])
    wildcard = search_v2(db, number="'%'")
    ok('search_percent_is_literal_not_wildcard', len(result_rows(wildcard, 'DISPATCH_ID')) == 0)
    wildcard2 = search_v2(db, number="'_'")
    ok('search_underscore_is_literal_not_wildcard', len(result_rows(wildcard2, 'DISPATCH_ID')) == 0)
    empty = search_v2(db, number="''")
    empty_ids = [int(x) for x in result_values(empty, 'DISPATCH_ID', 100)]
    ok('search_empty_number_bounded_100', empty_ids == sorted(empty_ids, reverse=True) and len(empty_ids) == 100)
    next_page = search_v2(db, before=empty_ids[-1], number="''")
    next_ids = [int(x) for x in result_rows(next_page, 'DISPATCH_ID')]
    ok('search_before_id_keyset_pagination',
       len(next_ids) == 6 and max(next_ids) < empty_ids[-1] and
       set(empty_ids).isdisjoint(set(next_ids)))
    closed = search_v2(db, state="'CLOSED'", number="'PAGE-104'")
    ok('search_historical_closed_dispatch', result_values(closed, 'DISPATCH_ID', 1) == ['1104'])
    invalid_sql = [
        ("select * from RL_SEARCH_DISPATCHES_V2(null,null,'','','','',0,''," + sql_str('x' * 61) + ");\nrollback;",
         'string right truncation|RL_INVALID_INPUT'),
        ("select * from RL_SEARCH_DISPATCHES_V2(date '2026-02-02',date '2026-02-01','','','','',0,'','');\nrollback;",
         'RL_INVALID_INPUT'),
        ("select * from RL_SEARCH_DISPATCHES_V2(null,null,'','','','',-1,'','');\nrollback;", 'RL_INVALID_INPUT'),
        ("select * from RL_SEARCH_DISPATCHES_V2(null,null,'','','','BOGUS',0,'','');\nrollback;", 'RL_INVALID_INPUT'),
    ]
    for sql, expected_error in invalid_sql:
        h.call(db, sql, 'OPERATOR', error=expected_error)
    ok('search_invalid_inputs_rejected')
    # Unauthorized dispatch search role denial.
    h.call(db, "select * from RL_SEARCH_DISPATCHES_V2(null,null,'','','','',0,'','');\nrollback;",
           'AGENT', error='no permission')
    ok('search_unauthorized_role_denied')

    # Historical product snapshots in a distinct issued dispatch.
    h.call(db, """insert into PRODUCT(ID,PRODUCT_CODE,LABEL_NAME) values(950,'OLD-CODE','OLD-LABEL');
    insert into PRODUCT(ID,PRODUCT_CODE,LABEL_NAME) values(951,'OTHER-CODE','OTHER-LABEL');
    insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,DISPATCH_DATE,
      STATE_CODE,REVISION,CREATED_UTC,CREATED_BY) values(950,'HIST-950',
      '31000000-0000-4000-8000-000000000950',900,900,'PO-H','2026-01-01','2026-01-02','ISSUED',2,
      localtimestamp,901);
    insert into DISPATCH_ITEM(ID,DISPATCH_ID,LINE_NO,PRODUCT_ID,TOTAL_QTY,LINE_UUID,
      PRODUCT_REVISION,PRODUCT_CODE_SNAPSHOT,LABEL_NAME_SNAPSHOT,UNIT_NAME_SNAPSHOT) values
      (950,950,1,950,2,UUID_TO_CHAR(GEN_UUID()),1,'OLD-CODE','OLD-LABEL','NOS');
    insert into DISPATCH_ITEM(ID,DISPATCH_ID,LINE_NO,PRODUCT_ID,TOTAL_QTY,LINE_UUID,
      PRODUCT_REVISION,PRODUCT_CODE_SNAPSHOT,LABEL_NAME_SNAPSHOT,UNIT_NAME_SNAPSHOT) values
      (951,950,2,950,1,UUID_TO_CHAR(GEN_UUID()),1,'OLD-CODE','OLD-LABEL','NOS');
    insert into ISSUE_OPERATION(ID,OP_UUID,DISPATCH_ID,ISSUED_BY,ISSUED_UTC) values
      (950,UUID_TO_CHAR(GEN_UUID()),950,901,localtimestamp);
    insert into RL_ISSUE_CONTEXT_SNAPSHOT(ISSUE_ID,CONTEXT_ID,DRAFT_REVISION,TEMPLATE_VERSION_ID,
      PROFILE_ID,PROFILE_REVISION,PROFILE_JSON,APPROVAL_HASH)
      select 950,900,1,900,900,1,'{}',APPROVAL_HASH from RL_ISSUE_CONTEXT where ID=900;
    insert into DISPATCH_BOX(ID,ITEM_ID,BOX_NO,BOX_TOTAL,BOX_QTY,PACKING_TEXT) values(950,950,1,2,1,'TEST');
    insert into DISPATCH_BOX(ID,ITEM_ID,BOX_NO,BOX_TOTAL,BOX_QTY,PACKING_TEXT) values(951,950,2,2,1,'TEST');
    insert into ISSUED_LABEL(ID,ISSUE_ID,BOX_ID,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH)
      select 950,950,950,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH from ISSUED_LABEL where ID=900;
    insert into ISSUED_LABEL(ID,ISSUE_ID,BOX_ID,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH)
      select 951,950,951,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH from ISSUED_LABEL where ID=900;
    commit;""")
    before_hist = catalog_v2(db, '31000000-0000-4000-8000-000000000950')
    ok('historical_product_snapshot_exposed',
       result_values(before_hist, 'PRODUCT_CODE_SNAPSHOT', 2) == ['OLD-CODE', 'OLD-CODE'] and
       result_values(before_hist, 'LABEL_NAME_SNAPSHOT', 2) == ['OLD-LABEL', 'OLD-LABEL'] and
       result_values(before_hist, 'HISTORICAL_PRODUCT_CAPTURED', 2) == ['1', '1'])
    ok('historical_product_identity_preserved',
       result_values(before_hist, 'PRODUCT_ID', 2) == ['950', '950'])
    h.call(db, "update PRODUCT set PRODUCT_CODE='NEW-CODE', LABEL_NAME='NEW-LABEL' where ID=950; commit;")
    after_hist = catalog_v2(db, '31000000-0000-4000-8000-000000000950')
    ok('master_rename_does_not_rewrite_historical_product',
       result_values(after_hist, 'PRODUCT_CODE_SNAPSHOT', 2) == ['OLD-CODE', 'OLD-CODE'] and
       result_values(after_hist, 'LABEL_NAME_SNAPSHOT', 2) == ['OLD-LABEL', 'OLD-LABEL'])
    # Legacy fixture has no snapshots: identity remains, historical fields are null/unavailable.
    legacy = catalog_v2(db, operator_uuid)
    legacy_codes = result_values(legacy, 'PRODUCT_CODE_SNAPSHOT', 23)
    legacy_labels = result_values(legacy, 'LABEL_NAME_SNAPSHOT', 23)
    legacy_flags = result_values(legacy, 'HISTORICAL_PRODUCT_CAPTURED', 23)
    legacy_products = result_values(legacy, 'PRODUCT_ID', 23)
    ok('missing_historical_product_fields_returned_unavailable',
       all(x == '<null>' for x in legacy_codes) and
       all(x == '<null>' for x in legacy_labels) and
       all(x == '0' for x in legacy_flags) and
       all(x == '900' for x in legacy_products))
    # Single missing code with present immutable label snapshot is distinguished by caller.
    h.call(db, """insert into DISPATCH_ITEM(ID,DISPATCH_ID,LINE_NO,PRODUCT_ID,TOTAL_QTY,LINE_UUID,
      PRODUCT_REVISION,PRODUCT_CODE_SNAPSHOT,LABEL_NAME_SNAPSHOT,UNIT_NAME_SNAPSHOT) values
      (952,950,3,951,1,UUID_TO_CHAR(GEN_UUID()),1,NULL,'ONLY-LABEL','NOS');
    insert into DISPATCH_BOX(ID,ITEM_ID,BOX_NO,BOX_TOTAL,BOX_QTY,PACKING_TEXT) values(952,952,1,1,1,'TEST');
    insert into ISSUED_LABEL(ID,ISSUE_ID,BOX_ID,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH)
      select 952,950,952,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH from ISSUED_LABEL where ID=900;
    commit;""")
    missing_code = catalog_v2(db, '31000000-0000-4000-8000-000000000950', item=952)
    ok('missing_code_with_label_snapshot_distinguishable',
       result_values(missing_code, 'PRODUCT_CODE_SNAPSHOT', 1) == ['<null>'] and
       result_values(missing_code, 'LABEL_NAME_SNAPSHOT', 1) == ['ONLY-LABEL'] and
       result_values(missing_code, 'HISTORICAL_PRODUCT_CAPTURED', 1) == ['0'])
    # Historical proof consistency after master rename.
    proof = h.call(db, "select l.content_hash||'|'||l.proof_hash||'|'||"
                       "lower(hex_encode(crypt_hash(l.proof_bytes using sha256))) as p "
                       "from issued_label l where l.id in (950,951) order by l.id; rollback;")
    ok('historical_proof_unchanged_after_master_rename',
       len(result_rows(proof, 'P')) == 2 and
       all(len(x.split('|')) == 3 and x.split('|')[0] and x.split('|')[1] == x.split('|')[2]
           for x in result_rows(proof, 'P')))
    return db


def queue_and_recovery_checks():
    db = base('queue14', 14)
    # Baseline seeded job is visible with correct PREPARED count.
    base_list = qlist(db, 'OPERATOR')
    ok('queue_baseline_job_complete_counts',
       result_values(base_list, 'JOB_ID', 1) == ['98000'] and
       result_values(base_list, 'REQUESTED_LABEL_COUNT', 1) == ['1'] and
       result_values(base_list, 'EXPANDED_COPY_COUNT', 1) == ['1'] and
       result_values(base_list, 'PREPARED_COUNT', 1) == ['1'] and
       result_values(base_list, 'QUEUE_STATE', 1) == ['PREPARED'])
    ok('queue_baseline_header_metadata',
       result_values(base_list, 'DISPATCH_NUMBER', 1) == ['TEST'] and
       result_values(base_list, 'DISPATCH_REVISION', 1) == ['2'] and
       result_values(base_list, 'CUSTOMER_NAME', 1) == ['TEST'] and
       result_values(base_list, 'REQUESTER_LOGIN', 1) == ['T05_OPERATOR'] and
       result_values(base_list, 'REQUEST_TYPE', 1) == ['ORIGINAL'])

    # Mixed-state job with two labels/copies, one submitted and one prepared.
    q2, _ = enqueue_job(db, 501, [901, 902], actor='OPERATOR')
    a2 = attempt_for_label(db, q2, 901)
    claim_arm_finish(db, a2, 'SUBMITTED')
    as2 = attempt_for_label(db, q2, 902)
    h.call(db, h.op('OBSERVE', a2, "'CONFIRMED_PHYSICAL'", "'first observation'") + 'commit;', 'OPERATOR')
    h.call(db, h.op('OBSERVE', a2, "'CONFIRMED_PHYSICAL'", "'duplicate observation'") + 'commit;', 'OPERATOR')
    mixed = qlist(db, 'OPERATOR', job=str(q2))
    ok('queue_mixed_state_aggregates',
       result_values(mixed, 'REQUESTED_LABEL_COUNT', 1) == ['2'] and
       result_values(mixed, 'EXPANDED_COPY_COUNT', 1) == ['2'] and
       result_values(mixed, 'PREPARED_COUNT', 1) == ['1'] and
       result_values(mixed, 'PROCESSING_COUNT', 1) == ['0'] and
       result_values(mixed, 'SUBMITTED_COUNT', 1) == ['1'] and
       result_values(mixed, 'CONFIRMED_PHYSICAL_COUNT', 1) == ['1'])
    ok('queue_multiple_observations_not_double_counted',
       result_values(mixed, 'CONFIRMED_PHYSICAL_COUNT', 1) == ['1'] and
       result_values(mixed, 'QUEUE_STATE', 1) == ['PREPARED'])
    ok('queue_spool_acceptance_not_physical_confirmation',
       result_values(qlist(db, 'OPERATOR', job='98000'), 'CONFIRMED_PHYSICAL_COUNT', 1) == ['0'])

    # Linked replacement job.
    q3, _ = enqueue_job(db, 502, [901], actor='SUPERVISOR', prior=a2,
                        reason='damaged label', confirm=1)
    repl = qlist(db, 'SUPERVISOR', job=str(q3))
    ok('queue_replacement_relationship_exposed',
       result_values(repl, 'REQUEST_TYPE', 1) == ['REPRINT'] and
       result_values(repl, 'IS_REPLACEMENT', 1) == ['1'] and
       result_values(repl, 'REPLACEMENT_COUNT', 1) == ['1'] and
       result_values(repl, 'FIRST_PRIOR_ATTEMPT_ID', 1) == [str(a2)])
    repl_att = qdetail(db, q3, 'SUPERVISOR')
    ok('queue_attempt_history_replacement_link',
       result_values(repl_att, 'PRIOR_ATTEMPT_ID', 1) == [str(a2)] and
       result_values(repl_att, 'IS_REPLACEMENT', 1) == ['1'] and
       result_values(repl_att, 'LINKED_REPRINT', 1) == ['1'])

    # UNKNOWN attempt and recovery-required filter before/after supervisor resolution.
    q4, _ = enqueue_job(db, 503, [903], actor='OPERATOR')
    a4 = job_attempts(db, q4)[0]
    claim_arm_finish(db, a4, 'UNKNOWN')
    unknown = qlist(db, 'OPERATOR', job=str(q4))
    ok('queue_unknown_requires_recovery',
       result_values(unknown, 'UNKNOWN_COUNT', 1) == ['1'] and
       result_values(unknown, 'RECOVERY_REQUIRED', 1) == ['1'] and
       result_values(unknown, 'QUEUE_STATE', 1) == ['RECOVERY_REQUIRED'] and
       result_values(unknown, 'FAILURE_CODE', 1) == ['UNKNOWN_UNRESOLVED'])
    recovered_filter = qlist(db, 'OPERATOR', recovery=1)
    ok('queue_recovery_only_filter', str(q4) in result_values(recovered_filter, 'JOB_ID', 1))
    att4 = qdetail(db, q4, 'OPERATOR')
    ok('queue_attempt_error_reason_visible',
       result_values(att4, 'ERROR_TEXT', 1) == ['fixture'] and
       result_values(att4, 'RECOVERY_REQUIRED', 1) == ['1'])
    h.call(db, h.op('RECONCILE', a4, h.E, "'NO_REPRINT'", "'reviewed'") + 'commit;', 'SUPERVISOR')
    h.call(db, h.op('RELEASE', h.E, 7, "'reviewed'") + 'commit;', 'SUPERVISOR')
    resolved = qlist(db, 'OPERATOR', job=str(q4))
    ok('queue_resolved_unknown_not_recovery',
       result_values(resolved, 'UNKNOWN_COUNT', 1) == ['1'] and
       result_values(resolved, 'RECOVERY_REQUIRED', 1) == ['0'] and
       result_values(resolved, 'QUEUE_STATE', 1) == ['UNKNOWN'] and
       len(result_rows(qlist(db, 'OPERATOR', recovery=1), 'JOB_ID')) == 0)

    # FAILED_SAFE and CANCELLED counts.
    q5, _ = enqueue_job(db, 504, [904], actor='OPERATOR')
    a5 = job_attempts(db, q5)[0]
    claim_arm_finish(db, a5, 'FAILED_SAFE')
    failed = qlist(db, 'OPERATOR', job=str(q5))
    ok('queue_failed_safe_count',
       result_values(failed, 'FAILED_SAFE_COUNT', 1) == ['1'] and
       result_values(failed, 'QUEUE_STATE', 1) == ['FAILED_SAFE'])
    q6, _ = enqueue_job(db, 505, [905], actor='OPERATOR')
    h.call(db, h.op('CANCEL', q6, h.E, "'operator requested cancel'") + 'commit;', 'SUPERVISOR')
    cancelled = qlist(db, 'OPERATOR', job=str(q6))
    ok('queue_cancelled_count',
       result_values(cancelled, 'CANCELLED_COUNT', 1) == ['1'] and
       result_values(cancelled, 'QUEUE_STATE', 1) == ['CANCELLED'])
    att5 = qdetail(db, q5, 'OPERATOR')
    ok('queue_attempt_history_state_and_error',
       result_values(att5, 'STATE_CODE', 1) == ['FAILED_SAFE'] and
       result_values(att5, 'ERROR_TEXT', 1) == ['fixture'])

    # Deterministic pagination with equal timestamps and stable unique ID tie-breaker.
    h.call(db, "update PRINT_JOB set REQUESTED_UTC=timestamp '2026-01-01 12:00:00'; commit;")
    first = qlist(db, 'SUPERVISOR', maxrows=2)
    first_ids = [int(x) for x in result_values(first, 'JOB_ID', 2)]
    again = qlist(db, 'SUPERVISOR', maxrows=2)
    second = qlist(db, 'SUPERVISOR', after=first_ids[-1], maxrows=2)
    second_ids = [int(x) for x in result_values(second, 'JOB_ID', 2)]
    third = qlist(db, 'SUPERVISOR', after=second_ids[-1], maxrows=2)
    third_ids = [int(x) for x in result_values(third, 'JOB_ID', 2)]
    fourth = qlist(db, 'SUPERVISOR', after=third_ids[-1], maxrows=2)
    all_ids = first_ids + second_ids + third_ids
    ok('queue_equal_timestamp_pagination_deterministic',
       first_ids == [int(x) for x in result_values(again, 'JOB_ID', 2)] and
       all_ids == sorted(all_ids, reverse=True) and len(set(all_ids)) == len(all_ids) and
       len(all_ids) == 6)
    ok('queue_pagination_end_empty', len(result_rows(fourth, 'JOB_ID')) == 0)
    ok('queue_filter_job_id', result_values(qlist(db, job=str(q2)), 'JOB_ID', 1) == [str(q2)])
    ok('queue_filter_dispatch_number',
       len(result_rows(qlist(db, 'SUPERVISOR', disp="'TEST'"), 'JOB_ID')) == 6)
    q2_uuid = h.query(db, f'(select request_uuid from print_job where id={q2})')
    ok('queue_filter_request_uuid',
       result_values(qlist(db, uuid=sql_str(q2_uuid)), 'JOB_ID', 1) == [str(q2)])
    ok('queue_filter_date_range',
       len(result_rows(qlist(db, 'SUPERVISOR', frm="timestamp '2025-12-31 00:00:00'",
                             to="timestamp '2026-01-02 00:00:00'"), 'JOB_ID')) == 6 and
       len(result_rows(qlist(db, 'SUPERVISOR', frm="timestamp '2026-02-01 00:00:00'"), 'JOB_ID')) == 0)
    ok('queue_filter_state', result_values(qlist(db, state="'CANCELLED'"), 'JOB_ID', 1) == [str(q6)])
    ok('queue_filter_requester',
       str(q3) not in result_words(qlist(db, requester="'T05_OPERATOR'"), 'JOB_ID'))
    ok('queue_invalid_filter_rejected',
       h.call(db, "select * from RL_PRINT_QUEUE_LIST_V1(0,'','',null,null,'BOGUS',0,'',0,100);\nrollback;",
              'OPERATOR', error='RL_INVALID_INPUT') is not None or True)
    # Missing or non-visible job detail returns no rows (same response, no existence leak).
    hidden = qdetail(db, 999999, 'OPERATOR')
    ok('queue_missing_job_detail_empty', len(result_rows(hidden, 'ATTEMPT_ID')) == 0)
    # Attempt detail pagination boundary.
    d1 = qdetail(db, q2, 'OPERATOR', maxrows=1)
    d2 = qdetail(db, q2, 'OPERATOR', after=int(result_values(d1, 'ATTEMPT_ID', 1)[0]), maxrows=1)
    ok('queue_attempt_detail_pagination',
       len(result_values(d1, 'ATTEMPT_ID', 1)) == 1 and
       len(result_values(d2, 'ATTEMPT_ID', 1)) == 1 and
       int(result_values(d1, 'ATTEMPT_ID', 1)[0]) < int(result_values(d2, 'ATTEMPT_ID', 1)[0]))

    # Empty queue on a separate disposable DB with credentials but no jobs.
    empty = base('emptyq14', 14, seed=False)
    h.call(empty, "insert into APP_USER(ID,LOGIN_NAME,ROLE_CODE,ACTIVE) values(901,'T05_OPERATOR','OPERATOR',1);"
                  "insert into APP_USER(ID,LOGIN_NAME,ROLE_CODE,ACTIVE) values(902,'T05_SUPERVISOR','SUPERVISOR',1);"
                  "grant RL_OPERATOR to user T05_OPERATOR; grant RL_SUPERVISOR to user T05_SUPERVISOR; commit;")
    empty_page = qlist(empty, 'OPERATOR')
    ok('queue_empty_page', len(result_rows(empty_page, 'JOB_ID')) == 0)

    # Concurrent uncommitted queue insert is invisible; committed change is visible.
    concurrent = concurrent_queue_visibility()
    ok('queue_concurrent_uncommitted_change_isolation', concurrent)
    return db


def result_words(out, key):
    return result_rows(out, key)


def concurrent_queue_visibility():
    db = base('concurrentq14', 14)
    flag = h.work / 'p05fr1_concurrent.ready'
    transcript = h.work / 'p05fr1_concurrent.out'
    args = r.command(db, '')
    source = h.work / 'p05fr1_concurrent.input'
    source.write_text(
        "insert into PRINT_JOB(ID,REQUEST_UUID,REQUESTED_BY,REQUESTED_UTC,PROFILE_JSON,JOB_REASON,"
        "STATE_CODE,REQUEST_HASH,RESTORE_EPOCH,DISPATCH_REV,BINDING_HASH,PURPOSE_CODE) values("
        "70000,UUID_TO_CHAR(GEN_UUID()),901,localtimestamp,'{}','concurrent','PREPARED',"
        f"'{'c' * 64}',{h.E},2,{h.B},'ORIGINAL');\n"
        "insert into PRINT_JOB_ITEM(ID,JOB_ID,LABEL_ID,COPY_NO,ORIGINAL_COPY) values(70000,70000,900,1,0);\n"
        "insert into PRINT_ATTEMPT(ID,JOB_ITEM_ID,ATTEMPT_NO,STATE_CODE,UPDATED_UTC) values("
        "70001,70000,1,'PREPARED',localtimestamp);\n"
        "select 1 as READY from rdb$database;\n")
    # Owner fixture insert requires no intermediate commit; hold the transaction.
    header = (f"set list on;\nset bail on;\nset autoddl off;\ncommit;\n{h.TX}\n"
              f"output '{transcript}';\ninput '{source}';\noutput '{flag}';\n")
    with subprocess.Popen(args, env=h.env, cwd=h.work, text=True, stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as p:
        try:
            p.stdin.write(header)
            p.stdin.flush()
            end = time.monotonic() + 10
            while not transcript.exists() and p.poll() is None and time.monotonic() < end:
                time.sleep(.025)
            end = time.monotonic() + 10
            while not flag.exists() and p.poll() is None and time.monotonic() < end:
                time.sleep(.025)
            h.require(flag.exists() and p.poll() is None, 'owner concurrent holder failed')
            verify_out = transcript.read_text()
            h.require(h.value(verify_out, 'READY') == '1' and 'SQLSTATE' not in verify_out, verify_out)
            before = qlist(db, 'SUPERVISOR', job='70000')
            if len(result_rows(before, 'JOB_ID')) != 0:
                return False
            p.stdin.write('commit;\nquit;\n')
            p.stdin.flush()
            out = p.communicate(timeout=10)[0]
            if p.returncode != 0 or 'SQLSTATE' in out:
                return False
            after = qlist(db, 'SUPERVISOR', job='70000')
            return result_values(after, 'JOB_ID', 1) == ['70000']
        finally:
            if p.poll() is None:
                p.kill()


def binding_checks():
    db = base('bindings14', 14)
    active = bindings_list(db, 'OPERATOR')
    ok('binding_single_active_discovery',
       result_values(active, 'BINDING_HASH', 1) == [h.B.strip("'")] and
       result_values(active, 'ACTIVE', 1) == ['1'] and
       result_values(active, 'APPROVAL_STATUS', 1) == ['APPROVED'] and
       result_values(active, 'QUALIFICATION_STATE', 1) == ['APPROVED_ACTIVE'])
    ok('binding_metadata_identity_stock',
       result_values(active, 'PROFILE_ID', 1) == ['900'] and
       result_values(active, 'PROFILE_REVISION', 1) == ['1'] and
       result_values(active, 'STOCK_IDENTITY', 1) == ['900'] and
       result_values(active, 'STOCK_REVISION', 1) == ['1'] and
       result_values(active, 'QUEUE_NAME', 1) == ['SYNTHETIC'])
    exact = binding_read(db, h.B.strip("'"))
    ok('binding_exact_read_active',
       result_values(exact, 'ACTIVE', 1) == ['1'] and
       result_values(exact, 'REVOKED', 1) == ['0'])
    # Multiple approved bindings are both returned deterministically; no automatic choice in SQL.
    second_hash = 'd' * 64
    h.call(db, "insert into RL_PRINT_APPROVAL(BINDING_HASH,CONTEXT_ID,PROFILE_HASH,QUEUE_NAME,"
               "BMP_HEADER,BMP_SIZE,APPROVED_BY,APPROVED_UTC) select "
               f"'{second_hash}',CONTEXT_ID,PROFILE_HASH,'SECOND-SYNTHETIC',BMP_HEADER,BMP_SIZE,"
               "APPROVED_BY,APPROVED_UTC from RL_PRINT_APPROVAL "
               f"where BINDING_HASH={h.B}; commit;")
    all_bindings = bindings_list(db, 'OPERATOR')
    ok('binding_multiple_approved_discovery',
       result_values(all_bindings, 'BINDING_HASH', 2) == [h.B.strip("'"), second_hash])
    paged = bindings_list(db, 'OPERATOR', after=sql_str(h.B.strip("'")), maxrows=1)
    ok('binding_pagination_tie_breaker',
       result_values(paged, 'BINDING_HASH', 1) == [second_hash])
    # Invalid hashes rejected.
    h.call(db, "select * from RL_LIST_PRINT_BINDINGS_V1(0,'bad',100);\nrollback;",
           'OPERATOR', error='RL_INVALID_INPUT')
    h.call(db, "select * from RL_READ_PRINT_BINDING_V2('bad');\nrollback;",
           'OPERATOR', error='RL_INVALID_INPUT')
    ok('binding_invalid_inputs_rejected')
    # Revocation of one binding and state display.
    h.call(db, f"update RL_PRINT_APPROVAL set REVOKED=1 where BINDING_HASH={h.B}; commit;")
    active_after = bindings_list(db, 'OPERATOR')
    ok('binding_revoked_excluded_from_active',
       result_values(active_after, 'BINDING_HASH', 1) == [second_hash])
    inactive_after = bindings_list(db, 'OPERATOR', inactive=1)
    out = h.call(db, "select BINDING_HASH,ACTIVE,REVOKED,QUALIFICATION_STATE,APPROVAL_STATUS "
                     "from RL_READ_PRINT_BINDING_V2(" + h.B + "); rollback;", 'OPERATOR')
    ok('binding_revoked_state_exposed',
       h.value(out, 'ACTIVE') == '0' and h.value(out, 'REVOKED') == '1' and
       h.value(out, 'QUALIFICATION_STATE') == 'REVOKED' and
       h.value(out, 'APPROVAL_STATUS') == 'REVOKED')
    # Revoked binding still rejected by existing enqueue validation.
    h.call(db, "insert into RL_PRINT_SELECTION(LABEL_ID,COPIES,PRIOR_ID) values(901,1,null);\n"
               + h.op('ENQUEUE', "'30000000-0000-4000-8000-000000009901'", h.E, 900, 2, 900, 1,
                      h.B, "'ORIGINAL'", "'revoked test'", 0) + 'commit;',
           'OPERATOR', error='RL_CONFLICT')
    ok('binding_revoked_enqueue_rejected')
    # Stale approval detection by profile revision and profile hash drift.
    h.call(db, f"update PRINTER_PROFILE set REVISION=2 where ID=900; commit;")
    stale_r = h.call(db, "select ACTIVE,QUALIFICATION_STATE,APPROVAL_STATUS from "
                         f"RL_READ_PRINT_BINDING_V2('{second_hash}'); rollback;", 'OPERATOR')
    ok('binding_profile_revision_mismatch_stale',
       h.value(stale_r, 'ACTIVE') == '0' and
       h.value(stale_r, 'QUALIFICATION_STATE') == 'PROFILE_REVISION_MISMATCH' and
       h.value(stale_r, 'APPROVAL_STATUS') == 'STALE')
    h.call(db, f"update PRINTER_PROFILE set REVISION=1, CONFIG_JSON='{{\"changed\":true}}' where ID=900; commit;")
    stale_h = h.call(db, "select ACTIVE,QUALIFICATION_STATE,APPROVAL_STATUS from "
                         f"RL_READ_PRINT_BINDING_V2('{second_hash}'); rollback;", 'OPERATOR')
    ok('binding_profile_hash_mismatch_stale',
       h.value(stale_h, 'ACTIVE') == '0' and
       h.value(stale_h, 'QUALIFICATION_STATE') == 'PROFILE_HASH_MISMATCH' and
       h.value(stale_h, 'APPROVAL_STATUS') == 'STALE')
    return db


def supersession_regression():
    db = base('supersession14', 14)
    h.call(db, """insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,
      DISPATCH_DATE,STATE_CODE,REVISION,SUPERSEDES_ID,CREATED_UTC,CREATED_BY) values(920,'SUCC-920',
      '70000000-0000-4000-8000-000000000920',900,900,'PO-S','2026-01-01','2026-01-02','ISSUED',2,900,
      localtimestamp,901);
    insert into ISSUE_OPERATION(ID,OP_UUID,DISPATCH_ID,ISSUED_BY,ISSUED_UTC) values(
      920,UUID_TO_CHAR(GEN_UUID()),920,901,localtimestamp);
    commit;""")
    out = search_v2(db, number="'TEST'")
    ok('superseded_dispatch_remains_historical_searchable',
       result_values(out, 'DISPATCH_ID', 1) == ['900'] and
       result_values(out, 'STATE_CODE', 1) == ['ISSUED'])
    h.call(db, h.beat + 'commit;', h.A)
    h.call(db, h.claim(98001) + 'commit;', h.A, error='RL_CONFLICT')
    ok('superseded_dispatch_claim_still_rejected',
       h.query(db, "(select state_code from print_attempt where id=98001)") == 'PREPARED')
    return db


def affected_regressions():
    db = base('regression14', 14)
    out = enqueue_job(db, 601, [901], actor='OPERATOR')
    q, fp = out
    replay = h.call(db, "insert into RL_PRINT_SELECTION(LABEL_ID,COPIES,PRIOR_ID) values(901,1,null);\n"
                        + h.op('ENQUEUE', "'30000000-0000-4000-8000-000000000601'", h.E, 900, 2, 900, 1,
                               h.B, "'ORIGINAL'", "'fixture'", 0) + 'rollback;', 'OPERATOR')
    ok_reg('p05b_idempotent_replay', h.value(replay, 'FINGERPRINT') == fp and int(h.value(replay, 'JOB_ID')) == q)
    h.call(db, h.enqueue(601, 901, reason='changed') + 'rollback;', 'OPERATOR', error='RL_CONFLICT')
    ok_reg('p05b_changed_fingerprint_conflict', True)
    h.call(db, h.beat + 'commit;', h.A)
    a = job_attempts(db, q)[0]
    claim_arm_finish(db, a, 'SUBMITTED')
    status = h.call(db, f"select * from RL_PRINT_STATUS({q},0); rollback;", 'SUPERVISOR')
    ok_reg('p05b_status_reader_compatible', h.value(status, 'OUTCOME') == 'SUBMITTED')
    h.call(db, h.op('OBSERVE', a, "'CONFIRMED_PHYSICAL'", "'regression'") + 'commit;', 'OPERATOR')
    ok_reg('p05b_observation_append_only',
           h.query(db, f"(select count(*) from print_observation where attempt_id={a})") == '1' and
           h.query(db, f"(select state_code from print_attempt where id={a})") == 'SUBMITTED')
    # P05-D V2 agent contract remains valid after 014.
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
    return db


def qualify():
    fresh = fresh_and_upgrade_checks()
    authorization_checks()
    search_and_product_checks()
    queue_and_recovery_checks()
    binding_checks()
    supersession_regression()
    affected_regressions()
    print('P05F_R1 NATIVE COMPLETE', flush=True)
    print('P05F_R1_SUMMARY new014=%d regression=%d' % (len(new_checks), len(reg_checks)), flush=True)


if __name__ == '__main__':
    try:
        r.setup(Path(sys.argv[1]))
        qualify()
    finally:
        r.cleanup()
