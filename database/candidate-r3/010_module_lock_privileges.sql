-- PROPOSED forward migration 010. Not part of the accepted active package.
-- R3 module-only locking privileges; never grant these to users or roles.
-- Apply atomically with its pinned ledger row, only after backup and copy rehearsal.
-- @statement
GRANT UPDATE (ACTIVE) ON PACKING_PROFILE TO PROCEDURE RL_SAVE_PRODUCT;
-- @statement
GRANT UPDATE (ACTIVE) ON CUSTOMER TO PROCEDURE RL_SAVE_DELIVERY_ADDRESS, PROCEDURE RL_SAVE_DISPATCH_DRAFT;
-- @statement
GRANT UPDATE (ACTIVE) ON DELIVERY_ADDRESS TO PROCEDURE RL_SAVE_DISPATCH_DRAFT;
-- @statement
GRANT UPDATE (REVISION) ON PRODUCT TO PROCEDURE RL_SAVE_DISPATCH_DRAFT;
-- @statement
GRANT UPDATE (REVISION) ON DISPATCH TO PROCEDURE RL_LOAD_DISPATCH_DRAFT, PROCEDURE RL_CREATE_DISPATCH_CORRECTION;
