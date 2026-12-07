-- Kòmam : gestion de boutique (stock + ventes), réservée aux comptes Premium.
-- À coller dans Supabase > SQL Editor, APRÈS supabase-droits.sql.
-- ATTENTION : suppose que public.profiles a les colonnes id (= auth.users.id) et premium (booléen).
-- Teste d'abord sur une copie si tu peux.

-- 0) Qui est Premium ? (lu côté serveur, impossible à tricher depuis l'appli)
create or replace function public.est_premium()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select premium from public.profiles where id = auth.uid()), false);
$$;
revoke all on function public.est_premium() from public, anon;
grant execute on function public.est_premium() to authenticated;

-- 1) Produits
create table if not exists public.produits (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nom        text not null check (char_length(btrim(nom)) between 1 and 60),
  prix       integer not null check (prix > 0 and prix <= 100000000),
  stock      integer not null default 0 check (stock >= 0 and stock <= 1000000000),
  seuil      integer not null default 5 check (seuil >= 0),
  created_at timestamptz not null default now()
);
create unique index if not exists produits_nom_unique on public.produits (user_id, lower(btrim(nom)));

-- 2) Ventes (historique figé : on peut lire, jamais modifier ni supprimer)
create table if not exists public.ventes (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null default auth.uid() references auth.users(id) on delete cascade,
  produit_id    uuid references public.produits(id) on delete set null,
  nom           text not null,
  quantite      integer not null check (quantite > 0 and quantite <= 1000000),
  prix_unitaire integer not null check (prix_unitaire > 0 and prix_unitaire <= 100000000),
  total         bigint generated always as (quantite::bigint * prix_unitaire) stored,
  created_at    timestamptz not null default now()
);
create index if not exists ventes_user_date on public.ventes (user_id, created_at desc);

-- 3) Droits ligne par ligne
alter table public.produits enable row level security;
alter table public.ventes   enable row level security;

drop policy if exists produits_select on public.produits;
drop policy if exists produits_insert on public.produits;
drop policy if exists produits_update on public.produits;
drop policy if exists produits_delete on public.produits;
create policy produits_select on public.produits for select to authenticated
  using (user_id = auth.uid());
create policy produits_insert on public.produits for insert to authenticated
  with check (user_id = auth.uid() and public.est_premium());
create policy produits_update on public.produits for update to authenticated
  using (user_id = auth.uid() and public.est_premium()) with check (user_id = auth.uid());
create policy produits_delete on public.produits for delete to authenticated
  using (user_id = auth.uid());

drop policy if exists ventes_select on public.ventes;
create policy ventes_select on public.ventes for select to authenticated
  using (user_id = auth.uid());

revoke all on public.produits, public.ventes from anon;
-- Le stock ne change que par les deux fonctions ci-dessous (jamais directement).
revoke update on public.produits from authenticated;
grant  update (nom, prix, seuil) on public.produits to authenticated;
-- Les ventes ne s'écrivent que par la fonction enregistrer_vente.
revoke insert, update, delete on public.ventes from authenticated;

-- 4) Enregistrer une vente : vérifie le stock, le retire et note la vente, en une seule opération
create or replace function public.enregistrer_vente(p_produit uuid, p_quantite integer, p_prix integer default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  pr  public.produits;
  vid uuid;
begin
  if uid is null then raise exception 'NON_CONNECTE'; end if;
  if not public.est_premium() then raise exception 'PREMIUM_REQUIS'; end if;
  if p_quantite is null or p_quantite < 1 then raise exception 'QUANTITE_INVALIDE'; end if;
  select * into pr from public.produits where id = p_produit and user_id = uid for update;
  if not found then raise exception 'PRODUIT_INTROUVABLE'; end if;
  if pr.stock < p_quantite then raise exception 'STOCK_INSUFFISANT'; end if;
  update public.produits set stock = stock - p_quantite where id = pr.id;
  insert into public.ventes (user_id, produit_id, nom, quantite, prix_unitaire)
    values (uid, pr.id, pr.nom, p_quantite, coalesce(p_prix, pr.prix))
    returning id into vid;
  return vid;
end $$;

-- 5) Ajouter du stock
create or replace function public.reapprovisionner(p_produit uuid, p_ajout integer)
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if auth.uid() is null then raise exception 'NON_CONNECTE'; end if;
  if not public.est_premium() then raise exception 'PREMIUM_REQUIS'; end if;
  if p_ajout is null or p_ajout < 1 or p_ajout > 1000000 then raise exception 'QUANTITE_INVALIDE'; end if;
  update public.produits set stock = stock + p_ajout
    where id = p_produit and user_id = auth.uid() returning stock into n;
  if n is null then raise exception 'PRODUIT_INTROUVABLE'; end if;
  return n;
end $$;

revoke all on function public.enregistrer_vente(uuid, integer, integer) from public, anon;
revoke all on function public.reapprovisionner(uuid, integer) from public, anon;
grant execute on function public.enregistrer_vente(uuid, integer, integer) to authenticated;
grant execute on function public.reapprovisionner(uuid, integer) to authenticated;
