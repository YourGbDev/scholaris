-- Daily cap on AI requests (November 10, 2026).
--
-- The provider Intelligence tab (and later the student chat) call the
-- "ai-assist" Edge Function, which uses the free Google Gemini API tier. A
-- per-account daily cap keeps one account from using up the shared free
-- quota. The function calls consume_ai_request() with the signed-in user's
-- token before every AI call; it counts the request and says whether it is
-- within today's limit (Philippine time).

begin;

create table if not exists public.ai_usage (
  user_id  uuid not null references auth.users (id) on delete cascade,
  day      date not null,
  requests integer not null default 0,
  primary key (user_id, day)
);

-- No policies: only consume_ai_request() (security definer) touches it.
alter table public.ai_usage enable row level security;
revoke all on public.ai_usage from public, anon, authenticated;

create or replace function public.consume_ai_request()
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid   uuid := auth.uid();
  v_day   date := (now() at time zone 'Asia/Manila')::date;
  v_count integer;
  c_daily_limit constant integer := 30;
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  insert into public.ai_usage (user_id, day, requests)
  values (v_uid, v_day, 1)
  on conflict (user_id, day)
  do update set requests = public.ai_usage.requests + 1
  returning requests into v_count;
  return v_count <= c_daily_limit;
end;
$$;

revoke all on function public.consume_ai_request() from public, anon;
grant execute on function public.consume_ai_request() to authenticated;

commit;

-- Check: true means signed-in users can call it, anon cannot.
select has_function_privilege('authenticated', 'public.consume_ai_request()', 'execute') as signed_in_can_call,
       has_function_privilege('anon', 'public.consume_ai_request()', 'execute') as anon_can_call;
