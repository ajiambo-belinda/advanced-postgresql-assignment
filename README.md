# Advanced PostgreSQL: Audit Logging, Hierarchies, Migrations, and Security

## Overview

This assignment demonstrates four advanced PostgreSQL capabilities: automatic audit logging with triggers, hierarchical data modeling with recursive common table expressions, versioned schema migrations, and least-privilege database security.

The lab was completed using PostgreSQL **18.4** in the `bootcamp` database. Dedicated demonstration tables were used so that earlier coursework tables were not modified.

## Objectives

The assignment was designed to track data changes automatically, represent parent-child category relationships, record schema changes in an ordered migration ledger, and restrict database access according to each role’s responsibility.

## 1. Trigger-based audit logging

An `audit_log` table was created with columns for the table name, operation, affected row ID, old row data, new row data, timestamp, and executing user. The row data is stored as JSONB, which preserves the state of a row before and after a change.

A reusable trigger function named `record_row_change()` was attached to `audit_demo_records`. It handles all three data-changing operations:

| Operation | Stored snapshot |
|---|---|
| `INSERT` | `new_data` |
| `UPDATE` | `old_data` and `new_data` |
| `DELETE` | `old_data` |

The test inserted, updated, and deleted one record. The audit query returned three rows with operations `INSERT`, `UPDATE`, and `DELETE`. The update record correctly showed the status changing from `active` to `inactive`, while the delete record preserved the last version of the row in `old_data`.

## 2. Hierarchical category tree

The `categories` table uses a self-referencing foreign key:

```sql
parent_id BIGINT REFERENCES categories(id)
```

This allows one table to represent root categories, child categories, and categories several levels deep. The hierarchy contained seven categories:

| Category | Depth | Full path |
|---|---:|---|
| Electronics | 0 | Electronics |
| Audio | 1 | Electronics > Audio |
| Computers | 1 | Electronics > Computers |
| Laptops | 2 | Electronics > Computers > Laptops |
| Home and Office | 0 | Home and Office |
| Furniture | 1 | Home and Office > Furniture |
| Desks | 2 | Home and Office > Furniture > Desks |

A recursive CTE started with root categories and repeatedly joined child rows to their parent rows. The query calculated both the depth and the complete ancestry path, producing an indented tree and making the hierarchy easy to inspect.

## 3. Versioned schema migrations

A `schema_migrations` table was created to record the version, description, and time of every applied schema change. Two migrations were applied in order:

| Version | Description | Result |
|---|---|---|
| `001` | Create schema migration ledger | Migration table created and recorded |
| `002` | Add email column to audit demo records | `email TEXT` column added and recorded |

Both migrations were executed inside transactions. The migration ledger returned versions `001` and `002` in order, and the information-schema query confirmed that `audit_demo_records` contained the new `email` column. A test record with `migration@example.com` was inserted successfully.

The migration ledger provides a simple way to identify which schema changes have already been applied and to preserve the order in which the database evolved.

## 4. Least-privilege security

Two login roles were created:

| Role | Intended responsibility | Verified access |
|---|---|---|
| `audit_reader` | Read audit, category, and migration information | Can select from `audit_log`, `categories`, and `schema_migrations` |
| `audit_writer` | Write demonstration records | Can select, insert, and update `audit_demo_records` |

Both roles were confirmed to be non-superusers and unable to create roles. Public privileges on the assignment tables were revoked. The audit trigger function was configured as `SECURITY DEFINER` with a fixed `search_path`, allowing the writer’s insert to create a protected audit entry without granting the writer direct access to the audit table.

The security tests produced the intended results. `audit_writer` inserted the least-privilege test record, and the trigger created its corresponding audit row. `audit_reader` successfully read the audit log, but an attempt to insert into `audit_demo_records` returned:

```text
ERROR: permission denied for table audit_demo_records
```

This permission-denied result is evidence that the read-only role cannot perform unauthorized writes.

## Verified results

| Assignment requirement | Evidence |
|---|---|
| Audit trigger | `INSERT`, `UPDATE`, and `DELETE` events recorded automatically |
| JSONB history | Old and new row states stored in `audit_log` |
| Hierarchical model | Seven categories with depths 0–2 |
| Recursive query | Full category paths generated correctly |
| Migration tracking | Versions `001` and `002` recorded |
| Schema change | `email TEXT` added to `audit_demo_records` |
| Reader role | Five audit rows readable during verification |
| Writer role | Test record inserted and audited |
| Restricted write | Reader insert rejected with permission denied |

## Conclusion

The lab shows how PostgreSQL can provide data integrity, traceability, flexible hierarchy queries, controlled schema evolution, and fine-grained access control using built-in database features. The audit trigger ensures that row changes are recorded automatically, the recursive CTE exposes the full category tree, the migration ledger makes schema changes traceable, and role grants enforce the principle of least privilege.

## Files

| File | Purpose |
|---|---|
| `assignment.sql` | SQL implementation and verification commands. |
| `README.md` | Explanation of the design and observed results. |

## References

[1]: https://www.postgresql.org/docs/current/plpgsql-trigger.html "PostgreSQL Documentation: Trigger Procedures"

[2]: https://www.postgresql.org/docs/current/queries-with.html "PostgreSQL Documentation: WITH Queries and Recursive Queries"

[3]: https://www.postgresql.org/docs/current/ddl-priv.html "PostgreSQL Documentation: Privileges"

[4]: https://www.postgresql.org/docs/current/sql-createrole.html "PostgreSQL Documentation: CREATE ROLE"
