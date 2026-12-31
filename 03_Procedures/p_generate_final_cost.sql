create or replace PROCEDURE p_generate_final_cost(p_entity						VARCHAR2,
												  p_doc_no						VARCHAR2,
												  p_user						VARCHAR2)
AS

	CURSOR c0
	    IS
	SELECT *
	  FROM fm_cost_calc_hdr
	 WHERE entity = p_entity
	   AND doc_no = p_doc_no;
   
	   cr0						c0%ROWTYPE;

	CURSOR c1
		IS
    SELECT ln.seq_no,
           pm.product_id,
           pm.product_code,
           pm.product_name,
           ln.product_price,
           oh.overhead_id,
           oh.overhead_code,
           oh.overhead_name,
           oh.overhead_percentage,
           ft.formula_type_id,
           ft.formula_type_code,
           ft.formula_type_name,
           ft.overhead_percentage AS tag_overhead_percentage,
		   ln.formula_hdr_id,
		   ln.formula_revision_no,
           pm.calculate_final_cost
      FROM fm_cost_calc_ln ln
      JOIN fm_product_master pm
        ON pm.entity = ln.entity
       AND pm.product_id = ln.product_id
      LEFT JOIN fm_overhead_master oh
        ON oh.entity = pm.entity
       AND oh.overhead_id = pm.overhead_id
      LEFT JOIN fm_formula_type ft
        ON ft.entity = ln.entity
       AND ft.formula_type_id = ln.formula_type_id
     WHERE ln.entity = p_entity
       AND ln.doc_no = p_doc_no
       AND ln.status = 'CC'
     ORDER BY ln.seq_no;
	 
	CURSOR c2(c_hdr_id                      VARCHAR2,
              c_rev_no                      NUMBER)
	    IS
	SELECT dt.packing_product_id,
           pm.product_code,
           pm.product_name,
           pm.packing_capacity,
	       dt.quantity,
           pm.uom_id,
           um.uom_code,
           um.uom_name,
           dt.is_standard_packing_flag
	  FROM fm_formula_packing_dtl dt
      JOIN fm_product_master pm
        ON pm.entity = dt.entity
       AND pm.product_id = dt.packing_product_id
      LEFT JOIN fm_uom_master um
        ON um.entity = pm.entity
       AND um.uom_id = pm.uom_id
	 WHERE dt.entity = p_entity
	   AND dt.formula_hdr_id = c_hdr_id
	   AND dt.revision_no = c_rev_no
	 ORDER BY dt.line_no;

    CURSOR c3(c_run_id                      VARCHAR2)
        IS
    SELECT *
      FROM fm_final_cost_packing
     WHERE entity = p_entity
       AND run_id = c_run_id
     ORDER BY product_cost_id, line_no;
 
    v_amt_rnd_off               NUMBER := 2;
    v_source_run_id				fm_final_cost_run_hdr.run_id%TYPE;
	v_run_id					fm_final_cost_run_hdr.run_id%TYPE;
	v_product_cost_id			fm_final_cost_product.product_cost_id%TYPE;
    v_product_seq_no            fm_final_cost_product.line_no%TYPE;
    v_product_rmc               fm_final_cost_product.rmc%TYPE;
    v_product_ohc               fm_final_cost_product.ohc%TYPE;
    v_product_ohc_pct           fm_final_cost_product.ohc_pct%TYPE;
    v_product_rmc_ohc           fm_final_cost_product.rmc_ohc%TYPE;
    v_packing_product_exist     VARCHAR2(1) := 'N';
    v_packing_cost_id			fm_final_cost_packing.packing_cost_id%TYPE;
    v_packing_seq_no            fm_final_cost_packing.line_no%TYPE;
    v_packing_product_rate      fm_final_cost_packing.packing_rate%TYPE;
    v_packing_product_price     fm_final_cost_packing.packing_price%TYPE;
    v_rmc_ohc_packing_cost      fm_final_cost_packing.rmc_ohc_packing_cost%TYPE;
    v_sales_cost_id             fm_final_cost_sales.sales_cost_id%TYPE;
    v_sales_seq_no              fm_final_cost_sales.line_no%TYPE;
    v_margin_percentage         fm_final_cost_sales.margin_percentage%TYPE;
    v_margin_price              fm_final_cost_sales.margin_price%TYPE;
    v_margin_available_flag     fm_final_cost_sales.margin_available_flag%TYPE;
    v_freight_rate              fm_final_cost_sales.freight_rate%TYPE;
    v_final_price_wo_freight    fm_final_cost_sales.final_price_wo_freight%TYPE;
    v_special_freight_rate      fm_final_cost_sales.special_freight_rate%TYPE;
    v_special_final_price       fm_final_cost_sales.special_final_price%TYPE;
    v_freight_available_flag    fm_final_cost_sales.freight_available_flag%TYPE;
    v_final_price               fm_final_cost_sales.final_price%TYPE;
    v_pay_term_id               fm_final_cost_sales.pay_term_id%TYPE;
    v_pay_term_code             fm_final_cost_sales.pay_term_code%TYPE;
    v_pay_term_name             fm_final_cost_sales.pay_term_name%TYPE;
    v_credit_days               fm_final_cost_sales.credit_days%TYPE;
    

    ----------------------------------------------------------------------
    -- GET APPROVED PRODUCT PRICE
    ----------------------------------------------------------------------
    FUNCTION f_get_product_price(p_product_id                      VARCHAR2,
                                 p_year_period                     VARCHAR2)
    RETURN NUMBER
    IS
        v_price                         NUMBER;
    BEGIN

        SELECT MAX(pdl.unit_price)
          INTO v_price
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

        RETURN v_price;

        EXCEPTION WHEN NO_DATA_FOUND THEN
            RETURN NULL;

    END f_get_product_price;

BEGIN

	OPEN c0;
	FETCH c0 INTO cr0;
	
		IF c0%NOTFOUND THEN
			RAISE_APPLICATION_ERROR(-20001, 'Cost Preparation details not found.');
		ELSE

            BEGIN
                
                SELECT run_id
                  INTO v_source_run_id
                  FROM fm_final_cost_run_hdr
                 WHERE entity = p_entity
                   AND cost_calc_doc_no = p_doc_no
                   AND run_status = 'RUNNING';
                
                EXCEPTION WHEN OTHERS THEN v_source_run_id := NULL;

            END;

            IF v_source_run_id IS NOT NULL THEN
                DELETE FROM fm_final_cost_sales WHERE entity = p_entity AND run_id = v_source_run_id;
                DELETE FROM fm_final_cost_packing WHERE entity = p_entity AND run_id = v_source_run_id;
                DELETE FROM fm_final_cost_product WHERE entity = p_entity AND run_id = v_source_run_id;
                DELETE FROM fm_final_cost_run_hdr WHERE entity = p_entity AND run_id = v_source_run_id;
            END IF;
		
			v_run_id := fm_get_next_id('FM_FINAL_COST_RUN_HDR', 'RUN_ID', 'FCR', p_entity);
			
			INSERT INTO fm_final_cost_run_hdr(entity,
											  run_id,
											  year_period,
											  cost_calc_doc_no,
											  run_by,
											  run_time,
											  run_status,
											  run_remarks,
											  error_message,
											  active_flag,
											  created_by,
											  created_date)
									   VALUES(p_entity,						--entity
											  v_run_id,						--run_id
											  cr0.calc_year_period,			--year_period
											  cr0.doc_no,					--cost_calc_doc_no
											  p_user,						--run_by
											  CURRENT_DATE,						--run_time
											  'RUNNING',					--run_status
											  NULL,							--run_remarks
											  NULL,							--error_message
											  'Y',							--active_flag
											  p_user,						--created_by
											  CURRENT_DATE);						--created_date
						
			FOR cr1 IN c1
			LOOP
			
				v_product_cost_id := fm_get_next_id('FM_FINAL_COST_PRODUCT', 'PRODUCT_COST_ID', 'FCP', p_entity);
				
				SELECT NVL(MAX(line_no), 0) + 1
				  INTO v_product_seq_no
				  FROM fm_final_cost_product
				 WHERE entity = p_entity
				   AND run_id = v_run_id;	

                v_product_rmc     := cr1.product_price;
                v_product_ohc_pct := (cr1.overhead_percentage * cr1.tag_overhead_percentage/100);
                v_product_ohc     := ROUND((v_product_rmc * v_product_ohc_pct/100), v_amt_rnd_off);
                v_product_rmc_ohc := ROUND((v_product_rmc + v_product_ohc), v_amt_rnd_off);

				INSERT INTO fm_final_cost_product(entity,
												  product_cost_id,
												  run_id,
												  line_no,
 												  product_id,
												  product_code,
												  product_name,
												  cost_type,
                                                  overhead_id,
                                                  overhead_code,
                                                  overhead_name,
												  overhead_percentage,
												  formula_type_id,
												  formula_type_code,
												  formula_type_name,
												  tag_overhead_percentage,
												  rmc,
												  ohc,
                                                  ohc_pct,
												  rmc_ohc,
												  cost_calc_doc_no,
												  cost_calc_seq_no,
												  active_flag,
												  created_by,
												  created_date)
										  VALUES (p_entity,						--entity
												  v_product_cost_id,			--product_cost_id
												  v_run_id,						--run_id
												  v_product_seq_no,				--line_no
 												  cr1.product_id,				--product_id
												  cr1.product_code,				--product_code
												  cr1.product_name,				--product_name
												  cr0.calc_type,				--cost_type
                                                  cr1.overhead_id,              --overhead_id
                                                  cr1.overhead_code,            --overhead_code
                                                  cr1.overhead_name,            --overhead_name
												  cr1.overhead_percentage,		--overhead_percentage
												  cr1.formula_type_id,  		--formula_type_id
												  cr1.formula_type_code,		--formula_type_code
												  cr1.formula_type_name,    	--formula_type_name
												  cr1.tag_overhead_percentage,	--tag_overhead_percentage
												  v_product_rmc,			    --rmc
												  v_product_ohc,				--ohc
                                                  v_product_ohc_pct,            --ohc_pct
												  v_product_rmc_ohc,			--rmc_ohc
												  cr0.doc_no,					--cost_calc_doc_no
												  cr1.seq_no,					--cost_calc_seq_no
												  'Y',							--active_flag
												  p_user,						--created_by
												  CURRENT_DATE);				--created_date

                UPDATE fm_cost_calc_ln
                   SET oh_cost = v_product_ohc,
                       rmc_oh_price = v_product_rmc_ohc
                 WHERE entity = p_entity
                    AND doc_no = cr0.doc_no
                    AND seq_no = cr1.seq_no
                    AND product_id = cr1.product_id;

                IF NVL(cr1.calculate_final_cost, 'N') = 'Y' THEN
				
                    v_packing_product_exist := 'N';

    				FOR cr2 IN c2(cr1.formula_hdr_id, cr1.formula_revision_no)
    				LOOP

                        v_packing_cost_id := fm_get_next_id('FM_FINAL_COST_PACKING', 'PACKING_COST_ID', 'FCG', p_entity);

        				SELECT NVL(MAX(line_no), 0) + 1
        				  INTO v_packing_seq_no
        				  FROM fm_final_cost_packing
        				 WHERE entity = p_entity
        				   AND run_id = v_run_id
                           AND product_cost_id = v_product_cost_id;

                        v_packing_product_rate := f_get_product_price(cr2.packing_product_id, cr0.calc_year_period);

                        v_packing_product_price := ROUND((v_packing_product_rate/cr2.quantity), v_amt_rnd_off);

                        v_rmc_ohc_packing_cost := v_packing_product_price + v_product_rmc_ohc;
    					
                        INSERT INTO fm_final_cost_packing(entity,
                                                          packing_cost_id,
                                                          run_id,
                                                          product_cost_id,
                                                          line_no,
                                                          packing_product_id,
                                                          packing_product_code,
                                                          packing_product_name,
                                                          actual_capacity,
                                                          fill_capacity,
                                                          capacity_uom_id,
                                                          capacity_uom_code,
                                                          capacity_uom_name,
                                                          packing_rate,
                                                          packing_price,
                                                          rmc_ohc_packing_cost,
                                                          packing_available_flag,
                                                          is_standard_packing_flag,
                                                          active_flag,
                                                          created_by,
                                                          created_date)
                                                  VALUES (p_entity,                         --entity
                                                          v_packing_cost_id,                --packing_cost_id
                                                          v_run_id,                         --run_id
                                                          v_product_cost_id,                --product_cost_id
                                                          v_packing_seq_no,                 --line_no
                                                          cr2.packing_product_id,           --packing_product_id
                                                          cr2.product_code,                 --packing_product_code
                                                          cr2.product_name,                 --packing_product_name
                                                          cr2.packing_capacity,             --actual_capacity
                                                          cr2.quantity,                     --fill_capacity
                                                          cr2.uom_id,                       --capacity_uom_id
                                                          cr2.uom_code,                     --capacity_uom_code
                                                          cr2.uom_name,                     --capacity_uom_name
                                                          v_packing_product_rate,           --packing_rate
                                                          v_packing_product_price,          --packing_price
                                                          v_rmc_ohc_packing_cost,           --rmc_ohc_packing_cost
                                                          'Y',                              --packing_available_flag
                                                          cr2.is_standard_packing_flag,     --is_standard_packing_flag
                                                          'Y',                              --active_flag
                                                          p_user,                           --created_by
                                                          CURRENT_DATE);                    --created_date

                        v_packing_product_exist := 'Y';

                    END LOOP c2;

                    IF v_packing_product_exist = 'N' THEN

                        v_packing_cost_id := fm_get_next_id('FM_FINAL_COST_PACKING', 'PACKING_COST_ID', 'FCG', p_entity);

        				SELECT NVL(MAX(line_no), 0) + 1
        				  INTO v_packing_seq_no
        				  FROM fm_final_cost_packing
        				 WHERE entity = p_entity
        				   AND run_id = v_run_id
                           AND product_cost_id = v_product_cost_id;

                        v_packing_product_rate := 0;

                        v_packing_product_price := 0;

                        v_rmc_ohc_packing_cost := v_product_rmc_ohc;
    					
                        INSERT INTO fm_final_cost_packing(entity,
                                                          packing_cost_id,
                                                          run_id,
                                                          product_cost_id,
                                                          line_no,
                                                          packing_product_id,
                                                          packing_product_code,
                                                          packing_product_name,
                                                          actual_capacity,
                                                          fill_capacity,
                                                          capacity_uom_id,
                                                          capacity_uom_code,
                                                          capacity_uom_name,
                                                          packing_rate,
                                                          packing_price,
                                                          rmc_ohc_packing_cost,
                                                          packing_available_flag,
                                                          active_flag,
                                                          created_by,
                                                          created_date)
                                                  VALUES (p_entity,                 --entity
                                                          v_packing_cost_id,        --packing_cost_id
                                                          v_run_id,                 --run_id
                                                          v_product_cost_id,        --product_cost_id
                                                          v_packing_seq_no,         --line_no
                                                          NULL,                     --packing_product_id
                                                          NULL,                     --packing_product_code
                                                          'Packing not available',  --packing_product_name
                                                          0,                        --actual_capacity
                                                          0,                        --fill_capacity
                                                          NULL,                     --capacity_uom_id
                                                          NULL,                     --capacity_uom_code
                                                          NULL,                     --capacity_uom_name
                                                          v_packing_product_rate,   --packing_rate
                                                          v_packing_product_price,  --packing_price
                                                          v_rmc_ohc_packing_cost,   --rmc_ohc_packing_cost
                                                          'N',                      --packing_available_flag
                                                          'Y',                      --active_flag
                                                          p_user,                   --created_by
                                                          CURRENT_DATE);            --created_date

                    END IF;

                END IF;
				
			END LOOP c1;

            FOR cr3 IN c3(v_run_id)
            LOOP

                FOR area IN (SELECT dm.district_code,
                            	    dm.district_name                            	   
                               FROM fm_business_district bd
                               JOIN fm_district_master dm
                                 ON dm.district_code = bd.district_code
                              WHERE entity = p_entity 
                                AND active_flag = 'Y')
                LOOP

                    FOR sale IN (SELECT sales_type_id,
                                        sales_type_code, 
                                        sales_type_name
                                   FROM fm_sales_type 
                                  WHERE entity = p_entity 
                                    AND active_flag = 'Y')
                    LOOP

                        v_sales_cost_id := fm_get_next_id('FM_FINAL_COST_SALES', 'SALES_COST_ID', 'FCS', p_entity);

                        SELECT NVL(MAX(line_no), 0) + 1
                          INTO v_sales_seq_no
                          FROM fm_final_cost_sales
                         WHERE entity = p_entity
                           AND product_cost_id = cr3.product_cost_id
                           AND packing_cost_id = cr3.packing_cost_id;        

                        BEGIN

                            SELECT sm.margin_percentage,
                                   sm.pay_term_id,
                                   pt.pay_term_code,
                                   pt.pay_term_name,
                                   pt.credit_days
                              INTO v_margin_percentage,
                                   v_pay_term_id,
                                   v_pay_term_code,
                                   v_pay_term_name,
                                   v_credit_days
                              FROM fm_sales_margin sm
                              LEFT JOIN fm_pay_term pt
                                ON pt.entity = sm.entity
                               AND pt.pay_term_id = sm.pay_term_id
                             WHERE sm.entity = p_entity
                               AND sm.district_code = area.district_code
                               AND sm.sales_type_id = sale.sales_type_id
                               AND sm.active_flag = 'Y';

                            EXCEPTION WHEN OTHERS THEN 
                                v_margin_percentage := 0;
                                v_pay_term_id := NULL;
                                v_pay_term_code := NULL;
                                v_pay_term_name := NULL;
                                v_credit_days   := NULL;

                        END;

                        BEGIN

                            SELECT price, special_price
                              INTO v_freight_rate, v_special_freight_rate
                              FROM fm_freight_charges
                             WHERE entity = p_entity
                               AND district_code = area.district_code
                               AND active_flag = 'Y';

                            EXCEPTION WHEN OTHERS THEN 
                                v_freight_rate := 0;
                                v_special_freight_rate := 0;

                        END;

                        IF v_margin_percentage > 0 THEN
                            v_margin_percentage := v_margin_percentage;
                            v_margin_price := ROUND((NVL(cr3.rmc_ohc_packing_cost, 0) * (v_margin_percentage/100)), v_amt_rnd_off);
                            v_margin_available_flag := 'Y';
                        ELSE
                            v_margin_percentage := 0;
                            v_margin_price := 0;
                            v_margin_available_flag := 'N';
                        END IF;

                        IF v_margin_price > 0 THEN
                            v_freight_available_flag := 'Y';
                        ELSE
                            v_freight_available_flag := 'N';
                        END IF;

                        v_final_price_wo_freight := ROUND((cr3.rmc_ohc_packing_cost + v_margin_price), v_amt_rnd_off);

                        v_final_price := ROUND((cr3.rmc_ohc_packing_cost + v_margin_price + v_freight_rate), v_amt_rnd_off);

                        v_special_final_price := ROUND((cr3.rmc_ohc_packing_cost + v_margin_price + v_special_freight_rate), v_amt_rnd_off);

                        INSERT INTO fm_final_cost_sales(entity,
                                                        sales_cost_id,
                                                        run_id,
                                                        product_cost_id,
                                                        packing_cost_id,
                                                        line_no,
                                                        packing_product_id,
                                                        packing_product_code,
                                                        packing_product_name,
                                                        rmc_ohc_packing_cost,
                                                        sales_type_id,
                                                        sales_type_code,
                                                        sales_type_name,
                                                        district_code,
                                                        district_name,
                                                        pay_term_id,
                                                        pay_term_code,
                                                        pay_term_name,
                                                        credit_days,
                                                        margin_percentage,
                                                        margin_price,
                                                        margin_available_flag,
                                                        freight_rate,
                                                        freight_available_flag,
                                                        final_price_wo_freight,
                                                        final_price,     
                                                        special_freight_rate,
                                                        special_final_price,                                                   
                                                        active_flag,
                                                        created_by,
                                                        created_date)
                                                VALUES (p_entity,                       --entity
                                                        v_sales_cost_id,                --sales_cost_id
                                                        v_run_id,                       --run_id
                                                        cr3.product_cost_id,            --product_cost_id
                                                        cr3.packing_cost_id,            --packing_cost_id
                                                        v_sales_seq_no,                 --line_no
                                                        cr3.packing_product_id,         --packing_product_id
                                                        cr3.packing_product_code,       --packing_product_code
                                                        cr3.packing_product_name,       --packing_product_name
                                                        cr3.rmc_ohc_packing_cost,       --rmc_ohc_packing_cost
                                                        sale.sales_type_id,             --sales_type_id
                                                        sale.sales_type_code,           --sales_type_code
                                                        sale.sales_type_name,           --sales_type_name
                                                        area.district_code,             --district_code
                                                        area.district_name,             --district_name
                                                        v_pay_term_id,                  --pay_term_id
                                                        v_pay_term_code,                --pay_term_code
                                                        v_pay_term_name,                --pay_term_name
                                                        v_credit_days,                  --credit_days
                                                        v_margin_percentage,            --margin_percentage
                                                        v_margin_price,                 --margin_price
                                                        v_margin_available_flag,        --margin_available_flag
                                                        v_freight_rate,                 --freight_rate
                                                        v_freight_available_flag,       --freight_available_flag
                                                        v_final_price_wo_freight,       --final_price_wo_freight
                                                        v_final_price,                  --final_price
                                                        v_special_freight_rate,         --special_freight_rate
                                                        v_special_final_price,          --special_final_price
                                                        'Y',                            --active_flag
                                                        p_user,                         --created_by
                                                        CURRENT_DATE);                       --created_date
                    
                    END LOOP sale;

                END LOOP area;

            END LOOP c3;

            UPDATE fm_final_cost_run_hdr
               SET updated_by = p_user,
                   updated_date = CURRENT_DATE
             WHERE entity = p_entity
               AND run_id = v_run_id;
               			
		END IF;
	
	CLOSE c0;
	 
END;
/