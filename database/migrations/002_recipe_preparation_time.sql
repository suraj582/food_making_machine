BEGIN;

ALTER TABLE recipes
    ADD COLUMN IF NOT EXISTS estimated_preparation_seconds INTEGER
        CHECK (estimated_preparation_seconds IS NULL OR estimated_preparation_seconds > 0);

COMMIT;
