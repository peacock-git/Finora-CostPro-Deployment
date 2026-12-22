create or replace PACKAGE BODY peacock_authenticate_user
AS
    FUNCTION authenticate_user (p_username      IN      VARCHAR2,
                                p_password      IN      VARCHAR2)
    RETURN BOOLEAN
    IS
        l_user_id               peacock_users.user_id%TYPE;
        l_ip_address            VARCHAR2(255);
    BEGIN

        SELECT user_id
          INTO l_user_id
          FROM peacock_users
         WHERE UPPER(username) = UPPER(p_username)
           AND password_hash = STANDARD_HASH(p_password, 'SHA256')
           AND is_active = 'Y'
           AND is_locked = 'N';

        -- Get client IP address
        l_ip_address := COALESCE(OWA_UTIL.GET_CGI_ENV('X-FORWARDED-FOR'),
                                 OWA_UTIL.GET_CGI_ENV('REMOTE_ADDR'),
                                 SYS_CONTEXT('USERENV', 'IP_ADDRESS'));

        -- Update login information
        UPDATE peacock_users
           SET last_login_date     = current_login_date,
               current_login_date  = CURRENT_DATE,
               login_attempt_count = 0,
               last_login_ip       = current_login_ip,
               current_login_ip    = l_ip_address,
               updated_on          = CURRENT_DATE
         WHERE user_id = l_user_id;

        COMMIT;

        RETURN TRUE;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN

            -- Increment failed login attempts
            UPDATE peacock_users
               SET login_attempt_count =
                   NVL(login_attempt_count, 0) + 1,
                   is_locked = CASE WHEN NVL(login_attempt_count, 0) + 1 >= 5 THEN 'Y' ELSE 'N' END,
                   updated_on = CURRENT_DATE
             WHERE UPPER(username) = UPPER(p_username)
               AND is_locked = 'N';

            COMMIT;

            RETURN FALSE;

        WHEN OTHERS THEN RAISE;

    END authenticate_user;

    PROCEDURE register_session
    IS
        l_old_session_id                NUMBER;
        l_new_session_id                NUMBER;
    BEGIN

        l_new_session_id := APEX_APPLICATION.G_INSTANCE;

        SELECT active_session_id
          INTO l_old_session_id
          FROM peacock_users
         WHERE UPPER(username) = UPPER(APEX_APPLICATION.G_USER)
           AND is_active = 'Y'
           AND is_locked = 'N'
           FOR UPDATE;

        IF l_old_session_id IS NOT NULL
           AND l_old_session_id <> l_new_session_id
        THEN
            BEGIN
                APEX_SESSION.DELETE_SESSION(
                    p_session_id => l_old_session_id
                );
            EXCEPTION
                WHEN OTHERS THEN
                    NULL;
            END;
        END IF;

        UPDATE peacock_users
           SET active_session_id = l_new_session_id,
               updated_on = CURRENT_DATE
         WHERE UPPER(username) = UPPER(APEX_APPLICATION.G_USER);

        COMMIT;

    END register_session;

    PROCEDURE logout_session
    IS
    BEGIN

        UPDATE peacock_users
           SET active_session_id = NULL,
               updated_on = CURRENT_DATE
         WHERE UPPER(username) = UPPER(APEX_APPLICATION.G_USER)
           AND active_session_id = APEX_APPLICATION.G_INSTANCE;

        COMMIT;

    END logout_session;

END peacock_authenticate_user;
/