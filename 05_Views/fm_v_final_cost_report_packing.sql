
  CREATE OR REPLACE FORCE EDITIONABLE VIEW "FM_V_FINAL_COST_REPORT_PACKING" ("ENTITY", "RUN_ID", "PRODUCT_COST_ID", "PACKING_COST_ID", "IS_STANDARD_PACKING_FLAG", "PACKING_PRODUCT_NAME", "ACTUAL_CAPACITY", "FILL_CAPACITY", "PACKING_RATE", "PACKING_PRICE", "RMC_OHC_PACKING_COST", "PACK_NO") AS 
  SELECT pk.entity,
       pk.run_id,
       pk.product_cost_id,
       pk.packing_cost_id,
       pk.is_standard_packing_flag,
       pk.packing_product_name,
       pk.actual_capacity,
       pk.fill_capacity,
       pk.packing_rate,
       pk.packing_price,
       pk.rmc_ohc_packing_cost,
       ROW_NUMBER() OVER (
           PARTITION BY pk.product_cost_id,
                        pk.is_standard_packing_flag
           ORDER BY pk.packing_cost_id
       ) pack_no
  FROM fm_final_cost_packing pk;