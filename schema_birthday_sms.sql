-- Tathagata PSC Academy — Janmdin shubhkamna SMS — 17 Dec 2026
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle schema_sms_parent_link.sql aur schema_salary_sms.sql chale
-- hone chahiye. Isse sms_queue me 'birthday' kind jud jayega:
-- student/teacher/staff ke janmdin par subah auto SMS SIM se
-- jayega (dedupe_key se ek din me dobara nahi).
-- Migration na chala ho to app tootta nahi — janmdin SMS nahi
-- banega, baaki SMS chalte rahenge.

alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check
  check (kind in
    ('admission','fees_paid','fees_partial','fees_reminder',
     'library_admission','library_paid','library_partial',
     'library_reminder',
     'salary_paid','salary_partial','advance_paid',
     'birthday'));
