
  CREATE OR REPLACE FORCE EDITIONABLE VIEW "FM_V_FINAL_COST_REPORT_PRODUCT" ("ENTITY", "PRICE_HDR_ID", "PRODUCT_ID", "COST_CALC_TYPE", "COST_CALC_DOC_NO", "COST_CALC_SEQ_NO", "REVISION_NO", "PRICE_YEAR_MONTH", "PRICE_SOURCE", "PRODUCT_CODE", "PRODUCT_NAME", "GROUP_ID", "SUB_GROUP_ID", "RUN_ID", "PRODUCT_COST_ID", "FORMULA_TYPE_NAME", "OVERHEAD_NAME", "OVERHEAD_PERCENTAGE", "TAG_OVERHEAD_PERCENTAGE", "RMC", "OHC", "RMC_OHC") AS 
  SELECT d.entity,
       d.price_hdr_id,
       d.product_id,
       d.cost_calc_type,
       d.cost_calc_doc_no,
       d.cost_calc_seq_no,
       d.revision_no,
       h.price_year_month,
       h.price_source,
       pm.product_code,
       pm.product_name,
       pm.group_id,
       pm.sub_group_id,
       r.run_id,
       f.product_cost_id,
       f.formula_type_name,
       f.overhead_name,
       f.overhead_percentage,
       f.tag_overhead_percentage,
       f.rmc,
       f.ohc,
       f.rmc_ohc
  FROM fm_product_price_dtl d
  JOIN fm_product_price_hdr h
    ON h.entity = d.entity
   AND h.price_hdr_id = d.price_hdr_id
  JOIN fm_product_master pm
    ON pm.entity = d.entity
   AND pm.product_id = d.product_id
  JOIN fm_final_cost_run_hdr r
    ON r.entity = d.entity
   AND r.cost_calc_doc_no = d.cost_calc_doc_no
   AND r.run_status = 'COMPLETED'
  JOIN fm_final_cost_product f
    ON f.entity = r.entity
   AND f.run_id = r.run_id
   AND f.product_id = d.product_id
   AND f.cost_calc_doc_no = d.cost_calc_doc_no
   AND f.cost_calc_seq_no = d.cost_calc_seq_no
 WHERE h.price_source = 'FG'
   AND d.revision_no = 0
   AND h.status = 'APPROVED'
   AND d.cost_calc_type IN ('ACTUAL', 'FORECAST');