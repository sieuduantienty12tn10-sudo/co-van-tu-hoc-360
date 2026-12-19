-- Cố vấn tự học 360
-- Initial schema for Supabase PostgreSQL
-- Apply in Supabase SQL Editor or with Supabase CLI migrations.
-- This migration is additive and does not alter the existing website.

create extension if not exists pgcrypto;

-- ---------- Shared updated_at trigger ----------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------- User profiles and roles ----------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  avatar_path text,
  school_level text check (school_level in ('thcs','thpt','university','other')),
  grade_label text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('admin','teacher','moderator','student')),
  created_at timestamptz not null default now(),
  unique (user_id, role)
);

create or replace function public.has_role(required_role text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.user_roles
    where user_id = (select auth.uid()) and role = required_role
  );
$$;

create or replace function public.is_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.user_roles
    where user_id = (select auth.uid())
      and role in ('admin','teacher','moderator')
  );
$$;

-- Create a profile automatically when a Supabase Auth user signs up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'display_name', new.raw_user_meta_data ->> 'full_name'));
  insert into public.user_roles (user_id, role) values (new.id, 'student');
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_cvth360 on auth.users;
create trigger on_auth_user_created_cvth360
after insert on auth.users
for each row execute procedure public.handle_new_user();

-- ---------- Curriculum ----------
create table if not exists public.subjects (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  description text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.grades (
  id uuid primary key default gen_random_uuid(),
  school_level text not null check (school_level in ('thcs','thpt','university','other')),
  name text not null,
  sort_order integer not null default 0,
  unique (school_level, name)
);

create table if not exists public.chapters (
  id uuid primary key default gen_random_uuid(),
  subject_id uuid not null references public.subjects(id) on delete restrict,
  grade_id uuid not null references public.grades(id) on delete restrict,
  title text not null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.lessons (
  id uuid primary key default gen_random_uuid(),
  chapter_id uuid not null references public.chapters(id) on delete cascade,
  title text not null,
  description text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.topics (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid references public.lessons(id) on delete set null,
  subject_id uuid not null references public.subjects(id) on delete restrict,
  grade_id uuid not null references public.grades(id) on delete restrict,
  title text not null,
  description text,
  created_at timestamptz not null default now()
);

-- ---------- Question bank ----------
create table if not exists public.questions (
  id uuid primary key default gen_random_uuid(),
  subject_id uuid not null references public.subjects(id) on delete restrict,
  grade_id uuid not null references public.grades(id) on delete restrict,
  chapter_id uuid references public.chapters(id) on delete set null,
  lesson_id uuid references public.lessons(id) on delete set null,
  topic_id uuid references public.topics(id) on delete set null,
  content text not null,
  question_type text not null check (question_type in ('single_choice','multiple_choice','true_false','short_answer','essay')),
  difficulty text not null check (difficulty in ('easy','medium','hard','advanced')),
  explanation text,
  status text not null default 'draft' check (status in ('draft','pending_review','published','archived')),
  source_type text not null default 'manual' check (source_type in ('manual','file_import','ai_generated')),
  created_by uuid references auth.users(id) on delete set null,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.question_options (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions(id) on delete cascade,
  option_label text,
  content text not null,
  sort_order integer not null default 0
);

-- Keep answer keys separate so the student-facing role cannot read them directly.
create table if not exists public.question_answer_keys (
  question_id uuid primary key references public.questions(id) on delete cascade,
  correct_option_ids uuid[] not null default '{}',
  accepted_text_answers text[],
  explanation_private text,
  updated_at timestamptz not null default now()
);

create table if not exists public.question_tags (
  id uuid primary key default gen_random_uuid(),
  name text not null unique
);

create table if not exists public.question_tag_links (
  question_id uuid not null references public.questions(id) on delete cascade,
  tag_id uuid not null references public.question_tags(id) on delete cascade,
  primary key (question_id, tag_id)
);

create table if not exists public.question_reviews (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions(id) on delete cascade,
  reviewer_id uuid references auth.users(id) on delete set null,
  decision text not null check (decision in ('approved','changes_requested','rejected')),
  note text,
  created_at timestamptz not null default now()
);

-- ---------- Learning materials ----------
create table if not exists public.material_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  slug text not null unique
);

create table if not exists public.materials (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  category_id uuid references public.material_categories(id) on delete set null,
  subject_id uuid references public.subjects(id) on delete set null,
  grade_id uuid references public.grades(id) on delete set null,
  topic_id uuid references public.topics(id) on delete set null,
  storage_bucket text,
  storage_path text,
  mime_type text,
  status text not null default 'draft' check (status in ('draft','published','archived')),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- File records and import jobs ----------
create table if not exists public.file_metadata (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid references auth.users(id) on delete set null,
  bucket_id text not null,
  storage_path text not null,
  original_name text not null,
  mime_type text,
  size_bytes bigint check (size_bytes is null or size_bytes >= 0),
  purpose text not null check (purpose in ('question_import','material','avatar','other')),
  is_temporary boolean not null default true,
  created_at timestamptz not null default now(),
  unique (bucket_id, storage_path)
);

create table if not exists public.question_imports (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references auth.users(id) on delete set null,
  file_id uuid references public.file_metadata(id) on delete set null,
  source_name text,
  status text not null default 'uploaded' check (status in ('uploaded','processing','preview_ready','completed','failed')),
  total_rows integer not null default 0,
  imported_rows integer not null default 0,
  error_report jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  completed_at timestamptz
);

-- ---------- Learning progress ----------
create table if not exists public.learning_paths (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  description text,
  generated_by text not null default 'system' check (generated_by in ('system','ai','teacher','user')),
  status text not null default 'active' check (status in ('active','completed','paused','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.learning_path_items (
  id uuid primary key default gen_random_uuid(),
  learning_path_id uuid not null references public.learning_paths(id) on delete cascade,
  topic_id uuid references public.topics(id) on delete set null,
  title text not null,
  sort_order integer not null default 0,
  status text not null default 'not_started' check (status in ('not_started','in_progress','completed','skipped'))
);

create table if not exists public.learning_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  activity_type text not null default 'study',
  metadata jsonb not null default '{}'::jsonb
);

create table if not exists public.quiz_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text,
  total_questions integer not null default 0,
  correct_count integer not null default 0,
  score numeric(6,2),
  started_at timestamptz not null default now(),
  submitted_at timestamptz
);

create table if not exists public.quiz_answers (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.quiz_attempts(id) on delete cascade,
  question_id uuid not null references public.questions(id) on delete restrict,
  selected_option_ids uuid[] not null default '{}',
  answer_text text,
  is_correct boolean,
  answered_at timestamptz not null default now(),
  unique (attempt_id, question_id)
);

create table if not exists public.user_topic_progress (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  topic_id uuid not null references public.topics(id) on delete cascade,
  mastery_score numeric(5,2) check (mastery_score between 0 and 100),
  questions_attempted integer not null default 0,
  questions_correct integer not null default 0,
  last_studied_at timestamptz,
  updated_at timestamptz not null default now(),
  unique (user_id, topic_id)
);

create table if not exists public.knowledge_assessments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subject_id uuid references public.subjects(id) on delete set null,
  topic_id uuid references public.topics(id) on delete set null,
  assessment_type text not null default 'diagnostic',
  result jsonb not null default '{}'::jsonb,
  assessed_at timestamptz not null default now()
);

-- ---------- Indexes ----------
create index if not exists idx_questions_filter on public.questions(subject_id, grade_id, status, difficulty);
create index if not exists idx_questions_lesson on public.questions(lesson_id);
create index if not exists idx_question_options_question on public.question_options(question_id, sort_order);
create index if not exists idx_materials_filter on public.materials(subject_id, grade_id, status);
create index if not exists idx_learning_paths_user on public.learning_paths(user_id, status);
create index if not exists idx_quiz_attempts_user on public.quiz_attempts(user_id, started_at desc);
create index if not exists idx_quiz_answers_attempt on public.quiz_answers(attempt_id);
create index if not exists idx_topic_progress_user on public.user_topic_progress(user_id);
create index if not exists idx_file_metadata_owner on public.file_metadata(owner_id, created_at desc);

-- ---------- updated_at triggers ----------
drop trigger if exists set_profiles_updated_at on public.profiles;
create trigger set_profiles_updated_at before update on public.profiles
for each row execute procedure public.set_updated_at();

drop trigger if exists set_questions_updated_at on public.questions;
create trigger set_questions_updated_at before update on public.questions
for each row execute procedure public.set_updated_at();

drop trigger if exists set_materials_updated_at on public.materials;
create trigger set_materials_updated_at before update on public.materials
for each row execute procedure public.set_updated_at();

drop trigger if exists set_learning_paths_updated_at on public.learning_paths;
create trigger set_learning_paths_updated_at before update on public.learning_paths
for each row execute procedure public.set_updated_at();

-- ---------- Row Level Security ----------
alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.subjects enable row level security;
alter table public.grades enable row level security;
alter table public.chapters enable row level security;
alter table public.lessons enable row level security;
alter table public.topics enable row level security;
alter table public.questions enable row level security;
alter table public.question_options enable row level security;
alter table public.question_answer_keys enable row level security;
alter table public.question_tags enable row level security;
alter table public.question_tag_links enable row level security;
alter table public.question_reviews enable row level security;
alter table public.material_categories enable row level security;
alter table public.materials enable row level security;
alter table public.file_metadata enable row level security;
alter table public.question_imports enable row level security;
alter table public.learning_paths enable row level security;
alter table public.learning_path_items enable row level security;
alter table public.learning_sessions enable row level security;
alter table public.quiz_attempts enable row level security;
alter table public.quiz_answers enable row level security;
alter table public.user_topic_progress enable row level security;
alter table public.knowledge_assessments enable row level security;

-- Profiles: users can view/update their own profile; admins can view all.
create policy "profiles_select_own_or_admin" on public.profiles
for select to authenticated
using (id = (select auth.uid()) or (select public.has_role('admin')));
create policy "profiles_update_own_or_admin" on public.profiles
for update to authenticated
using (id = (select auth.uid()) or (select public.has_role('admin')))
with check (id = (select auth.uid()) or (select public.has_role('admin')));

-- Roles are readable by the account owner and manageable only by admins.
create policy "roles_select_own_or_admin" on public.user_roles
for select to authenticated
using (user_id = (select auth.uid()) or (select public.has_role('admin')));
create policy "roles_admin_manage" on public.user_roles
for all to authenticated
using ((select public.has_role('admin')))
with check ((select public.has_role('admin')));

-- Curriculum is readable by signed-in users; staff maintain it.
create policy "curriculum_read_authenticated" on public.subjects
for select to authenticated using (true);
create policy "curriculum_staff_manage" on public.subjects
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

create policy "grades_read_authenticated" on public.grades
for select to authenticated using (true);
create policy "grades_staff_manage" on public.grades
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

create policy "chapters_read_authenticated" on public.chapters
for select to authenticated using (true);
create policy "chapters_staff_manage" on public.chapters
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

create policy "lessons_read_authenticated" on public.lessons
for select to authenticated using (true);
create policy "lessons_staff_manage" on public.lessons
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

create policy "topics_read_authenticated" on public.topics
for select to authenticated using (true);
create policy "topics_staff_manage" on public.topics
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

-- Students can read published questions/options only. Staff manage the bank.
create policy "questions_read_published_or_staff" on public.questions
for select to authenticated using (status = 'published' or (select public.is_staff()));
create policy "questions_staff_manage" on public.questions
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

create policy "options_read_published_or_staff" on public.question_options
for select to authenticated using (
  exists (select 1 from public.questions q where q.id = question_id and (q.status = 'published' or (select public.is_staff())))
);
create policy "options_staff_manage" on public.question_options
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

-- Answer keys and review history are staff-only in this first iteration.
create policy "answer_keys_staff_only" on public.question_answer_keys
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));
create policy "question_reviews_staff_only" on public.question_reviews
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

create policy "tags_read_authenticated" on public.question_tags
for select to authenticated using (true);
create policy "tags_staff_manage" on public.question_tags
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));
create policy "tag_links_read_authenticated" on public.question_tag_links
for select to authenticated using (true);
create policy "tag_links_staff_manage" on public.question_tag_links
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

create policy "material_categories_read_authenticated" on public.material_categories
for select to authenticated using (true);
create policy "material_categories_staff_manage" on public.material_categories
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));
create policy "materials_read_published_or_staff" on public.materials
for select to authenticated using (status = 'published' or (select public.is_staff()));
create policy "materials_staff_manage" on public.materials
for all to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

-- A user sees their own file/import records; staff can manage all records.
create policy "files_select_owner_or_staff" on public.file_metadata
for select to authenticated using (owner_id = (select auth.uid()) or (select public.is_staff()));
create policy "files_insert_owner_or_staff" on public.file_metadata
for insert to authenticated with check (owner_id = (select auth.uid()) or (select public.is_staff()));
create policy "files_update_owner_or_staff" on public.file_metadata
for update to authenticated using (owner_id = (select auth.uid()) or (select public.is_staff()))
with check (owner_id = (select auth.uid()) or (select public.is_staff()));
create policy "imports_select_owner_or_staff" on public.question_imports
for select to authenticated using (created_by = (select auth.uid()) or (select public.is_staff()));
create policy "imports_insert_owner_or_staff" on public.question_imports
for insert to authenticated with check (created_by = (select auth.uid()) or (select public.is_staff()));
create policy "imports_staff_update" on public.question_imports
for update to authenticated using ((select public.is_staff())) with check ((select public.is_staff()));

-- Learning records are private to each user; staff access is limited to support/administration.
create policy "learning_paths_own_or_staff" on public.learning_paths
for all to authenticated using (user_id = (select auth.uid()) or (select public.is_staff()))
with check (user_id = (select auth.uid()) or (select public.is_staff()));
create policy "learning_path_items_own_or_staff" on public.learning_path_items
for all to authenticated using (
  exists (select 1 from public.learning_paths lp where lp.id = learning_path_id and (lp.user_id = (select auth.uid()) or (select public.is_staff())))
)
with check (
  exists (select 1 from public.learning_paths lp where lp.id = learning_path_id and (lp.user_id = (select auth.uid()) or (select public.is_staff())))
);
create policy "learning_sessions_own_or_staff" on public.learning_sessions
for all to authenticated using (user_id = (select auth.uid()) or (select public.is_staff()))
with check (user_id = (select auth.uid()) or (select public.is_staff()));
create policy "quiz_attempts_own_or_staff" on public.quiz_attempts
for all to authenticated using (user_id = (select auth.uid()) or (select public.is_staff()))
with check (user_id = (select auth.uid()) or (select public.is_staff()));
create policy "quiz_answers_own_or_staff" on public.quiz_answers
for all to authenticated using (
  exists (select 1 from public.quiz_attempts qa where qa.id = attempt_id and (qa.user_id = (select auth.uid()) or (select public.is_staff())))
)
with check (
  exists (select 1 from public.quiz_attempts qa where qa.id = attempt_id and (qa.user_id = (select auth.uid()) or (select public.is_staff())))
);
create policy "topic_progress_own_or_staff" on public.user_topic_progress
for all to authenticated using (user_id = (select auth.uid()) or (select public.is_staff()))
with check (user_id = (select auth.uid()) or (select public.is_staff()));
create policy "assessments_own_or_staff" on public.knowledge_assessments
for all to authenticated using (user_id = (select auth.uid()) or (select public.is_staff()))
with check (user_id = (select auth.uid()) or (select public.is_staff()));

-- Public/anonymous access is intentionally not granted in this migration.
-- Storage buckets and their object policies will be created after the project is provisioned.
