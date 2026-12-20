-- Schock-Turnier – Erweiterung für den gemeinsamen Supabase-Server der Pilot-Apps.
-- Legt nur neue Tabellen/Funktionen mit dem Präfix "schock_" an, ändert nichts Bestehendes.
-- Mehrfach ausführbar. Ausführen: Supabase-Dashboard → SQL Editor → einfügen → Run.

create extension if not exists pgcrypto;
create schema if not exists private;

-- ---------- Tabellen ----------
create table if not exists public.schock_turniere (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 120),
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  state jsonb,
  rev bigint not null default 0,
  by_dev text,
  view_token text not null unique default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  view_on boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists schock_turniere_owner on public.schock_turniere(owner);

create table if not exists public.schock_mitglieder (
  turnier_id uuid not null references public.schock_turniere(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  rolle text not null check (rolle in ('leitung','helfer')),
  name text check (name is null or char_length(name) <= 80),
  created_at timestamptz not null default now(),
  primary key (turnier_id, user_id)
);
create index if not exists schock_mitglieder_user on public.schock_mitglieder(user_id);

create table if not exists public.schock_einladungen (
  id uuid primary key default gen_random_uuid(),
  turnier_id uuid not null references public.schock_turniere(id) on delete cascade,
  rolle text not null default 'helfer' check (rolle in ('leitung','helfer')),
  created_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '30 days'
);

create table if not exists public.schock_scans (
  turnier_id uuid not null references public.schock_turniere(id) on delete cascade,
  user_id uuid,
  at timestamptz not null default now()
);
create index if not exists schock_scans_t on public.schock_scans(turnier_id, at);

-- Nur über die Funktionen unten zugänglich
alter table public.schock_turniere enable row level security;
alter table public.schock_mitglieder enable row level security;
alter table public.schock_einladungen enable row level security;
alter table public.schock_scans enable row level security;
revoke all on public.schock_turniere, public.schock_mitglieder, public.schock_einladungen, public.schock_scans from anon, authenticated;

-- ---------- Hilfsfunktion ----------
create or replace function private.schock_rolle(t uuid) returns text
language sql stable security definer set search_path = '' as $$
  select m.rolle from public.schock_mitglieder m where m.turnier_id = t and m.user_id = auth.uid()
$$;
revoke all on function private.schock_rolle(uuid) from public, anon;

-- ---------- Funktionen für die App ----------
-- Meine Turniere
create or replace function public.schock_liste() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'rolle', m.rolle, 'updated_at', t.updated_at,
    'spieler', coalesce(jsonb_array_length(t.state->'players'), 0), 'phase', t.state->>'phase') order by t.updated_at desc), '[]'::jsonb)
  from public.schock_mitglieder m join public.schock_turniere t on t.id = m.turnier_id
  where m.user_id = auth.uid()
$$;

create or replace function public.schock_neu(p_name text, p_state jsonb default null, p_mein_name text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v uuid;
begin
  if auth.uid() is null then raise exception 'Nicht angemeldet'; end if;
  if (select count(*) from public.schock_turniere where owner = auth.uid()) >= 50 then
    raise exception 'Höchstens 50 Turniere pro Konto – bitte alte löschen'; end if;
  if p_state is not null and pg_column_size(p_state) > 1500000 then raise exception 'Turnier zu groß'; end if;
  insert into public.schock_turniere(name, state, rev) values (left(trim(p_name), 120), p_state, case when p_state is null then 0 else 1 end) returning id into v;
  insert into public.schock_mitglieder(turnier_id, user_id, rolle, name) values (v, auth.uid(), 'leitung', left(p_mein_name, 80));
  return v;
end $$;

-- Stand holen; p_rev = was das Gerät schon hat → nur bei Änderung kommt der ganze Stand
create or replace function public.schock_get(p_id uuid, p_rev bigint default -1) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare r public.schock_turniere; ro text;
begin
  ro := private.schock_rolle(p_id);
  if ro is null then raise exception 'Kein Zugriff' using errcode = '42501'; end if;
  select * into r from public.schock_turniere where id = p_id;
  if r.rev = p_rev then return jsonb_build_object('same', true, 'rev', r.rev); end if;
  return jsonb_build_object('rev', r.rev, 'by', r.by_dev, 'state', r.state, 'name', r.name, 'rolle', ro,
    'view_token', case when ro = 'leitung' then r.view_token end, 'view_on', r.view_on);
end $$;

-- Stand speichern (Leitung und Helfer). Letzte Änderung gewinnt, rev zählt der Server hoch.
create or replace function public.schock_set(p_id uuid, p_state jsonb, p_dev text) returns bigint
language plpgsql security definer set search_path = '' as $$
declare v bigint;
begin
  if private.schock_rolle(p_id) is null then raise exception 'Kein Zugriff' using errcode = '42501'; end if;
  if p_state is null or jsonb_typeof(p_state) <> 'object' or pg_column_size(p_state) > 1500000 then raise exception 'Ungültiger Stand'; end if;
  update public.schock_turniere set state = p_state, rev = rev + 1, by_dev = left(p_dev, 64), updated_at = now(),
    name = coalesce(nullif(left(trim(p_state->>'name'), 120), ''), name)
    where id = p_id returning rev into v;
  return v;
end $$;

create or replace function public.schock_umbenennen(p_id uuid, p_name text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if private.schock_rolle(p_id) is distinct from 'leitung' then raise exception 'Nur die Turnierleitung' using errcode = '42501'; end if;
  update public.schock_turniere set name = left(trim(p_name), 120) where id = p_id;
end $$;

create or replace function public.schock_loeschen(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.schock_turniere where id = p_id and owner = auth.uid()) then
    raise exception 'Nur wer das Turnier angelegt hat, kann es löschen' using errcode = '42501'; end if;
  delete from public.schock_turniere where id = p_id;
end $$;

-- Selbst austreten (Helfer)
create or replace function public.schock_austreten(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.schock_turniere where id = p_id and owner = auth.uid()) then
    raise exception 'Du hast das Turnier angelegt – lösche es stattdessen'; end if;
  delete from public.schock_mitglieder where turnier_id = p_id and user_id = auth.uid();
end $$;

-- Mitglieder ansehen / entfernen (Leitung)
create or replace function public.schock_mitglieder_liste(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if private.schock_rolle(p_id) is distinct from 'leitung' then raise exception 'Nur die Turnierleitung' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('user_id', m.user_id, 'rolle', m.rolle, 'name', m.name,
    'ich', m.user_id = auth.uid(), 'owner', m.user_id = t.owner) order by m.created_at), '[]'::jsonb)
    from public.schock_mitglieder m join public.schock_turniere t on t.id = m.turnier_id where m.turnier_id = p_id);
end $$;

create or replace function public.schock_entfernen(p_id uuid, p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if private.schock_rolle(p_id) is distinct from 'leitung' then raise exception 'Nur die Turnierleitung' using errcode = '42501'; end if;
  if exists (select 1 from public.schock_turniere where id = p_id and owner = p_user) then raise exception 'Der Ersteller bleibt immer dabei'; end if;
  delete from public.schock_mitglieder where turnier_id = p_id and user_id = p_user;
end $$;

-- Einladungen
create or replace function public.schock_einladen(p_id uuid, p_rolle text default 'helfer') returns uuid
language plpgsql security definer set search_path = '' as $$
declare v uuid;
begin
  if private.schock_rolle(p_id) is distinct from 'leitung' then raise exception 'Nur die Turnierleitung' using errcode = '42501'; end if;
  delete from public.schock_einladungen where expires_at < now();
  insert into public.schock_einladungen(turnier_id, rolle) values (p_id, case when p_rolle = 'leitung' then 'leitung' else 'helfer' end) returning id into v;
  return v;
end $$;

create or replace function public.schock_einladung_info(p_inv uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('turnier', t.name, 'rolle', e.rolle, 'id', t.id)
  from public.schock_einladungen e join public.schock_turniere t on t.id = e.turnier_id
  where e.id = p_inv and e.expires_at > now()
$$;

-- Ein Einladungslink kann von mehreren Helfern benutzt werden, bis er abläuft.
create or replace function public.schock_beitreten(p_inv uuid, p_name text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare e public.schock_einladungen;
begin
  if auth.uid() is null then raise exception 'Nicht angemeldet'; end if;
  select * into e from public.schock_einladungen where id = p_inv and expires_at > now();
  if e.id is null then raise exception 'Der Einladungslink ist abgelaufen oder ungültig'; end if;
  if (select count(*) from public.schock_mitglieder where turnier_id = e.turnier_id) >= 40 then raise exception 'Zu viele Helfer in diesem Turnier'; end if;
  insert into public.schock_mitglieder(turnier_id, user_id, rolle, name) values (e.turnier_id, auth.uid(), e.rolle, left(p_name, 80))
    on conflict (turnier_id, user_id) do update set rolle = case when public.schock_mitglieder.rolle = 'leitung' then 'leitung' else excluded.rolle end;
  return e.turnier_id;
end $$;

-- Zuschauer-Link (ohne Konto)
create or replace function public.schock_zuschauen(p_token text, p_rev bigint default -1) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare r public.schock_turniere;
begin
  select * into r from public.schock_turniere where view_token = p_token and view_on;
  if r.id is null then return jsonb_build_object('error', 'Link ungültig oder ausgeschaltet'); end if;
  if r.rev = p_rev then return jsonb_build_object('same', true, 'rev', r.rev); end if;
  return jsonb_build_object('rev', r.rev, 'state', r.state, 'name', r.name);
end $$;

create or replace function public.schock_zuschauer(p_id uuid, p_on boolean, p_neu boolean default false) returns text
language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  if private.schock_rolle(p_id) is distinct from 'leitung' then raise exception 'Nur die Turnierleitung' using errcode = '42501'; end if;
  update public.schock_turniere set view_on = p_on,
    view_token = case when p_neu then replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '') else view_token end
    where id = p_id returning view_token into v;
  return v;
end $$;

-- Für die Scan-Funktion: Darf dieser Benutzer jetzt scannen? (Mitglied + max. 150 Scans/Stunde je Turnier)
create or replace function public.schock_scan_ok(p_id uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if private.schock_rolle(p_id) is null then return false; end if;
  delete from public.schock_scans where at < now() - interval '2 days';
  if (select count(*) from public.schock_scans where turnier_id = p_id and at > now() - interval '1 hour') >= 150 then return false; end if;
  insert into public.schock_scans(turnier_id, user_id) values (p_id, auth.uid());
  return true;
end $$;

-- Rechte: nur die Funktionen, keine Tabellen
revoke all on function public.schock_liste(), public.schock_neu(text, jsonb, text), public.schock_get(uuid, bigint),
  public.schock_set(uuid, jsonb, text), public.schock_umbenennen(uuid, text), public.schock_loeschen(uuid), public.schock_austreten(uuid),
  public.schock_mitglieder_liste(uuid), public.schock_entfernen(uuid, uuid), public.schock_einladen(uuid, text),
  public.schock_einladung_info(uuid), public.schock_beitreten(uuid, text), public.schock_zuschauen(text, bigint),
  public.schock_zuschauer(uuid, boolean, boolean), public.schock_scan_ok(uuid) from public, anon;
grant execute on function public.schock_liste(), public.schock_neu(text, jsonb, text), public.schock_get(uuid, bigint),
  public.schock_set(uuid, jsonb, text), public.schock_umbenennen(uuid, text), public.schock_loeschen(uuid), public.schock_austreten(uuid),
  public.schock_mitglieder_liste(uuid), public.schock_entfernen(uuid, uuid), public.schock_einladen(uuid, text),
  public.schock_einladung_info(uuid), public.schock_beitreten(uuid, text), public.schock_zuschauer(uuid, boolean, boolean),
  public.schock_scan_ok(uuid) to authenticated;
grant execute on function public.schock_einladung_info(uuid), public.schock_zuschauen(text, bigint) to anon, authenticated;
