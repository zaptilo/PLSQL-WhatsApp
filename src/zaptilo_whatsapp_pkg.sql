-- ============================================================================
--  Zaptilo WhatsApp API - PL/SQL Package
--  Send WhatsApp Business messages directly from Oracle Database using UTL_HTTP
--
--  Repository: https://github.com/zaptilo/PLSQL-WhatsApp
--  Website:    https://zaptilo.ai
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Step 1: Create the message log table (audit trail for every API call)
-- ----------------------------------------------------------------------------
CREATE TABLE message_log (
    id            NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    mobile_number VARCHAR2(20),
    template_name VARCHAR2(100),
    request_body  CLOB,
    response_code NUMBER,
    response_body CLOB,
    created_at    TIMESTAMP DEFAULT SYSTIMESTAMP
);

-- ----------------------------------------------------------------------------
-- Step 2: Grant network ACL permission (run as SYS / privileged user)
-- ----------------------------------------------------------------------------
-- BEGIN
--     DBMS_NETWORK_ACL_ADMIN.append_host_ace(
--         host => 'web.zaptilo.ai',
--         ace  => xs$ace_type(
--             privilege_list => xs$name_list('http', 'connect', 'resolve'),
--             principal_name => 'YOUR_DB_USER',
--             principal_type => xs_acl.ptype_db
--         )
--     );
-- END;
-- /

-- ----------------------------------------------------------------------------
-- Step 3: Package specification
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE zaptilo_whatsapp_pkg AS

    -- API token (replace with your token from https://web.zaptilo.ai)
    g_api_token CONSTANT VARCHAR2(200) := 'YOUR_ZAPTILO_API_TOKEN';
    g_base_url  CONSTANT VARCHAR2(200) := 'https://web.zaptilo.ai';

    -- Send a plain text WhatsApp message
    PROCEDURE send_text_message(
        p_mobile_number IN VARCHAR2,
        p_message       IN VARCHAR2
    );

    -- Send a WhatsApp template message
    PROCEDURE send_template_message(
        p_mobile_number IN VARCHAR2,
        p_template_name IN VARCHAR2,
        p_language      IN VARCHAR2 DEFAULT 'en',
        p_body_param_1  IN VARCHAR2 DEFAULT NULL,
        p_body_param_2  IN VARCHAR2 DEFAULT NULL,
        p_body_param_3  IN VARCHAR2 DEFAULT NULL,
        p_image_url     IN VARCHAR2 DEFAULT NULL
    );

    -- Send a media message (image / video / document)
    PROCEDURE send_media_message(
        p_mobile_number IN VARCHAR2,
        p_media_url     IN VARCHAR2,
        p_media_type    IN VARCHAR2,
        p_caption       IN VARCHAR2 DEFAULT NULL
    );

END zaptilo_whatsapp_pkg;
/

-- ----------------------------------------------------------------------------
-- Step 4: Package body
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY zaptilo_whatsapp_pkg AS

    --------------------------------------------------------------------------
    -- Internal: Make HTTP POST call to Zaptilo API and log result
    --------------------------------------------------------------------------
    PROCEDURE call_api(
        p_endpoint      IN VARCHAR2,
        p_payload       IN CLOB,
        p_mobile_number IN VARCHAR2,
        p_template_name IN VARCHAR2
    ) IS
        l_http_request  UTL_HTTP.req;
        l_http_response UTL_HTTP.resp;
        l_response_text VARCHAR2(32767) := '';
        l_buffer        VARCHAR2(32767);
    BEGIN
        l_http_request := UTL_HTTP.begin_request(g_base_url || p_endpoint, 'POST', 'HTTP/1.1');

        UTL_HTTP.set_header(l_http_request, 'Content-Type',  'application/json');
        UTL_HTTP.set_header(l_http_request, 'Authorization', 'Bearer ' || g_api_token);
        UTL_HTTP.set_header(l_http_request, 'Content-Length', LENGTH(p_payload));

        UTL_HTTP.write_text(l_http_request, p_payload);

        l_http_response := UTL_HTTP.get_response(l_http_request);

        BEGIN
            LOOP
                UTL_HTTP.read_line(l_http_response, l_buffer, TRUE);
                l_response_text := l_response_text || l_buffer;
            END LOOP;
        EXCEPTION
            WHEN UTL_HTTP.end_of_body THEN NULL;
        END;

        INSERT INTO message_log (mobile_number, template_name, request_body, response_code, response_body)
        VALUES (p_mobile_number, p_template_name, p_payload, l_http_response.status_code, l_response_text);

        UTL_HTTP.end_response(l_http_response);
        COMMIT;

    EXCEPTION
        WHEN OTHERS THEN
            INSERT INTO message_log (mobile_number, template_name, request_body, response_code, response_body)
            VALUES (p_mobile_number, p_template_name, p_payload, NULL, SQLERRM);
            COMMIT;
            RAISE;
    END call_api;

    --------------------------------------------------------------------------
    -- Send plain text message
    --------------------------------------------------------------------------
    PROCEDURE send_text_message(
        p_mobile_number IN VARCHAR2,
        p_message       IN VARCHAR2
    ) IS
        l_payload CLOB;
    BEGIN
        l_payload :=
            '{' ||
              '"number":"'  || p_mobile_number || '",' ||
              '"message":"' || REPLACE(p_message, '"', '\"') || '"' ||
            '}';

        call_api('/api/send', l_payload, p_mobile_number, 'TEXT');
    END send_text_message;

    --------------------------------------------------------------------------
    -- Send template message
    --------------------------------------------------------------------------
    PROCEDURE send_template_message(
        p_mobile_number IN VARCHAR2,
        p_template_name IN VARCHAR2,
        p_language      IN VARCHAR2 DEFAULT 'en',
        p_body_param_1  IN VARCHAR2 DEFAULT NULL,
        p_body_param_2  IN VARCHAR2 DEFAULT NULL,
        p_body_param_3  IN VARCHAR2 DEFAULT NULL,
        p_image_url     IN VARCHAR2 DEFAULT NULL
    ) IS
        l_payload     CLOB;
        l_body_values VARCHAR2(4000);
        l_header      VARCHAR2(2000);
    BEGIN
        -- Build body parameter array
        IF p_body_param_1 IS NOT NULL THEN
            l_body_values := '"' || p_body_param_1 || '"';
        END IF;
        IF p_body_param_2 IS NOT NULL THEN
            l_body_values := l_body_values || ',"' || p_body_param_2 || '"';
        END IF;
        IF p_body_param_3 IS NOT NULL THEN
            l_body_values := l_body_values || ',"' || p_body_param_3 || '"';
        END IF;

        -- Build optional header (image)
        IF p_image_url IS NOT NULL THEN
            l_header := '"header_values":["' || p_image_url || '"],';
        END IF;

        l_payload :=
            '{' ||
              '"number":"'        || p_mobile_number || '",' ||
              '"template_name":"' || p_template_name || '",' ||
              '"language":"'      || p_language      || '",' ||
              l_header ||
              '"body_values":[' || l_body_values || ']' ||
            '}';

        call_api('/api/send/template', l_payload, p_mobile_number, p_template_name);
    END send_template_message;

    --------------------------------------------------------------------------
    -- Send media message
    --------------------------------------------------------------------------
    PROCEDURE send_media_message(
        p_mobile_number IN VARCHAR2,
        p_media_url     IN VARCHAR2,
        p_media_type    IN VARCHAR2,
        p_caption       IN VARCHAR2 DEFAULT NULL
    ) IS
        l_payload CLOB;
        l_caption VARCHAR2(2000);
    BEGIN
        IF p_caption IS NOT NULL THEN
            l_caption := ',"caption":"' || REPLACE(p_caption, '"', '\"') || '"';
        END IF;

        l_payload :=
            '{' ||
              '"number":"'     || p_mobile_number || '",' ||
              '"media_url":"'  || p_media_url     || '",' ||
              '"media_type":"' || p_media_type    || '"' ||
              l_caption ||
            '}';

        call_api('/api/send/media', l_payload, p_mobile_number, 'MEDIA');
    END send_media_message;

END zaptilo_whatsapp_pkg;
/
