-- """Initialize Atlas tables in Render PostgreSQL from infra/schema.sql.

-- Usage (from project root): python scripts/init_db.py
-- Safe to rerun: the supplied schema uses CREATE ... IF NOT EXISTS.
-- """
-- from pathlib import Path
-- import sys

-- import psycopg
-- from dotenv import load_dotenv
-- import os

-- ROOT = Path(__file__).resolve().parents[1]
-- load_dotenv(ROOT / '.env')
-- SCHEMA = ROOT / 'infra' / 'schema.sql'
-- REQUIRED = ('documents', 'feedback', 'audit_events', 'approvals', 'chat_messages')


-- def main():
--     url = os.getenv('DATABASE_URL', '').strip()
--     if not url or 'YOUR_' in url or 'USERNAME:' in url:
--         print('ERROR: Set a real DATABASE_URL in the project .env file.')
--         return 1
--     if not SCHEMA.is_file():
--         print(f'ERROR: Schema not found: {SCHEMA}')
--         return 1
--     print('Connecting to Render PostgreSQL (credentials hidden)...')
--     try:
--         with psycopg.connect(url, connect_timeout=15) as conn:
--             # Execute as one transaction: either the schema succeeds or it rolls back.
--             with conn.transaction():
--                 conn.execute(SCHEMA.read_text(encoding='utf-8'))
--             with conn.cursor() as cur:
--                 cur.execute('SELECT current_database()')
--                 dbname = cur.fetchone()[0]
--                 cur.execute('SELECT to_regclass(%s)', ('public.chat_messages',))
--                 if cur.fetchone()[0] is None:
--                     raise RuntimeError('chat_messages table was not created')
--                 for table in REQUIRED:
--                     cur.execute('SELECT to_regclass(%s)', (f'public.{table}',))
--                     if cur.fetchone()[0] is None:
--                         raise RuntimeError(f'Missing table: {table}')
--         print(f'SUCCESS: Database {dbname!r} initialized; verified {len(REQUIRED)} tables.')
--         print('You can safely rerun this script. Existing rows are preserved.')
--         return 0
--     except Exception as exc:
--         print(f'ERROR: Database initialization failed: {type(exc).__name__}: {exc}')
--         return 1


-- if __name__ == '__main__':
--     sys.exit(main())




CREATE TABLE IF NOT EXISTS documents (
 id uuid PRIMARY KEY, tenant_id text NOT NULL, title text NOT NULL, owner_sub text NOT NULL,
 allowed_groups text[] NOT NULL, s3_key text NOT NULL UNIQUE,
 status text NOT NULL CHECK(status IN ('pending','processing','ready','failed','retired')),
 current_version integer NOT NULL DEFAULT 1, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS documents_acl_idx ON documents(tenant_id,status);
CREATE TABLE IF NOT EXISTS feedback (
 id bigserial PRIMARY KEY, tenant_id text NOT NULL, actor text NOT NULL,
 rating integer NOT NULL CHECK(rating BETWEEN -1 AND 1), note text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS audit_events (
 id bigserial PRIMARY KEY, actor text NOT NULL, tenant_id text NOT NULL,
 action text NOT NULL, detail jsonb NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS audit_tenant_time ON audit_events(tenant_id,created_at DESC);

CREATE TABLE IF NOT EXISTS approvals (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), tenant_id text NOT NULL,
 requester text NOT NULL, question text NOT NULL, status text NOT NULL DEFAULT 'pending',
 reviewer text, created_at timestamptz NOT NULL DEFAULT now(), reviewed_at timestamptz
);
CREATE INDEX IF NOT EXISTS approvals_tenant_idx ON approvals(tenant_id,status);

-- Persistent short-term conversation memory (Aurora, no local database).
CREATE TABLE IF NOT EXISTS chat_messages (
 id bigserial PRIMARY KEY,
 tenant_id text NOT NULL,
 conversation_id uuid NOT NULL,
 role text NOT NULL CHECK(role IN ('user','assistant')),
 content text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS chat_messages_session_idx ON chat_messages(tenant_id,conversation_id,id DESC);
