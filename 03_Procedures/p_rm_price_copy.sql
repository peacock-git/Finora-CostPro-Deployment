create or replace PROCEDURE p_rm_price_copy
AS
	v_current_month       		VARCHAR2(6);
	v_previous_month      		VARCHAR2(6);
	v_run_date             		DATE := CURRENT_DATE;

	v_source_hdr_id        		fm_product_price_hdr.price_hdr_id%TYPE;
	v_source_revision      		fm_product_price_hdr.revision_no%TYPE;
    v_source_status             fm_product_price_hdr.status%TYPE;
	v_target_hdr_id        		fm_product_price_hdr.price_hdr_id%TYPE;
	v_target_dtl_id				fm_product_price_dtl.price_dtl_id%TYPE;

	v_count                		NUMBER;
	v_detail_count         		NUMBER;

	v_error                		VARCHAR2(4000);

    v_error_message             VARCHAR2(4000);
    e_rm_price_error            EXCEPTION;
	
    -- Local subprocedure to maintain execution logs
    PROCEDURE p_log_rm_price_copy ( p_entity              		IN 			VARCHAR2,
									p_source_year_month   		IN 			VARCHAR2,
									p_target_year_month   		IN 			VARCHAR2,
									p_source_hdr_id       		IN 			VARCHAR2,
									p_target_hdr_id       		IN 			VARCHAR2,
									p_status              		IN 			VARCHAR2,
									p_comments            		IN 			VARCHAR2)
    AS
	BEGIN
	
        INSERT INTO fm_rm_price_copy_log (entity,
										  source_year_month,
										  target_year_month,
										  source_hdr_id,
										  target_hdr_id,
										  status,
										  log_date,
										  comments,
										  created_by)
								  VALUES (p_entity,
										  p_source_year_month,
										  p_target_year_month,
										  p_source_hdr_id,
										  p_target_hdr_id,
										  p_status,
										  v_run_date,
										  p_comments,
										  USER);
										  
    END p_log_rm_price_copy;

BEGIN

    v_current_month  := TO_CHAR(v_run_date, 'YYYYMM');
    v_previous_month := TO_CHAR(ADD_MONTHS(v_run_date, -1), 'YYYYMM');

    v_previous_month := '202605';
    v_current_month  := '202606';    

    FOR e IN (SELECT entity
			    FROM fm_entity_defaults
			   WHERE NVL(auto_rm_price_copy_flag, 'N') = 'Y')
    LOOP
	
        BEGIN

            v_error_message     := NULL;
            v_error             := NULL;		
            v_source_hdr_id   := NULL;
            v_target_hdr_id   := NULL;
            v_source_revision := NULL;
            v_source_status   := NULL;

            -- Skip if this source period was already copied successfully
            SELECT COUNT(*)
              INTO v_count
              FROM fm_entity_defaults fed
             WHERE fed.entity = e.entity
               AND fed.last_rm_price_copy_year_month = v_previous_month
               AND fed.last_rm_price_copy_status = 'SUCCESS';

            IF v_count > 0 THEN
                CONTINUE;
            END IF;

            -- Mark execution as RUNNING
            UPDATE fm_entity_defaults
               SET last_rm_price_copy_target_year_month = v_current_month,
                   last_rm_price_copy_status   = 'RUNNING',
                   last_rm_price_copy_date     = v_run_date,
                   last_rm_price_copy_comments = 'RM price copy process started.'
             WHERE entity = e.entity;
			 
			p_log_rm_price_copy(e.entity,
								v_previous_month,
								v_current_month,
								NULL,
								NULL,
								'RUNNING',
								'RM price copy process started.');

            COMMIT;

            BEGIN

                -- Find the latest approved RM source header
                SELECT price_hdr_id, revision_no, status
                  INTO v_source_hdr_id, v_source_revision, v_source_status
                  FROM (SELECT hd.price_hdr_id,
                               hd.revision_no,
                               hd.status
                          FROM fm_product_price_hdr hd
                         WHERE hd.entity = e.entity
                           AND hd.price_year_month = v_previous_month
                           AND hd.price_source = 'RM'
                           --AND hd.status = 'APPROVED'
                         ORDER BY hd.revision_no DESC, hd.created_date DESC)
                 WHERE ROWNUM = 1;

                IF UPPER(v_source_status) <> 'APPROVED' THEN
                    v_error_message := 'Previous month RM price header is not approved. '|| 'Header ID: ' || v_source_hdr_id|| ', Status: ' || v_source_status;
                    RAISE e_rm_price_error;
                END IF;

                EXCEPTION WHEN NO_DATA_FOUND THEN
                    v_error_message := 'No RM price header found for source period ' || v_previous_month;
                    RAISE e_rm_price_error;

            END;

            -- Check source details
            SELECT COUNT(*)
              INTO v_detail_count
              FROM fm_product_price_dtl dt
             WHERE dt.entity = e.entity
               AND dt.price_hdr_id = v_source_hdr_id
               AND dt.revision_no = v_source_revision;

            IF v_detail_count = 0 THEN
                v_error_message := 'No RM price details found for source period ' || v_previous_month;
                RAISE e_rm_price_error;
            END IF;

            -- Check whether a target RM header already exists
            SELECT COUNT(*)
              INTO v_count
              FROM fm_product_price_hdr hd
             WHERE hd.entity = e.entity
               AND hd.price_year_month = v_current_month
               AND hd.price_source = 'RM';

            IF v_count > 0 THEN
                v_error_message := 'RM price header already exists for target period ' || v_current_month;
                RAISE e_rm_price_error;
            END IF;

            -- Generate new header ID
			v_target_hdr_id := fm_get_next_id('FM_PRODUCT_PRICE_HDR', 'PRICE_HDR_ID', 'PPH', e.entity);

            -- Create target month header
            INSERT INTO fm_product_price_hdr (price_hdr_id,
											  entity,
											  price_year_month,
											  revision_no,
											  status,
											  remarks,
											  created_by,
											  created_date,
											  price_source,
											  price_source_mode,
											  price_source_hdr_id,
											  price_source_year_month)
									  VALUES (v_target_hdr_id,										--price_hdr_id
											  e.entity,												--entity
											  v_current_month,										--price_year_month
											  0,													--revision_no
											  'NEW',												--status
											  'Automatically copied from ' || v_previous_month,		--remarks
											  USER,													--created_by
											  v_run_date,											--created_date
											  'RM',													--price_source
											  'SYSTEM',												--price_source_mode
											  v_source_hdr_id,										--price_source_hdr_id
											  v_previous_month);									--price_source_year_month

			FOR dtl IN (SELECT *
						  FROM fm_product_price_dtl dt
                         WHERE dt.entity = e.entity
						   AND dt.price_hdr_id = v_source_hdr_id
						   AND dt.revision_no = v_source_revision)
			LOOP
			
				-- Generate starting detail ID
				v_target_dtl_id := fm_get_next_id('FM_PRODUCT_PRICE_DTL', 'PRICE_DTL_ID', 'PPD', e.entity);
			
				-- Copy source details
				INSERT INTO fm_product_price_dtl (price_dtl_id,
												  price_hdr_id,
												  entity,
												  revision_no,
												  seq_no,
												  product_id,
												  unit_price,
												  created_by,
												  created_date,
												  price_source_mode,
												  price_source_hdr_id,
												  price_source_year_month,
												  price_source_dtl_id,
												  price_source_unit_price,
												  price_variance,
												  price_variance_type)
										   VALUES(v_target_dtl_id,					--price_dtl_id,
												  v_target_hdr_id,					--price_hdr_id,
												  e.entity,							--entity,
												  0,								--revision_no,
												  dtl.seq_no,						--seq_no,
												  dtl.product_id,					--product_id,
												  dtl.unit_price,					--unit_price,
												  USER,								--created_by,
												  v_run_date,						--created_date,
												  'SYSTEM',							--price_source_mode,
												  v_source_hdr_id,					--price_source_hdr_id,
												  v_previous_month,					--price_source_year_month,
												  dtl.price_dtl_id,					--price_source_dtl_id,
												  dtl.unit_price,					--price_source_unit_price,
												  0,								--price_variance,
												  'NO_CHANGE');						--price_variance_type
			
			END LOOP dtl;
			
            -- Update entity defaults after successful copy
            UPDATE fm_entity_defaults ed
               SET ed.last_rm_price_copy_year_month = v_previous_month,
                   ed.last_rm_price_copy_target_year_month = v_current_month,
                   ed.last_rm_price_copy_status = 'SUCCESS',
                   ed.last_rm_price_copy_date = v_run_date,
                   ed.last_rm_price_copy_comments = 'RM prices copied successfully. Source header: ' || v_source_hdr_id
             WHERE ed.entity = e.entity;
			 
			p_log_rm_price_copy(e.entity,
								v_previous_month,
								v_current_month,
								v_source_hdr_id,
								v_target_hdr_id,
								'SUCCESS',
								'RM prices copied successfully.');

             COMMIT;

        EXCEPTION             
            WHEN e_rm_price_error THEN 

                v_error := v_error_message;        

                -- Roll back header/detail inserts for this entity
                ROLLBACK;

                -- Update latest execution status
                UPDATE fm_entity_defaults
                   SET last_rm_price_copy_target_year_month = v_current_month,
                       last_rm_price_copy_status = 'ERROR',
                       last_rm_price_copy_date = v_run_date,
                       last_rm_price_copy_comments = v_error
                 WHERE entity = e.entity;

                -- Log ERROR
    			p_log_rm_price_copy(e.entity,
    								v_previous_month,
    								v_current_month,
    								v_source_hdr_id,
    								v_target_hdr_id,
    								'ERROR',
    								v_error);

                COMMIT;

            WHEN OTHERS THEN
            
                v_error := SUBSTR(DBMS_UTILITY.FORMAT_ERROR_STACK || CHR(10) || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 4000 );        

                -- Roll back header/detail inserts for this entity
                ROLLBACK;

                -- Update latest execution status
                UPDATE fm_entity_defaults
                   SET last_rm_price_copy_target_year_month = v_current_month,
                       last_rm_price_copy_status = 'ERROR',
                       last_rm_price_copy_date = v_run_date,
                       last_rm_price_copy_comments = v_error
                 WHERE entity = e.entity;

                -- Log ERROR
    			p_log_rm_price_copy(e.entity,
    								v_previous_month,
    								v_current_month,
    								v_source_hdr_id,
    								v_target_hdr_id,
    								'ERROR',
    								v_error);

                COMMIT;
        END;
		
    END LOOP;

END p_rm_price_copy;
/