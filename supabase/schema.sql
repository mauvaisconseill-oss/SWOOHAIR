-- ============================================================
-- SWOO HAIR — schéma Supabase
-- À exécuter dans : Supabase > SQL Editor > New query > Run
-- ============================================================

create table if not exists reservations (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  service_name text,
  prestation text not null,
  service_price text,
  acompte text,
  note text,
  date_rdv date,
  heure_rdv text,
  duree_minutes integer,
  nom text not null,
  telephone text,
  email text not null,
  instagram text,
  capture_paiement text,
  photo_etat_perruque text,
  supplement_total numeric,
  status text not null default 'pending' check (status in ('pending','confirmed','declined'))
);

-- Compatibilité avec les projets créés avec l'ancien formulaire.
alter table reservations add column if not exists prestation text;
alter table reservations add column if not exists acompte text;
alter table reservations add column if not exists date_rdv date;
alter table reservations add column if not exists heure_rdv text;
alter table reservations add column if not exists duree_minutes integer;
alter table reservations add column if not exists capture_paiement text;
alter table reservations add column if not exists photo_etat_perruque text;
alter table reservations add column if not exists supplement_total numeric;
alter table reservations add column if not exists service_name text;

-- L'ancien schéma imposait service_name, que le formulaire actuel n'envoie plus.
alter table reservations alter column service_name drop not null;

alter table reservations enable row level security;

-- N'importe qui (le site public) peut CRÉER une demande de réservation.
drop policy if exists "public can insert reservations" on reservations;
create policy "public can insert reservations"
on reservations for insert
to anon
with check (true);

-- Seule une personne connectée (toi, via admin.html) peut LIRE les demandes.
drop policy if exists "admin can read reservations" on reservations;
create policy "admin can read reservations"
on reservations for select
to authenticated
using (true);

-- Seule une personne connectée peut CHANGER le statut (accepter/refuser).
drop policy if exists "admin can update reservations" on reservations;
create policy "admin can update reservations"
on reservations for update
to authenticated
using (true);

-- Les demandes en attente et confirmées bloquent aussi les horaires qui se chevauchent.
do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'reservations_no_overlapping_active_slots'
      and conrelid = 'public.reservations'::regclass
  ) then
    alter table public.reservations
      add constraint reservations_no_overlapping_active_slots
      exclude using gist (
        tsrange(
          date_rdv + heure_rdv::time,
          date_rdv + heure_rdv::time + (duree_minutes * interval '1 minute'),
          '[)'
        ) with &&
      )
      where (
        status in ('pending', 'confirmed')
        and date_rdv is not null
        and heure_rdv is not null
        and duree_minutes > 0
      );
  end if;
end $$;

-- Laisse le site public consulter uniquement les horaires occupés, sans données client.
create or replace function public.get_reserved_slots(p_date date)
returns table (heure_rdv text, duree_minutes integer)
language sql
stable
security definer
set search_path = ''
as $$
  select r.heure_rdv, r.duree_minutes
  from public.reservations r
  where r.date_rdv = p_date
    and r.status in ('pending', 'confirmed')
    and r.heure_rdv is not null
    and r.duree_minutes > 0;
$$;

revoke all on function public.get_reserved_slots(date) from public;
grant execute on function public.get_reserved_slots(date) to anon, authenticated;
