-- Deletes every Class Scheduling table and ALL of their data, so schema.sql can recreate them.
-- Use it to upgrade a database made with an older schema.sql. The app reloads the sample data
-- the next time it starts on the empty database. This cannot be undone.

drop view  if exists public.v_schedules;
drop table if exists public.enrollments, public.schedules, public.teacher_slots, public.students,
  public.sections, public.teachers, public.rooms, public.subjects, public.settings cascade;
