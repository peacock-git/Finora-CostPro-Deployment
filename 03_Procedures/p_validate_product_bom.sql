create or replace PROCEDURE p_validate_product_bom (p_entity                            VARCHAR2,
                                                    p_formula_hdr_id                    VARCHAR2,
                                                    p_formula_rev_no                    NUMBER)
IS

    CURSOR c0
        IS
    SELECT *
      FROM fm_formula_hdr fh
     WHERE fh.entity = p_entity
       AND fh.formula_hdr_id = p_formula_hdr_id
       AND fh.revision_no = p_formula_rev_no;

    cr0                                         c0%ROWTYPE;


    CURSOR c1 (c_product_id                     VARCHAR2)
        IS
    SELECT *
      FROM (SELECT entity,
                   parent_product_id,
                   parent_product_code,
                   child_product_id,
                   child_product_code,
                   LEVEL AS dependency_level,
                   SYS_CONNECT_BY_PATH(parent_product_id || ' [' || parent_product_code, '] -> ' ) || ' -> ' || child_product_id || ' [' || child_product_code || ']' AS dependency_path,
                   CONNECT_BY_ISCYCLE AS is_cycle
              FROM (SELECT DISTINCT
                           fh.entity,
                           fh.product_id AS parent_product_id,
                           (SELECT pm.product_code FROM fm_product_master pm WHERE pm.entity = fh.entity AND pm.product_id = fh.product_id) AS parent_product_code,
                           fd.material_product_id AS child_product_id,
                           (SELECT pm.product_code FROM fm_product_master pm WHERE pm.entity = fh.entity AND pm.product_id = fd.material_product_id) AS child_product_code
                      FROM fm_formula_hdr fh
                      JOIN fm_formula_dtl fd
                        ON fh.entity = fd.entity
                       AND fh.formula_hdr_id = fd.formula_hdr_id
                       AND fh.revision_no = fd.revision_no
                     WHERE fh.entity = p_entity
                       AND ((fh.formula_hdr_id = p_formula_hdr_id AND fh.revision_no = p_formula_rev_no)
                        OR fh.formula_status = 'APPROVED'))
                 START WITH parent_product_id = c_product_id
               CONNECT BY NOCYCLE PRIOR child_product_id = parent_product_id
                              AND PRIOR entity = entity)
         WHERE is_cycle = 1;

    cr1                                         c1%ROWTYPE;

BEGIN

    OPEN c0;
    FETCH c0 INTO cr0;

        IF c0%NOTFOUND THEN
            RAISE_APPLICATION_ERROR(-20999, 'Product BOM Header not found.');
        END IF;

    CLOSE c0;

    OPEN c1(cr0.product_id);
    FETCH c1 INTO cr1;

        IF c1%FOUND THEN
            RAISE_APPLICATION_ERROR(-20999, 'Circular BOM relationship detected: ' || cr1.dependency_path || '. Please review the BOM structure and remove the circular reference.');
        END IF;

    CLOSE c1;

END;
/