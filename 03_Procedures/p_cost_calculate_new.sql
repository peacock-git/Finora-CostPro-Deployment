create or replace PROCEDURE p_cost_calculate_new(p_entity                          VARCHAR2,
                                                 p_doc_no                           VARCHAR2,
                                                 p_seq_no                           NUMBER,
                                                 p_product_id                       VARCHAR2,
                                                 p_formula_type_id                  VARCHAR2,
                                                 p_sou_product_id                   VARCHAR2,
                                                 p_year_period                      VARCHAR2,
                                                 p_user                             VARCHAR2,
                                                 p_cost_type                        VARCHAR2    DEFAULT 'ACTUAL'
)
IS
    ----------------------------------------------------------------------
    -- VARIABLES
    ----------------------------------------------------------------------
    v_total_qty                                     NUMBER(22,6) := 0;
    v_total_value                                   NUMBER(22,6) := 0;
    v_product_price                                 NUMBER(22,6);
    v_sfg_price                                     NUMBER(22,6);
    v_dq_value                                      NUMBER(22,6);

    v_rm_cost_flag                                  VARCHAR2(1);
    v_round_off                                     NUMBER := 2;
    v_enable_std_param                              VARCHAR2(1) := 'Y';
    v_start_date                                    DATE := TRUNC(TO_DATE((p_year_period||'01'), 'YYYYMMDD'));
    v_end_date                                      DATE := LAST_DAY(TO_DATE((p_year_period||'01'), 'YYYYMMDD'));

    v_child_error_found                             BOOLEAN := FALSE;
    v_final_product_price                           NUMBER(22, 6);

    ----------------------------------------------------------------------
    -- ERROR INFORMATION
    ----------------------------------------------------------------------
    v_error_message                                 VARCHAR2(4000);
    v_error_type                                    VARCHAR2(50);
    v_error_element_id                              VARCHAR2(30);
    v_error_formula                                 VARCHAR2(32767);

    ----------------------------------------------------------------------
    -- CHECK BOM EXISTS
    ----------------------------------------------------------------------
    v_child_formula_type_id                         fm_formula_type.formula_type_id%TYPE;
    v_child_formula_type_name                       fm_formula_type.formula_type_name%TYPE;
    v_bom_found                                     BOOLEAN := FALSE;

    ----------------------------------------------------------------------
    -- GET PRODUCT CODE
    ----------------------------------------------------------------------
    FUNCTION f_get_product_dtl(p_product_id                      VARCHAR2,
                               p_rtn_column                      VARCHAR2  DEFAULT 'CODE') --CODE, NAME, TYPE, SS_PCT
    RETURN VARCHAR2
    IS
        v_product_code                          fm_product_master.product_code%TYPE;
        v_product_name                          fm_product_master.product_name%TYPE;
        v_product_type                          fm_product_master.product_type%TYPE;
        v_semi_solid_pct                        fm_product_master.product_semi_solid_pct%TYPE;

    BEGIN

        SELECT product_code, product_name, product_type, product_semi_solid_pct
          INTO v_product_code, v_product_name, v_product_type, v_semi_solid_pct
          FROM fm_product_master
         WHERE entity = p_entity
           AND product_id = p_product_id;

        IF p_rtn_column = 'CODE' THEN
            RETURN v_product_code;
        ELSIF p_rtn_column = 'NAME' THEN
            RETURN v_product_name;
        ELSIF p_rtn_column = 'TYPE' THEN
            RETURN v_product_type;
        ELSIF p_rtn_column = 'SS_PCT' THEN
            RETURN v_semi_solid_pct;
        ELSE
            RETURN p_product_id||' - '||v_product_code;
        END IF;

        EXCEPTION WHEN OTHERS THEN RETURN p_product_id;

    END;

    ----------------------------------------------------------------------
    -- GET ELEMENT CODE
    ----------------------------------------------------------------------
    FUNCTION f_get_element_dtl(p_element_id                      VARCHAR2,
                               p_rtn_column                      VARCHAR2  DEFAULT 'CODE') --CODE, NAME
    RETURN VARCHAR2
    IS
        v_element_code                         fm_element_master.element_code%TYPE;
        v_element_name                         fm_element_master.element_name%TYPE;
    BEGIN

        SELECT element_code, element_name
          INTO v_element_code, v_element_name
          FROM fm_element_master
         WHERE entity = p_entity
           AND element_id = p_element_id;

        IF p_rtn_column = 'CODE' THEN
            RETURN v_element_code;
        ELSIF p_rtn_column = 'NAME' THEN
            RETURN v_element_name;
        ELSE
            RETURN p_element_id||' - '||v_element_code;
        END IF;

        EXCEPTION WHEN OTHERS THEN RETURN p_element_id;

    END;

    ----------------------------------------------------------------------
    -- LOG COST CALCULATION ERROR
    ----------------------------------------------------------------------
    PROCEDURE p_log_error(p_entity                  VARCHAR2,
                          p_doc_no                  VARCHAR2,
                          p_seq_no                  NUMBER,
                          p_product_id              VARCHAR2,
                          p_source_product_id       VARCHAR2,
                          p_year_period             VARCHAR2,
                          p_error_code              NUMBER,
                          p_error_type              VARCHAR2,
                          p_error_message           VARCHAR2,
                          p_element_id              VARCHAR2 DEFAULT NULL,
                          p_formula_text            VARCHAR2 DEFAULT NULL)
    IS
        PRAGMA AUTONOMOUS_TRANSACTION;
        l_error_log_id                              VARCHAR2(10);
        v_product_code                              fm_cost_calc_error_log.product_code%TYPE;
        v_product_name                              fm_cost_calc_error_log.product_name%TYPE;
        v_source_product_code                       fm_cost_calc_error_log.source_product_code%TYPE;
        v_source_product_name                       fm_cost_calc_error_log.source_product_name%TYPE;
        v_element_code                              fm_cost_calc_error_log.element_code%TYPE;
        v_element_name                              fm_cost_calc_error_log.element_name%TYPE;
    BEGIN

        ------------------------------------------------------------------
        -- Generate ERROR LOG ID
        ------------------------------------------------------------------
        SELECT NVL(MAX(TO_NUMBER(error_log_id)), 0) + 100
          INTO l_error_log_id
          FROM fm_cost_calc_error_log
         WHERE entity = p_entity;

        v_product_code := f_get_product_dtl(p_product_id, 'CODE');
        v_product_name := f_get_product_dtl(p_product_id, 'NAME');
        v_source_product_code := f_get_product_dtl(p_source_product_id, 'CODE');
        v_source_product_name := f_get_product_dtl(p_source_product_id, 'NAME');
        v_element_code := f_get_element_dtl(p_element_id, 'CODE');
        v_element_name := f_get_element_dtl(p_element_id, 'NAME');    

        ------------------------------------------------------------------
        -- INSERT ERROR
        ------------------------------------------------------------------
        INSERT INTO fm_cost_calc_error_log(error_log_id,
                                           entity,
                                           doc_no,
                                           seq_no,
                                           product_id,
                                           product_code,
                                           product_name,
                                           source_product_id,
                                           source_product_code,
                                           source_product_name,
                                           year_period,
                                           error_code,
                                           error_type,
                                           error_message,
                                           element_id,
                                           element_code,
                                           element_name,
                                           formula_text,
                                           error_stack,
                                           error_backtrace,
                                           created_by,
                                           created_date)
                                   VALUES (l_error_log_id,
                                           p_entity,
                                           p_doc_no,
                                           p_seq_no,
                                           p_product_id,
                                           v_product_code,
                                           v_product_name, 
                                           p_source_product_id,
                                           v_source_product_code,
                                           v_source_product_name, 
                                           p_year_period,
                                           p_error_code,
                                           p_error_type,
                                           SUBSTR(p_error_message, 1, 4000),
                                           p_element_id,
                                           v_element_code,
                                           v_element_name,
                                           p_formula_text,
                                           SUBSTR(DBMS_UTILITY.FORMAT_ERROR_STACK, 1, 4000),
                                           SUBSTR(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 4000),
                                           p_user,
                                           CURRENT_DATE);

        COMMIT;

        EXCEPTION WHEN OTHERS THEN
            ROLLBACK;
            ----------------------------------------------------------------
            -- Error logging must NEVER stop cost calculation.
            ----------------------------------------------------------------
            NULL;

    END p_log_error;

    ----------------------------------------------------------------------
    -- SET PRODUCT STATUS = ERROR
    ----------------------------------------------------------------------
    PROCEDURE p_set_error_status
    IS
    BEGIN

        UPDATE fm_cost_calc_ln
           SET status = 'ERROR'
         WHERE entity     = p_entity
           AND doc_no     = p_doc_no
           AND seq_no     = p_seq_no
           AND product_id = p_product_id;

    END p_set_error_status;

    ----------------------------------------------------------------------
    -- SET PRODUCT STATUS = CC
    ----------------------------------------------------------------------
    PROCEDURE p_set_success_status
    IS
    BEGIN

        UPDATE fm_cost_calc_ln
           SET status = 'CC'
         WHERE entity     = p_entity
           AND doc_no     = p_doc_no
           AND seq_no     = p_seq_no
           AND product_id = p_product_id;

    END p_set_success_status;

    ----------------------------------------------------------------------
    -- INSERT INTO FM_COST_CALC_PREP
    ----------------------------------------------------------------------
    PROCEDURE p_ins_cost_calc(p_entity                            VARCHAR2,
                              p_doc_no                            VARCHAR2,
                              p_seq_no                            NUMBER,
                              p_year_period                       VARCHAR2,
                              p_calc_type                         VARCHAR2,
                              p_calc_sub_type                     VARCHAR2      DEFAULT NULL,
                              p_product_id                        VARCHAR2      DEFAULT NULL,
                              p_sou_product_id                    VARCHAR2      DEFAULT NULL,
                              p_quantity                          NUMBER        DEFAULT NULL,
                              p_price                             NUMBER        DEFAULT NULL,
                              p_total_price                       NUMBER        DEFAULT NULL,
                              p_element_id                        VARCHAR2      DEFAULT NULL,
                              p_element_print_seq                 NUMBER        DEFAULT NULL,
                              p_sou_element_id                    VARCHAR2      DEFAULT NULL,
                              p_sys_element_id                    VARCHAR2      DEFAULT NULL,
                              p_element_value                     VARCHAR2      DEFAULT NULL,
                              p_param_seq_no                      NUMBER        DEFAULT NULL,
                              p_formula_level                     NUMBER        DEFAULT NULL)
    IS
    BEGIN

        INSERT INTO fm_cost_calc_prep(entity,
                                      doc_no,
                                      seq_no,
                                      year_period,
                                      calc_type,
                                      calc_sub_type,
                                      product_id,
                                      source_product_id,
                                      quantity,
                                      price,
                                      total_price,
                                      element_id,
                                      element_print_seq,
                                      source_element_id,
                                      system_element_id,
                                      element_value,
                                      prepared_by,
                                      prepared_date,
                                      param_seq_no,
                                      formula_level)
                               VALUES(p_entity,
                                      p_doc_no,
                                      p_seq_no,
                                      p_year_period,
                                      p_calc_type,
                                      p_calc_sub_type,
                                      p_product_id,
                                      p_sou_product_id,
                                      p_quantity,
                                      p_price,
                                      p_total_price,
                                      p_element_id,
                                      p_element_print_seq,
                                      p_sou_element_id,
                                      p_sys_element_id,
                                      p_element_value,
                                      p_user,
                                      CURRENT_DATE,
                                      p_param_seq_no,
                                      p_formula_level);

        --EXCEPTION WHEN OTHERS THEN
            --RAISE_APPLICATION_ERROR(-20999, 'Error inserting FM_COST_CALC_PREP: ' || SQLERRM);

    END p_ins_cost_calc;

    ----------------------------------------------------------------------
    -- GET APPROVED PRODUCT PRICE
    ----------------------------------------------------------------------
    FUNCTION f_get_product_price(p_product_id                       VARCHAR2,
                                 p_price_type                       VARCHAR2    DEFAULT 'ACTUAL')
    RETURN NUMBER
    IS
        l_price                         NUMBER;
    BEGIN

        SELECT DECODE(p_price_type, 'ACTUAL', MAX(pdl.unit_price), 'FORECAST', MAX(forecast_unit_price), MAX(pdl.unit_price))
          INTO l_price
          FROM fm_product_price_hdr phd,
               fm_product_price_dtl pdl
         WHERE phd.entity       = pdl.entity
           AND phd.price_hdr_id = pdl.price_hdr_id
           AND phd.revision_no  = pdl.revision_no
           AND pdl.entity       = p_entity
           AND pdl.product_id   = p_product_id
           AND phd.price_year_month = p_year_period
           AND phd.status       IN ('APPROVED','NEW')
           AND phd.revision_no  = (SELECT MAX(ph.revision_no)
                                     FROM fm_product_price_hdr ph,
                                          fm_product_price_dtl pd
                                    WHERE ph.entity       = pd.entity
                                      AND ph.price_hdr_id = pd.price_hdr_id
                                      AND ph.revision_no  = pd.revision_no
                                      AND pd.entity       = p_entity
                                      AND pd.product_id   = p_product_id
                                      AND ph.price_year_month = p_year_period
                                      AND ph.status       IN ('APPROVED','NEW'));

        RETURN l_price;

        EXCEPTION WHEN NO_DATA_FOUND THEN
            RETURN NULL;

    END f_get_product_price;

    ----------------------------------------------------------------------
    -- CHECK WHETHER PRODUCT HAS A BOM
    ----------------------------------------------------------------------
    FUNCTION f_has_bom(p_product_id                         VARCHAR2,
                       p_check_formula_type_id              VARCHAR2)
    RETURN BOOLEAN
    IS
        l_count                         NUMBER;
    BEGIN

        SELECT COUNT(*)
          INTO l_count
          FROM fm_formula_hdr fhd
         WHERE fhd.entity     = p_entity
           AND fhd.product_id = p_product_id
           AND fhd.formula_type_id  = p_check_formula_type_id
           AND fhd.formula_status IN ('APPROVED');

        RETURN l_count > 0;

    END f_has_bom;

    ----------------------------------------------------------------------
    -- GET FINAL PRICE OF SFG PRODUCT
    ----------------------------------------------------------------------
    FUNCTION f_get_sfg_price(p_product_id                   VARCHAR2,
                             p_sfg_formula_type_id          VARCHAR2)
    RETURN NUMBER
    IS
        l_formula_hdr_id                fm_formula_hdr.formula_hdr_id%TYPE;
        l_revision_no                   fm_formula_hdr.revision_no%TYPE;
        l_price_element_id              fm_formula_parameter.element_id%TYPE;
        l_price_param_seq_no            fm_formula_parameter.seq_no%TYPE;
        l_sfg_price                     NUMBER(22,6);
    BEGIN

        ------------------------------------------------------------------
        -- GET CURRENT FORMULA HEADER OF CHILD PRODUCT
        ------------------------------------------------------------------
        BEGIN

            SELECT formula_hdr_id,
                   revision_no
              INTO l_formula_hdr_id,
                   l_revision_no
              FROM (SELECT fhd.formula_hdr_id,
                           fhd.revision_no
                      FROM fm_formula_hdr fhd
                     WHERE fhd.entity           = p_entity
                       AND fhd.product_id       = p_product_id
                       AND fhd.formula_type_id  = p_sfg_formula_type_id
                       AND fhd.formula_status   IN ('APPROVED')
                       --AND TRUNC(fhd.effective_from) <= TRUNC(v_start_date)
                       --AND (fhd.effective_to IS NULL OR TRUNC(fhd.effective_to) >= TRUNC(v_end_date))
                     ORDER BY fhd.revision_no DESC)
             WHERE ROWNUM = 1;

            EXCEPTION WHEN NO_DATA_FOUND THEN
                v_error_type    := 'SFG_FORMULA_NOT_FOUND';
                v_error_message := 'Formula header not found for SFG product ' || f_get_product_dtl(p_product_id);
                RAISE;                

        END;

        ------------------------------------------------------------------
        -- GET ELEMENT CONFIGURED AS PRODUCT PRICE
        ------------------------------------------------------------------
        BEGIN

            SELECT fp.element_id,
                   fp.seq_no
              INTO l_price_element_id,
                   l_price_param_seq_no
              FROM fm_formula_parameter fp
             WHERE fp.entity             = p_entity
               AND fp.formula_hdr_id     = l_formula_hdr_id
               AND fp.revision_no        = l_revision_no
               AND fp.product_price_flag = 'Y';

            EXCEPTION WHEN NO_DATA_FOUND THEN
                v_error_type    := 'PRODUCT_PRICE_ELEMENT_MISSING';
                v_error_message := 'Product price element is not configured for SFG product ' || f_get_product_dtl(p_product_id);
                RAISE;
            WHEN TOO_MANY_ROWS THEN
                v_error_type    := 'MULTIPLE_PRICE_ELEMENTS';
                v_error_message := 'Multiple product price elements configured for SFG product ' || f_get_product_dtl(p_product_id);
                RAISE;

        END;

        ------------------------------------------------------------------
        -- GET FINAL CALCULATED VALUE OF PRICE ELEMENT
        ------------------------------------------------------------------
        BEGIN

            SELECT MAX(TO_NUMBER(TRIM(ccp.element_value)))
              INTO l_sfg_price
              FROM fm_cost_calc_prep ccp
             WHERE ccp.entity             = p_entity
               AND ccp.doc_no             = p_doc_no
               AND ccp.seq_no             = p_seq_no
               AND ccp.source_product_id  = p_product_id
               AND ccp.calc_type          = 'PARAMETER'
               AND ccp.calc_sub_type      = 'VALUE'
               AND ccp.element_id         = l_price_element_id
               AND ccp.param_seq_no       = l_price_param_seq_no;

            EXCEPTION WHEN VALUE_ERROR THEN
                v_error_type    := 'INVALID_SFG_PRICE';
                v_error_message := 'Invalid numeric value for product price element ' || l_price_element_id || ' for SFG product ' || f_get_product_dtl(p_product_id);
                RAISE;
        END;

        ------------------------------------------------------------------
        -- PRICE ELEMENT VALUE MUST EXIST
        ------------------------------------------------------------------
        IF l_sfg_price IS NULL THEN
            v_error_type    := 'SFG_PRICE_NOT_CALCULATED';
            v_error_message := 'Product price element ' || l_price_element_id || ' value is not calculated for SFG product ' || f_get_product_dtl(p_product_id);
            RAISE NO_DATA_FOUND;
        END IF;

        DBMS_OUTPUT.PUT_LINE('SFG PRICE ELEMENT : ' ||f_get_product_dtl(p_product_id) ||
                             ' | ELEMENT = ' || f_get_element_dtl(l_price_element_id) ||
                             ' | SEQ = ' || l_price_param_seq_no ||
                             ' | PRICE = ' ||l_sfg_price);

        RETURN l_sfg_price;

    END f_get_sfg_price;

    ----------------------------------------------------------------------
    -- RECURSIVE FORMULA CALCULATION
    ----------------------------------------------------------------------
    PROCEDURE p_calc_formula(p_entity                           VARCHAR2,
                             p_element_id                       VARCHAR2,
                             p_par_element_id                   VARCHAR2,
                             p_sou_product_id                   VARCHAR2,
                             p_doc_no                           VARCHAR2,
                             p_param_seq_no                     NUMBER,
                             p_formula_path                     VARCHAR2    DEFAULT NULL,
                             p_level                            NUMBER      DEFAULT 0)
    IS
        ------------------------------------------------------------------
        -- FORMULA HEADER
        ------------------------------------------------------------------
        l_formula_hdr_id                    fm_parameter_formula_hdr.parameter_formula_hdr_id%TYPE;

        ------------------------------------------------------------------
        -- FORMULA
        ------------------------------------------------------------------
        v_formula                           VARCHAR2(32767);
        v_result                            NUMBER(22,6);
        v_child_value                       NUMBER(22,6);
        v_system_value                      NUMBER(22,6);
        v_product_qty                       NUMBER(22,6);

    BEGIN

        ------------------------------------------------------------------
        -- CURRENT ELEMENT FOR ERROR LOG
        ------------------------------------------------------------------
        v_error_element_id := p_element_id;
        v_error_formula    := NULL;

        ------------------------------------------------------------------
        -- MAXIMUM RECURSION
        ------------------------------------------------------------------
        IF p_level > 100 THEN
            v_error_type    := 'MAX_RECURSION';
            v_error_message := 'Maximum formula dependency level exceeded for element ' || f_get_element_dtl(p_element_id);
            RAISE PROGRAM_ERROR;
        END IF;

        ------------------------------------------------------------------
        -- CIRCULAR DEPENDENCY CHECK
        ------------------------------------------------------------------
        IF p_formula_path IS NOT NULL AND INSTR(':' || p_formula_path || ':',':' || f_get_element_dtl(p_element_id) || ':') > 0 THEN
            v_error_type    := 'CIRCULAR_DEPENDENCY';
            v_error_message := 'Circular formula dependency detected: ' || p_formula_path || ' -> ' || f_get_element_dtl(p_element_id);
            RAISE PROGRAM_ERROR;
        END IF;

        ------------------------------------------------------------------
        -- GET FORMULA HEADER
        ------------------------------------------------------------------
        BEGIN

            SELECT parameter_formula_hdr_id
              INTO l_formula_hdr_id
              FROM (SELECT pfh.parameter_formula_hdr_id
                      FROM fm_parameter_formula_hdr pfh
                     WHERE pfh.entity = p_entity
                       AND pfh.element_id = p_element_id
                       AND pfh.active_flag = 'Y'
                     ORDER BY pfh.parameter_formula_hdr_id DESC)
             WHERE ROWNUM = 1;

            EXCEPTION WHEN NO_DATA_FOUND THEN
                v_error_type    := 'FORMULA_NOT_DEFINED';
                v_error_message := 'Formula not defined for element : ' || f_get_element_dtl(p_element_id);
                RAISE;                
                --RAISE_APPLICATION_ERROR(-20999, 'Formula not defined for element : ' || p_element_id);

        END;

        v_formula := NULL;

        ------------------------------------------------------------------
        -- PROCESS FORMULA TOKENS
        ------------------------------------------------------------------
        FOR tok IN (SELECT pfd.token_type,
                           pfd.token_value,
                           pfd.print_seq_no
                      FROM fm_parameter_formula_dtl pfd
                     WHERE pfd.entity = p_entity
                       AND pfd.parameter_formula_hdr_id = l_formula_hdr_id
                     ORDER BY pfd.print_seq_no)
        LOOP

            ----------------------------------------------------------------
            -- ELEMENT
            ----------------------------------------------------------------
            IF tok.token_type = 'ELEMENT' THEN

                ------------------------------------------------------------
                -- CHECK WHETHER CHILD ELEMENT HAS FORMULA
                ------------------------------------------------------------
                BEGIN

                    DECLARE
                        l_child_formula_hdr_id                      fm_parameter_formula_hdr.parameter_formula_hdr_id%TYPE;
                    BEGIN

                        SELECT parameter_formula_hdr_id
                          INTO l_child_formula_hdr_id
                          FROM (SELECT pfh.parameter_formula_hdr_id
                                  FROM fm_parameter_formula_hdr pfh
                                 WHERE pfh.entity = p_entity
                                   AND pfh.element_id = tok.token_value
                                   AND pfh.active_flag = 'Y'
                                 ORDER BY pfh.parameter_formula_hdr_id DESC)
                         WHERE ROWNUM = 1;

                        ----------------------------------------------------
                        -- CALCULATE CHILD ELEMENT FIRST
                        ----------------------------------------------------
                        p_calc_formula(p_entity         => p_entity,
                                       p_element_id     => tok.token_value,
                                       p_par_element_id => p_element_id,
                                       p_sou_product_id => p_sou_product_id,
                                       p_doc_no         => p_doc_no,
                                       p_param_seq_no   => p_param_seq_no,
                                       p_formula_path   => CASE WHEN p_formula_path IS NULL THEN p_element_id ELSE p_formula_path || ':' || p_element_id END,
                                       p_level          => p_level + 1);

                    END;

                    EXCEPTION WHEN NO_DATA_FOUND THEN
                        NULL;

                END;

                ------------------------------------------------------------
                -- GET CHILD VALUE
                ------------------------------------------------------------
                BEGIN

                    SELECT MAX(TO_NUMBER(TRIM(ccp.element_value)))
                      INTO v_child_value
                      FROM fm_cost_calc_prep ccp
                     WHERE ccp.entity = p_entity
                       AND ccp.doc_no = p_doc_no
                       AND ccp.seq_no = p_seq_no
                       AND ccp.param_seq_no = p_param_seq_no
                       AND ccp.source_product_id = p_sou_product_id
                       AND ccp.calc_type = 'PARAMETER'
                       AND ccp.calc_sub_type = 'VALUE'
                       AND ccp.element_id = tok.token_value
                       AND ccp.source_element_id = p_element_id;

                    EXCEPTION WHEN NO_DATA_FOUND THEN v_child_value := NULL;
                              WHEN VALUE_ERROR THEN
                                    v_error_type    := 'INVALID_ELEMENT_VALUE';
                                    v_error_message := 'Invalid numeric value for child element ' || f_get_element_dtl(tok.token_value) || ' used by parent element ' || f_get_element_dtl(p_element_id);
                                    RAISE;

                END;

                ------------------------------------------------------------
                -- CHILD VALUE MUST EXIST
                ------------------------------------------------------------
                IF v_child_value IS NULL THEN
                    v_error_type    := 'CHILD_VALUE_MISSING';
                    v_error_message := 'Value not calculated for child element ' || f_get_element_dtl(tok.token_value) || ' used by parent element ' || f_get_element_dtl(p_element_id);
                    RAISE NO_DATA_FOUND;
                END IF;

                ------------------------------------------------------------
                -- STORE CHILD TOKEN
                ------------------------------------------------------------
                p_ins_cost_calc(p_entity             => p_entity,
                                p_doc_no             => p_doc_no,
                                p_seq_no             => p_seq_no,
                                p_year_period        => p_year_period,
                                p_calc_type          => 'PARAMETER',
                                p_calc_sub_type      => 'ELEMENT',
                                p_product_id         => NULL,
                                p_sou_product_id     => p_sou_product_id,
                                p_element_print_seq  => tok.print_seq_no,
                                p_element_id         => p_element_id,
                                p_sou_element_id     => p_par_element_id,
                                p_element_value      => TO_CHAR(v_child_value),
                                p_param_seq_no       => p_param_seq_no,
                                p_formula_level      => p_level);

                ------------------------------------------------------------
                -- ADD VALUE TO FORMULA
                ------------------------------------------------------------
                v_formula := v_formula || TO_CHAR(v_child_value);

            ----------------------------------------------------------------
            -- SYSTEM
            ----------------------------------------------------------------
            ELSIF tok.token_type = 'SYSTEM' THEN

                ------------------------------------------------------------
                -- GET SYSTEM VALUE
                ------------------------------------------------------------
                BEGIN

                    SELECT NVL(SUM(TO_NUMBER(TRIM(ccp.element_value))), 0)
                      INTO v_system_value
                      FROM fm_cost_calc_prep ccp
                     WHERE ccp.entity = p_entity
                       AND ccp.doc_no = p_doc_no
                       AND ccp.seq_no = p_seq_no
                       AND ccp.product_id = p_sou_product_id
                       AND ccp.calc_type = 'SYSTEM'
                       AND ccp.element_id = tok.token_value;

                    EXCEPTION WHEN NO_DATA_FOUND THEN v_system_value := 0;
                              WHEN VALUE_ERROR THEN
                                    v_error_type    := 'INVALID_SYSTEM_VALUE';
                                    v_error_message := 'Invalid numeric system value for element ' || f_get_element_dtl(tok.token_value);
                                    RAISE;

                END;

                ------------------------------------------------------------
                -- STORE SYSTEM TOKEN
                ------------------------------------------------------------
                p_ins_cost_calc(p_entity             => p_entity,
                                p_doc_no             => p_doc_no,
                                p_seq_no             => p_seq_no,
                                p_year_period        => p_year_period,
                                p_calc_type          => 'PARAMETER',
                                p_calc_sub_type      => 'SYSTEM',
                                p_product_id         => NULL,
                                p_sou_product_id     => p_sou_product_id,
                                p_element_id         => p_element_id,
                                p_element_print_seq  => tok.print_seq_no,
                                p_sou_element_id     => p_par_element_id,
                                p_sys_element_id     => tok.token_value,
                                p_element_value      => TO_CHAR(v_system_value),
                                p_param_seq_no       => p_param_seq_no,
                                p_formula_level      => p_level);


                v_formula := v_formula || TO_CHAR(v_system_value);

            ----------------------------------------------------------------
            -- PRODUCT
            ----------------------------------------------------------------
            ELSIF tok.token_type = 'PRODUCT' THEN

                ------------------------------------------------------------
                -- GET PRODUCT QUANTITY
                ------------------------------------------------------------
                BEGIN

                    SELECT NVL(SUM(quantity),0)
                      INTO v_product_qty
                      FROM fm_cost_calc_prep ccp
                     WHERE ccp.entity = p_entity
                       AND ccp.doc_no = p_doc_no
                       AND ccp.seq_no = p_seq_no
                       AND ccp.product_id = tok.token_value
                       AND ccp.source_product_id = p_sou_product_id
                       AND ccp.calc_type = 'PRODUCT';

                    EXCEPTION WHEN NO_DATA_FOUND THEN
                        v_product_qty := 0;

                END;

                IF f_get_product_dtl(tok.token_value, 'TYPE') = 'SEMI_SOLID' AND v_product_qty > 0 AND TO_NUMBER(f_get_product_dtl(tok.token_value, 'SS_PCT'))  > 0 THEN
                    --v_product_qty := v_product_qty - (v_product_qty * (TO_NUMBER(f_get_product_dtl(tok.token_value, 'SS_PCT'))/100));
                    v_product_qty := (v_product_qty * (TO_NUMBER(f_get_product_dtl(tok.token_value, 'SS_PCT'))/100));
                END IF;

                ------------------------------------------------------------
                -- STORE PRODUCT TOKEN
                ------------------------------------------------------------
                p_ins_cost_calc(p_entity             => p_entity,
                                p_doc_no             => p_doc_no,
                                p_seq_no             => p_seq_no,
                                p_year_period        => p_year_period,
                                p_calc_type          => 'PARAMETER',
                                p_calc_sub_type      => 'PRODUCT',
                                p_product_id         => tok.token_value,
                                p_sou_product_id     => p_sou_product_id,
                                p_element_id         => p_element_id,
                                p_element_print_seq  => tok.print_seq_no,
                                p_sou_element_id     => p_par_element_id,
                                p_element_value      => TO_CHAR(v_product_qty),
                                p_param_seq_no       => p_param_seq_no,
                                p_formula_level      => p_level);

                v_formula := v_formula || TO_CHAR(v_product_qty);

            ----------------------------------------------------------------
            -- ALL PRODUCT
            ----------------------------------------------------------------
            ELSIF tok.token_type = 'ALL_PRODUCT' THEN

                ------------------------------------------------------------
                -- GET ALL PRODUCT QUANTITY
                ------------------------------------------------------------
                BEGIN

                    SELECT NVL(SUM(quantity),0)
                      INTO v_product_qty
                      FROM (SELECT CASE WHEN pm.product_type = 'SEMI_SOLID' THEN 
                                            --NVL(ccp.quantity, 0) - (NVL(ccp.quantity, 0) * (pm.product_semi_solid_pct/100)) 
                                            (NVL(ccp.quantity, 0) * (pm.product_semi_solid_pct/100)) 
                                        WHEN pm.product_type = 'LIQUID' THEN 
                                            0
                                        ELSE 
                                            NVL(ccp.quantity, 0) 
                                        END quantity
                              FROM fm_cost_calc_prep ccp, 
                                   fm_product_master pm
                             WHERE ccp.entity = pm.entity
                               AND ccp.product_id = pm.product_id
                               AND ccp.entity = p_entity
                               AND ccp.doc_no = p_doc_no
                               AND ccp.seq_no = p_seq_no
                               AND ccp.source_product_id = p_sou_product_id
                               AND ccp.calc_type = 'PRODUCT');

                    EXCEPTION WHEN NO_DATA_FOUND THEN
                        v_product_qty := 0;

                END;

                ------------------------------------------------------------
                -- STORE ALL PRODUCT TOKEN
                ------------------------------------------------------------
                p_ins_cost_calc(p_entity             => p_entity,
                                p_doc_no             => p_doc_no,
                                p_seq_no             => p_seq_no,
                                p_year_period        => p_year_period,
                                p_calc_type          => 'PARAMETER',
                                p_calc_sub_type      => 'PRODUCT',
                                p_product_id         => NULL,--tok.token_value,
                                p_sou_product_id     => p_sou_product_id,
                                p_element_id         => p_element_id,
                                p_element_print_seq  => tok.print_seq_no,
                                p_sou_element_id     => p_par_element_id,
                                p_element_value      => TO_CHAR(v_product_qty),
                                p_param_seq_no       => p_param_seq_no,
                                p_formula_level      => p_level);

                v_formula := v_formula || TO_CHAR(v_product_qty);

            ----------------------------------------------------------------
            -- FS PRODUCT
            ----------------------------------------------------------------
            ELSIF tok.token_type = 'FS_PRODUCT' THEN

                ------------------------------------------------------------
                -- GET FULLY SOLID PRODUCT QUANTITY
                ------------------------------------------------------------
                BEGIN

                    SELECT NVL(SUM(ccp.quantity),0)
                      INTO v_product_qty
                      FROM fm_cost_calc_prep ccp,
                           fm_product_master pm
                     WHERE ccp.entity = pm.entity
                       AND ccp.product_id = pm.product_id
                       AND ccp.entity = p_entity
                       AND ccp.doc_no = p_doc_no
                       AND ccp.seq_no = p_seq_no
                       AND ccp.source_product_id = p_sou_product_id
                       AND ccp.calc_type = 'PRODUCT'
                       AND pm.product_type = 'FULL_SOLID';

                    EXCEPTION WHEN NO_DATA_FOUND THEN
                        v_product_qty := 0;

                END;

                ------------------------------------------------------------
                -- STORE FULLY SOLID PRODUCT TOKEN
                ------------------------------------------------------------
                p_ins_cost_calc(p_entity             => p_entity,
                                p_doc_no             => p_doc_no,
                                p_seq_no             => p_seq_no,
                                p_year_period        => p_year_period,
                                p_calc_type          => 'PARAMETER',
                                p_calc_sub_type      => 'PRODUCT',
                                p_product_id         => NULL,--tok.token_value,
                                p_sou_product_id     => p_sou_product_id,
                                p_element_id         => p_element_id,
                                p_element_print_seq  => tok.print_seq_no,
                                p_sou_element_id     => p_par_element_id,
                                p_element_value      => TO_CHAR(v_product_qty),
                                p_param_seq_no       => p_param_seq_no,
                                p_formula_level      => p_level);

                v_formula := v_formula || TO_CHAR(v_product_qty);

            ----------------------------------------------------------------
            -- SS PRODUCT
            ----------------------------------------------------------------
            ELSIF tok.token_type = 'SS_PRODUCT' THEN

                ------------------------------------------------------------
                -- GET SEMI SOLID PRODUCT QUANTITY
                ------------------------------------------------------------
                BEGIN

                    SELECT NVL(SUM(quantity),0)
                      INTO v_product_qty
                      FROM (SELECT --NVL(ccp.quantity, 0) - (NVL(ccp.quantity, 0) * (pm.product_semi_solid_pct/100)) quantity
                                   (NVL(ccp.quantity, 0) * (pm.product_semi_solid_pct/100)) quantity
                              FROM fm_cost_calc_prep ccp, 
                                   fm_product_master pm
                             WHERE ccp.entity = pm.entity
                               AND ccp.product_id = pm.product_id
                               AND ccp.entity = p_entity
                               AND ccp.doc_no = p_doc_no
                               AND ccp.seq_no = p_seq_no
                               AND ccp.source_product_id = p_sou_product_id
                               AND ccp.calc_type = 'PRODUCT'
                               AND pm.product_type = 'SEMI_SOLID');

                    EXCEPTION WHEN NO_DATA_FOUND THEN
                        v_product_qty := 0;

                END;

                ------------------------------------------------------------
                -- STORE SEMI SOLID PRODUCT TOKEN
                ------------------------------------------------------------
                p_ins_cost_calc(p_entity             => p_entity,
                                p_doc_no             => p_doc_no,
                                p_seq_no             => p_seq_no,
                                p_year_period        => p_year_period,
                                p_calc_type          => 'PARAMETER',
                                p_calc_sub_type      => 'PRODUCT',
                                p_product_id         => NULL,--tok.token_value,
                                p_sou_product_id     => p_sou_product_id,
                                p_element_id         => p_element_id,
                                p_element_print_seq  => tok.print_seq_no,
                                p_sou_element_id     => p_par_element_id,
                                p_element_value      => TO_CHAR(v_product_qty),
                                p_param_seq_no       => p_param_seq_no,
                                p_formula_level      => p_level);

                v_formula := v_formula || TO_CHAR(v_product_qty);

            ----------------------------------------------------------------
            -- LQ PRODUCT
            ----------------------------------------------------------------
            ELSIF tok.token_type = 'LQ_PRODUCT' THEN

                ------------------------------------------------------------
                -- GET LIQUID PRODUCT QUANTITY
                ------------------------------------------------------------
                BEGIN

                    SELECT NVL(SUM(ccp.quantity),0)
                      INTO v_product_qty
                      FROM fm_cost_calc_prep ccp,
                           fm_product_master pm
                     WHERE ccp.entity = pm.entity
                       AND ccp.product_id = pm.product_id
                       AND ccp.entity = p_entity
                       AND ccp.doc_no = p_doc_no
                       AND ccp.seq_no = p_seq_no
                       AND ccp.source_product_id = p_sou_product_id
                       AND ccp.calc_type = 'PRODUCT'
                       AND pm.product_type = 'LIQUID';

                    EXCEPTION WHEN NO_DATA_FOUND THEN
                        v_product_qty := 0;

                END;

                v_product_qty := 0;

                ------------------------------------------------------------
                -- STORE LIQUID PRODUCT TOKEN
                ------------------------------------------------------------
                p_ins_cost_calc(p_entity             => p_entity,
                                p_doc_no             => p_doc_no,
                                p_seq_no             => p_seq_no,
                                p_year_period        => p_year_period,
                                p_calc_type          => 'PARAMETER',
                                p_calc_sub_type      => 'PRODUCT',
                                p_product_id         => NULL,--tok.token_value,
                                p_sou_product_id     => p_sou_product_id,
                                p_element_id         => p_element_id,
                                p_element_print_seq  => tok.print_seq_no,
                                p_sou_element_id     => p_par_element_id,
                                p_element_value      => TO_CHAR(v_product_qty),
                                p_param_seq_no       => p_param_seq_no,
                                p_formula_level      => p_level);

                v_formula := v_formula || TO_CHAR(v_product_qty);

             ----------------------------------------------------------------
            -- CONSTANT
            ----------------------------------------------------------------
            ELSIF tok.token_type = 'CONSTANT' THEN

                p_ins_cost_calc(p_entity             => p_entity,
                                p_doc_no             => p_doc_no,
                                p_seq_no             => p_seq_no,
                                p_year_period        => p_year_period,
                                p_calc_type          => 'PARAMETER',
                                p_calc_sub_type      => 'CONSTANT',
                                p_product_id         => NULL,
                                p_sou_product_id     => p_sou_product_id,
                                p_element_id         => p_element_id,
                                p_element_print_seq  => tok.print_seq_no,
                                p_sou_element_id     => p_par_element_id,
                                p_element_value      => tok.token_value,
                                p_param_seq_no       => p_param_seq_no,
                                p_formula_level      => p_level);

                v_formula := v_formula || tok.token_value;

            ----------------------------------------------------------------
            -- FUNCTION / BRACKETS / OPERATORS
            ----------------------------------------------------------------
            ELSIF tok.token_type IN ('FUNCTION', 'OPEN_BRACKET', 'CLOSE_BRACKET', 'OPERATOR') THEN

                p_ins_cost_calc(p_entity             => p_entity,
                                p_doc_no             => p_doc_no,
                                p_seq_no             => p_seq_no,
                                p_year_period        => p_year_period,
                                p_calc_type          => 'PARAMETER',
                                p_calc_sub_type      => tok.token_type,
                                p_product_id         => NULL,
                                p_sou_product_id     => p_sou_product_id,
                                p_element_id         => p_element_id,
                                p_element_print_seq  => tok.print_seq_no,
                                p_sou_element_id     => p_par_element_id,
                                p_element_value      => tok.token_value,
                                p_param_seq_no       => p_param_seq_no,
                                p_formula_level      => p_level);

                v_formula := v_formula || tok.token_value;

            END IF;

            DBMS_OUTPUT.PUT_LINE('TOKEN : ' ||f_get_element_dtl(p_element_id) ||' | ' ||
                                 tok.print_seq_no || ' | ' ||
                                 tok.token_type || ' | ' ||
                                 CASE WHEN tok.token_type IN ('SYSTEM','ELEMENT') THEN f_get_element_dtl(tok.token_value) ELSE tok.token_value END ||' | FORMULA = ' || v_formula);

        END LOOP;

        ------------------------------------------------------------------
        -- FORMULA EMPTY
        ------------------------------------------------------------------
        IF v_formula IS NULL THEN
            v_error_type    := 'EMPTY_FORMULA';
            v_error_message := 'Generated formula is empty for element ' || f_get_element_dtl(p_element_id);
            RAISE VALUE_ERROR;
        END IF;

        ------------------------------------------------------------------
        -- CALCULATE FORMULA
        ------------------------------------------------------------------
        DBMS_OUTPUT.PUT_LINE('CALCULATING : ' || f_get_element_dtl(p_element_id) || ' = ' || v_formula);

        BEGIN

            EXECUTE IMMEDIATE 'SELECT ROUND((' || v_formula || '), ' || v_round_off || ') FROM dual' INTO v_result;

            EXCEPTION WHEN ZERO_DIVIDE THEN
                v_error_type    := 'DIVIDE_BY_ZERO';
                v_error_message := 'Divide by zero while calculating element ' || f_get_element_dtl(p_element_id) || '. Formula = ' || v_formula;
                RAISE;
            WHEN OTHERS THEN
                v_error_type    := 'FORMULA_ERROR';
                v_error_message := 'Error calculating element ' || f_get_element_dtl(p_element_id) || '. Formula = ' || v_formula || '. Error = ' || SQLERRM;
                RAISE;

        END;

        ------------------------------------------------------------------
        -- STORE FINAL VALUE
        ------------------------------------------------------------------
        p_ins_cost_calc(p_entity             => p_entity,
                        p_doc_no             => p_doc_no,
                        p_seq_no             => p_seq_no,
                        p_year_period        => p_year_period,
                        p_calc_type          => 'PARAMETER',
                        p_calc_sub_type      => 'VALUE',
                        p_product_id         => NULL,
                        p_sou_product_id     => p_sou_product_id,
                        p_element_id         => p_element_id,
                        p_sou_element_id     => p_par_element_id,
                        p_element_value      => TO_CHAR(v_result),
                        p_param_seq_no       => p_param_seq_no,
                        p_formula_level      => p_level);

        DBMS_OUTPUT.PUT_LINE('ELEMENT RESULT : ' || f_get_element_dtl(p_element_id) || ' = ' || v_result || ' | PARENT = ' || NVL(f_get_element_dtl(p_par_element_id),'NULL'));

    END p_calc_formula;


BEGIN

    ----------------------------------------------------------------------
    -- DEFAULT ERROR VARIABLES
    ----------------------------------------------------------------------
    v_error_type       := NULL;
    v_error_message    := NULL;
    v_error_element_id := NULL;
    v_error_formula    := NULL;

    ----------------------------------------------------------------------
    -- PROCESS CURRENT PRODUCT FORMULA HEADER
    ----------------------------------------------------------------------
    FOR hdr IN (SELECT fhd.formula_hdr_id,
                       fhd.revision_no,
                       fhd.formula_type_id,
                       fhd.effective_from,
                       fhd.effective_to,
                       fhd.dq_value,
                       fhd.standard_batch_uom,
                       fhd.target_ph,
                       fhd.standard_density,
                       fhd.product_id,
                       fpm.product_code
                  FROM fm_formula_hdr fhd,
                       fm_product_master fpm
                 WHERE fhd.entity = fpm.entity
                   AND fhd.product_id = fpm.product_id
                   AND fhd.entity = p_entity
                   AND fhd.product_id = p_product_id
                   AND fhd.formula_type_id = p_formula_type_id
                   AND fhd.formula_status IN ('APPROVED')
                   --AND TRUNC(fhd.effective_from) <= TRUNC(v_start_date)
                   --AND (fhd.effective_to IS NULL OR TRUNC(fhd.effective_to) >= TRUNC(v_end_date))
                   AND fhd.revision_no = (SELECT MAX(fh.revision_no)
                                            FROM fm_formula_hdr fh
                                           WHERE fh.entity = p_entity
                                             AND fh.product_id = p_product_id
                                             AND fh.formula_type_id = p_formula_type_id
                                             AND fh.formula_status IN ('APPROVED')
                                             --AND TRUNC(fh.effective_from) <= TRUNC(v_start_date)
                                             --AND (fh.effective_to IS NULL OR TRUNC(fh.effective_to) >= TRUNC(v_end_date))
                                            ))
    LOOP

        v_bom_found := TRUE;

        ------------------------------------------------------------------
        -- TOTAL BOM QUANTITY
        ------------------------------------------------------------------
        SELECT NVL(SUM(quantity),0)
          INTO v_total_qty
          FROM fm_formula_dtl dtl
         WHERE dtl.entity = p_entity
           AND dtl.formula_hdr_id = hdr.formula_hdr_id
           AND dtl.revision_no = hdr.revision_no;

        ------------------------------------------------------------------
        -- SYSTEM TOTAL QTY
        ------------------------------------------------------------------
        p_ins_cost_calc(p_entity          => p_entity,
                        p_doc_no          => p_doc_no,
                        p_seq_no          => p_seq_no,
                        p_year_period     => p_year_period,
                        p_calc_type       => 'SYSTEM',
                        p_calc_sub_type   => 'ELEMENT',
                        p_product_id      => hdr.product_id,
                        p_sou_product_id  => NULL,
                        p_element_id      => 'CE10001',
                        p_element_value   => TO_CHAR(v_total_qty));

        IF v_total_qty = 0 THEN

            v_error_type    := 'TOTAL_QTY_ZERO';
            v_error_message := 'Total BOM quantity cannot be zero for product ' ||
                               f_get_product_dtl(hdr.product_id);

            RAISE VALUE_ERROR;

        END IF;

        ------------------------------------------------------------------
        -- PROCESS BOM ITEMS
        ------------------------------------------------------------------
        FOR dtl IN (SELECT ffd.formula_dtl_id,
                           ffd.revision_no,
                           ffd.line_no,
                           ffd.material_product_id,
                           fpm.product_code,
                           fpm.include_in_cost,
                           ffd.quantity,
                           ffd.formula_type_id,
                           fpm.price_maintenance
                      FROM fm_formula_dtl ffd,
                           fm_product_master fpm
                     WHERE ffd.entity = fpm.entity
                       AND ffd.material_product_id = fpm.product_id
                       AND ffd.entity = p_entity
                       AND ffd.formula_hdr_id = hdr.formula_hdr_id
                       AND ffd.revision_no = hdr.revision_no
                     ORDER BY ffd.line_no)
        LOOP

            v_rm_cost_flag  := 'N';
            v_product_price := NULL;
            v_sfg_price     := NULL;

            IF dtl.price_maintenance = 'Y' THEN

                ----------------------------------------------------------------
                -- 1. CHECK NORMAL PRODUCT PRICE
                ----------------------------------------------------------------
                v_product_price := f_get_product_price(dtl.material_product_id, p_cost_type);

                --------------------------------------------------------
                -- PRICE REQUIRED
                --------------------------------------------------------
                IF v_product_price IS NULL THEN
                    v_error_type    := 'RM_PRICE_MISSING';
                    v_error_message := 'RM price details not found for Product ' || f_get_product_dtl(dtl.material_product_id);
                    RAISE VALUE_ERROR;
                END IF;

                --------------------------------------------------------
                -- PRICE CANNOT BE ZERO
                --------------------------------------------------------
                IF v_product_price = 0 THEN
                    v_error_type    := 'RM_PRICE_MISSING';
                    v_error_message := 'RM price cannot be zero for product ' || f_get_product_dtl(dtl.material_product_id);
                    RAISE VALUE_ERROR;
                END IF;

            END IF;

            ----------------------------------------------------------------
            -- 2. NORMAL RM / PRODUCT
            ----------------------------------------------------------------
            IF v_product_price IS NOT NULL THEN

                v_rm_cost_flag := 'Y';

                p_ins_cost_calc(p_entity          => p_entity,
                                p_doc_no          => p_doc_no,
                                p_seq_no          => p_seq_no,
                                p_year_period     => p_year_period,
                                p_calc_type       => 'PRODUCT',
                                p_calc_sub_type   => 'RM',
                                p_product_id      => dtl.material_product_id,
                                p_sou_product_id  => hdr.product_id,
                                p_quantity        => dtl.quantity,
                                p_price           => v_product_price,
                                p_total_price     => ROUND(dtl.quantity * v_product_price, v_round_off));

            END IF;

            ----------------------------------------------------------------
            -- 3. SFG
            ----------------------------------------------------------------
            IF v_rm_cost_flag = 'N' THEN

                --------------------------------------------------------
                -- DETERMINE CHILD PRODUCT FORMULA TYPE
                --------------------------------------------------------

                v_child_formula_type_id := NULL;
                v_child_formula_type_name := NULL;

                -- FIRST PRIORITY: CHILD DETAIL FORMULA TYPE
                IF dtl.formula_type_id IS NOT NULL AND f_has_bom(dtl.material_product_id, dtl.formula_type_id) THEN
                    v_child_formula_type_id := dtl.formula_type_id;
                -- SECOND PRIORITY: PARENT FORMULA TYPE
                ELSIF f_has_bom(dtl.material_product_id, hdr.formula_type_id) THEN
                    v_child_formula_type_id := hdr.formula_type_id;
                END IF;

                BEGIN

                    SELECT formula_type_name
                      INTO v_child_formula_type_name
                      FROM fm_formula_type
                     WHERE entity = p_entity
                       AND formula_type_id = NVL(dtl.formula_type_id, hdr.formula_type_id);
                    
                    EXCEPTION WHEN OTHERS THEN v_child_formula_type_name := NULL;

                END;

                DBMS_OUTPUT.PUT_LINE('------------------------------------------------');
                DBMS_OUTPUT.PUT_LINE('START SFG CHILD CALCULATION : ' || f_get_product_dtl(dtl.material_product_id) || ' | PARENT = ' || f_get_product_dtl(hdr.product_id)||' | Tag = '||v_child_formula_type_id);


                --------------------------------------------------------
                -- PROCESS CHILD BOM IF AVAILABLE
                --------------------------------------------------------

                IF v_child_formula_type_id IS NOT NULL THEN

                    --------------------------------------------------------
                    -- CALCULATE CHILD PRODUCT COMPLETELY
                    --------------------------------------------------------
                    DBMS_OUTPUT.PUT_LINE('------------------------------------------------');
                    DBMS_OUTPUT.PUT_LINE('START SFG CHILD CALCULATION : ' || f_get_product_dtl(dtl.material_product_id) || ' | PARENT = ' || f_get_product_dtl(hdr.product_id));

                    BEGIN

                        p_cost_calculate_new(p_entity          => p_entity,
                                             p_doc_no          => p_doc_no,
                                             p_seq_no          => p_seq_no,
                                             p_product_id      => dtl.material_product_id,
                                             p_formula_type_id => v_child_formula_type_id,
                                             p_sou_product_id  => hdr.product_id,
                                             p_year_period     => p_year_period,
                                             p_user            => p_user,
                                             p_cost_type       => p_cost_type);

                    EXCEPTION
                        WHEN OTHERS THEN

                            ------------------------------------------------------------------
                            -- CHILD SFG ALREADY LOGGED ITS OWN ERROR
                            -- DO NOT LOG AGAIN HERE
                            ------------------------------------------------------------------
                            v_child_error_found := TRUE;

                            DBMS_OUTPUT.PUT_LINE(
                                'CHILD SFG FAILED : ' ||
                                f_get_product_dtl(dtl.material_product_id) ||
                                ' | PARENT = ' ||
                                f_get_product_dtl(hdr.product_id)
                            );

                            ------------------------------------------------------------------
                            -- SKIP THIS SFG AND CONTINUE WITH NEXT BOM ITEM
                            ------------------------------------------------------------------
                            CONTINUE;

                    END;

                    DBMS_OUTPUT.PUT_LINE('END SFG CHILD CALCULATION : ' || f_get_product_dtl(dtl.material_product_id));

                    --------------------------------------------------------
                    -- GET FINAL PRICE FROM PRODUCT-PRICE ELEMENT
                    --------------------------------------------------------
                    v_sfg_price := f_get_sfg_price(dtl.material_product_id, v_child_formula_type_id);

                    --------------------------------------------------------
                    -- PRICE REQUIRED
                    --------------------------------------------------------
                    IF v_sfg_price IS NULL THEN
                        v_error_type    := 'SFG_PRICE_MISSING';
                        v_error_message := 'Product price value not calculated for SFG product ' || f_get_product_dtl(dtl.material_product_id);
                        RAISE VALUE_ERROR;
                    END IF;

                    --------------------------------------------------------
                    -- PRICE CANNOT BE ZERO
                    --------------------------------------------------------
                    IF v_sfg_price = 0 THEN
                        v_error_type    := 'SFG_PRICE_ZERO';
                        v_error_message := 'Product price cannot be zero for SFG product ' || f_get_product_dtl(dtl.material_product_id);
                        RAISE VALUE_ERROR;
                    END IF;

                    --------------------------------------------------------
                    -- INSERT SFG INTO PARENT
                    --------------------------------------------------------
                    p_ins_cost_calc(p_entity          => p_entity,
                                    p_doc_no          => p_doc_no,
                                    p_seq_no          => p_seq_no,
                                    p_year_period     => p_year_period,
                                    p_calc_type       => 'PRODUCT',
                                    p_calc_sub_type   => 'SFG',
                                    p_product_id      => dtl.material_product_id,
                                    p_sou_product_id  => hdr.product_id,
                                    p_quantity        => dtl.quantity,
                                    p_price           => v_sfg_price,
                                    p_total_price     => ROUND(dtl.quantity * v_sfg_price, v_round_off));

                    DBMS_OUTPUT.PUT_LINE('SFG : ' || f_get_product_dtl(dtl.material_product_id) ||
                                         ' | QTY = ' || dtl.quantity ||
                                         ' | PRICE = ' || v_sfg_price ||
                                         ' | TOTAL = ' || ROUND(dtl.quantity * v_sfg_price, v_round_off));

                ELSE

                    IF NVL(dtl.include_in_cost, 'N') = 'Y' THEN

                        v_error_type := 'CHILD_BOM_NOT_FOUND';

                        v_error_message :=
                            'BOM not found for child product : ' ||
                            f_get_product_dtl(dtl.material_product_id) ||
                            ' used in parent product : ' ||
                            f_get_product_dtl(hdr.product_id) ||
                            ' for BOM Tag : ' ||
                            v_child_formula_type_name;

                        RAISE VALUE_ERROR;

                    END IF;

                    --------------------------------------------------------
                    -- 4. OTHER
                    --------------------------------------------------------
                    p_ins_cost_calc(p_entity          => p_entity,
                                    p_doc_no          => p_doc_no,
                                    p_seq_no          => p_seq_no,
                                    p_year_period     => p_year_period,
                                    p_calc_type       => 'PRODUCT',
                                    p_calc_sub_type   => 'OTHER',
                                    p_product_id      => dtl.material_product_id,
                                    p_sou_product_id  => hdr.product_id,
                                    p_quantity        => dtl.quantity,
                                    p_price           => 0,
                                    p_total_price     => 0);

                END IF;

            END IF;

        END LOOP;

        IF v_child_error_found THEN

            DBMS_OUTPUT.PUT_LINE(
                'PRODUCT FAILED DUE TO CHILD SFG ERROR : ' ||
                f_get_product_dtl(p_product_id)
            );

            p_set_error_status;

            ------------------------------------------------------------------
            -- If this is itself an SFG, propagate the failure to its parent.
            --
            -- -20990 is an internal control error only.
            -- It must NOT be logged as a new calculation error.
            ------------------------------------------------------------------
            IF p_sou_product_id IS NOT NULL THEN

                v_error_type    := 'CHILD_SFG_ERROR';
                v_error_message := 'Child SFG calculation failed for product ' ||
                                   f_get_product_dtl(p_product_id);

                RAISE_APPLICATION_ERROR(
                    -20990,
                    v_error_message
                );

            ELSE

                ----------------------------------------------------------------
                -- Top-level FG:
                -- child errors are already logged individually.
                -- Do not raise and do not calculate the FG.
                ----------------------------------------------------------------
                RETURN;

            END IF;

        END IF;

        ------------------------------------------------------------------
        -- TOTAL PRODUCT VALUE
        ------------------------------------------------------------------
        SELECT NVL(SUM(total_price),0)
          INTO v_total_value
          FROM fm_cost_calc_prep ccp
         WHERE ccp.entity = p_entity
           AND ccp.doc_no = p_doc_no
           AND ccp.seq_no = p_seq_no
           AND ccp.source_product_id = hdr.product_id
           AND ccp.calc_type = 'PRODUCT'
           AND ccp.calc_sub_type IN ('RM', 'SFG', 'OTHER');

        IF v_total_value = 0 THEN

            v_error_type    := 'TOTAL_VALUE_ZERO';

            v_error_message :=
                'Total product value cannot be zero for product ' ||
                f_get_product_dtl(hdr.product_id) ||
                '. TOTAL_QTY = ' ||
                TO_CHAR(v_total_qty) ||
                ', TOTAL_VALUE = ' ||
                TO_CHAR(v_total_value);

            RAISE VALUE_ERROR;

        END IF;
        
        ------------------------------------------------------------------
        -- FG
        ------------------------------------------------------------------
        IF p_sou_product_id IS NULL THEN

            p_ins_cost_calc(p_entity          => p_entity,
                            p_doc_no          => p_doc_no,
                            p_seq_no          => p_seq_no,
                            p_year_period     => p_year_period,
                            p_calc_type       => 'PRODUCT',
                            p_calc_sub_type   => 'FG',
                            p_product_id      => hdr.product_id,
                            p_sou_product_id  => NULL,
                            p_quantity        => 1,
                            p_price           => v_total_value,
                            p_total_price     => ROUND(v_total_value, v_round_off));

        END IF;

        ------------------------------------------------------------------
        -- SYSTEM TOTAL VALUE
        ------------------------------------------------------------------
        p_ins_cost_calc(p_entity          => p_entity,
                        p_doc_no          => p_doc_no,
                        p_seq_no          => p_seq_no,
                        p_year_period     => p_year_period,
                        p_calc_type       => 'SYSTEM',
                        p_calc_sub_type   => 'ELEMENT',
                        p_product_id      => hdr.product_id,
                        p_sou_product_id  => NULL,
                        p_element_id      => 'CE10002',
                        p_element_value   => TO_CHAR(v_total_value));

        ------------------------------------------------------------------
        -- STANDARD PARAMETERS
        ------------------------------------------------------------------
        IF v_enable_std_param = 'Y' THEN

            FOR stdparam IN (SELECT *
                              FROM fm_formula_std_parameter fsp
                             WHERE fsp.entity = p_entity
                               AND fsp.formula_hdr_id = hdr.formula_hdr_id
                               AND fsp.revision_no = hdr.revision_no
                               AND fsp.element_type = 'CONSTANT'
                             ORDER BY fsp.seq_no)
            LOOP

                p_ins_cost_calc(p_entity          => p_entity,
                                p_doc_no          => p_doc_no,
                                p_seq_no          => p_seq_no,
                                p_year_period     => p_year_period,
                                p_calc_type       => 'SYSTEM',
                                p_calc_sub_type   => 'ELEMENT',
                                p_product_id      => hdr.product_id,
                                p_sou_product_id  => NULL,
                                p_element_id      => stdparam.element_id,
                                p_element_value   => TO_CHAR(stdparam.element_value));

            END LOOP;

        ELSE

            ----------------------------------------------------------------
            -- DQ CALCULATION FOR CURRENT PRODUCT
            ----------------------------------------------------------------
            IF hdr.dq_value IS NOT NULL THEN

                IF hdr.dq_value = 0 THEN
                    v_error_type    := 'DQ_ZERO';
                    v_error_message := 'DQ value cannot be zero for product ' || f_get_product_dtl(hdr.product_id);
                    RAISE ZERO_DIVIDE;
                END IF;

                v_dq_value := ROUND(v_total_value / hdr.dq_value, v_round_off);

                p_ins_cost_calc(p_entity          => p_entity,
                                p_doc_no          => p_doc_no,
                                p_seq_no         => p_seq_no,
                                p_year_period     => p_year_period,
                                p_calc_type       => 'SYSTEM',
                                p_calc_sub_type   => 'ELEMENT',
                                p_product_id      => hdr.product_id,
                                p_sou_product_id  => NULL,
                                p_element_id      => 'CE10003',
                                p_element_value   => TO_CHAR(v_dq_value));

            END IF;

        END IF;

        ------------------------------------------------------------------
        -- FORMULA PARAMETERS
        ------------------------------------------------------------------
        FOR fparam IN (SELECT *
                         FROM fm_formula_parameter fp
                        WHERE fp.entity = p_entity
                          AND fp.formula_hdr_id = hdr.formula_hdr_id
                          AND fp.revision_no = hdr.revision_no
                        ORDER BY fp.seq_no)
        LOOP

            DBMS_OUTPUT.PUT_LINE('====================================================');
            DBMS_OUTPUT.PUT_LINE('START PARAMETER : ' || f_get_element_dtl(fparam.element_id) || ' | SEQ = ' || fparam.seq_no);

            ----------------------------------------------------------------
            -- CALCULATE PARAMETER
            ----------------------------------------------------------------
            p_calc_formula(p_entity             => p_entity,
                           p_element_id         => fparam.element_id,
                           p_par_element_id     => NULL,
                           p_sou_product_id     => hdr.product_id,
                           p_doc_no             => p_doc_no,
                           p_param_seq_no       => fparam.seq_no,
                           p_formula_path       => NULL,
                           p_level              => 0);


            DBMS_OUTPUT.PUT_LINE('END PARAMETER : ' || f_get_element_dtl(fparam.element_id));
            DBMS_OUTPUT.PUT_LINE('====================================================');

            ----------------------------------------------------------------
            -- SAVE FINAL PRODUCT PRICE AND FORMULA DETAILS
            ----------------------------------------------------------------
            IF fparam.product_price_flag = 'Y' THEN

                SELECT MAX(TO_NUMBER(TRIM(ccp.element_value)))
                  INTO v_final_product_price
                  FROM fm_cost_calc_prep ccp
                 WHERE ccp.entity            = p_entity
                   AND ccp.doc_no            = p_doc_no
                   AND ccp.seq_no            = p_seq_no
                   AND ccp.source_product_id = hdr.product_id
                   AND ccp.calc_type         = 'PARAMETER'
                   AND ccp.calc_sub_type     = 'VALUE'
                   AND ccp.element_id        = fparam.element_id
                   AND ccp.param_seq_no      = fparam.seq_no;

                IF v_final_product_price IS NOT NULL THEN

                    UPDATE fm_cost_calc_ln
                       SET formula_hdr_id           = hdr.formula_hdr_id,
                           formula_revision_no      = hdr.revision_no,
                           product_price_element_id = fparam.element_id,
                           product_price            = ROUND(v_final_product_price, v_round_off)
                     WHERE entity     = p_entity
                       AND doc_no     = p_doc_no
                       AND seq_no     = p_seq_no
                       AND product_id = p_product_id;

                END IF;

            END IF;

        END LOOP;

    END LOOP;

    IF NOT v_bom_found THEN

        v_error_type := 'BOM_NOT_FOUND';

        v_error_message := 'BOM details not found for product ' || f_get_product_dtl(p_product_id);

        RAISE VALUE_ERROR;

    END IF;

    ----------------------------------------------------------------------
    -- SUCCESS
    --
    -- If we reached here, the current product was calculated completely.
    ----------------------------------------------------------------------
    p_set_success_status;

EXCEPTION
    WHEN OTHERS THEN

        ------------------------------------------------------------------
        -- CHILD SFG FAILURE PROPAGATION
        --
        -- -20990 is NOT a real calculation error.
        -- It only tells the parent that a child SFG failed.
        --
        -- The original child error has already been logged by the
        -- child procedure.
        ------------------------------------------------------------------
        IF SQLCODE = -20990 THEN

            DBMS_OUTPUT.PUT_LINE(
                'PROPAGATING CHILD SFG ERROR : ' ||
                f_get_product_dtl(p_product_id)
            );

            ----------------------------------------------------------------
            -- Current product is also ERROR because one of its children
            -- failed.
            ----------------------------------------------------------------
            p_set_error_status;

            ----------------------------------------------------------------
            -- Propagate again if this product itself has a parent.
            ----------------------------------------------------------------
            IF p_sou_product_id IS NOT NULL THEN
                RAISE;
            END IF;

            ----------------------------------------------------------------
            -- Top-level FG:
            -- do not raise further.
            ----------------------------------------------------------------
            RETURN;

        END IF;

        ------------------------------------------------------------------
        -- NORMAL CALCULATION ERROR
        ------------------------------------------------------------------
        IF v_error_type IS NULL THEN
            v_error_type := 'CALCULATION_ERROR';
        END IF;

        IF v_error_message IS NULL THEN
            v_error_message := SQLERRM;
        END IF;

        ------------------------------------------------------------------
        -- LOG THE REAL ERROR ONLY ONCE
        ------------------------------------------------------------------
        p_log_error(
            p_entity              => p_entity,
            p_doc_no              => p_doc_no,
            p_seq_no              => p_seq_no,
            p_product_id          => p_product_id,
            p_source_product_id   => p_sou_product_id,
            p_year_period         => p_year_period,
            p_error_code          => SQLCODE,
            p_error_type          => v_error_type,
            p_error_message       => v_error_message,
            p_element_id          => v_error_element_id,
            p_formula_text        => v_error_formula
        );

        ------------------------------------------------------------------
        -- MARK CURRENT PRODUCT ERROR
        ------------------------------------------------------------------
        p_set_error_status;

        DBMS_OUTPUT.PUT_LINE(
            'COST CALCULATION ERROR'
        );

        DBMS_OUTPUT.PUT_LINE(
            'PRODUCT      : ' || f_get_product_dtl(p_product_id)
        );

        DBMS_OUTPUT.PUT_LINE(
            'ERROR TYPE   : ' || v_error_type
        );

        DBMS_OUTPUT.PUT_LINE(
            'ERROR MESSAGE: ' || v_error_message
        );

        ------------------------------------------------------------------
        -- If this is an SFG, propagate the ORIGINAL error to parent.
        --
        -- Parent catches it and continues with the next SFG.
        ------------------------------------------------------------------
        IF p_sou_product_id IS NOT NULL THEN
            RAISE;
        END IF;

        ------------------------------------------------------------------
        -- Top-level FG:
        -- error is logged and swallowed intentionally.
        ------------------------------------------------------------------
        ------------------------------------------------------------------
        -- DO NOT RAISE ERROR AGAIN.
        --
        -- This is intentional.
        -- The failed product is marked ERROR and the calling process
        -- can continue with the next product.
        ------------------------------------------------------------------
        DBMS_OUTPUT.PUT_LINE('COST CALCULATION ERROR');
        DBMS_OUTPUT.PUT_LINE('PRODUCT      : ' ||f_get_product_dtl(p_product_id));
        DBMS_OUTPUT.PUT_LINE('ERROR TYPE   : ' ||v_error_type);
        DBMS_OUTPUT.PUT_LINE('ERROR MESSAGE: ' ||v_error_message);

END;
/