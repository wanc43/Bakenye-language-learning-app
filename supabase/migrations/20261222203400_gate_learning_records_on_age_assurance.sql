-- Keep account-linked learning records behind age assurance while leaving published lesson content public.
drop policy if exists "Learners read their own attempts" on public.learning_attempts;
create policy "Learners read their own attempts" on public.learning_attempts for select to authenticated
using(auth.uid()=user_id and private.is_age_assured(auth.uid()));
drop policy if exists "Learners read their own progress" on public.learning_progress;
create policy "Learners read their own progress" on public.learning_progress for select to authenticated
using(auth.uid()=user_id and private.is_age_assured(auth.uid()));
drop policy if exists learners_read_own_progress on public.lesson_progress;
create policy learners_read_own_progress on public.lesson_progress for select to authenticated
using((user_id=(select auth.uid()) and private.is_age_assured(auth.uid())) or (select private.is_admin()));
drop policy if exists learners_create_own_progress on public.lesson_progress;
create policy learners_create_own_progress on public.lesson_progress for insert to authenticated
with check(user_id=(select auth.uid()) and private.is_age_assured(auth.uid()));
drop policy if exists learners_update_own_progress on public.lesson_progress;
create policy learners_update_own_progress on public.lesson_progress for update to authenticated
using(user_id=(select auth.uid()) and private.is_age_assured(auth.uid()))
with check(user_id=(select auth.uid()) and private.is_age_assured(auth.uid()));
drop trigger if exists age_assurance_learning_attempts on public.learning_attempts;
create trigger age_assurance_learning_attempts before insert or update on public.learning_attempts
for each row execute function private.enforce_age_assurance_for_community();
drop trigger if exists age_assurance_learning_progress on public.learning_progress;
create trigger age_assurance_learning_progress before insert or update on public.learning_progress
for each row execute function private.enforce_age_assurance_for_community();
drop trigger if exists age_assurance_lesson_progress on public.lesson_progress;
create trigger age_assurance_lesson_progress before insert or update on public.lesson_progress
for each row execute function private.enforce_age_assurance_for_community();
