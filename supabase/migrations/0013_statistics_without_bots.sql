-- Statistics count people, not crawlers. From 12/2026 search and AI indexers (mostly Meta's) opened
-- every page of the site in a real browser, about 100 visits a day, and buried the real visitors.
-- New visits: the site itself no longer records a browser that says it is a bot (src/lib/analytics.js).
-- Past visits, and bots that hide what they are: leave out a visit that came from nowhere (no referrer,
-- no campaign tag), opened exactly one page and left within a second (no "engage" or cart event).
-- Nothing is deleted: page_view keeps every row, only the summaries read human_page_view.
create index if not exists page_view_session_idx on public.page_view (session_id);
create index if not exists site_event_session_idx on public.site_event (session_id);

create view public.human_page_view with (security_invoker = true) as
  select pv.* from public.page_view pv
  where pv.session_id is null                                    -- before 12/10/2026: no time on page to judge by
     or pv.created_date > now() - interval '30 minutes'          -- may still be reading
     or pv.referrer is not null or pv.utm_source is not null or pv.utm_medium is not null or pv.utm_campaign is not null
     or exists (select 1 from public.site_event e where e.session_id = pv.session_id)
     or exists (select 1 from public.page_view o where o.session_id = pv.session_id and o.id <> pv.id);

-- the same summaries as before (0005, 0006), now reading human_page_view
create or replace view public.traffic_daily with (security_invoker = true) as
  select (created_date at time zone 'Asia/Ho_Chi_Minh')::date as day, count(*) as views, count(distinct visitor_id) as visitors
  from public.human_page_view where created_date > now() - interval '31 days' group by 1;

create or replace view public.traffic_page with (security_invoker = true) as
  select path, count(*) as views, count(distinct visitor_id) as visitors
  from public.human_page_view where created_date > now() - interval '30 days' group by path;

create or replace view public.traffic_summary with (security_invoker = true) as
  select count(*) filter (where d = today) as views_today, count(distinct visitor_id) filter (where d = today) as visitors_today,
         count(*) filter (where d > today - 7) as views_7d, count(distinct visitor_id) filter (where d > today - 7) as visitors_7d,
         count(*) filter (where d > today - 30) as views_30d, count(distinct visitor_id) filter (where d > today - 30) as visitors_30d
  from (select visitor_id, (created_date at time zone 'Asia/Ho_Chi_Minh')::date as d, (now() at time zone 'Asia/Ho_Chi_Minh')::date as today
        from public.human_page_view where created_date > now() - interval '31 days') t;

create or replace function public.tool_analytics(p_days int default 7) returns jsonb
language sql stable security definer set search_path = public as $$
with p as (
  select greatest(1, least(coalesce(p_days, 7), 366)) as n, (now() at time zone 'Asia/Ho_Chi_Minh')::date as today
),
v as (
  select pv.*, (pv.created_date at time zone 'Asia/Ho_Chi_Minh')::date as d,
         coalesce(pv.session_id, pv.visitor_id || ':' || (pv.created_date at time zone 'Asia/Ho_Chi_Minh')::date) as sid
  from public.human_page_view pv, p where pv.created_date > now() - make_interval(days => 2 * p.n + 2)
),
vv as (
  select v.*, v.d > p.today - p.n as cur, v.d <= p.today - p.n and v.d > p.today - 2 * p.n as prev from v, p
),
eng as (
  select session_id, sum(value) as ms from public.site_event, p
  where name = 'engage' and created_date > now() - make_interval(days => 2 * p.n + 2) group by session_id
),
s as (   -- one row per session; where it came from = its first page
  select sid, bool_or(cur) as cur, bool_or(prev) as prev, min(visitor_id) as visitor_id, count(*) as views,
         (array_agg(referrer order by created_date))[1] as ref,
         (array_agg(utm_source order by created_date))[1] as us,
         (array_agg(utm_medium order by created_date))[1] as um
  from vv where cur or prev group by sid
),
se as (
  select s.*, coalesce(eng.ms, 0) as ms, public.traffic_channel(s.ref, s.us, s.um) as channel,
         case when public.traffic_channel(s.ref, s.us, s.um) = 'Direct' then '(direct)'
              else coalesce(nullif(s.us, ''), lower(substring(s.ref from '^[a-z][a-z0-9+.-]*://(?:www\.|m\.)?([^/:?#]+)')), '(direct)') end as source,
         coalesce(eng.ms, 0) >= 10000 or s.views >= 2 as engaged
  from s left join eng on eng.session_id = s.sid
),
names as (
  select '/books/' || slug as path, title from public.ebook
  union all select '/shop/' || slug, title from public.product
  union all select '/bible-studies/' || slug, title from public.bible_study
  union all select '/watch/' || slug, title from public.video
),
rt as (
  select visitor_id, created_date from public.human_page_view where created_date > now() - interval '30 minutes'
  union all select visitor_id, created_date from public.site_event where created_date > now() - interval '30 minutes'
),
ev as (
  select e.* from public.site_event e, p
  where e.name = 'add_to_cart' and (e.created_date at time zone 'Asia/Ho_Chi_Minh')::date > p.today - p.n
),
ca as (
  select c.* from public.checkout_attempt c, p where (c.created_date at time zone 'Asia/Ho_Chi_Minh')::date > p.today - p.n
),
bp as (
  select b.* from public.ebook_purchase b, p
  where b.payment_status = 'paid' and (coalesce(b.purchase_date, b.created_date) at time zone 'Asia/Ho_Chi_Minh')::date > p.today - p.n
)
select jsonb_build_object(
  'days_range', (select n from p),
  'summary', (select jsonb_build_object(
      'users', count(distinct visitor_id) filter (where cur),
      'sessions', count(*) filter (where cur),
      'views', coalesce(sum(views) filter (where cur), 0),
      'engaged', count(*) filter (where cur and engaged),
      'engage_ms', coalesce(sum(ms) filter (where cur), 0),
      'prev_users', count(distinct visitor_id) filter (where prev),
      'prev_sessions', count(*) filter (where prev),
      'prev_views', coalesce(sum(views) filter (where prev), 0),
      'new_users', (select count(*) from (select visitor_id from public.human_page_view group by visitor_id
                     having (min(created_date) at time zone 'Asia/Ho_Chi_Minh')::date > (select today - n from p)) f))
    from se),
  'days', (select jsonb_agg(jsonb_build_object('day', g.d::date,
      'users', (select count(distinct visitor_id) from vv where vv.d = g.d::date),
      'views', (select count(*) from vv where vv.d = g.d::date),
      'prev_users', (select count(distinct visitor_id) from vv where vv.d = g.d::date - p.n)) order by g.d)
    from p, generate_series(p.today - p.n + 1, p.today, interval '1 day') g(d)),
  'countries', (select coalesce(jsonb_agg(x order by x.users desc), '[]') from (
      select coalesce(country, '') as country, count(distinct visitor_id) as users from vv where cur group by 1 order by 2 desc limit 12) x),
  'pages', (select coalesce(jsonb_agg(x order by x.views desc), '[]') from (
      select vv.path, max(names.title) as title, count(*) as views, count(distinct visitor_id) as users
      from vv left join names on names.path = vv.path where cur group by vv.path order by 3 desc limit 12) x),
  'channels', (select coalesce(jsonb_agg(x order by x.sessions desc), '[]') from (
      select channel, count(*) as sessions, count(distinct visitor_id) as users, count(*) filter (where engaged) as engaged, sum(ms) as engage_ms
      from se where cur group by channel) x),
  'sources', (select coalesce(jsonb_agg(x order by x.sessions desc), '[]') from (
      select source, min(channel) as channel, count(*) as sessions, count(distinct visitor_id) as users,
             count(*) filter (where engaged) as engaged, sum(ms) as engage_ms
      from se where cur group by source order by 3 desc limit 15) x),
  'realtime', jsonb_build_object(
      'users_30m', (select count(distinct visitor_id) from rt),
      'users_5m', (select count(distinct visitor_id) from rt where created_date > now() - interval '5 minutes'),
      'minutes', (select jsonb_agg((select count(distinct visitor_id) from rt
                    where created_date > now() - make_interval(mins => m + 1) and created_date <= now() - make_interval(mins => m)) order by m desc)
                  from generate_series(0, 29) m),
      'countries', (select coalesce(jsonb_agg(x order by x.users desc), '[]') from (
          select country, count(*) as users from (
            select distinct on (visitor_id) visitor_id, coalesce(country, '') as country from public.human_page_view
            where visitor_id in (select visitor_id from rt) and created_date > now() - interval '1 day'
            order by visitor_id, created_date desc) l group by country) x)),
  'subscribers', jsonb_build_object(
      'total', (select count(*) from public.subscriber),
      'in_range', (select count(*) from public.subscriber, p where (created_date at time zone 'Asia/Ho_Chi_Minh')::date > p.today - p.n),
      'items', (select coalesce(jsonb_agg(x order by x.date desc), '[]') from (
          select email, source, created_date as date from public.subscriber order by created_date desc limit 100) x)),
  'funnel', jsonb_build_object(
      'book_views', (select count(*) from vv where cur and path like '/books/_%'),
      'add_to_cart', (select count(*) from ev),
      'checkouts', (select count(*) from ca),
      'checkouts_paid', (select count(*) from ca where status <> 'started'),
      'orders', (select count(distinct coalesce(provider_order_id, id)) from bp)),
  'books', (select coalesce(jsonb_agg(x order by x.add_to_cart desc, x.checkouts desc, x.views desc), '[]') from (
      select e.id, e.title,
             (select count(*) from vv where cur and vv.path = '/books/' || e.slug) as views,
             (select count(*) from ev where ev.item_id = e.id) as add_to_cart,
             (select count(*) from ca where e.id = any(ca.ebook_ids)) as checkouts,
             (select count(*) from bp where bp.ebook_id = e.id) as sold
      from public.ebook e) x where x.views + x.add_to_cart + x.checkouts + x.sold > 0),
  'checkouts', (select coalesce(jsonb_agg(x order by x.date desc), '[]') from (
      select ca.created_date as date, ca.total, ca.email, ca.status, ca.order_id, ca.user_id is not null as account,
             (select coalesce(jsonb_agg(coalesce(e.title, 'Ebook đã xoá')), '[]') from unnest(ca.ebook_ids) i left join public.ebook e on e.id = i) as items
      from ca order by ca.created_date desc limit 100) x)
)
$$;
revoke execute on function public.tool_analytics(int) from public, anon, authenticated;
grant execute on function public.tool_analytics(int) to service_role;
