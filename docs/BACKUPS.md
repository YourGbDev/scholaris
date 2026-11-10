# Database backups

The live Supabase project (`yqwbarzxpduzmtrxnrbm`, free plan) has **no
automatic backups**, so they are taken by hand. Take one before any risky
migration, before demos and defenses, and at least weekly once real students
use the app.

## Take a backup

Needs the PostgreSQL 17 command-line tools (the server runs PostgreSQL 17;
an older `pg_dump` refuses to dump it). On Windows:

```powershell
winget install --id PostgreSQL.PostgreSQL.17 --exact --override "--mode unattended --unattendedmodeui none --disable-components server,pgAdmin,stackbuilder"
```

Then, from the repo root:

```powershell
powershell -ExecutionPolicy Bypass -File tools\backup_supabase.ps1
```

It asks for the **database password** (Supabase → Project Settings →
Database; reset it there if nobody knows it — the app does not use it) and
writes `C:\scholaris-backups\<date-time>\`:

| File | What it is |
| --- | --- |
| `scholaris.dump` | Custom format for `pg_restore`; restore all or one table |
| `scholaris.sql` | The same as plain SQL, readable in any editor |
| `contents.txt` | Every table, view, function and policy in the dump |
| `SHA256SUMS.txt` | Checksums, to check a copied backup is intact |

It dumps the `public` (app data), `auth` (accounts) and `storage` (file
records) schemas through the Session pooler, which works on IPv4 networks.
The Supabase CLI's `supabase db dump` would need Docker, which this setup
does not use.

**A backup holds real account emails and student data.** Keep it out of the
repo, chat and shared drives; store a copy somewhere private (for example an
encrypted USB drive) and delete old copies you no longer need.

## What a backup does not include

- **Stored files** (bucket contents: Vault documents, application
  attachments, provider verification files). The dump has their records in
  `storage.objects`, not the files. As of November 10, 2026 there are only
  test uploads (33 files, about 16 KB). Before real students upload
  documents, add a file backup (download each bucket with the service role
  key, run by the owner).
- Auth settings, email templates, API keys and the CAPTCHA configuration —
  these live in the dashboard, not the database.

## Restore

Restoring overwrites data, so it is the owner's decision every time.

- **One table** (for example after a bad migration), into the live project:
  ```powershell
  & 'C:\Program Files\PostgreSQL\17\bin\pg_restore.exe' --host aws-0-ap-southeast-1.pooler.supabase.com --port 5432 --username postgres.yqwbarzxpduzmtrxnrbm --dbname postgres --data-only --table scholarships C:\scholaris-backups\<date-time>\scholaris.dump
  ```
  Empty the table first (or restore into a copy) or the rows will clash.
- **Everything, into a new Supabase project** (if the project is lost): run
  `scholaris.sql` with `psql` against the new project's connection string,
  then point `lib/app/supabase_config.dart` and the iOS workflow secrets at
  the new project. Expect errors for objects Supabase already creates (the
  `auth` and `storage` tables); the data still loads.

Try a restore into a throwaway project once, so the steps are known to work
before they are needed.
