-- Week 4 (advisor feedback): scan statistics.
-- One row per scan (POST /api/analyze): what the AI answered, so the admin can see how often
-- photos are not food, how often the AI is unsure, and which menus it mixes up.
-- No photo is stored here, only the result.
-- Run once in Supabase SQL Editor. Safe to run again.

create table if not exists public.scan_events (
  scan_id        bigint generated always as identity primary key,
  user_id        integer not null references public.users (user_id) on delete cascade,
  scanned_at     timestamptz not null default now(),
  status         varchar(20) not null check (status in ('ok', 'uncertain', 'bad_image', 'not_food')),
  reason         varchar(20) check (reason in ('no_food', 'person')),      -- only when status = not_food
  top1_food      varchar(100),                                             -- foods.food_name (model class)
  top1_conf      numeric(5, 4) check (top1_conf between 0 and 1),
  top2_food      varchar(100),
  top2_conf      numeric(5, 4) check (top2_conf between 0 and 1),
  food_prob      numeric(5, 4) check (food_prob between 0 and 1),          -- food gate score
  issues         text[] not null default '{}',                             -- blurry, too_dark, person, ...
  saved_menu_id  integer references public.saved_menu (saved_menu_id) on delete set null  -- set when the user saves this scan
);

create index if not exists scan_events_scanned_at_idx on public.scan_events (scanned_at desc);
create index if not exists scan_events_user_idx on public.scan_events (user_id);

alter table public.scan_events enable row level security;

notify pgrst, 'reload schema';
