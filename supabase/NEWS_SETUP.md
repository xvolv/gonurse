# Moving news from GitHub to Supabase

Done on 15 Dec 2026 (by Claude, with the CLI). The cron key is in
`%USERPROFILE%\.gonurse\news_cron_key`, in the `NEWS_CRON_KEY` function
secret and in Vault as `news_cron_key`. The steps stay here to learn from
or to set it up again.

News used to be `news.json` in the public `gonurse-content` repo, refreshed
by a GitHub Action every 6 hours. After this setup:

- News is a **table** in the Supabase database (`public.news`).
- The admin app writes, edits, pins, deletes and restores news in it.
- An **Edge Function** (`news-fetch`) reads the Telegram channels and adds
  new posts to the table.
- A **Cron job** inside the database calls that function every 6 hours.
- The student app reads the table directly (no login: Row Level Security
  lets anyone read news that is not deleted).

## The Supabase features you use

| Feature | What it does here | Where in the dashboard |
|---|---|---|
| Database (Postgres) | the `news` table | Table Editor, SQL Editor |
| Row Level Security (RLS) | students read live news, only admins change it | Authentication > Policies |
| Realtime | the admin list updates by itself | Database > Publications |
| Edge Functions | `news-fetch`, the Telegram reader (TypeScript, Deno) | Edge Functions |
| Secrets | `NEWS_CRON_KEY`, the password the cron job uses | Edge Functions > Secrets |
| Vault | keeps that same key inside the database, encrypted | Integrations > Vault |
| Cron (`pg_cron`) | runs a job on a timetable | Integrations > Cron |
| `pg_net` | lets the database make the HTTP call to the function | Database > Extensions |

Run every command below in PowerShell, from `C:\works\gonurse`.

---

## Step 1: create the table

1. Open the project in the dashboard, then **SQL Editor > New query**.
2. Open `supabase/migrations/20261215030000_news.sql` from the repo, copy all
   of it, paste it in, and press **Run**. It should say *Success*.
3. Check: **Table Editor > news** shows 1 row, "University Exit Exam
   Registration".

Read the file while you paste it: the comments say what each part does.
The two `create policy` lines are the RLS rules.

4. Tell the CLI this migration is already applied. You ran it by hand, so
   without this a later `db push` would try to create the table again and
   fail:

```powershell
npx supabase migration repair --status applied 20261215030000
```

## Step 2: deploy the Telegram reader

```powershell
npx supabase functions deploy news-fetch --no-verify-jwt
```

`--no-verify-jwt` means Supabase lets every call through to the function,
and the function checks the caller itself. It accepts only a signed-in admin
or the cron key.

Check: **Edge Functions** lists `news-fetch`.

## Step 3: make the cron key

The cron job needs a password to call the function. Make a random one:

```powershell
$key = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
npx supabase secrets set NEWS_CRON_KEY=$key
$key
```

The function reads it from its secrets. Now store the same key in the
database's Vault, so the cron job can read it:

1. **Integrations > Vault > Add new secret**.
2. Name: `news_cron_key`. Secret: the key PowerShell printed. Save.

Keep the key to yourself; don't paste it anywhere else.

## Step 4: try it by hand

Install the new admin app (ask Claude), sign in, open **News** and press
**Fetch from Telegram now**. It should say about 6 new from Telegram. They
appear in the list marked FROM TELEGRAM.

If it fails, the function's logs say why: **Edge Functions > news-fetch >
Logs**.

## Step 5: run it every 6 hours

1. **Database > Extensions**: turn on `pg_net`.
2. **Integrations > Cron**: enable it (this turns on `pg_cron`).
3. **SQL Editor > New query**, paste this and **Run**:

```sql
select cron.schedule(
  'news-from-telegram',
  '17 */6 * * *',
  $$
  select net.http_post(
    url := 'https://nmyhemkoaldernumvdqc.supabase.co/functions/v1/news-fetch',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-key', (select decrypted_secret from vault.decrypted_secrets
                     where name = 'news_cron_key')
    ),
    body := '{}'::jsonb,
    -- Reading Telegram takes several seconds; the default is 5.
    timeout_milliseconds := 60000
  );
  $$
);
```

`17 */6 * * *` means minute 17 of every 6th hour (00:17, 06:17, 12:17 and
18:17 UTC).

Check: **Integrations > Cron > Jobs** lists `news-from-telegram`. After the
next run, look at its history, or run these queries:

```sql
-- Did the job run?
select status, start_time from cron.job_run_details
order by start_time desc limit 5;

-- What did the function answer? Look for {"found":..., "added":...}.
select status_code, content from net._http_response
order by created desc limit 5;
```

To change the timetable later, run `select cron.unschedule('news-from-telegram');`
and then schedule it again.

## Step 6: switch off the GitHub job

On GitHub, open **xvolv/gonurse-content > Actions > News from Telegram**.
Click **...** and choose **Disable workflow**.

## Step 7: new apps on the phone

Tell Claude it's done. Claude will install the new student app (it reads
news from Supabase now) and the new admin app on the phone.
