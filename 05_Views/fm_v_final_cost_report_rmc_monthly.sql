
  CREATE OR REPLACE FORCE EDITIONABLE VIEW "FM_V_FINAL_COST_REPORT_RMC_MONTHLY" ("ENTITY", "PRODUCT_ID", "COST_CALC_TYPE", "PRICE_YEAR_MONTH", "MONTHLY_RMC") AS 
  SELECT d.entity,
       d.product_id,
       d.cost_calc_type,
       h.price_year_month,
       AVG(d.unit_price) monthly_rmc
  FROM fm_product_price_dtl d
  JOIN fm_product_price_hdr h
    ON h.entity = d.entity
   AND h.price_hdr_id = d.price_hdr_id
 WHERE h.price_source = 'FG'
   AND d.revision_no = 0
 GROUP BY d.entity,
          d.product_id,
          d.cost_calc_type,
          h.price_year_month;