create or replace PACKAGE peacock_authenticate_user
AS
	
    FUNCTION authenticate_user(p_username       IN      VARCHAR2,
                               p_password       IN      VARCHAR2 )
    RETURN BOOLEAN;

    PROCEDURE register_session;

    PROCEDURE logout_session;

END peacock_authenticate_user;
/