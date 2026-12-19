create table if not exists public.student_workspace_data (
  user_id uuid primary key references auth.users(id) on delete cascade,
  workspace jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.student_workspace_data enable row level security;
drop policy if exists "Students manage own workspace data" on public.student_workspace_data;
create policy "Students manage own workspace data"
on public.student_workspace_data
for all
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);
grant select, insert, update on public.student_workspace_data to authenticated;
revoke all on public.student_workspace_data from anon;