-- Traffic log for Lavender Boys and Friends Play Snood.
-- Paste this whole file into Supabase: SQL Editor -> New query -> Run.
-- FIRST change MY-PASSWORD-HERE (near the bottom) to the password you want for the stats page.

create table if not exists public.visits (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  sid text,          -- random id saved on each phone/browser (one per visitor device)
  kind text,         -- visit | play | level | score
  ref text,          -- where the link was opened from
  tz text,           -- visitor's time zone, e.g. America/New_York
  lang text,
  dev text,          -- phone / browser summary
  scr text,          -- screen size
  detail text        -- level number, or "name: score"
);
alter table public.visits enable row level security;
-- No policies on purpose: nobody can read or write the table directly.
-- Visitors can only add rows through log_event; only the password unlocks get_traffic.

create table if not exists public.traffic_admin (pw_hash text not null);
alter table public.traffic_admin enable row level security;

create or replace function public.log_event(p_sid text, p_kind text, p_ref text, p_tz text, p_lang text, p_dev text, p_scr text, p_detail text)
returns void language sql security definer set search_path = public as $$
  insert into visits(sid, kind, ref, tz, lang, dev, scr, detail)
  values (left(p_sid,40), left(p_kind,12), left(p_ref,200), left(p_tz,60), left(p_lang,20), left(p_dev,120), left(p_scr,20), left(p_detail,80));
$$;

create or replace function public.get_traffic(p_pw text)
returns setof public.visits language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from traffic_admin where pw_hash = encode(sha256(convert_to(p_pw,'UTF8')),'hex')) then
    raise exception 'wrong password';
  end if;
  return query select * from visits where created_at > now() - interval '60 days' order by created_at desc limit 20000;
end $$;

revoke all on function public.log_event(text,text,text,text,text,text,text,text) from public;
revoke all on function public.get_traffic(text) from public;
grant execute on function public.log_event(text,text,text,text,text,text,text,text) to anon, authenticated;
grant execute on function public.get_traffic(text) to anon, authenticated;

delete from public.traffic_admin;
insert into public.traffic_admin values (encode(sha256(convert_to('MY-PASSWORD-HERE','UTF8')),'hex'));

-- Tell the API to pick up the new table and functions right away.
notify pgrst, 'reload schema';
