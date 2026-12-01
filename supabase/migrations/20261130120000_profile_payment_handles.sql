alter table public.profiles
    add column if not exists payment_handles jsonb;

alter table public.profiles
    add column if not exists preferred_payment text;
