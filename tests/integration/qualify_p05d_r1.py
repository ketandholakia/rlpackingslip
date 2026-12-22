"""P05-D-R1 isolated Firebird qualification through forward migration 013.

Reuses the verified disposable loopback infrastructure. No shared/production DB,
no Delphi/FireDAC/physical printer execution. Reports new 013 outcomes and
repeated P05-B-R2/P05-C regression outcomes separately (no double counting).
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
catalog = json.loads((h.ROOT / 'database/baseline-p05d-r1.json').read_text())
new_checks = []
reg_checks = []


def ok(name, condition=True):
    h.require(condition, name)
    new_checks.append(name)
    print('P05D_R1_NEW_OK', name, flush=True)


def ok_reg(name, condition=True):
    h.require(condition, name)
    reg_checks.append(name)
    print('P05D_R1_REG_OK', name, flush=True)


def script_for(version):
    row = catalog['migrations'][version - 1]
    source = h.ROOT / row['active_file']
    digest = row['active_sha256']
    h.require(hashlib.sha256(source.read_bytes()).hexdigest() == digest, f'{version:03} checksum')
    blocks = h.blocks(source) if version >= 10 else h.blocks(source)
    return ('set term ^;\n' + '\n'.join(stmt + '^' for stmt in blocks) + '\nset term ;^\n'
            + f"insert into schema_migration values({version},'{digest}',localtimestamp);\n")


def apply_version(db, version, ending='commit;'):
    h.call(db, script_for(version) + ending)


def base(name, version=13, seed=True):
    db = r.create(name)
    h.migrate(db, 1, 9)
    r.apply_forward(db)
    for value in range(11, version + 1):
        apply_version(db, value)
    if seed:
        h.ready(db)
    return db


def state(db, attempt=98001):
    return h.query(db, f'(select state_code from print_attempt where id={attempt})')


def gate(db):
    return h.query(db, '(select on_hold from rl_queue_gate where id=1)')


def attempt_rows(out, key):
    return [m.strip() for m in re.findall(r'(?mi)^' + re.escape(key) + r'\s+(.+)$', out)]


def claim_v2_sql(attempt=98001, gen=7, epoch=None):
    return f'execute procedure RL_PRINT_CLAIM_V2({attempt},{gen},{epoch or h.E});\n'


def read_v2_sql(attempt, fence, gen=7, epoch=None):
    return f'execute procedure RL_PRINT_READ_V2({attempt},{gen},{epoch or h.E},{fence});\n'


def state_sql(attempt, gen=7, epoch=None):
    return f'execute procedure RL_PRINT_ATTEMPT_STATE({attempt},{gen},{epoch or h.E});\n'


def recovery_sql(gen=7, epoch=None, after=0, max_rows=100):
    return (f'select * from RL_PRINT_RECOVERY_LIST({gen},{epoch or h.E},{after},{max_rows});\n'
            'rollback;\n')


def add_successor(db, new_id=5101, issued=True):
    state_code = 'ISSUED' if issued else 'DRAFT'
    sql = (f"insert into DISPATCH(ID,DISPATCH_NO,REQUEST_UUID,CUSTOMER_ID,ADDRESS_ID,PO_NO,PO_DATE,"
           f"DISPATCH_DATE,STATE_CODE,REVISION,SUPERSEDES_ID,CREATED_UTC,CREATED_BY) values("
           f"{new_id},'SUCC{new_id}','70000000-0000-4000-8000-{new_id:012}',900,900,'T',"
           f"current_date,current_date,'{state_code}',{2 if issued else 1},900,localtimestamp,901);")
    if issued:
        sql += (f"insert into ISSUE_OPERATION(ID,OP_UUID,DISPATCH_ID,ISSUED_BY,ISSUED_UTC) values("
                f"{new_id},uuid_to_char(gen_uuid()),{new_id},901,localtimestamp);")
    h.call(db, sql + ' commit;')


def seed_extra_labels(db):
    h.call(db, """insert into PRODUCT(ID,PRODUCT_CODE,LABEL_NAME) values(901,'DIFFERENT','TEST');
    insert into DISPATCH_ITEM(ID,DISPATCH_ID,LINE_NO,PRODUCT_ID,TOTAL_QTY,LINE_UUID)
      values(901,900,2,900,1,uuid_to_char(gen_uuid()));
    insert into DISPATCH_ITEM(ID,DISPATCH_ID,LINE_NO,PRODUCT_ID,TOTAL_QTY,LINE_UUID)
      values(902,900,3,901,1,uuid_to_char(gen_uuid()));
    insert into DISPATCH_BOX(ID,ITEM_ID,BOX_NO,BOX_TOTAL,BOX_QTY,PACKING_TEXT)
      values(1000,901,1,1,1,'TEST');
    insert into DISPATCH_BOX(ID,ITEM_ID,BOX_NO,BOX_TOTAL,BOX_QTY,PACKING_TEXT)
      values(1001,902,1,1,1,'TEST');
    insert into ISSUED_LABEL(ID,ISSUE_ID,BOX_ID,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH)
      select 1000,ISSUE_ID,1000,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH from ISSUED_LABEL where ID=900;
    insert into ISSUED_LABEL(ID,ISSUE_ID,BOX_ID,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH)
      select 1001,ISSUE_ID,1001,TEMPLATE_VERSION_ID,SNAPSHOT_JSON,CONTENT_HASH,PROOF_BYTES,PROOF_HASH from ISSUED_LABEL where ID=900;
    commit;""")


def enqueue_labels(db, n, labels, copies=None, confirm=1):
    copies = copies or [1] * len(labels)
    uuid = f"'30000000-0000-4000-8000-{n:012}'"
    sql = ''.join(f'insert into RL_PRINT_SELECTION(LABEL_ID,COPIES,PRIOR_ID) values({label},{copy},null);\n'
                  for label, copy in zip(labels, copies))
    sql += h.op('ENQUEUE', uuid, h.E, 900, 2, 900, 1, h.B, "'ORIGINAL'", "'fixture'", confirm)
    out = h.call(db, sql + ' commit;', h.OP)
    return int(h.value(out, 'JOB_ID')), h.value(out, 'FINGERPRINT')


def job_attempts(db, job):
    out = h.call(db, f'select a.id as attempt_id from print_attempt a '
                     f'join print_job_item i on i.id=a.job_item_id '
                     f'where i.job_id={job} order by a.id; rollback;')
    return [int(x) for x in attempt_rows(out, 'ATTEMPT_ID')]


def seed_direct_attempt(db, job_id, attempt_id, label_id, owner_agent=None, generation=7,
                        attempt_state='PREPARED', arm=False, request_hash='c' * 64, binding=None):
    owner = 'null' if owner_agent is None else str(owner_agent)
    binding_sql = h.B if binding is None else "'" + binding + "'"
    fence = f"'20000000-0000-4000-8000-{attempt_id:012}'"
    sql = (
        f"insert into PRINT_JOB(ID,REQUEST_UUID,REQUESTED_BY,REQUESTED_UTC,PROFILE_JSON,JOB_REASON,"
        f"STATE_CODE,REQUEST_HASH,RESTORE_EPOCH,DISPATCH_REV,BINDING_HASH,PURPOSE_CODE) values("
        f"{job_id},uuid_to_char(gen_uuid()),901,localtimestamp,'{{}}','fixture','ATTENTION',"
        f"'{request_hash}',{h.E},2,{binding_sql},'ORIGINAL');\n"
        f"insert into PRINT_JOB_ITEM(ID,JOB_ID,LABEL_ID,COPY_NO,ORIGINAL_COPY) values("
        f"{attempt_id},{job_id},{label_id},1,0);\n"
        f"insert into PRINT_ATTEMPT(ID,JOB_ITEM_ID,ATTEMPT_NO,AGENT_ID,FENCE_TOKEN,STATE_CODE,UPDATED_UTC) "
        f"values({attempt_id},{attempt_id},1,{owner},"
        f"{fence if owner_agent is not None else 'null'},'{attempt_state}',localtimestamp);\n")
    if owner_agent is not None:
        sql += (f"insert into RL_ATTEMPT_FENCE(ATTEMPT_ID,GENERATION_NO) values({attempt_id},{generation});\n"
                f"insert into RL_SUBMISSION(ATTEMPT_ID,CLAIM_TX"
                f"{',ARM_TX,ARMED_UTC,DOC_NAME' if arm else ''}) values({attempt_id},1"
                f"{f',2,localtimestamp,\'RL-TEST-{attempt_id}\'' if arm else ''});\n")
    h.call(db, sql + 'commit;')


def db_fingerprint(db):
    out = h.call(db, """select l.id||'|'||l.content_hash||'|'||coalesce(l.proof_hash,'null')||'|'||
      coalesce(lower(hex_encode(crypt_hash(l.proof_bytes using sha256))),'null')||'|'||
      lower(hex_encode(crypt_hash(l.snapshot_json using sha256))) as evidence
      from issued_label l order by l.id;
    select j.id||'|'||trim(j.request_uuid)||'|'||trim(j.state_code)||'|'||coalesce(trim(j.restore_epoch),'null')||
      '|'||coalesce(trim(j.binding_hash),'null')||'|'||coalesce(j.dispatch_rev,0) as evidence
      from print_job j order by j.id;
    select a.id||'|'||trim(a.state_code)||'|'||coalesce(a.agent_id,0)||'|'||coalesce(trim(a.fence_token),'null') as evidence
      from print_attempt a order by a.id;
    select g.id||'|'||g.on_hold||'|'||coalesce(trim(g.restore_epoch),'null')||'|'||g.designated_agent_id as evidence
      from rl_queue_gate g;
    select ag.id||'|'||ag.active||'|'||ag.generation_no||'|'||coalesce(trim(ag.heartbeat_utc),'null') as evidence
      from print_agent ag order by ag.id;
    rollback;""")
    rows = [m.strip() for m in re.findall(r'(?mi)^EVIDENCE\s+(.+)$', out)]
    h.require(len(rows) > 20, len(rows))
    return hashlib.sha256('\n'.join(rows).encode()).hexdigest(), len(rows)


def valid_procedures(db, names):
    text = ','.join("'" + n + "'" for n in names)
    return h.query(db, f"(select count(*) from rdb$procedures where rdb$procedure_name in ({text}) "
                       f"and rdb$valid_blr=1)")


def grant_rows(db):
    out = h.call(db, "select trim(rdb$user)||'|'||trim(rdb$relation_name)||'|'||trim(rdb$privilege) as g "
                     "from rdb$user_privileges order by 1; rollback;")
    return [m.strip() for m in re.findall(r'(?mi)^G\s+(.+)$', out)]


def race(db, name, winner, sql, loser, other, check, expected):
    flag = h.work / (name + '.barrier')
    transcript = h.work / (name + '.txt')
    args = h.command(db, winner)
    source = h.work / (name + '.input')
    probe = h.work / (name + '.probe')
    probe.write_bytes(h.guard(db, winner).encode())
    verified = h.work / (name + '.verified')
    source.write_text(sql + '\nselect 1 as ready from rdb$database;\n')
    check_id = f"output '{verified}';\ninput '{probe}';\noutput '{transcript}';\n"
    start = f"input '{source}';\noutput '{flag}';\n"
    with (h.work / (name + '.sql')).open('w') as log:
        log.write(subprocess.list2cmdline(args) + '\n' + check_id + start + 'commit;\nquit;\n')
    with subprocess.Popen(args, env=h.env, cwd=h.work, text=True, stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as p:
        try:
            p.stdin.write(check_id)
            p.stdin.flush()
            end = time.monotonic() + 10
            while not transcript.exists() and p.poll() is None and time.monotonic() < end:
                time.sleep(.025)
            info = verified.read_text()
            h.require(h.value(info, 'CHECKED') == '1' and 'SQLSTATE' not in info, info)
            p.stdin.write(start)
            p.stdin.flush()
            end = time.monotonic() + 10
            while not flag.exists() and p.poll() is None and time.monotonic() < end:
                time.sleep(.025)
            log = info + transcript.read_text() if transcript.exists() else ''
            h.require(flag.exists() and h.value(log, 'CHECKED') == '1' and
                      h.value(log, 'READY') == '1' and 'SQLSTATE' not in log, (name, log))
            result = h.call(db, other + '\nrollback;', loser,
                            error='lock conflict|deadlock|update conflict|RL_ACCESS_DENIED|RL_CONFLICT')
            ids = (h.value(log, 'ATTACHMENT'), h.value(result, 'ATTACHMENT'))
            h.require(ids[0] != ids[1] and p.poll() is None, ids)
            out = p.communicate('commit;\nquit;\n', timeout=10)[0] + flag.read_text()
            h.require(p.returncode == 0 and 'SQLSTATE' not in out, out)
        finally:
            if p.poll() is None:
                p.kill()
    actual = h.query(db, check)
    h.require(actual == expected, (name, expected, actual))
    print('P05D_R1_RACE', name, ids, re.findall(r'SQLSTATE = (\w+)', result), actual, flush=True)
    return result


def fresh_and_upgrade_checks():
    fresh = base('fresh13', 13)
    ok('fresh_001_013_ledger', h.query(fresh, '(select count(*) from schema_migration)') == '13')
    ok('migration_013_checksum_ledger',
       h.query(fresh, "(select checksum from schema_migration where version_no=13)") ==
       catalog['migrations'][-1]['active_sha256'])
    ok('migration_013_procedures_valid', valid_procedures(
        fresh, ['RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2', 'RL_PRINT_ATTEMPT_STATE',
                'RL_PRINT_RECOVERY_LIST']) == '4')
    ok('legacy_procedures_retained_valid', valid_procedures(
        fresh, ['RL_PRINT_CLAIM', 'RL_PRINT_READ', 'RL_PRINT_ARM', 'RL_PRINT_FINISH',
                'RL_PRINT_RECEIPT', 'RL_PRINT_HEARTBEAT', 'RL_NEXT_ATTEMPT']) == '7')

    # Effective grants: new procedures are agent-only role grants; no PUBLIC/base DML.
    grants = grant_rows(fresh)
    for proc in ['RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2', 'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST']:
        ok('grant_role_agent_' + proc,
           any(g == f'RL_AGENT|{proc}|X' for g in grants))
        ok('grant_no_other_role_' + proc,
           not any(g.endswith(f'|{proc}|X') and
                   g.startswith(('RL_OPERATOR|', 'RL_SUPERVISOR|', 'RL_ADMIN|', 'PUBLIC|', 'T05_'))
                   for g in grants))
    role_grants = [g for g in grants if '|' in g]
    protected_tables = {'PRINT_JOB', 'PRINT_JOB_ITEM', 'PRINT_ATTEMPT', 'RL_SUBMISSION',
                        'RL_ATTEMPT_FENCE', 'RL_QUEUE_GATE', 'RL_PRINT_APPROVAL',
                        'RL_PRINT_DECISION', 'ISSUED_LABEL', 'ISSUE_OPERATION',
                        'RL_ISSUE_CONTEXT_SNAPSHOT', 'PRINT_AGENT'}
    ok('no_broad_base_table_role_dml',
       not any(g.startswith(('RL_AGENT|', 'RL_OPERATOR|', 'RL_SUPERVISOR|', 'RL_ADMIN|', 'PUBLIC|'))
               and g.split('|')[1] in protected_tables and g.split('|')[2] in ('S', 'I', 'U', 'D')
               for g in role_grants))
    ok('legacy_claim_compatibility_grant',
       any(g == 'RL_AGENT|RL_PRINT_CLAIM|X' for g in grants))
    ok('existing_p05a_module_grant_preserved',
       any(g == 'RL_RESOLVE_DISPATCH_TRANSITION|DISPATCH|U' for g in grants))
    # Authenticated denial matrix (no new grant to operators/supervisors/admin/ordinary).
    for actor in ['OPERATOR', 'SUPERVISOR', 'ADMIN', 'ORDINARY']:
        h.call(fresh, claim_v2_sql(), actor, error='no permission')
        h.call(fresh, read_v2_sql(98001, "'00000000-0000-4000-8000-000000000099'"), actor, error='no permission')
        h.call(fresh, state_sql(98001), actor, error='no permission')
        h.call(fresh, recovery_sql(), actor, error='no permission')
    ok('grant_non_agent_roles_denied', True)
    h.call(fresh, claim_v2_sql(), 'OTHER', error='RL_ACCESS_DENIED')
    h.call(fresh, state_sql(98001), 'OTHER', error='RL_ACCESS_DENIED')
    ok('grant_different_agent_denied', True)
    for table in ('RL_SUBMISSION', 'PRINT_ATTEMPT', 'PRINT_JOB', 'RL_QUEUE_GATE', 'RL_ATTEMPT_FENCE'):
        h.call(fresh, f'select * from {table};', h.A, error='no permission')
    ok('agent_direct_base_table_read_denied', True)
    for proc, args in [('RL_PRINT_ELIGIBLE', '98001,' + h.E), ('RL_PRINT_AGENT_CHECK', '7,' + h.E + ',0'),
                       ('RL_PRINT_REFRESH', '98000'), ('RL_PRINT_GATE', h.E + ',null')]:
        h.call(fresh, f'execute procedure {proc}({args});', h.A, error='no permission')
    ok('internal_helpers_remain_protected', True)

    # Genuine upgrade 012->013 on a restored disposable copy; rollback/failure checks.
    up = base('upgrade12', 12)
    before_fp, before_rows = db_fingerprint(up)
    backup = h.work / 'pre13.fbk'
    copy = h.work / 'upgrade13.fdb'
    r.gbak(up, backup, True)
    r.gbak(backup, copy, False)
    h.require(h.query(copy, '(select count(*) from schema_migration)') == '12', '012 base')
    h.call(copy, script_for(13) + 'rollback;')
    ok('precommit_rollback_013',
       h.query(copy, '(select count(*) from schema_migration)') == '12' and
       valid_procedures(copy, ['RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2',
                               'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST']) == '0' and
       valid_procedures(copy, ['RL_PRINT_CLAIM', 'RL_PRINT_READ', 'RL_PRINT_VALIDATE']) == '3')
    h.call(copy, script_for(13) + "select 1/0 from rdb$database; commit;", error='divide by zero')
    ok('injected_failure_rollback_013',
       h.query(copy, '(select count(*) from schema_migration)') == '12' and
       valid_procedures(copy, ['RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2',
                               'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST']) == '0' and
       valid_procedures(copy, ['RL_PRINT_CLAIM', 'RL_PRINT_READ', 'RL_PRINT_VALIDATE']) == '3')
    apply_version(copy, 13)
    ok('upgrade_012_013_ledger', h.query(copy, '(select count(*) from schema_migration)') == '13' and
       h.query(copy, "(select checksum from schema_migration where version_no=13)") ==
       catalog['migrations'][-1]['active_sha256'])
    after_fp, after_rows = db_fingerprint(copy)
    ok('upgrade_preserves_immutable_and_queue_data', before_fp == after_fp and after_rows == before_rows)
    ok('upgrade_013_procedures_valid', valid_procedures(
        copy, ['RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2', 'RL_PRINT_ATTEMPT_STATE',
               'RL_PRINT_RECOVERY_LIST']) == '4')
    # Existing compatibility: legacy claim still works and returns old signature outputs.
    h.call(copy, h.beat + 'commit;', h.A)
    txn = h.call(copy, 'execute procedure RL_PRINT_CLAIM(98001,7,' + h.E + '); rollback;', h.A)
    ok('legacy_claim_signature_compatible',
       re.search(r'(?mi)^FENCE_TOKEN\s+[0-9A-F-]{36}', txn) and
       re.search(r'(?mi)^BINDING_HASH\s+a{64}', txn) and
       re.search(r'(?mi)^QUEUE_NAME\s+SYNTHETIC', txn))
    return fresh


def new_contract_checks():
    db = base('contract13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    # V2 claim complete identity and rollback preservation.
    out = h.call(db, claim_v2_sql(98001) + 'commit;', h.A)
    ok('complete_claimed_job_identity',
       h.value(out, 'JOB_ID') == '98000' and h.value(out, 'JOB_ITEM_ID') == '98000' and
       h.value(out, 'ATTEMPT_ID') == '98001' and h.value(out, 'ISSUED_LABEL_ID') == '900')
    ok('complete_dispatch_identity',
       h.value(out, 'DISPATCH_ID') == '900' and h.value(out, 'DISPATCH_REVISION') == '2')
    ok('correct_copy_number', h.value(out, 'COPY_NUMBER') == '1')
    ok('claim_profile_and_queue_identity',
       h.value(out, 'PROFILE_ID') == '900' and h.value(out, 'PROFILE_REVISION') == '1' and
       h.value(out, 'QUEUE_NAME') == 'SYNTHETIC' and
       h.value(out, 'SUBMISSION_STATE') == 'CLAIMED_UNARMED')
    fence = "'" + h.value(out, 'FENCE_TOKEN') + "'"
    ok('claim_agent_generation_and_epoch',
       h.value(out, 'AGENT_ID') == '900' and h.value(out, 'AGENT_GENERATION') == '7' and
       h.value(out, 'RESTORE_EPOCH') == h.E.strip("'") and
       h.query(db, '(select count(*) from rl_submission where attempt_id=98001)') == '1')
    ok('claim_commits_submitting', state(db) == 'SUBMITTING')

    # V2 read complete immutable material with strict identity and fence checks.
    rd = h.call(db, read_v2_sql(98001, fence) + 'rollback;', h.A)
    ok('read_v2_returns_complete_identity',
       h.value(rd, 'JOB_ID') == '98000' and h.value(rd, 'JOB_ITEM_ID') == '98000' and
       h.value(rd, 'ISSUED_LABEL_ID') == '900' and h.value(rd, 'DISPATCH_ID') == '900' and
       h.value(rd, 'DISPATCH_REVISION') == '2' and h.value(rd, 'COPY_NUMBER') == '1')
    ok('read_v2_returns_proof_and_hashes',
       bool(re.search(r'(?mi)^PROOF_HASH\s+[0-9a-f]{64}', rd)) and
       bool(re.search(r'(?mi)^CONTENT_HASH\s+[0-9a-f]{64}', rd)) and
       bool(re.search(r'(?mi)^PROOF_BYTES\s+', rd)) and
       bool(re.search(r'(?mi)^SNAPSHOT_JSON\s+', rd)))
    wrong = "'20000000-0000-4000-8000-000000000099'"
    h.call(db, read_v2_sql(98001, wrong), h.A, error='RL_CONFLICT')
    h.call(db, read_v2_sql(98001, fence, gen=6), h.A, error='RL_ACCESS_DENIED')
    h.call(db, read_v2_sql(98001, fence, epoch=h.E2), h.A, error='RL_CONFLICT|RL_ACCESS_DENIED')
    ok('read_v2_rejects_wrong_fence_generation_epoch',
       state(db) == 'SUBMITTING' and
       h.query(db, "(select count(*) from rl_submission where attempt_id=98001 and arm_tx is not null)") == '0')

    # Observation-only attempt state: no fence token, authorized restart visibility.
    st = h.call(db, state_sql(98001) + 'rollback;', h.A)
    ok('attempt_state_claimed_unarmed',
       h.value(st, 'STATE_CODE') == 'SUBMITTING' and h.value(st, 'SUBMISSION_STATE') == 'CLAIMED_UNARMED' and
       h.value(st, 'ATTEMPT_ID') == '98001' and h.value(st, 'JOB_ID') == '98000')
    ok('attempt_state_excludes_fence_token', 'FENCE_TOKEN' not in st.upper())
    h.call(db, state_sql(98001, gen=6), h.A, error='RL_ACCESS_DENIED')
    h.call(db, state_sql(98001, epoch=h.E2), h.A, error='RL_ACCESS_DENIED')
    h.call(db, state_sql(98001), 'OTHER', error='RL_ACCESS_DENIED')
    ok('attempt_state_rejects_wrong_owner_scope', True)

    # Recovery list: claimed unarmed then armed, deterministic.
    rec = h.call(db, recovery_sql(), h.A)
    ok('recovery_list_claimed_unarmed',
       attempt_rows(rec, 'RECORD_KIND') == ['ATTEMPT'] and
       attempt_rows(rec, 'RECOVERY_CLASS') == ['CLAIMED_UNARMED'] and
       attempt_rows(rec, 'OWNERSHIP_CLASS') == ['CURRENT'] and
       attempt_rows(rec, 'QUEUE_HELD') == ['0'])
    auth = h.call(db, h.arm(98001, fence) + 'commit;', h.A)
    tag = "'" + h.value(auth, 'DOCUMENT_TAG') + "'"
    rec = h.call(db, recovery_sql(), h.A)
    ok('recovery_list_armed_inflight',
       attempt_rows(rec, 'RECOVERY_CLASS') == ['ARMED_INFLIGHT'] and
       attempt_rows(rec, 'OWNERSHIP_CLASS') == ['CURRENT'] and
       attempt_rows(rec, 'DOCUMENT_TAG') == [h.value(auth, 'DOCUMENT_TAG')])
    st = h.call(db, state_sql(98001) + 'rollback;', h.A)
    ok('attempt_state_armed_tag_visible',
       h.value(st, 'SUBMISSION_STATE') == 'ARMED' and
       h.value(st, 'DOCUMENT_TAG') == h.value(auth, 'DOCUMENT_TAG') and
       'FENCE_TOKEN' not in st.upper())
    # Lost claim/authorization acknowledgements: repeated mutation does not create another claim/submission.
    h.call(db, claim_v2_sql(98001) + 'commit;', h.A, error='RL_CONFLICT')
    h.call(db, h.arm(98001, fence) + 'commit;', h.A, error='RL_CONFLICT')
    ok('lost_acknowledgements_no_duplicate_mutation',
       state(db) == 'SUBMITTING' and
       h.query(db, '(select count(*) from rl_submission where attempt_id=98001)') == '1' and
       h.query(db, '(select count(*) from rl_attempt_fence where attempt_id=98001)') == '1')

    # Complete, then previously submitted history remains immutable and no recovery row.
    h.call(db, h.finish(98001, fence, tag, 'SUBMITTED') + 'commit;', h.A)
    ok('submit_state_and_no_physical_observation',
       state(db) == 'SUBMITTED' and
       h.query(db, '(select count(*) from print_observation where attempt_id=98001)') == '0')
    st = h.call(db, state_sql(98001) + 'rollback;', h.A)
    ok('attempt_state_submitted_history',
       h.value(st, 'STATE_CODE') == 'SUBMITTED' and h.value(st, 'SUBMISSION_STATE') == 'ARMED' and
       h.value(st, 'DOCUMENT_TAG') == h.value(auth, 'DOCUMENT_TAG'))
    rec = h.call(db, recovery_sql(), h.A)
    ok('empty_recovery_catalog', 'RECORD_KIND' not in rec.upper())
    h.call(db, h.finish(98001, fence, tag, 'SUBMITTED') + 'commit;', h.A, error='RL_CONFLICT')
    ok('late_result_rejected_terminal_history_preserved', state(db) == 'SUBMITTED')

    # Distinct copies and cross-product same box numbers.
    db = base('copies13', 13)
    job, _ = enqueue_labels(db, 201, [902], [2])
    attempts = sorted(job_attempts(db, job))
    h.require(len(attempts) == 2, attempts)
    h.call(db, h.beat + 'commit;', h.A)
    first = h.call(db, claim_v2_sql(attempts[0]) + 'commit;', h.A)
    ok('distinct_copy_one_identity',
       h.value(first, 'COPY_NUMBER') == '1' and h.value(first, 'ISSUED_LABEL_ID') == '902' and
       h.value(first, 'JOB_ID') == str(job))
    fence1 = "'" + h.value(first, 'FENCE_TOKEN') + "'"
    auth1 = h.call(db, h.arm(attempts[0], fence1) + 'commit;', h.A)
    tag1 = "'" + h.value(auth1, 'DOCUMENT_TAG') + "'"
    h.call(db, h.finish(attempts[0], fence1, tag1, 'SUBMITTED') + 'commit;', h.A)
    second = h.call(db, claim_v2_sql(attempts[1]) + 'commit;', h.A)
    ok('distinct_copy_two_identity',
       h.value(second, 'COPY_NUMBER') == '2' and h.value(second, 'JOB_ITEM_ID') != h.value(first, 'JOB_ITEM_ID') and
       h.value(second, 'JOB_ID') == str(job))
    # Same box number across different products/items.
    db = base('crossproduct13', 13)
    seed_extra_labels(db)
    job, _ = enqueue_labels(db, 202, [1000, 1001])
    attempts = sorted(job_attempts(db, job))
    h.require(len(attempts) == 2, attempts)
    h.call(db, h.beat + 'commit;', h.A)
    one = h.call(db, claim_v2_sql(attempts[0]) + 'commit;', h.A)
    fx = "'" + h.value(one, 'FENCE_TOKEN') + "'"
    ax = h.call(db, h.arm(attempts[0], fx) + 'commit;', h.A)
    tx = "'" + h.value(ax, 'DOCUMENT_TAG') + "'"
    h.call(db, h.finish(attempts[0], fx, tx, 'SUBMITTED') + 'commit;', h.A)
    two = h.call(db, claim_v2_sql(attempts[1]) + 'commit;', h.A)
    ok('same_box_numbers_across_products',
       h.value(one, 'JOB_ID') == str(job) and h.value(two, 'JOB_ID') == str(job) and
       h.value(one, 'JOB_ITEM_ID') != h.value(two, 'JOB_ITEM_ID') and
       h.value(one, 'ISSUED_LABEL_ID') != h.value(two, 'ISSUED_LABEL_ID') and
       h.value(one, 'DISPATCH_ID') == '900' and h.value(two, 'DISPATCH_ID') == '900' and
       h.query(db, f'(select count(*) from dispatch_box b join issued_label l on l.box_id=b.id '
                    f'where l.id in (1000,1001) and b.box_no=1)') == '2')

    # Missing identity/proof eligibility rollback: no orphan SUBMITTING/fence/submission/audit.
    db = base('rollback13', 13)
    seed_direct_attempt(db, 98200, 98201, 922)
    h.call(db, h.beat + 'commit;', h.A)
    h.call(db, claim_v2_sql(98201) + 'commit;', h.A, error='RL_INVALID_INPUT')
    ok('missing_identity_proof_rollback',
       state(db, 98201) == 'PREPARED' and
       h.query(db, '(select count(*) from rl_submission where attempt_id=98201)') == '0' and
       h.query(db, '(select count(*) from rl_attempt_fence where attempt_id=98201)') == '0' and
       h.query(db, "(select count(*) from audit_event where correlation_id='98201')") == '0')
    seed_direct_attempt(db, 98202, 98203, 905, binding='b' * 64)
    h.call(db, claim_v2_sql(98203) + 'commit;', h.A, error='RL_CONFLICT')
    ok('missing_identity_approval_rollback',
       state(db, 98203) == 'PREPARED' and
       h.query(db, '(select count(*) from rl_submission where attempt_id=98203)') == '0' and
       h.query(db, '(select count(*) from rl_attempt_fence where attempt_id=98203)') == '0' and
       h.query(db, "(select count(*) from audit_event where correlation_id='98203')") == '0')

    # Lost claim acknowledgement: committed claim remains observable; no replay/duplicate.
    db = base('lostclaim13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    lost = h.call(db, claim_v2_sql(98001) + 'commit;', h.A)
    st = h.call(db, state_sql(98001) + 'rollback;', h.A)
    h.call(db, claim_v2_sql(98001) + 'commit;', h.A, error='RL_CONFLICT')
    ok('lost_claim_acknowledgement_recovery_state',
       h.value(st, 'STATE_CODE') == 'SUBMITTING' and h.value(st, 'SUBMISSION_STATE') == 'CLAIMED_UNARMED' and
       state(db) == 'SUBMITTING' and
       h.query(db, '(select count(*) from rl_submission where attempt_id=98001)') == '1' and
       h.query(db, '(select count(*) from rl_attempt_fence where attempt_id=98001)') == '1')

    # Lost authorization acknowledgement: committed ARM remains armed; no replay/re-arm.
    db = base('lostarm13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    c = h.call(db, claim_v2_sql(98001) + 'commit;', h.A)
    fence = "'" + h.value(c, 'FENCE_TOKEN') + "'"
    h.call(db, h.arm(98001, fence) + 'commit;', h.A)
    st = h.call(db, state_sql(98001) + 'rollback;', h.A)
    h.call(db, h.arm(98001, fence) + 'commit;', h.A, error='RL_CONFLICT')
    rec = h.call(db, recovery_sql(), h.A)
    ok('lost_authorization_acknowledgement_no_rearm',
       h.value(st, 'SUBMISSION_STATE') == 'ARMED' and h.value(st, 'DOCUMENT_TAG') != '' and
       attempt_rows(rec, 'RECOVERY_CLASS') == ['ARMED_INFLIGHT'] and
       h.query(db, '(select count(*) from rl_submission where attempt_id=98001 and arm_tx is not null)') == '1')

    # Authorization/ownership/recovery/races on fresh database.
    db = base('recovery13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    # Prepared observation.
    st = h.call(db, state_sql(98001) + 'rollback;', h.A)
    ok('attempt_state_prepared_observation',
       h.value(st, 'STATE_CODE') == 'PREPARED' and h.value(st, 'SUBMISSION_STATE') == 'NONE')
    # Unauthorized agent/ownership/generation/epoch/fence.
    h.call(db, claim_v2_sql(98001, gen=6) + 'commit;', h.A, error='RL_ACCESS_DENIED')
    h.call(db, claim_v2_sql(98001, epoch=h.E2) + 'commit;', h.A, error='RL_CONFLICT|RL_ACCESS_DENIED')
    h.call(db, claim_v2_sql(98001), 'OTHER', error='RL_ACCESS_DENIED')
    ok('claim_v2_denies_stale_generation_epoch_and_other_agent',
       state(db) == 'PREPARED' and
       h.query(db, '(select count(*) from rl_submission where attempt_id=98001)') == '0')
    # Queue hold enforcement and hold recovery row.
    h.call(db, 'execute procedure RL_HOLD_QUEUE; commit;', h.SUP)
    h.call(db, claim_v2_sql(98001) + 'commit;', h.A, error='RL_ACCESS_DENIED')
    rec = h.call(db, recovery_sql(), h.A)
    ok('queue_hold_enforcement_and_recovery_hold_row',
       state(db) == 'PREPARED' and gate(db) == '1' and
       attempt_rows(rec, 'RECORD_KIND') == ['QUEUE_HOLD'] and
       attempt_rows(rec, 'RECOVERY_CLASS') == ['QUEUE_HOLD'] and
       attempt_rows(rec, 'QUEUE_HELD') == ['1'])
    h.call(db, h.op('RELEASE', h.E, 7, "'reviewed'") + 'commit;', h.SUP)
    h.call(db, h.beat + 'commit;', h.A)
    ok('hold_release_reviewed', gate(db) == '0')

    # Claimed unarmed restart inspection with stale heartbeat still observable.
    claim = h.call(db, claim_v2_sql(98001) + 'commit;', h.A)
    fence = "'" + h.value(claim, 'FENCE_TOKEN') + "'"
    h.call(db, "update print_agent set heartbeat_utc=timestamp '2000-01-01 00:00:00' where id=900; commit;")
    st = h.call(db, state_sql(98001) + 'rollback;', h.A)
    rec = h.call(db, recovery_sql(), h.A)
    ok('authorized_restart_inspection_stale_heartbeat',
       h.value(st, 'STATE_CODE') == 'SUBMITTING' and h.value(st, 'SUBMISSION_STATE') == 'CLAIMED_UNARMED' and
       attempt_rows(rec, 'RECOVERY_CLASS') == ['CLAIMED_UNARMED'] and gate(db) == '0')

    # Claimed unarmed stale attempt requires supervisor isolation/reconciliation.
    h.call(db, 'execute procedure RL_HOLD_QUEUE; commit;', h.SUP)
    h.call(db, h.op('RECOVER', 98001, h.E, fence, 7, 1, "'isolated stale claim'") + 'commit;', h.SUP)
    ok('claimed_unarmed_recovery_requires_hold_unknown',
       state(db) == 'UNKNOWN' and gate(db) == '1')
    rec = h.call(db, recovery_sql(gen=8), h.A)
    ok('claimed_unarmed_recovery_visible_as_unknown',
       attempt_rows(rec, 'RECOVERY_CLASS') == ['UNKNOWN_UNRESOLVED'] and
       attempt_rows(rec, 'QUEUE_HELD') == ['1'])
    h.call(db, h.op('RELEASE', h.E, 8, "'premature'") + 'commit;', h.SUP, error='RL_CONFLICT')
    ok('supervisor_release_blocked_until_reconcile', gate(db) == '1')
    h.call(db, h.op('RECONCILE', 98001, h.E, "'NO_REPRINT'", "'reviewed'") + 'commit;', h.SUP)
    h.call(db, h.op('RELEASE', h.E, 8, "'reviewed'") + 'commit;', h.SUP)
    rec = h.call(db, recovery_sql(gen=8), h.A)
    ok('reconciled_unknown_removed_from_recovery_catalog', 'RECORD_KIND' not in rec.upper())

    # Armed recovery and wrong fence rejection with fresh ownership.
    db = base('armed13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    c = h.call(db, claim_v2_sql(98001) + 'commit;', h.A)
    fence = "'" + h.value(c, 'FENCE_TOKEN') + "'"
    auth = h.call(db, h.arm(98001, fence) + 'commit;', h.A)
    tag = "'" + h.value(auth, 'DOCUMENT_TAG') + "'"
    rec = h.call(db, recovery_sql(), h.A)
    ok('armed_recovery_visible', attempt_rows(rec, 'RECOVERY_CLASS') == ['ARMED_INFLIGHT'])
    h.call(db, h.finish(98001, "'20000000-0000-4000-8000-000000000099'", tag, 'SUBMITTED') + 'commit;', h.A, error='RL_CONFLICT')
    ok('invalid_fence_finish_rejected', state(db) == 'SUBMITTING')
    # Supervisor recovery required after UNKNOWN.
    h.call(db, h.finish(98001, fence, tag, 'UNKNOWN') + 'commit;', h.A)
    ok('unknown_holds_queue_recovery_visible',
       state(db) == 'UNKNOWN' and gate(db) == '1' and
       attempt_rows(h.call(db, recovery_sql(), h.A), 'RECOVERY_CLASS') == ['UNKNOWN_UNRESOLVED'])
    h.call(db, h.op('RELEASE', h.E, 7, "'premature'") + 'commit;', h.SUP, error='RL_CONFLICT')
    ok('supervisor_release_blocked_until_reconcile_armed', gate(db) == '1')
    h.call(db, h.op('RECONCILE', 98001, h.E, "'NO_REPRINT'", "'reviewed'") + 'commit;', h.SUP)
    h.call(db, h.op('RELEASE', h.E, 7, "'reviewed'") + 'commit;', h.SUP)
    rec = h.call(db, recovery_sql(), h.A)
    ok('reconciled_armed_unknown_removed_from_recovery_catalog', 'RECORD_KIND' not in rec.upper())

    # Supersession rejects pending claim and V2 read/arm after claim.
    db = base('supersede13', 13)
    add_successor(db, 5101, issued=True)
    h.call(db, h.beat + 'commit;', h.A)
    h.call(db, claim_v2_sql(98001) + 'commit;', h.A, error='RL_CONFLICT')
    ok('superseded_dispatch_claim_rejected', state(db) == 'PREPARED')

    db = base('supersede_read13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    c = h.call(db, claim_v2_sql(98001) + 'commit;', h.A)
    f = "'" + h.value(c, 'FENCE_TOKEN') + "'"
    add_successor(db, 5102, issued=True)
    h.call(db, read_v2_sql(98001, f), h.A, error='RL_CONFLICT')
    h.call(db, h.arm(98001, f) + 'commit;', h.A, error='RL_CONFLICT')
    ok('superseded_dispatch_read_and_arm_rejected',
       state(db) == 'SUBMITTING' and
       h.query(db, '(select count(*) from rl_submission where attempt_id=98001 and arm_tx is not null)') == '0')

    # Cancellation race via independent authenticated attachments.
    db = base('cancelrace13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    cancel_sql = h.op('CANCEL', 98000, h.E, "'race stop'")
    race(db, 'p05dr1_cancel_vs_claim_v2', 'SUPERVISOR', cancel_sql, 'AGENT',
         claim_v2_sql(98001),
         "(select trim(state_code) from print_attempt where id=98001)||'/'||"
         "(select count(*) from rl_submission where attempt_id=98001)", 'CANCELLED/0')
    ok('cancellation_race_blocks_claim', state(db) == 'CANCELLED')

    # Atomic concurrent claiming race.
    db = base('concurrentclaim13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    claim_sql = claim_v2_sql(98001)
    race(db, 'p05dr1_atomic_claim_v2', 'AGENT', claim_sql, 'AGENT', claim_sql,
         "(select trim(state_code) from print_attempt where id=98001)||'/'||"
         "(select count(*) from rl_submission where attempt_id=98001)||'/'||"
         "(select count(*) from rl_attempt_fence where attempt_id=98001)", 'SUBMITTING/1/1')
    ok('concurrent_atomic_claiming_single_winner', state(db) == 'SUBMITTING')

    # Cross-agent recovery isolation and unauthorized attempt-state lookup.
    db = base('crossagent13', 13)
    h.call(db, """insert into PRINT_AGENT(ID,PRINCIPAL_ID,HOST_NAME,ACTIVE,GENERATION_NO) values(9900,905,'OTHER',1,7);
    commit;""")
    seed_direct_attempt(db, 98300, 98301, 903, owner_agent=9900, generation=7, attempt_state='UNKNOWN', arm=True)
    h.call(db, h.beat + 'commit;', h.A)
    rec = h.call(db, recovery_sql(), h.A)
    ok('cross_agent_recovery_isolation', 'RECORD_KIND' not in rec.upper())
    h.call(db, state_sql(98301), h.A, error='RL_CONFLICT')
    ok('unauthorized_attempt_state_lookup_rejected', True)
    # Historical ownership visibility for designated agent's previous generation.
    seed_direct_attempt(db, 98310, 98311, 904, owner_agent=900, generation=6, attempt_state='UNKNOWN', arm=True)
    rec = h.call(db, recovery_sql(), h.A)
    ok('historical_ownership_recovery_class',
       attempt_rows(rec, 'RECOVERY_CLASS') == ['UNKNOWN_UNRESOLVED'] and
       attempt_rows(rec, 'OWNERSHIP_CLASS') == ['HISTORICAL'])

    # Bounded recovery pagination on deterministic UNKNOWN attempts.
    db = base('pagination13', 13)
    for offset in range(3):
        seed_direct_attempt(db, 98400 + offset, 98410 + offset, 904 + offset,
                            owner_agent=900, generation=7, attempt_state='UNKNOWN', arm=True)
    h.call(db, h.beat + 'commit;', h.A)
    first = h.call(db, recovery_sql(after=0, max_rows=1), h.A)
    first_id = attempt_rows(first, 'ATTEMPT_ID')[0]
    second = h.call(db, recovery_sql(after=int(first_id), max_rows=1), h.A)
    second_id = attempt_rows(second, 'ATTEMPT_ID')[0]
    third = h.call(db, recovery_sql(after=int(second_id), max_rows=1), h.A)
    third_id = attempt_rows(third, 'ATTEMPT_ID')[0]
    ok('recovery_pagination_deterministic_and_bounded',
       len(attempt_rows(first, 'RECORD_KIND')) == 1 and len(attempt_rows(second, 'RECORD_KIND')) == 1 and
       len(attempt_rows(third, 'RECORD_KIND')) == 1 and
       int(first_id) < int(second_id) < int(third_id))
    h.call(db, recovery_sql(after=0, max_rows=0), h.A, error='RL_INVALID_INPUT')
    h.call(db, recovery_sql(after=0, max_rows=101), h.A, error='RL_INVALID_INPUT')
    ok('recovery_pagination_bounds_rejected', True)

    # Restore epoch mismatch/invalid epoch and wrong role checks on recovery/inspection.
    db = base('epoch13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    h.call(db, state_sql(98001, epoch=h.E2), h.A, error='RL_ACCESS_DENIED')
    h.call(db, recovery_sql(epoch=h.E2), h.A, error='RL_ACCESS_DENIED')
    h.call(db, state_sql(98001, epoch="'10000000-0000-4000-8000-00000000000A'"), h.A, error='RL_ACCESS_DENIED')
    h.call(db, recovery_sql(epoch="'10000000-0000-4000-8000-00000000000A'"), h.A, error='RL_ACCESS_DENIED')
    ok('incorrect_restore_epoch_rejected', True)


def regression_checks():
    # Repeat applicable P05-B-R2/P05-C outcomes against 001-013; count separately.
    db = base('regression13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    fc = h.call(db, h.claim(98001) + 'commit;', h.A)
    fence = "'" + h.value(fc, 'FENCE_TOKEN') + "'"
    ok_reg('legacy_claim_read_compatible', bool(re.search(r'(?mi)^PROOF_HASH\s+[0-9a-f]{64}',
        h.call(db, 'execute procedure RL_PRINT_READ(98001,7,' + h.E + ',' + fence + '); rollback;', h.A))))
    auth = h.call(db, h.arm(98001, fence) + 'commit;', h.A)
    tag = "'" + h.value(auth, 'DOCUMENT_TAG') + "'"
    h.call(db, h.finish(98001, fence, "'wrong-tag'", 'SUBMITTED') + 'commit;', h.A, error='RL_INVALID_INPUT')
    ok_reg('wrong_document_tag_rejected', state(db) == 'SUBMITTING')
    h.call(db, h.finish(98001, fence, tag, 'SUBMITTED') + 'commit;', h.A)
    ok_reg('submit_without_physical',
           state(db) == 'SUBMITTED' and h.query(db, '(select count(*) from print_observation where attempt_id=98001)') == '0')
    # Supersession after ARM cannot recall already-authorized work.
    db = base('regression_armed13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    fc = h.call(db, h.claim(98001) + 'commit;', h.A)
    fence = "'" + h.value(fc, 'FENCE_TOKEN') + "'"
    auth = h.call(db, h.arm(98001, fence) + 'commit;', h.A)
    tag = "'" + h.value(auth, 'DOCUMENT_TAG') + "'"
    add_successor(db, 5103, issued=True)
    h.call(db, h.finish(98001, fence, tag, 'SUBMITTED') + 'commit;', h.A)
    ok_reg('armed_submission_survives_supersession', state(db) == 'SUBMITTED')
    # Unarmed stale recovery, hold/reconcile/release.
    db = base('regression_stale13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    fc = h.call(db, h.claim(98001) + 'commit;', h.A)
    fence = "'" + h.value(fc, 'FENCE_TOKEN') + "'"
    h.call(db, 'execute procedure RL_HOLD_QUEUE; commit;', h.SUP)
    h.call(db, h.op('RECOVER', 98001, h.E, fence, 7, 1, "'isolated'") + 'commit;', h.SUP)
    ok_reg('unarmed_stale_becomes_unknown_holds_queue', state(db) == 'UNKNOWN' and gate(db) == '1')
    h.call(db, h.op('RECONCILE', 98001, h.E, "'NO_REPRINT'", "'reviewed'") + 'commit;', h.SUP)
    h.call(db, h.op('RELEASE', h.E, 8, "'reviewed'") + 'commit;', h.SUP)
    ok_reg('reconcile_release_reviewed', gate(db) == '0' and state(db) == 'UNKNOWN')
    # Lost acknowledgement UNKNOWN + replacement link.
    db = base('regression_lost13', 13)
    h.call(db, h.beat + 'commit;', h.A)
    fc = h.call(db, h.claim(98001) + 'commit;', h.A)
    fence = "'" + h.value(fc, 'FENCE_TOKEN') + "'"
    auth = h.call(db, h.arm(98001, fence) + 'commit;', h.A)
    tag = "'" + h.value(auth, 'DOCUMENT_TAG') + "'"
    h.call(db, h.finish(98001, fence, tag, 'UNKNOWN') + 'commit;', h.A)
    h.call(db, h.op('RECONCILE', 98001, h.E, "'REPLACE'", "'missing label'") + 'commit;', h.SUP)
    h.call(db, h.op('RELEASE', h.E, 7, "'reviewed'") + 'commit;', h.SUP)
    out = h.call(db, h.enqueue(41, 900, 1, 1, 98001, 'damage') + 'commit;', h.SUP)
    new_job = h.value(out, 'JOB_ID')
    ok_reg('replacement_prior_link_preserved',
           h.query(db, f'(select count(*) from print_attempt a join print_job_item i on i.id=a.job_item_id '
                        f'where i.job_id={new_job} and a.prior_attempt_id=98001)') == '1')
    # Cancellation before submission; restore rotation.
    db = base('regression_cancel13', 13)
    h.call(db, 'execute procedure RL_PRINT_CANCEL(98000,' + h.E + ",'operator cancel'); commit;", h.SUP)
    h.call(db, h.beat + 'commit;', h.A)
    h.call(db, h.claim(98001) + 'commit;', h.A, error='RL_CONFLICT')
    ok_reg('cancel_before_submission_blocks_claim', state(db) == 'CANCELLED')
    db = base('regression_restore13', 13)
    h.call(db, 'execute procedure RL_HOLD_QUEUE; commit;', h.SUP)
    h.call(db, h.op('ROTATE', h.E2, 7) + 'commit;', 'ADMIN')
    h.call(db, h.beat + 'commit;', h.A, error='RL_ACCESS_DENIED')
    h.call(db, h.op('CANCEL', 98000, h.E2, "'historical'") + 'commit;', h.SUP)
    h.call(db, h.op('RELEASE', h.E2, 8, "'reviewed'") + 'commit;', h.SUP)
    ok_reg('restore_epoch_rotation_holds_and_cancels', state(db) == 'CANCELLED' and gate(db) == '0')


def qualify():
    fresh_and_upgrade_checks()
    new_contract_checks()
    regression_checks()
    print('P05D_R1 NATIVE COMPLETE', flush=True)
    print('P05D_R1_SUMMARY new013=%d regression=%d' % (len(new_checks), len(reg_checks)), flush=True)


if __name__ == '__main__':
    try:
        r.setup(Path(sys.argv[1]))
        qualify()
    finally:
        r.cleanup()
