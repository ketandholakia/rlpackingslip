-- Read only. Run through the R1 identity guard against a disposable copy.
select count(*) as queue_fk from rdb$relation_constraints
  where rdb$relation_name in ('RL_PRINT_APPROVAL','RL_PRINT_DECISION','RL_SUBMISSION')
    and rdb$constraint_type='FOREIGN KEY';
select count(*) as queue_pk from rdb$relation_constraints
  where rdb$relation_name in ('RL_PRINT_APPROVAL','RL_PRINT_DECISION','RL_SUBMISSION','RL_PRINT_SELECTION')
    and rdb$constraint_type='PRIMARY KEY';
select count(*) as queue_checks from rdb$relation_constraints
  where rdb$relation_name in ('RL_PRINT_APPROVAL','RL_PRINT_DECISION','RL_SUBMISSION','RL_PRINT_SELECTION')
    and rdb$constraint_type='CHECK';
select count(*) as orphan_fk from rdb$ref_constraints f
  left join rdb$relation_constraints p on p.rdb$constraint_name=f.rdb$const_name_uq
  where p.rdb$constraint_name is null;
select count(*) as bad_link from issued_label l
  left join issue_operation o on o.id=l.issue_id
  left join dispatch_box b on b.id=l.box_id
  left join dispatch_item i on i.id=b.item_id
  where o.id is null or b.id is null or i.id is null or i.dispatch_id<>o.dispatch_id;
select count(*) as bad_copy from print_attempt a
  left join print_job_item i on i.id=a.job_item_id
  left join issued_label l on l.id=i.label_id
  left join print_job j on j.id=i.job_id
  left join print_attempt p on p.id=a.prior_attempt_id
  where i.id is null or l.id is null or j.id is null
     or (a.prior_attempt_id is not null and p.id is null);
select count(*) as bad_privileges from rdb$user_privileges where rdb$user in
  ('PUBLIC','RL_AGENT','RL_ADMIN','RL_OPERATOR','RL_SUPERVISOR')
  and rdb$privilege in ('I','U','D','S','R')
  and rdb$relation_name in ('RL_QUEUE_GATE','RL_ATTEMPT_FENCE','PRINT_JOB','PRINT_ATTEMPT',
    'PRINT_JOB_ITEM','PRINT_OBSERVATION','ISSUED_LABEL','PRINT_AGENT','RL_PRINT_DECISION',
    'RL_PRINT_APPROVAL','RL_SUBMISSION','RL_STAGE_ISSUE_PROOF','AUDIT_EVENT');
select count(*) as invoker_count from rdb$procedures where rdb$procedure_name starting with 'RL_PRINT_'
  and rdb$sql_security is false and rdb$valid_blr=1;
select count(*) as grants_to_public from rdb$user_privileges where rdb$user='PUBLIC'
  and rdb$relation_name starting with 'RL_';
rollback;
