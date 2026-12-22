create or replace PROCEDURE p_validate_param_formula(p_entity                   VARCHAR2,
                                                     p_formula_hdr_id           VARCHAR2)
IS
CURSOR c0
    IS
SELECT *
  FROM fm_parameter_formula_hdr pfh
 WHERE pfh.entity = p_entity
   AND pfh.parameter_formula_hdr_id = p_formula_hdr_id;

   cr0                                   c0%ROWTYPE;

CURSOR c1
    IS
SELECT LISTAGG(CASE WHEN pfd.token_type IN ('ELEMENT', 'SYSTEM', 'PRODUCT', 'ALL_PRODUCT', 'FS_PRODUCT', 'SS_PRODUCT', 'LQ_PRODUCT') THEN '1' ELSE pfd.token_value END, ' ') WITHIN GROUP (ORDER BY pfd.print_seq_no) pfd_formula
  FROM fm_parameter_formula_dtl pfd
 WHERE pfd.entity = p_entity
   AND pfd.parameter_formula_hdr_id = p_formula_hdr_id;

   cr1                                  c1%ROWTYPE;

CURSOR c2(c_element_id                  VARCHAR2)
    IS
SELECT *
  FROM (SELECT parent_element_id,
               parent_element_code,
               child_element_id,
               child_element_code,
               print_seq_no,
               LEVEL AS dependency_level,
               SYS_CONNECT_BY_PATH(parent_element_id||' ['||parent_element_code, '] -> ')|| ' -> ' ||child_element_id ||' ['||child_element_code||']' AS dependency_path,
               CONNECT_BY_ISCYCLE AS is_cycle
         FROM (SELECT DISTINCT
                      fhd.element_id  AS parent_element_id,
                      (SELECT em.element_code FROM fm_element_master em WHERE em.entity = fhd.entity AND em.element_id = fhd.element_id) parent_element_code,
                      fdt.token_value AS child_element_id,
                      (SELECT em.element_code FROM fm_element_master em WHERE em.entity = fhd.entity AND em.element_id = fdt.token_value) child_element_code,
                      fdt.print_seq_no
                 FROM fm_parameter_formula_hdr fhd
                 JOIN fm_parameter_formula_dtl fdt
                   ON fhd.entity = fdt.entity
                  AND fhd.parameter_formula_hdr_id = fdt.parameter_formula_hdr_id
                WHERE fhd.entity = p_entity)
        START WITH parent_element_id = c_element_id
      CONNECT BY NOCYCLE PRIOR child_element_id = parent_element_id
        ORDER SIBLINGS BY print_seq_no)
 WHERE is_cycle = 1;

    cr2                                 c2%ROWTYPE;

    v_formula_result                    VARCHAR2(4000);

BEGIN

    OPEN c0;
    FETCH c0 INTO cr0;

        IF c0%NOTFOUND THEN
            RAISE_APPLICATION_ERROR(-20999, 'Parameter Formula Header not found.');
        ELSE
    
            OPEN c1;
            FETCH c1 INTO cr1;

                IF c1%NOTFOUND THEN
                    RAISE_APPLICATION_ERROR(-20999, 'Parameter Formula details not found.');
                ELSE

                    BEGIN

                        EXECUTE IMMEDIATE 'SELECT ' || cr1.pfd_formula || ' FROM dual' INTO v_formula_result;

                        EXCEPTION WHEN OTHERS THEN
                            RAISE_APPLICATION_ERROR(-20999, 'Formula is invalid. Please check the operators, brackets, and formula sequence.');

                    END;

                    OPEN c2(cr0.element_id);
                    FETCH c2 INTO cr2;

                        IF c2%FOUND THEN
                            RAISE_APPLICATION_ERROR(-20999,'Circular dependency detected in the formula: '||cr2.dependency_path||'. Please review the dependent formulas and remove the circular reference.');
                        END IF;

                    CLOSE c2;

                END IF;

            CLOSE c1;

        END IF;
    
    CLOSE c0;

END;
/