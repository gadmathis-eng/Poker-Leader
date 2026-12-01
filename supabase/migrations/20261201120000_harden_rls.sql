-- Harden row level security for circles, circle members, sessions, open tables
-- and payment usernames.
--
-- Safe to run more than once: every policy is dropped before it is created,
-- every function is created or replaced and every trigger is dropped first.
--
-- After this file the app must:
--   * read payment usernames through public.payment_profiles_for_handles(text[])
--     (or public.payment_handles_for(uuid[])) instead of selecting
--     profiles.payment_handles / profiles.preferred_payment directly;
--   * never `select *` from public.profiles (list the columns instead);
--   * write to public.profiles with `returning: .minimal`, because the default
--     `return=representation` asks for RETURNING * and is refused once two
--     columns are no longer readable.

-- ---------------------------------------------------------------------------
-- 0. Columns this file depends on (no-ops on an up-to-date project).
-- ---------------------------------------------------------------------------

alter table public.profiles
    add column if not exists payment_handles jsonb;

alter table public.profiles
    add column if not exists preferred_payment text;

-- ---------------------------------------------------------------------------
-- 1. Helpers. SECURITY DEFINER so policies on circles / circle_members can ask
--    about membership without recursing into their own RLS.
-- ---------------------------------------------------------------------------

-- True when the signed-in user owns the circle or has a circle_members row in it.
create or replace function public.is_circle_member(p_circle_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select auth.uid() is not null
        and (
            exists (
                select 1
                from public.circles c
                where c.id = p_circle_id
                  and c.owner_user_id = auth.uid()
            )
            or exists (
                select 1
                from public.circle_members m
                where m.circle_id = p_circle_id
                  and m.user_id = auth.uid()
            )
        );
$$;

revoke all on function public.is_circle_member(uuid) from public, anon;
grant execute on function public.is_circle_member(uuid) to authenticated, service_role;

-- True when p_other is the signed-in user, or both are in at least one common
-- circle (as owner or as a member row linked to their account).
create or replace function public.shares_circle_with(p_other uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select auth.uid() is not null
        and p_other is not null
        and (
            p_other = auth.uid()
            or exists (
                select 1
                from (
                    select c.id as circle_id
                    from public.circles c
                    where c.owner_user_id = auth.uid()
                    union
                    select m.circle_id
                    from public.circle_members m
                    where m.user_id = auth.uid()
                ) mine
                join (
                    select c.id as circle_id
                    from public.circles c
                    where c.owner_user_id = p_other
                    union
                    select m.circle_id
                    from public.circle_members m
                    where m.user_id = p_other
                ) theirs on theirs.circle_id = mine.circle_id
            )
        );
$$;

revoke all on function public.shares_circle_with(uuid) from public, anon;
grant execute on function public.shares_circle_with(uuid) to authenticated, service_role;

-- True when an open_tables.seats value holds a seat whose playerKey is p_user_id.
-- Signed-in players use their auth user id as playerKey; the iOS client writes
-- it as an uppercase UUID string, so both spellings are matched. Containment
-- never errors on a non-array value (it just returns false).
create or replace function public.open_table_seats_include(p_seats jsonb, p_user_id uuid)
returns boolean
language sql
immutable
set search_path = ''
as $$
    select p_user_id is not null
        and p_seats is not null
        and (
            p_seats @> jsonb_build_array(jsonb_build_object('playerKey', upper(p_user_id::text)))
            or p_seats @> jsonb_build_array(jsonb_build_object('playerKey', lower(p_user_id::text)))
        );
$$;

revoke all on function public.open_table_seats_include(jsonb, uuid) from public, anon;
grant execute on function public.open_table_seats_include(jsonb, uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2. circles
--    SELECT stays open to every signed-in user: joining by invite code looks the
--    circle up by short_code before the user is a member, and new invite codes
--    are checked for uniqueness the same way.
-- ---------------------------------------------------------------------------

drop policy if exists "circles_update_authenticated" on public.circles;
drop policy if exists "circles_update_members" on public.circles;
create policy "circles_update_members"
    on public.circles for update to authenticated
    using (public.is_circle_member(id))
    with check (public.is_circle_member(id));

drop policy if exists "circles_delete_owner" on public.circles;
create policy "circles_delete_owner"
    on public.circles for delete to authenticated
    using (auth.uid() = owner_user_id);

-- The owner never changes once the circle exists. A member re-uploading the
-- circle (currency change, session setup) sends owner_user_id = themselves; that
-- value is quietly replaced by the real owner instead of failing the write.
-- Only API roles are pinned so the auth.users ON DELETE SET NULL cascade (which
-- runs as the table owner) can still clear the column when a user is removed.
create or replace function public.circles_keep_owner()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    if current_user in ('authenticated', 'anon') then
        new.owner_user_id := old.owner_user_id;
    end if;
    return new;
end;
$$;

drop trigger if exists circles_keep_owner on public.circles;
create trigger circles_keep_owner
    before update on public.circles
    for each row
    execute function public.circles_keep_owner();

-- ---------------------------------------------------------------------------
-- 3. circle_members
--    SELECT stays open: the join flow reads the circle's member names (embedded
--    in the short_code lookup) to refuse a duplicate name before joining.
-- ---------------------------------------------------------------------------

-- A row may be added by someone already in the circle (guest players, the
-- owner's own row), or by a user adding their own row (joining by invite code).
-- A linked user_id can only ever be the caller, so nobody can pull another
-- account into a circle (which would also expose that account's payment
-- usernames through shares_circle_with).
drop policy if exists "circle_members_insert_authenticated" on public.circle_members;
drop policy if exists "circle_members_insert_member_or_self" on public.circle_members;
create policy "circle_members_insert_member_or_self"
    on public.circle_members for insert to authenticated
    with check (
        (user_id is null or user_id = auth.uid())
        and (user_id = auth.uid() or public.is_circle_member(circle_id))
    );

drop policy if exists "circle_members_update_authenticated" on public.circle_members;
drop policy if exists "circle_members_update_members" on public.circle_members;
create policy "circle_members_update_members"
    on public.circle_members for update to authenticated
    using (public.is_circle_member(circle_id))
    with check (public.is_circle_member(circle_id));

-- Deletes stay as before: a user may only delete their own row.
drop policy if exists "circle_members_delete_own" on public.circle_members;
create policy "circle_members_delete_own"
    on public.circle_members for delete to authenticated
    using (auth.uid() = user_id);

-- The client re-uploads every member of a circle with user_id = null for anyone
-- who is not the current phone's user. Without this guard that unlinks every
-- other account from the circle. A row linked to an account keeps that link
-- unless the account itself changes it, and an unlinked row can only be claimed
-- by the caller.
create or replace function public.circle_members_guard_user_id()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    if current_user in ('authenticated', 'anon') then
        if old.user_id is not null and old.user_id is distinct from auth.uid() then
            new.user_id := old.user_id;
        elsif old.user_id is null and new.user_id is distinct from auth.uid() then
            new.user_id := null;
        end if;
    end if;
    return new;
end;
$$;

drop trigger if exists circle_members_guard_user_id on public.circle_members;
create trigger circle_members_guard_user_id
    before update on public.circle_members
    for each row
    execute function public.circle_members_guard_user_id();

-- ---------------------------------------------------------------------------
-- 4. sessions
--    Only read for circles the user owns or belongs to, so SELECT is narrowed
--    to members as well.
-- ---------------------------------------------------------------------------

drop policy if exists "sessions_select_authenticated" on public.sessions;
drop policy if exists "sessions_select_members" on public.sessions;
create policy "sessions_select_members"
    on public.sessions for select to authenticated
    using (public.is_circle_member(circle_id));

drop policy if exists "sessions_insert_authenticated" on public.sessions;
drop policy if exists "sessions_insert_members" on public.sessions;
create policy "sessions_insert_members"
    on public.sessions for insert to authenticated
    with check (public.is_circle_member(circle_id));

drop policy if exists "sessions_update_authenticated" on public.sessions;
drop policy if exists "sessions_update_members" on public.sessions;
create policy "sessions_update_members"
    on public.sessions for update to authenticated
    using (public.is_circle_member(circle_id))
    with check (public.is_circle_member(circle_id));

-- ---------------------------------------------------------------------------
-- 5. open_tables
--
--    SELECT stays open: joining by a 6-character code reads the row before the
--    player has a seat, and "live tables in your circles" reads by host id.
--
--    Seats are JSON objects with a playerKey. A signed-in player's playerKey is
--    their auth user id, so "already seated" can be checked. Taking a seat goes
--    through merge_open_table_seat (SECURITY DEFINER below), which only lets the
--    caller place a seat for their own playerKey. Every other write is limited
--    to the host and to players already seated.
--
--    Tradeoff: the game is client-authoritative. Every seated phone rewrites
--    the whole seats list and hand (hand moves, paying out a hand, adding money,
--    leaving the table), so a seated player can still change other seats or the
--    hand. The new row cannot be required to still contain the caller either,
--    because leaving removes the caller's own seat; hence WITH CHECK (true).
--    Ownership columns are pinned by the trigger below instead. Tightening this
--    further needs server-side game moves (RPCs) rather than whole-row writes.
-- ---------------------------------------------------------------------------

drop policy if exists "open_tables_update_authenticated" on public.open_tables;
drop policy if exists "open_tables_update_host_or_seated" on public.open_tables;
create policy "open_tables_update_host_or_seated"
    on public.open_tables for update to authenticated
    using (
        auth.uid() = host_user_id
        or public.open_table_seats_include(seats, auth.uid())
    )
    with check (true);

-- host_user_id never changes. Players other than the host also cannot touch the
-- row's identity or the host's settings (they never send these columns).
-- Only columns from the original table definition are referenced, so this works
-- on projects that never added ante_amount / hand.
create or replace function public.open_tables_guard_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    new.host_user_id := old.host_user_id;
    if current_user in ('authenticated', 'anon') then
        new.id := old.id;
        new.invite_code := old.invite_code;
        new.created_at := old.created_at;
        if auth.uid() is distinct from old.host_user_id then
            new.host_display_name := old.host_display_name;
            new.host_player_key := old.host_player_key;
            new.session_currency_code := old.session_currency_code;
        end if;
    end if;
    return new;
end;
$$;

drop trigger if exists open_tables_guard_update on public.open_tables;
create trigger open_tables_guard_update
    before update on public.open_tables
    for each row
    execute function public.open_tables_guard_update();

-- Seats one player under a row lock so two devices cannot overwrite each other.
-- SECURITY DEFINER because a joining player is not seated yet, so the UPDATE
-- policy above would refuse them. In exchange the function only ever writes the
-- caller's own seat:
--   * the caller must be signed in;
--   * p_seat.playerKey must be the caller's auth user id;
--   * a seat held by a different playerKey is never replaced ('seat taken');
--   * only the host may mark their seat isHost;
--   * every other item, including the packed ante/hand marker (seatNumber 0),
--     is copied through untouched.
-- Error texts ('Not authenticated', 'invalid seat', 'seat taken',
-- 'table not found') are matched by the iOS client and must not change.
create or replace function public.merge_open_table_seat(
    p_invite_code text,
    p_seat jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    uid uuid := auth.uid();
    normalized_code text := upper(trim(p_invite_code));
    player_key text;
    seat_number integer;
    table_host uuid;
    current_seats jsonb;
    next_seats jsonb := '[]'::jsonb;
    item jsonb;
begin
    if uid is null then
        raise exception 'Not authenticated';
    end if;

    if p_seat is null or jsonb_typeof(p_seat) <> 'object' then
        raise exception 'invalid seat';
    end if;

    player_key := p_seat->>'playerKey';

    begin
        seat_number := nullif(p_seat->>'seatNumber', '')::integer;
    exception
        when invalid_text_representation or numeric_value_out_of_range then
            raise exception 'invalid seat';
    end;

    if player_key is null or player_key = '' or seat_number is null or seat_number < 1 or seat_number > 8 then
        raise exception 'invalid seat';
    end if;

    if lower(player_key) <> lower(uid::text) then
        raise exception 'invalid seat'
            using detail = 'A player can only take a seat for themselves.';
    end if;

    select t.seats, t.host_user_id
    into current_seats, table_host
    from public.open_tables t
    where t.invite_code = normalized_code
    for update;

    if not found then
        raise exception 'table not found';
    end if;

    if uid is distinct from table_host then
        p_seat := jsonb_set(p_seat, '{isHost}', 'false'::jsonb);
    end if;

    current_seats := coalesce(current_seats, '[]'::jsonb);
    if jsonb_typeof(current_seats) <> 'array' then
        raise exception 'invalid seats';
    end if;

    for item in select value from jsonb_array_elements(current_seats)
    loop
        if jsonb_typeof(item) = 'object' then
            if lower(coalesce(item->>'playerKey', '')) = lower(player_key) then
                continue;
            end if;
            if item->>'seatNumber' = seat_number::text then
                raise exception 'seat taken';
            end if;
        end if;
        next_seats := next_seats || jsonb_build_array(item);
    end loop;

    next_seats := next_seats || jsonb_build_array(p_seat);

    update public.open_tables
    set seats = next_seats,
        updated_at = now()
    where invite_code = normalized_code;

    return next_seats;
end;
$$;

revoke all on function public.merge_open_table_seat(text, jsonb) from public, anon;
grant execute on function public.merge_open_table_seat(text, jsonb) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 6. profiles: payment usernames
--
--    Column privileges hide payment_handles and preferred_payment from direct
--    reads. A table-level SELECT grant would override a column revoke, so the
--    table grant is removed and every other column is granted one by one.
--    NOTE: a column added to profiles later is not readable until it is granted.
-- ---------------------------------------------------------------------------

revoke select on table public.profiles from anon, authenticated;
revoke select (payment_handles, preferred_payment) on table public.profiles from anon, authenticated;

do $$
declare
    readable_columns text;
begin
    select string_agg(quote_ident(column_name), ', ' order by ordinal_position)
    into readable_columns
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name not in ('payment_handles', 'preferred_payment');

    execute format('grant select (%s) on table public.profiles to authenticated', readable_columns);
end;
$$;

-- Payment usernames for the given profiles.handle_lower values, limited to the
-- caller and people who share a circle with them. Matches the shape the app
-- reads today (handle_lower, payment_handles, preferred_payment).
create or replace function public.payment_profiles_for_handles(p_handles text[])
returns table (handle_lower text, payment_handles jsonb, preferred_payment text)
language sql
stable
security definer
set search_path = ''
as $$
    select p.handle_lower, p.payment_handles, p.preferred_payment
    from public.profiles p
    where auth.uid() is not null
      and p.handle_lower = any (p_handles)
      and public.shares_circle_with(p.id);
$$;

revoke all on function public.payment_profiles_for_handles(text[]) from public, anon;
grant execute on function public.payment_profiles_for_handles(text[]) to authenticated, service_role;

-- Same, keyed by auth user id.
create or replace function public.payment_handles_for(user_ids uuid[])
returns table (id uuid, payment_handles jsonb, preferred_payment text)
language sql
stable
security definer
set search_path = ''
as $$
    select p.id, p.payment_handles, p.preferred_payment
    from public.profiles p
    where auth.uid() is not null
      and p.id = any (user_ids)
      and public.shares_circle_with(p.id);
$$;

revoke all on function public.payment_handles_for(uuid[]) from public, anon;
grant execute on function public.payment_handles_for(uuid[]) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 7. Pin search_path on any SECURITY DEFINER function in public that lacks it
--    (for example ones created from the dashboard). Extension-owned functions
--    are skipped; a function this role cannot alter is reported, not fatal.
-- ---------------------------------------------------------------------------

do $$
declare
    fn regprocedure;
begin
    for fn in
        select p.oid::regprocedure
        from pg_catalog.pg_proc p
        join pg_catalog.pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
          and p.prosecdef
          and not exists (
              select 1
              from unnest(coalesce(p.proconfig, '{}'::text[])) as cfg
              where cfg like 'search_path=%'
          )
          and not exists (
              select 1
              from pg_catalog.pg_depend d
              where d.classid = 'pg_catalog.pg_proc'::regclass
                and d.objid = p.oid
                and d.deptype = 'e'
          )
    loop
        begin
            execute format('alter function %s set search_path = public', fn);
        exception
            when insufficient_privilege then
                raise notice 'Could not set search_path on %: not the owner', fn;
        end;
    end loop;
end;
$$;

notify pgrst, 'reload schema';
