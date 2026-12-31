create or replace PROCEDURE p_cost_calc_prep_new(p_entity                       VARCHAR2,
                                                 p_doc_no                       VARCHAR2,
                                                 p_user                         VARCHAR2)
IS

    CURSOR c0
        IS
    SELECT *
      FROM fm_cost_calc_hdr cch
     WHERE cch.entity = p_entity
       AND cch.doc_no = p_doc_no;

       cr0                                          c0%ROWTYPE;

    CURSOR c1
        IS
    SELECT *
      FROM fm_cost_calc_ln ccl
     WHERE ccl.entity = p_entity
       AND ccl.doc_no = p_doc_no
     ORDER BY ccl.seq_no;

    CURSOR c2(c_seq_no                              NUMBER,
              c_par_product_id                      VARCHAR2)
        IS
    SELECT *
      FROM fm_cost_calc_prep ccp
     WHERE ccp.entity = p_entity
       AND ccp.doc_no = p_doc_no
       AND ccp.seq_no = c_seq_no
       AND ccp.source_product_id = c_par_product_id
       AND ccp.calc_type = 'PRODUCT' 
       AND ccp.calc_sub_type IN ('RM', 'SFG', 'OTHER');

    CURSOR c3(c_seq_no                              NUMBER,
              c_par_product_id                      VARCHAR2)
        IS
    SELECT *
      FROM fm_cost_calc_prep ccp
     WHERE ccp.entity = p_entity
       AND ccp.doc_no = p_doc_no
       AND ccp.seq_no = c_seq_no
       AND ccp.source_product_id = c_par_product_id
       AND (ccp.calc_type IN ('PARAMETER') AND ccp.calc_sub_type IN ('VALUE'))
       AND ccp.source_element_id IS NULL
     UNION ALL
    SELECT *
      FROM fm_cost_calc_prep ccp
     WHERE ccp.entity = p_entity
       AND ccp.doc_no = p_doc_no
       AND ccp.seq_no = c_seq_no
       AND ccp.product_id = c_par_product_id
       AND ccp.source_product_id IS NULL
       AND (ccp.calc_type IN ('SYSTEM') AND ccp.calc_sub_type IN ('ELEMENT'));

    v_dtl_sub_seq_no                            fm_cost_calc_dtls.sub_seq_no%TYPE;
    v_element_sub_seq_no                        fm_cost_calc_cost_element.sub_seq_no%TYPE;
    v_par_product_id                            fm_cost_calc_ln.product_id%TYPE;
    v_product_type                              fm_cost_calc_dtls.product_type%TYPE;
    v_product_semi_solid_pct                    fm_cost_calc_dtls.product_semi_solid_pct%TYPE;
    v_solid_qty                                 fm_cost_calc_dtls.solid_qty%TYPE;
    v_liquid_qty                                fm_cost_calc_dtls.liquid_qty%TYPE;

BEGIN

    OPEN c0;
    FETCH c0 INTO cr0;

        IF c0%NOTFOUND THEN
            RAISE_APPLICATION_ERROR(-20999, 'Cost Calculation Header not found.');
        ELSE

            UPDATE fm_cost_calc_hdr
               SET calc_user = NULL,
                   calc_date = NULL
             WHERE entity = p_entity
               AND doc_no = p_doc_no;

            UPDATE fm_cost_calc_ln
               SET product_price = 0,
                   status = 'NC'
             WHERE entity = p_entity
               AND doc_no = p_doc_no;

            DELETE
              FROM fm_cost_calc_error_log
             WHERE entity = p_entity
               AND doc_no = p_doc_no;

            DELETE FROM fm_cost_calc_prep
             WHERE entity = p_entity
               AND doc_no = p_doc_no;

            DELETE FROM fm_cost_calc_dtls
             WHERE entity = p_entity
               AND doc_no = p_doc_no;

            DELETE FROM fm_cost_calc_cost_element
             WHERE entity = p_entity
               AND doc_no = p_doc_no;

            FOR cr1 IN c1
            LOOP

                p_cost_calculate_new(p_entity,
                                     p_doc_no,
                                     cr1.seq_no,
                                     cr1.product_id,
                                     cr1.formula_type_id,
                                     NULL,
                                     cr0.calc_year_period,                                     
                                     p_user,
                                     cr0.calc_type);

                v_dtl_sub_seq_no := 1;    

                FOR cr2 IN c2(cr1.seq_no, cr1.product_id)
                LOOP

                    BEGIN

                    SELECT product_type,
                           product_semi_solid_pct
                      INTO v_product_type,
                           v_product_semi_solid_pct
                      FROM fm_product_master
                     WHERE entity = p_entity
                       AND product_id = cr2.product_id;
                    
                        EXCEPTION WHEN OTHERS THEN
                            RAISE_APPLICATION_ERROR(-20001, 'Unexcepted error occurred while fetching Product Type.');

                    END;

                    IF v_product_type = 'FULL_SOLID' THEN
                        v_solid_qty  := cr2.quantity;
                        v_liquid_qty := 0;
                    ELSIF v_product_type = 'SEMI_SOLID' THEN
                        v_solid_qty := ROUND(cr2.quantity * (v_product_semi_solid_pct / 100), 3);
                        v_liquid_qty := cr2.quantity - v_solid_qty;
                    ELSE
                        v_solid_qty  := 0;
                        v_liquid_qty := cr2.quantity;
                    END IF;
                        
                    INSERT INTO fm_cost_calc_dtls(doc_no,
                                                  entity,
                                                  seq_no,
                                                  sub_seq_no,
                                                  product_type,
                                                  product_semi_solid_pct,
                                                  solid_qty,
                                                  liquid_qty,
                                                  product_id,
                                                  parent_product_id,
                                                  product_qty,
                                                  product_price,
                                                  product_total,
                                                  formula_type_id,
                                                  created_by,
                                                  created_date)
                                           VALUES(p_doc_no,                             --doc_no
                                                  p_entity,                             --entity
                                                  cr2.seq_no,                           --seq_no
                                                  v_dtl_sub_seq_no,                     --sub_seq_no
                                                  v_product_type,                       --product_type
                                                  v_product_semi_solid_pct,             --product_semi_solid_pct
                                                  v_solid_qty,                          --solid_qty
                                                  v_liquid_qty,                         --liquid_qty
                                                  cr2.product_id,                       --product_id
                                                  cr2.source_product_id,                --product_id
                                                  cr2.quantity,                         --product_qty
                                                  cr2.price,                            --product_price
                                                  cr2.total_price,                      --product_total
                                                  cr1.formula_type_id,                  --formula_type_id
                                                  p_user,                               --created_by
                                                  CURRENT_DATE);                        --created_date

                        v_dtl_sub_seq_no := v_dtl_sub_seq_no + 1;

                END LOOP c2;

                v_element_sub_seq_no := 1;

                FOR cr3 IN c3(cr1.seq_no, cr1.product_id)
                LOOP

                    INSERT INTO fm_cost_calc_cost_element(doc_no,
                                                          entity,
                                                          seq_no,
                                                          sub_seq_no,
                                                          parent_product_id,
                                                          element_id,
                                                          element_value,
                                                          formula_type_id,
                                                          created_by,
                                                          created_date)
                                                   VALUES(p_doc_no,
                                                          p_entity,
                                                          cr3.seq_no,
                                                          v_element_sub_seq_no,
                                                          CASE WHEN cr3.calc_type IN ('SYSTEM') AND cr3.calc_sub_type IN ('ELEMENT') THEN cr3.product_id ELSE cr3.source_product_id END,
                                                          cr3.element_id,
                                                          cr3.element_value,
                                                          cr1.formula_type_id,
                                                          p_user,
                                                          CURRENT_DATE);

                    v_element_sub_seq_no := v_element_sub_seq_no + 1;

                END LOOP c3;

            END LOOP c1;

            p_generate_final_cost(p_entity,
								  p_doc_no,
								  p_user);

            UPDATE fm_cost_calc_hdr
               SET calc_user = p_user,
                   calc_date = CURRENT_DATE
             WHERE entity = p_entity
               AND doc_no = p_doc_no;

        END IF;

    CLOSE c0;

    COMMIT;
    
END;
/