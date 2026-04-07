# Zaptilo WhatsApp API - PL/SQL SDK

## Overview

This is an Oracle PL/SQL package for sending WhatsApp Business messages directly from Oracle Database using the Zaptilo WhatsApp API.

* Send text, media, and template messages
* Built using Oracle's native `UTL_HTTP` package — no external dependencies
* Full audit trail in a `message_log` table
* Works from triggers, jobs, packages, and anonymous blocks
* Compatible with Oracle 11g and above

---

## Prerequisites

1. Oracle Database 11g or higher with `UTL_HTTP` available
2. A free [Zaptilo account](https://web.zaptilo.ai/signup) and API token
3. Network ACL permission for the database user to call `web.zaptilo.ai`

---

## Installation

### Step 1: Grant network ACL (run as SYS)

```sql
BEGIN
    DBMS_NETWORK_ACL_ADMIN.append_host_ace(
        host => 'web.zaptilo.ai',
        ace  => xs$ace_type(
            privilege_list => xs$name_list('http', 'connect', 'resolve'),
            principal_name => 'YOUR_DB_USER',
            principal_type => xs_acl.ptype_db
        )
    );
END;
/
```

### Step 2: Run the install script

Connect as your application schema and run [`src/zaptilo_whatsapp_pkg.sql`](src/zaptilo_whatsapp_pkg.sql). It creates:

- `message_log` table — stores every API request and response
- `zaptilo_whatsapp_pkg` package — exposes the API procedures

### Step 3: Set your API token

Edit the package body and replace `YOUR_ZAPTILO_API_TOKEN` with the token from your [Zaptilo dashboard](https://web.zaptilo.ai) under **Developer Tools → Access Tokens**.

---

## Usage

### Send a text message

```sql
BEGIN
    zaptilo_whatsapp_pkg.send_text_message(
        p_mobile_number => '919876543210',
        p_message       => 'Hello from Oracle Database!'
    );
END;
/
```

### Send a template message

```sql
BEGIN
    zaptilo_whatsapp_pkg.send_template_message(
        p_mobile_number => '919876543210',
        p_template_name => 'order_confirmation',
        p_language      => 'en',
        p_body_param_1  => 'John Doe',
        p_body_param_2  => 'ORD-12345',
        p_image_url     => 'https://example.com/logo.png'
    );
END;
/
```

### Send a media message

```sql
BEGIN
    zaptilo_whatsapp_pkg.send_media_message(
        p_mobile_number => '919876543210',
        p_media_url     => 'https://example.com/invoice.pdf',
        p_media_type    => 'document',
        p_caption       => 'Your invoice for ORD-12345'
    );
END;
/
```

---

## Use Cases

- **Order Confirmations** — trigger from `ORDERS` table after INSERT
- **Payment Reminders** — schedule a `DBMS_SCHEDULER` job for overdue invoices
- **OTP Delivery** — send one-time passwords from your authentication procedure
- **Shipment Updates** — notify customers when tracking status changes
- **Appointment Reminders** — daily reminder job for upcoming appointments
- **System Alerts** — notify on-call engineers when monitoring thresholds are crossed

---

## Audit Log

Every API call (success or failure) is logged in the `message_log` table:

```sql
SELECT id, mobile_number, template_name, response_code, response_body, created_at
FROM message_log
ORDER BY created_at DESC;
```

---

## Best Practices

- Store the API token in a secure config table or Oracle Wallet — never commit it to version control
- Use `DBMS_SCHEDULER` jobs for high-volume sends to avoid blocking transactions
- Wrap calls in autonomous transactions (`PRAGMA AUTONOMOUS_TRANSACTION`) so logging works even if the parent transaction rolls back
- Always escape user input when building JSON manually
- Monitor the `message_log` table for non-2xx responses

---

## Documentation

- [Zaptilo Website](https://zaptilo.ai)
- [Full integration guide](https://zaptilo.ai/pl-sql-whatsapp-api-integration)
- [API Documentation](https://zaptilo.ai/developers)

---

## License

MIT
