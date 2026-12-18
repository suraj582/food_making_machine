-- Preserve arbitrary MQTT payload bytes without assuming a text encoding.
ALTER TABLE machine_message_inbox
    ADD COLUMN IF NOT EXISTS payload_base64 TEXT;

ALTER TABLE machine_message_inbox
    ALTER COLUMN payload_text DROP NOT NULL;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'machine_message_inbox_payload_present'
          AND conrelid = 'machine_message_inbox'::regclass
    ) THEN
        ALTER TABLE machine_message_inbox
            ADD CONSTRAINT machine_message_inbox_payload_present
            CHECK (payload_text IS NOT NULL OR payload_base64 IS NOT NULL);
    END IF;
END
$$;
