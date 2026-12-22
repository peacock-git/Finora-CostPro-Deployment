create or replace FUNCTION f_get_entity_default (p_entity       	IN 			VARCHAR2,
												 p_default_code 	IN 			VARCHAR2)
RETURN VARCHAR2
IS
    v_column_name 			VARCHAR2(100);
    v_value       			VARCHAR2(500);
BEGIN

    CASE UPPER(p_default_code) 
    WHEN 'UOM' THEN v_column_name := 'DEFAULT_PRODUCT_UOM';
    WHEN 'FORMULA_FLAG' THEN v_column_name := 'AUTO_FORMULA_PARAMETER_FLAG';
    WHEN 'DEFAULT_PRODUCT_UOM' THEN v_column_name := 'DEFAULT_PRODUCT_UOM';
    WHEN 'DEFAULT_CURRENCY_CODE' THEN v_column_name := 'DEFAULT_CURRENCY_CODE';
    WHEN 'DEFAULT_PRICE_FORMAT' THEN v_column_name := 'DEFAULT_PRICE_FORMAT';
    WHEN 'DEFAULT_QTY_FORMAT' THEN v_column_name := 'DEFAULT_QTY_FORMAT';
    WHEN 'AUTO_FORMULA_PARAMETER_FLAG' THEN v_column_name := 'AUTO_FORMULA_PARAMETER_FLAG';
    WHEN 'AUTO_RM_PRICE_COPY_FLAG' THEN v_column_name := 'AUTO_RM_PRICE_COPY_FLAG';
    WHEN 'FINAL_COST_SHOW_ZERO_VALUE_FLAG' THEN v_column_name := 'FINAL_COST_SHOW_ZERO_VALUE_FLAG';
    ELSE RETURN NULL;
    END CASE;

    EXECUTE IMMEDIATE 'SELECT ' || v_column_name || ' FROM fm_entity_defaults WHERE entity = :1'
				 INTO v_value
				USING p_entity;

    RETURN v_value;

	EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
			  WHEN OTHERS THEN RAISE;
			  
END f_get_entity_default;
/