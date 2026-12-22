-- Finora CostPro post-installation validation
SET PAGESIZE 100
SET LINESIZE 220
SET FEEDBACK ON

PROMPT === Invalid objects ===
SELECT object_type, object_name, status
  FROM user_objects
 WHERE status <> 'VALID'
 ORDER BY object_type, object_name;

PROMPT === Compilation errors ===
SELECT name, type, line, position, text
  FROM user_errors
 ORDER BY name, sequence;

PROMPT === Core application objects ===
SELECT object_type, COUNT(*) object_count
  FROM user_objects
 WHERE object_name IN (
       'FM_COST_CALC_ERROR_LOG','FM_STATE_MAP','PEACOCK_ENTITY','PEACOCK_USERS',
       'FM_CURRENCY','FM_DISTRICT_MASTER','FM_STATE_MASTER','FM_UOM_MASTER',
       'FM_ELEMENT_MASTER','FM_PRODUCT_MASTER','FM_FORMULA_HDR',
       'FM_PRODUCT_PRICE_HDR','FM_FINAL_COST_RUN_HDR',
       'F_GET_ENTITY_DEFAULT','F_GET_USER_PERMISSIONS','F_GET_VALUE_FORMULA',
       'FM_GET_NEXT_ID','P_COST_CALC_PREP_NEW','P_COST_CALCULATE_NEW',
       'P_GENERATE_FINAL_COST','P_RM_PRICE_COPY','P_VALIDATE_PARAM_FORMULA',
       'P_VALIDATE_PRODUCT_BOM','PEACOCK_AUTHENTICATE_USER','VW_FORMULA_TREE'
 )
 GROUP BY object_type
 ORDER BY object_type;

PROMPT === State geometry count ===
SELECT COUNT(*) AS state_geometry_rows FROM fm_state_map;

PROMPT === Entity setup ===
SELECT entity_id, entity, entity_name, active_flag
  FROM peacock_entity
 WHERE entity = 'COST';

PROMPT === Administrator setup (verify account; do not display password hash) ===
SELECT username, entity, role_code, is_active, is_locked
  FROM peacock_users
 WHERE entity = 'COST';

PROMPT === Initial master-data counts ===
SELECT 'CURRENCY' master_name, COUNT(*) row_count FROM fm_currency
UNION ALL
SELECT 'STATE', COUNT(*) FROM fm_state_master
UNION ALL
SELECT 'DISTRICT', COUNT(*) FROM fm_district_master
UNION ALL
SELECT 'UOM', COUNT(*) FROM fm_uom_master
UNION ALL
SELECT 'ELEMENT', COUNT(*) FROM fm_element_master;
