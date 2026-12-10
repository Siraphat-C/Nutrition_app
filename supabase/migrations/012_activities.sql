-- Week 4 (advisor feedback): exercise activities managed by the admin.
-- Before: the 20 activities were written in exercise.py. Now they live in this table,
-- so the admin can add, edit, or turn off an activity without changing code.
-- The calorie formula stays in code: kcal = (MET - 1) x weight (kg) x hours.
-- Old exercise_logs are not affected: each log already keeps its own MET and calories.
-- MET values: 2024 Adult Compendium of Physical Activities (https://pacompendium.com/adult-compendium/)
-- Run once in Supabase SQL Editor. Safe to run again (existing rows are not overwritten).

create table if not exists public.activities (
  activity_key     varchar(30) primary key check (activity_key ~ '^[a-z][a-z0-9_]{1,29}$'),
  name_th          varchar(100) not null check (length(trim(name_th)) > 0),
  met              numeric(4, 1) not null check (met > 1 and met <= 25),
  compendium_code  varchar(5) check (compendium_code ~ '^[0-9]{5}$'),
  icon             varchar(20) not null default 'fitness',
  is_active        boolean not null default true,      -- turn off instead of delete (old logs keep their name)
  sort_order       integer not null default 0,
  updated_at       timestamptz not null default now()
);

alter table public.activities enable row level security;

insert into public.activities (activity_key, name_th, met, compendium_code, icon, sort_order) values
  ('walk', 'เดิน (ความเร็วปกติ)', 3.8, '17190', 'walk', 10),
  ('walk_brisk', 'เดินเร็ว', 4.8, '17200', 'walk', 20),
  ('jogging', 'วิ่งเหยาะ', 7.5, '12020', 'run', 30),
  ('running', 'วิ่ง (ประมาณ 10 กม./ชม.)', 9.3, '12050', 'run', 40),
  ('cycling_leisure', 'ปั่นจักรยาน (สบายๆ)', 4.0, '01010', 'bike', 50),
  ('cycling', 'ปั่นจักรยาน (ปานกลาง)', 8.0, '01030', 'bike', 60),
  ('stationary_bike', 'จักรยานอยู่กับที่', 6.8, '01200', 'bike', 70),
  ('swimming', 'ว่ายน้ำ (สบายๆ)', 6.0, '18310', 'swim', 80),
  ('aerobic', 'แอโรบิก', 7.3, '02000', 'dance', 90),
  ('weight_training', 'เวทเทรนนิ่ง', 3.5, '02054', 'fitness', 100),
  ('yoga', 'โยคะ', 2.3, '02150', 'yoga', 110),
  ('jump_rope', 'กระโดดเชือก', 11.0, '02068', 'fitness', 120),
  ('elliptical', 'เครื่องเดินวงรี (Elliptical)', 5.0, '02048', 'fitness', 130),
  ('football', 'ฟุตบอล', 7.0, '15610', 'soccer', 140),
  ('futsal', 'ฟุตซอล', 7.8, '15195', 'soccer', 150),
  ('basketball', 'บาสเกตบอล', 7.5, '15055', 'basketball', 160),
  ('badminton', 'แบดมินตัน', 5.5, '15030', 'racket', 170),
  ('volleyball', 'วอลเลย์บอล', 3.0, '15720', 'volleyball', 180),
  ('table_tennis', 'ปิงปอง', 4.0, '15660', 'racket', 190),
  ('muay_thai', 'มวยไทย', 10.3, '15430', 'combat', 200)
on conflict (activity_key) do nothing;

notify pgrst, 'reload schema';
