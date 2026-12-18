# Supabase Free Tier Setup Guide

PS Tracker uses **Supabase Free Tier** (Auth, PostgreSQL with Row Level Security, Storage, Realtime, and Edge Functions).

## 1. Create a Supabase Project

1. Sign in at [supabase.com](https://supabase.com) and create a new free-tier project.
2. Copy your **Project URL** (`SUPABASE_URL`) and **anon/publishable key** (`SUPABASE_ANON_KEY`) from **Project Settings → API**.
3. **Never** place the `service_role` key inside Flutter source code, `.env` commits, or GitHub client variables.

## 2. Run Database Migrations

Execute the SQL files in `supabase/migrations/` in exact order via the **Supabase SQL Editor** (or `supabase db push` with Supabase CLI):

1. `supabase/migrations/0001_initial_schema.sql` — creates normalized tables, constraints, and indexes.
2. `supabase/migrations/0002_functions_and_triggers.sql` — creates `handle_new_user` (auto-provisions profile & public privacy settings), `can_view_section`, `accept_friend_request`, `remove_friend`, and `block_user`.
3. `supabase/migrations/0003_rls_policies.sql` — enables Row Level Security across every table and enables Realtime on `notifications` and `activities`.
4. `supabase/migrations/0004_storage_buckets.sql` — creates `avatars`, `covers`, and `journal-images` buckets with size limits and owner-scoped policies.

## 3. Configure Auth Redirect URLs

In **Authentication → URL Configuration**:
- Add your GitHub Pages URL (e.g., `https://aliniakan.github.io/ps-tracker/`) to **Redirect URLs**.
- Add `io.supabase.pstracker://login-callback` for Android deep-link callbacks.

## 4. Deploy Edge Functions (Optional but Recommended)

Using the [Supabase CLI](https://supabase.com/docs/guides/cli):

```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase functions deploy psn-sync
supabase functions deploy game-search
```

To keep your free RAWG key off the Flutter client, set it as a Supabase Edge Function secret:

```bash
supabase secrets set RAWG_API_KEY=your_free_rawg_key
```

## 5. Configure GitHub Actions

In your GitHub repository: **Settings → Secrets and variables → Actions → Variables**, add:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

Then re-run the **Android Build** and **Flutter Web Build & Deploy** workflows.
