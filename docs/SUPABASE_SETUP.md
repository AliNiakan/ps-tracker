# Supabase Free Tier Setup Guide

PS Tracker uses **Supabase Free Tier** (Auth, PostgreSQL with Row Level Security, Storage, Realtime, and Edge Functions).

## 1. Create a Supabase Project

1. Sign in at [supabase.com](https://supabase.com) and create a new free-tier project.
2. Copy your **Project URL** (`SUPABASE_URL`) and **anon/publishable key** (`SUPABASE_ANON_KEY`) from **Project Settings → API**.
3. **Never** place the `service_role` key inside Flutter source code, `.env` commits, or GitHub client variables.

## 2. Run Database Migrations

Open **SQL Editor → New Query** in your Supabase Dashboard and paste [supabase/full_setup.sql](../supabase/full_setup.sql), then click **Run**.

*(Alternatively, execute the 4 individual files in `supabase/migrations/` in order: `0001_initial_schema.sql` → `0002_functions_and_triggers.sql` → `0003_rls_policies.sql` → `0004_storage_buckets.sql`.)*

## 3. Configure Auth Redirect URLs & Site URL

In **Authentication → URL Configuration**:
- Set **Site URL** to `https://aliniakan.github.io/ps-tracker/` (include `/ps-tracker/`, not just the root domain).
- Add these **Redirect URLs**:
  - `https://aliniakan.github.io/ps-tracker/`
  - `https://aliniakan.github.io/ps-tracker/**`
  - `io.supabase.pstracker://login-callback`
- *(Optional for quick testing)* In **Authentication → Providers → Email**, you can toggle **Confirm email** OFF if you want instant sign-up without email verification links.

## 4. Deploy Edge Functions & Secrets

Using the [Supabase CLI](https://supabase.com/docs/guides/cli):

```bash
npx supabase login
npx supabase link --project-ref YOUR_PROJECT_REF
npx supabase functions deploy psn-sync --yes
npx supabase functions deploy game-search --yes --no-verify-jwt
```

Set optional server secrets so players get 1-step PSN Online ID lookup and expanded game search without needing personal API keys:

```bash
npx supabase secrets set PSN_SERVICE_NPSSO=your_64_char_service_npsso
npx supabase secrets set RAWG_API_KEY=your_free_rawg_key
```

## 5. Configure GitHub Actions

In your GitHub repository: **Settings → Secrets and variables → Actions → Variables**, add:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

Then re-run the **Android Build** and **Flutter Web Build & Deploy** workflows.
