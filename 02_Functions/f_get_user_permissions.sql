create or replace FUNCTION f_get_user_permissions(p_entity   		IN 		VARCHAR2,
												  p_username 		IN 		VARCHAR2) 
RETURN VARCHAR2
IS
    v_permissions 						VARCHAR2(200);
BEGIN
    
	SELECT CASE WHEN r.admin_flag = 'Y' THEN 'INSERT,UPDATE,DELETE,READ,ADMIN'
                ELSE CASE WHEN r.insert_flag = 'Y' THEN 'INSERT,' END ||
                     CASE WHEN r.update_flag = 'Y' THEN 'UPDATE,' END ||
                     CASE WHEN r.delete_flag = 'Y' THEN 'DELETE,' END ||
                     CASE WHEN r.read_flag = 'Y' THEN 'READ' END
           END
      INTO v_permissions
      FROM peacock_users u
      JOIN peacock_user_roles r
        ON r.entity      = u.entity
       AND r.role_code   = u.role_code
     WHERE u.entity      = p_entity
       AND u.username    = p_username
       AND u.is_active   = 'Y'
       AND NVL(u.is_locked, 'N') = 'N'
       AND r.active_flag = 'Y';

    RETURN v_permissions;

	EXCEPTION 
		 WHEN NO_DATA_FOUND THEN
			RETURN NULL;
		 WHEN TOO_MANY_ROWS THEN
			RETURN NULL;
		 WHEN OTHERS THEN
			RETURN NULL;
			
END f_get_user_permissions;
/