import { PGlite } from '@electric-sql/pglite';
import { readFile } from 'node:fs/promises';

// The news migration on the three API roles in an in-memory PostgreSQL. Nothing touches the live project.
const db = new PGlite();
const sql = (path) => readFile(new URL(path, import.meta.url), 'utf8');
try {
  await db.exec('create role anon; create role authenticated; create role service_role; grant usage on schema public to anon, authenticated, service_role;');
  const migration = await sql('../migrations/20261231120000_news.sql');
  await db.exec(migration);
  await db.exec(migration);
  await db.exec(`begin; ${await sql('./news.sql')} rollback;`);
  console.log('PASS PGlite: the apps read news only through mm_news, at most 40 items, and write nothing');
  console.log('PASS PGlite: hiding, pinning and switching off are plain updates that a refresh never undoes');
} catch (error) {
  console.error('FAIL', error.message, error.detail ?? '', error.where ?? '', error.hint ?? '', error.position ?? '');
  process.exitCode = 1;
} finally {
  await db.close();
}
