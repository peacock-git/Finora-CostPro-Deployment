create or replace FUNCTION f_get_value_formula
(
    p_entity     IN fm_parameter_formula_hdr.entity%TYPE,
    p_element_id IN fm_parameter_formula_hdr.element_id%TYPE,
    p_hdr_id     IN fm_parameter_formula_hdr.parameter_formula_hdr_id%TYPE
)
RETURN VARCHAR2
IS
    v_value_formula VARCHAR2(32767);
    v_element_code  fm_element_master.element_code%TYPE;
BEGIN
    SELECT em.element_code
      INTO v_element_code
      FROM fm_element_master em
     WHERE em.entity = p_entity
       AND em.element_id = p_element_id;

    SELECT v_element_code || ' = ' ||
           NVL(
               LISTAGG(
                   CASE pfd.token_type
                       WHEN 'ELEMENT' THEN em.element_code
                       WHEN 'SYSTEM'  THEN em.element_code
                       WHEN 'PRODUCT' THEN pm.product_code
                       ELSE pfd.token_value
                   END,
                   ' '
               ) WITHIN GROUP (ORDER BY pfd.print_seq_no),
               'Not Defined'
           )
      INTO v_value_formula
      FROM fm_parameter_formula_hdr pfh
      LEFT JOIN fm_parameter_formula_dtl pfd
        ON pfd.entity = pfh.entity
       AND pfd.parameter_formula_hdr_id =
           pfh.parameter_formula_hdr_id
      LEFT JOIN fm_element_master em
        ON em.entity = pfd.entity
       AND em.element_id = pfd.token_value
       AND pfd.token_type IN ('ELEMENT', 'SYSTEM')
      LEFT JOIN fm_product_master pm
        ON pm.entity = pfd.entity
       AND pm.product_id = pfd.token_value
       AND pfd.token_type = 'PRODUCT'
     WHERE pfh.entity = p_entity
       AND pfh.element_id = p_element_id
       AND pfh.parameter_formula_hdr_id = p_hdr_id
     GROUP BY pfh.parameter_formula_hdr_id;

    RETURN v_value_formula;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Not Defined';
END f_get_value_formula;
/