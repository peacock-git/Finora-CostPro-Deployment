
  CREATE OR REPLACE FORCE EDITIONABLE VIEW "VW_FORMULA_TREE" ("PARAMETER_FORMULA_HDR_ID", "ENTITY", "HDR_ELEMENT_ID", "HDR_ELEMENT_CODE", "HDR_ELEMENT_NAME", "PRINT_SEQ_NO", "TOKEN_TYPE", "TOKEN_VALUE", "TOKEN_LABEL", "VALUE_FORMULA") AS 
  WITH element_master AS
(
    SELECT entity,
           element_id,
           element_name,
           element_code
      FROM fm_element_master
),
product_master AS
(
    SELECT entity,
           product_id,
           product_name,
           product_code
      FROM fm_product_master
)
SELECT pfh.parameter_formula_hdr_id,
       pfh.entity,
       pfh.element_id AS hdr_element_id,
       hem.element_code AS hdr_element_code,
       hem.element_name AS hdr_element_name,
       pfd.print_seq_no,
       pfd.token_type,
       pfd.token_value,
       CASE pfd.token_type
           WHEN 'ELEMENT' THEN em.element_code
           WHEN 'SYSTEM'  THEN em.element_code
           WHEN 'PRODUCT' THEN pm.product_code
           WHEN 'CONSTANT' THEN pfd.token_value
           WHEN 'FUNCTION' THEN pfd.token_value
           WHEN 'OPERATOR' THEN pfd.token_value
           ELSE pfd.token_value
       END AS token_label,
       LISTAGG(
           CASE pfd.token_type
               WHEN 'ELEMENT' THEN em.element_code
               WHEN 'SYSTEM'  THEN em.element_code
               WHEN 'PRODUCT' THEN pm.product_code
               WHEN 'CONSTANT' THEN pfd.token_value
               WHEN 'FUNCTION' THEN pfd.token_value
               WHEN 'OPERATOR' THEN pfd.token_value
               ELSE pfd.token_value
           END,
           ' '
       ) WITHIN GROUP (
           ORDER BY pfd.print_seq_no
       ) OVER (
           PARTITION BY pfh.entity,
                        pfh.parameter_formula_hdr_id
       ) AS value_formula
  FROM fm_parameter_formula_hdr pfh
  JOIN fm_parameter_formula_dtl pfd
    ON pfh.entity = pfd.entity
   AND pfh.parameter_formula_hdr_id =
       pfd.parameter_formula_hdr_id
  LEFT JOIN element_master em
    ON em.entity = pfd.entity
   AND em.element_id = pfd.token_value
   AND pfd.token_type IN ('ELEMENT', 'SYSTEM')
  LEFT JOIN element_master hem
    ON hem.entity = pfh.entity
   AND hem.element_id = pfh.element_id
  LEFT JOIN product_master pm
    ON pm.entity = pfd.entity
   AND pm.product_id = pfd.token_value
   AND pfd.token_type = 'PRODUCT';