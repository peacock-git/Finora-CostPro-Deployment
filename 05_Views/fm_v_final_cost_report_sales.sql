
  CREATE OR REPLACE FORCE EDITIONABLE VIEW "FM_V_FINAL_COST_REPORT_SALES" ("ENTITY", "PRICE_YEAR_MONTH", "PRICE_SOURCE", "REVISION_NO", "COST_CALC_TYPE", "COST_CALC_DOC_NO", "COST_CALC_SEQ_NO", "PRODUCT_ID", "PRODUCT_CODE", "PRODUCT_NAME", "GROUP_ID", "SUB_GROUP_ID", "RUN_ID", "PRODUCT_COST_ID", "PACKING_COST_ID", "IS_STANDARD_PACKING_FLAG", "PACK_NO", "SALES_TYPE_ID", "SALES_TYPE_NAME", "DISTRICT_CODE", "DISTRICT_NAME", "PAY_TERM_ID", "PAY_TERM_NAME", "CREDIT_DAYS", "MARGIN_AVAILABLE_FLAG", "FREIGHT_AVAILABLE_FLAG", "MARGIN_PERCENTAGE", "MARGIN_PRICE", "FINAL_PRICE_WO_FREIGHT", "FREIGHT_RATE", "FINAL_PRICE", "SPECIAL_FREIGHT_RATE", "SPECIAL_FINAL_PRICE") AS 
  SELECT p.entity,
       p.price_year_month,
       p.price_source,
       p.revision_no,
       p.cost_calc_type,
       p.cost_calc_doc_no,
       p.cost_calc_seq_no,
       p.product_id,
       p.product_code,
       p.product_name,
       p.group_id,
       p.sub_group_id,
       p.run_id,
       p.product_cost_id,

       pk.packing_cost_id,
       pk.is_standard_packing_flag,
       pk.pack_no,

       s.sales_type_id,
       s.sales_type_name,
       s.district_code,
       s.district_name,
       s.pay_term_id,
       s.pay_term_name,
       s.credit_days,
       s.margin_available_flag,
       s.freight_available_flag,
       s.margin_percentage,
       s.margin_price,
       s.final_price_wo_freight,
       s.freight_rate,
       s.final_price,
       s.special_freight_rate,
       s.special_final_price

  FROM fm_v_final_cost_report_product p
  JOIN fm_v_final_cost_report_packing pk
    ON pk.entity = p.entity
   AND pk.run_id = p.run_id
   AND pk.product_cost_id = p.product_cost_id
  JOIN fm_final_cost_sales s
    ON s.entity = pk.entity
   AND s.run_id = pk.run_id
   AND s.product_cost_id = pk.product_cost_id
   AND s.packing_cost_id = pk.packing_cost_id
 WHERE p.price_source = 'FG'
   AND p.revision_no = 0;