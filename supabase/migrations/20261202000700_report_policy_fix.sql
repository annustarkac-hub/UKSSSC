-- RLS sub-queries run with the caller's privileges, and students cannot read
-- attempt_questions. Use a narrow SECURITY DEFINER predicate instead.
create or replace function private.student_was_served(p_question_id uuid, p_attempt_id uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from attempt_questions aq join exam_attempts a on a.id = aq.attempt_id
    where aq.question_id = p_question_id and a.student_id = auth.uid()
      and (p_attempt_id is null or a.id = p_attempt_id))
$$;
grant execute on function private.student_was_served(uuid, uuid) to authenticated;

drop policy reports_insert on public.reported_questions;
create policy reports_insert on public.reported_questions for insert to authenticated
  with check (student_id = auth.uid() and private.student_was_served(question_id, attempt_id));
