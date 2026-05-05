-- ═══════════════════════════════════════════════════════════════
-- AURORACLASS · Esquema completo
-- Pégalo en Supabase → SQL Editor → Run
-- ═══════════════════════════════════════════════════════════════

-- ── PROFILES (extiende auth.users) ──────────────────────────────
create table if not exists profiles (
  id uuid references auth.users on delete cascade primary key,
  email text unique,
  name text not null,
  role text not null check (role in ('admin','student')) default 'student',
  grade text,
  subject text,
  pack text,
  paes_target int,
  notes text,
  created_at timestamptz default now()
);

-- ── LESSONS (clases programadas) ────────────────────────────────
create table if not exists lessons (
  id uuid default gen_random_uuid() primary key,
  student_id uuid references profiles(id) on delete cascade,
  scheduled_at timestamptz not null,
  duration_min int default 60,
  topic text,
  modality text default 'remoto',
  status text default 'programada' check (status in ('programada','realizada','cancelada')),
  notes text,
  created_at timestamptz default now()
);

-- ── PROGRESS (avance por unidad/semana) ─────────────────────────
create table if not exists progress (
  id uuid default gen_random_uuid() primary key,
  student_id uuid references profiles(id) on delete cascade,
  week_label text,
  topic text,
  status text default 'pendiente' check (status in ('pendiente','en_curso','completado')),
  notes text,
  sort_order int default 0,
  created_at timestamptz default now()
);

-- ── Auto-crear profile cuando alguien se registra ───────────────
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, email, name)
  values (new.id, new.email, coalesce(new.raw_user_meta_data->>'name', split_part(new.email,'@',1)))
  on conflict (id) do nothing;
  return new;
end; $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

-- ── Helper: ¿soy admin? (security definer evita recursión RLS) ──
create or replace function is_admin() returns boolean
language sql security definer set search_path = public stable as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'admin');
$$;

-- ═══════════════════════════════════════════════════════════════
-- ROW LEVEL SECURITY
-- ═══════════════════════════════════════════════════════════════

alter table profiles enable row level security;
alter table lessons  enable row level security;
alter table progress enable row level security;

-- PROFILES: el alumno ve el suyo, el admin ve todos
drop policy if exists "select_own_or_admin" on profiles;
create policy "select_own_or_admin" on profiles for select
  using (auth.uid() = id or is_admin());

drop policy if exists "admin_writes_profiles" on profiles;
create policy "admin_writes_profiles" on profiles for all
  using (is_admin()) with check (is_admin());

drop policy if exists "self_update_profile" on profiles;
create policy "self_update_profile" on profiles for update
  using (auth.uid() = id);

-- LESSONS: alumno ve las suyas, admin todo
drop policy if exists "lessons_select" on lessons;
create policy "lessons_select" on lessons for select
  using (auth.uid() = student_id or is_admin());

drop policy if exists "lessons_admin_all" on lessons;
create policy "lessons_admin_all" on lessons for all
  using (is_admin()) with check (is_admin());

-- PROGRESS: igual que lessons
drop policy if exists "progress_select" on progress;
create policy "progress_select" on progress for select
  using (auth.uid() = student_id or is_admin());

drop policy if exists "progress_admin_all" on progress;
create policy "progress_admin_all" on progress for all
  using (is_admin()) with check (is_admin());

-- Índices útiles
create index if not exists idx_lessons_student on lessons(student_id, scheduled_at);
create index if not exists idx_progress_student on progress(student_id, sort_order);
