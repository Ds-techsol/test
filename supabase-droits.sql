-- Kòmam : droits (RLS) Supabase. À coller dans Supabase > SQL Editor.
-- ATTENTION : j'ai écrit ce script sans voir ta base. Vérifie les noms de colonnes
-- (ici : clients.user_id, profiles.id = auth.users.id) avant de l'exécuter.
-- Si tes colonnes ont d'autres noms, adapte-les. Fais d'abord un test sur une copie.

-- 1) Activer la protection ligne par ligne
alter table public.clients    enable row level security;
alter table public.operations enable row level security;
alter table public.profiles   enable row level security;

-- 2) Profils : chacun lit le sien, mais personne ne peut modifier "premium" depuis l'appli.
--    Pour activer un Premium, fais-le toi-même ici dans le SQL Editor :
--      update public.profiles set premium = true where id = '<id-utilisateur>';
drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own on public.profiles
  for select to authenticated using (id = auth.uid());
revoke insert, update, delete on public.profiles from anon, authenticated;

-- 3) Clients : chacun voit et gère uniquement les siens
drop policy if exists clients_own on public.clients;
create policy clients_own on public.clients
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- 4) Opérations : on peut LIRE et AJOUTER, mais plus modifier ni supprimer (les infos enregistrées sont figées).
--    Supprimer un client efface toujours son historique (suppression en cascade).
drop policy if exists operations_own on public.operations;
drop policy if exists operations_select_own on public.operations;
drop policy if exists operations_insert_own on public.operations;
create policy operations_select_own on public.operations
  for select to authenticated
  using (exists (select 1 from public.clients c where c.id = operations.client_id and c.user_id = auth.uid()));
create policy operations_insert_own on public.operations
  for insert to authenticated
  with check (exists (select 1 from public.clients c where c.id = operations.client_id and c.user_id = auth.uid()));
revoke update, delete on public.operations from anon, authenticated;

-- 5) Garde-fous sur les données
alter table public.operations drop constraint if exists operations_type_ok;
alter table public.operations add constraint operations_type_ok check (type in ('debt','pay'));
alter table public.operations drop constraint if exists operations_amount_ok;
alter table public.operations add constraint operations_amount_ok check (amount > 0);
