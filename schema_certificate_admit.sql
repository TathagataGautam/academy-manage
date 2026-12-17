-- Tathagata PSC Academy — Praman-patra / Pravesh-patra (17 Dec 2026)
-- Sirf SMS ka naya prakar 'admit_card' jodta hai. Praman-patra aur
-- pravesh-patra maujooda data se bante hain, nayi table nahi chahiye.
alter table public.sms_queue drop constraint if exists sms_queue_kind_check;
alter table public.sms_queue add constraint sms_queue_kind_check check (kind in (
  'admission','fees_paid','fees_partial','fees_reminder',
  'library_admission','library_paid','library_partial','library_reminder',
  'salary_paid','salary_partial','advance_paid','birthday','absent_alert',
  'exam_sheet','holiday','book_return','admit_card'));
