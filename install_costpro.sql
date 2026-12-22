-- =====================================================================
-- Finora CostPro - Hitech installation driver
-- Run from the Hitech_Deployment folder using SQLcl / SQL*Plus.
--
-- IMPORTANT:
-- 1. Fresh-schema installation only. Do not run against an existing
--    application schema without a reviewed upgrade/migration plan.
-- 2. Review README.md and replace client-specific setup values first.
-- 3. Place all listed scripts in their respective folders.
-- 4. Geometry XML loading is deliberately a separate/manual stage until
--    the approved XML loader script and XML format are confirmed.
-- 5. APEX application import is performed separately in APEX.
-- =====================================================================

SET ECHO ON
SET FEEDBACK ON
SET SERVEROUTPUT ON
SET DEFINE OFF
SET SQLBLANKLINES ON
WHENEVER SQLERROR EXIT SQL.SQLCODE
SPOOL costpro_installation.log

PROMPT ================================================================
PROMPT Finora CostPro installation started
PROMPT ================================================================

PROMPT [01/08] Creating tables, triggers and constraints
@01_Tables/Table_script.sql

PROMPT [02/08] Creating functions
@02_Functions/f_get_entity_default.sql
@02_Functions/f_get_user_permissions.sql
@02_Functions/f_get_value_formula.sql
@02_Functions/fm_get_next_id.sql

PROMPT [03/08] Creating procedures
@03_Procedures/p_cost_calc_prep_new.sql
@03_Procedures/p_cost_calculate_new.sql
@03_Procedures/p_generate_final_cost.sql
@03_Procedures/p_rm_price_copy.sql
@03_Procedures/p_validate_param_formula.sql
@03_Procedures/p_validate_product_bom.sql

PROMPT [04/08] Creating authentication package specification and body
@04_Packages/peacock_authenticate_user.sql
@04_Packages/peacock_authenticate_user.plb

PROMPT [05/08] Creating views
@05_Views/vw_formula_tree.sql

PROMPT [06/08] Geometry data
PROMPT Manual step: load 06_Geometry_Data/india_state_geometry.xml into FM_STATE_MAP
PROMPT Do not continue until the approved XML load process has completed.
PAUSE Press Enter after FM_STATE_MAP geometry data has been loaded, or Ctrl+C to stop...

PROMPT [07/08] Inserting initial setup data
@07_Setup_Data/FinoraSetup.sql

PROMPT [08/08] Validating database objects
@09_Validation/verify_installation.sql

PROMPT ================================================================
PROMPT Finora CostPro installation script completed
PROMPT Review costpro_installation.log and resolve all errors.
PROMPT Import the APEX application separately; see README.md.
PROMPT ================================================================

SPOOL OFF
EXIT SUCCESS
