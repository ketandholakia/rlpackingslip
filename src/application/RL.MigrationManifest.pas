unit RL.MigrationManifest;

interface

uses
  RL.SchemaCompatibility;

const
  StageLedgerFile = 'database/stages/000_stage_ledger.sql';
  StageLedgerSHA256 = '26da5082ca01497af7e7b06b344623e8c28fc867372858f4535745f515a61ea4';
  StageBackfillFile = 'database/stages/005_backfill.sql';
  StageBackfillSHA256 = '30d1b91d7639e5b46cdc880c7a50cef4aed57fe78314bca8d4a9e3576bbf99f2';
  StageAccessFile = 'database/stages/005_stage_access.sql';
  StageAccessSHA256 = '6f42bb293285a3113c08c725af9284f0e426658fb81a47a0f407fda1ec624520';

  InitialMigrationFile = 'database/001_initial.sql';
  InitialMigrationSHA256 = '4e9ef8ac18f2a3ed86d6941eb689fe8e8caaa1ec42337fd892a7a6f37fc3c8aa';
  AuthorizationMigrationFile = 'database/002_authorization.sql';
  AuthorizationMigrationSHA256 = 'c7202f031574998ecf1b727ac00890eb4535166c1980f5bfd6d84bc394a25f89';
  CustomerMastersMigrationFile = 'database/003_customer_masters.sql';
  CustomerMastersMigrationSHA256 = '2d7676b4ce937010313488f803d46b8c9094c21adad0eedc3efb77fedd0f186f';
  CatalogMastersMigrationFile = 'database/004_catalog_masters.sql';
  CatalogMastersMigrationSHA256 = '1937de92b283a4bc374d2892f0f51ddaf0caefb38c84a8b8310e662494605e56';
  DispatchDraftsMigrationFile = 'database/005_dispatch_drafts.sql';
  DispatchDraftsMigrationSHA256 = '41fc2610a16e19adccaa9c32164fd5f66468e15d2bbffa5c80bbc3c5d7eb4c88';
  DispatchIssueMigrationFile = 'database/006_dispatch_issue.sql';
  DispatchIssueMigrationSHA256 = '1121e569c8e667c23981ea768b14179738920fc4225a3878882cfb9dff3ad90c';
  DispatchLifecycleMigrationFile = 'database/007_dispatch_lifecycle.sql';
  DispatchLifecycleMigrationSHA256 = '245d774278611f4119b55929ac029ad1f30c6756b6429cf4ead32117339e6354';

  IssuedSlipPreviewMigrationFile = 'database/008_issued_slip_preview.sql';
  IssuedSlipPreviewMigrationSHA256 = '5392880c976d7479c588adcf2bd3cca3fadd25c75fbbb8d834ccbc4aa64dafdf';

  ProtectedQueueMigrationFile = 'database/009_protected_queue.sql';
  ProtectedQueueMigrationSHA256 = '5d162a1d224728fdb542962ea051cb18651c77cfbdb14bbc30dd558ed22a59b5';

  ModuleLocksMigrationFile = 'database/010_module_lock_privileges.sql';
  ModuleLocksMigrationSHA256 = 'ba7be05a5806357fbbff25f2e907046ca2266f67034685a0dc671a53b1cc5eb6';

  IssuedCatalogMigrationFile = 'database/011_protected_issued_label_catalog.sql';
  IssuedCatalogMigrationSHA256 = 'f77b011bbeaf83224c1fc6d3580c3a038b64180776d16569ed2feaca01534f3f';

  PrintSupersessionMigrationFile = 'database/012_print_request_supersession_guard.sql';
  PrintSupersessionMigrationSHA256 = 'be35ae1fabbe2d0cb61615124c7c7b54f8a65df2a2b24e711f4253575631f20a';

  ProtectedAgentQueueContractFile = 'database/013_protected_agent_queue_contract.sql';
  ProtectedAgentQueueContractSHA256 = '4874e56bd790fff8a177c5b0c8e050df882b8dc21071028ed3f666f1cd4e6039';

  PrintCenterReadersMigrationFile = 'database/014_protected_print_center_readers.sql';
  PrintCenterReadersMigrationSHA256 = 'b1c1be79e9fedd7a16a710b881afd5f2b8676d02e4d5e0e2990d6dd719ee7433';

  OperationalStatusMigrationFile = 'database/015_protected_print_operational_status.sql';
  OperationalStatusMigrationSHA256 = '96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694';

  ProtectedIssueMigrationFile = 'database/016_protected_dispatch_issue.sql';
  ProtectedIssueMigrationSHA256 = '36333e87ecd04e34e17405bf688b3e7e0876787cd97d077b5b83e0780a27ea50';

  LabelSetupMigrationFile = 'database/017_label_setup_publication.sql';
  DispatchImportMigrationFile = 'database/018_dispatch_import.sql';
  DispatchImportMigrationSHA256 = '6559d52976f1eb31fcd3f3977d2fbb6664b3d3eddb939acaf308559f796f1bac';
  LabelSetupMigrationSHA256 = '0fa8f5af14958ad37867ecf45107a9aca57ced328ce2f098a0f908e847cb382a';

function FoundationMigrationManifest: TArray<TMigrationStamp>;
function MastersMigrationManifest: TArray<TMigrationStamp>;
function CurrentMigrationManifest: TArray<TMigrationStamp>;

implementation

function FoundationMigrationManifest: TArray<TMigrationStamp>;
begin
  SetLength(Result, 2);
  Result[0].Version := 1;
  Result[0].Checksum := InitialMigrationSHA256;
  Result[1].Version := 2;
  Result[1].Checksum := AuthorizationMigrationSHA256;
end;

function MastersMigrationManifest: TArray<TMigrationStamp>;
begin
  Result := FoundationMigrationManifest;
  SetLength(Result, 4);
  Result[2].Version := 3;
  Result[2].Checksum := CustomerMastersMigrationSHA256;
  Result[3].Version := 4;
  Result[3].Checksum := CatalogMastersMigrationSHA256;
end;

function CurrentMigrationManifest: TArray<TMigrationStamp>;
begin
  Result := MastersMigrationManifest;
  SetLength(Result, 18);
  Result[4].Version := 5;
  Result[4].Checksum := DispatchDraftsMigrationSHA256;
  Result[5].Version := 6;
  Result[5].Checksum := DispatchIssueMigrationSHA256;
  Result[6].Version := 7;
  Result[6].Checksum := DispatchLifecycleMigrationSHA256;
  Result[7].Version := 8;
  Result[7].Checksum := IssuedSlipPreviewMigrationSHA256;
  Result[8].Version := 9;
  Result[8].Checksum := ProtectedQueueMigrationSHA256;
  Result[9].Version := 10;
  Result[9].Checksum := ModuleLocksMigrationSHA256;
  Result[10].Version := 11;
  Result[10].Checksum := IssuedCatalogMigrationSHA256;
  Result[11].Version := 12;
  Result[11].Checksum := PrintSupersessionMigrationSHA256;
  Result[12].Version := 13;
  Result[12].Checksum := ProtectedAgentQueueContractSHA256;
  Result[13].Version := 14;
  Result[13].Checksum := PrintCenterReadersMigrationSHA256;
  Result[14].Version := 15;
  Result[14].Checksum := OperationalStatusMigrationSHA256;
  Result[15].Version := 16;
  Result[15].Checksum := ProtectedIssueMigrationSHA256;
  Result[16].Version := 17;
  Result[16].Checksum := LabelSetupMigrationSHA256;
  Result[17].Version := 18;
  Result[17].Checksum := DispatchImportMigrationSHA256;
end;

end.
