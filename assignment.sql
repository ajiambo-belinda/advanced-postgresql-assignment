-- Advanced PostgreSQL Assignment
-- Audit logging, hierarchical categories, versioned migrations,
-- and least-privilege database security.
-- Database: bootcamp | PostgreSQL 18.4

-- ================================================================
-- STEP 1: AUDIT LOGGING WITH A TRIGGER
-- ================================================================

CREATE TABLE audit_log (
    audit_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name TEXT NOT NULL,
    operation TEXT NOT NULL,
    row_id BIGINT,
    old_data JSONB,
    new_data JSONB,
    changed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    changed_by TEXT NOT NULL DEFAULT current_user
);

CREATE TABLE audit_demo_records (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'active'
);

CREATE OR REPLACE FUNCTION record_row_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO audit_log (table_name, operation, row_id, new_data)
        VALUES (TG_TABLE_NAME, TG_OP, NEW.id, to_jsonb(NEW));
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO audit_log (table_name, operation, row_id, old_data, new_data)
        VALUES (TG_TABLE_NAME, TG_OP, NEW.id, to_jsonb(OLD), to_jsonb(NEW));
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO audit_log (table_name, operation, row_id, old_data)
        VALUES (TG_TABLE_NAME, TG_OP, OLD.id, to_jsonb(OLD));
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER audit_demo_records_changes
AFTER INSERT OR UPDATE OR DELETE ON audit_demo_records
FOR EACH ROW EXECUTE FUNCTION record_row_change();

INSERT INTO audit_demo_records (name, status)
VALUES ('Audit test record', 'active');

UPDATE audit_demo_records
SET status = 'inactive'
WHERE name = 'Audit test record';

DELETE FROM audit_demo_records
WHERE name = 'Audit test record';

SELECT audit_id, table_name, operation, row_id,
       old_data, new_data, changed_by
FROM audit_log
WHERE table_name = 'audit_demo_records'
ORDER BY audit_id;

-- Expected: INSERT, UPDATE, and DELETE audit records.

-- ================================================================
-- STEP 2: HIERARCHICAL CATEGORIES AND RECURSIVE CTE
-- ================================================================

CREATE TABLE categories (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name TEXT NOT NULL,
    parent_id BIGINT REFERENCES categories(id),
    UNIQUE (name, parent_id)
);

CREATE INDEX idx_categories_parent_id ON categories (parent_id);

INSERT INTO categories (name, parent_id)
VALUES ('Electronics', NULL), ('Home and Office', NULL);

INSERT INTO categories (name, parent_id)
SELECT 'Computers', id FROM categories
WHERE name = 'Electronics' AND parent_id IS NULL;

INSERT INTO categories (name, parent_id)
SELECT 'Audio', id FROM categories
WHERE name = 'Electronics' AND parent_id IS NULL;

INSERT INTO categories (name, parent_id)
SELECT 'Furniture', id FROM categories
WHERE name = 'Home and Office' AND parent_id IS NULL;

INSERT INTO categories (name, parent_id)
SELECT 'Laptops', id FROM categories WHERE name = 'Computers';

INSERT INTO categories (name, parent_id)
SELECT 'Desks', id FROM categories WHERE name = 'Furniture';

WITH RECURSIVE category_tree AS (
    SELECT id, name, parent_id, 0 AS depth, name::TEXT AS path
    FROM categories
    WHERE parent_id IS NULL

    UNION ALL

    SELECT child.id, child.name, child.parent_id,
           parent.depth + 1,
           parent.path || ' > ' || child.name
    FROM categories AS child
    JOIN category_tree AS parent ON child.parent_id = parent.id
)
SELECT id,
       repeat('  ', depth) || name AS category,
       depth,
       path
FROM category_tree
ORDER BY path;

-- Expected: seven categories with depths from 0 to 2.

-- ================================================================
-- STEP 3: VERSIONED SCHEMA MIGRATIONS
-- ================================================================

CREATE TABLE schema_migrations (
    version TEXT PRIMARY KEY,
    description TEXT NOT NULL,
    applied_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

BEGIN;
INSERT INTO schema_migrations (version, description)
VALUES ('001', 'Create schema migration ledger');
COMMIT;

BEGIN;
ALTER TABLE audit_demo_records ADD COLUMN email TEXT;
INSERT INTO schema_migrations (version, description)
VALUES ('002', 'Add email column to audit demo records');
COMMIT;

SELECT version, description, applied_at
FROM schema_migrations
ORDER BY version;

SELECT column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'audit_demo_records'
ORDER BY ordinal_position;

-- ================================================================
-- STEP 4: LEAST-PRIVILEGE SECURITY
-- ================================================================

CREATE ROLE audit_reader LOGIN PASSWORD 'readerpass';
CREATE ROLE audit_writer LOGIN PASSWORD 'writerpass';

REVOKE ALL ON audit_log, audit_demo_records,
    categories, schema_migrations FROM PUBLIC;
REVOKE ALL ON SEQUENCE audit_demo_records_id_seq FROM PUBLIC;

GRANT CONNECT ON DATABASE bootcamp TO audit_reader, audit_writer;
GRANT USAGE ON SCHEMA public TO audit_reader, audit_writer;

GRANT SELECT ON audit_log, categories, schema_migrations
TO audit_reader;

GRANT SELECT, INSERT, UPDATE ON audit_demo_records
TO audit_writer;
GRANT USAGE, SELECT ON SEQUENCE audit_demo_records_id_seq
TO audit_writer;

ALTER FUNCTION record_row_change() SECURITY DEFINER;
ALTER FUNCTION record_row_change() SET search_path = public;
REVOKE ALL ON FUNCTION record_row_change() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION record_row_change() TO audit_writer;

SELECT rolname, rolsuper, rolcreaterole, rolcanlogin
FROM pg_roles
WHERE rolname IN ('audit_reader', 'audit_writer')
ORDER BY rolname;

-- Shell verification commands:
-- sudo -u postgres psql -d bootcamp -c "SET ROLE audit_writer; INSERT INTO audit_demo_records (name, status, email) VALUES ('Least privilege test', 'active', 'least@example.com');"
-- sudo -u postgres psql -d bootcamp -c "SELECT table_name, operation, row_id FROM audit_log WHERE new_data->>'email' = 'least@example.com';"
-- sudo -u postgres psql -d bootcamp -c "SET ROLE audit_reader; SELECT COUNT(*) FROM audit_log;"
-- The following is expected to fail with permission denied:
-- sudo -u postgres psql -d bootcamp -c "SET ROLE audit_reader; INSERT INTO audit_demo_records (name, status) VALUES ('Should fail', 'active');"

-- End of assignment.
