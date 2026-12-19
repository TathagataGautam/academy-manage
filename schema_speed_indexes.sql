-- Speed: nayi tables par index (RLS niyam nahi badla)
create index if not exists idx_fees_payments_student on public.fees_payments(student_id);
create index if not exists idx_fees_payments_month on public.fees_payments(month);
create index if not exists idx_attendance_date on public.attendance(date);
create index if not exists idx_attendance_student on public.attendance(student_id);
create index if not exists idx_library_payments_member on public.library_payments(member_id);
create index if not exists idx_book_issues_member on public.book_issues(member_id);
create index if not exists idx_students_batch on public.students(batch_id);
create index if not exists idx_test_marks_test on public.test_marks(test_id);
