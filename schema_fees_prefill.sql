-- Tathagata PSC Academy — Fees pre-fill (16 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Pehle ke schema chale hone chahiye (batches table).
--
-- Soch:
-- * Har batch ki mahine ki fees batches.monthly_fee me rahegi.
-- * Fees jama karte samay student chunte hi ye fees apne aap bharegi
--   (student ki apni fees ho to wahi, usme se discount ghatega,
--   7 tarikh ke baad Rs100 late fee judega).
-- * Purani fee_amount se monthly_fee bhar diya jayega (saal wali fees
--   ho to 12 se bhaag karke mahine ki). fee_amount bhi saath-saath
--   update hota rahega, taaki purana hisab na toote.
-- * Migration na chala ho to app tootta nahi — batch fees purane
--   fee_amount column me save hogi aur wahi se pre-fill hoga.

alter table public.batches
  add column if not exists monthly_fee numeric(10,2) not null default 0;

-- Purani fees se monthly_fee bharo (sirf jahan abhi 0 hai)
update public.batches
set monthly_fee = case
      when fee_cycle = 'yearly' then round(fee_amount / 12)
      else fee_amount
    end
where monthly_fee = 0 and fee_amount > 0;

comment on column public.batches.monthly_fee is
  'Batch ki mahine ki fees — fees jama karte samay pre-fill hoti hai';
