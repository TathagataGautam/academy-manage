-- Tathagata PSC Academy — Batch Subjects (17 Dec 2026)
-- Supabase SQL Editor me poora paste karke ek baar Run karo.
-- Batch ko subject assign hote hain (jsonb: [{"name":"Maths","max":50}]),
-- taaki test banate samay batch ke subject tick karke chune ja saken,
-- poore number (MM) ke saath. Aam subject app me pehle se bhare aate
-- hain, hatana/naya jodna batch form se hota hai.
-- Batches ki maujooda RLS policy hi is column ko bhi sambhalti hai.
-- Migration na chala ho to app tootta nahi — batch save ho jayega,
-- sirf subject save nahi honge.

alter table public.batches
  add column if not exists subjects jsonb not null default '[]'::jsonb;
