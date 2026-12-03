-- Remember when the user last changed their goal (lose / maintain / gain),
-- so weight alerts compare only weights logged under the current goal.
-- Example: gain to the target, then switch to maintain -> the earlier gain
-- is not reported as "going against your goal".
-- Run once in Supabase SQL Editor. Safe to run again.

alter table public.user_profiles add column if not exists goal_set_at timestamptz;

-- existing users: unknown, left empty (alerts use the last 4 weeks as before)

notify pgrst, 'reload schema';
