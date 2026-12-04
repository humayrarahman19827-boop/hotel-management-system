-- Update + demo data for a Supabase project that already ran supabase-setup.sql up to 20261204080100.
-- ===== supabase/migrations/20261204090100_employee_photos.sql =====
alter table hotel.employees add column photo text check (photo is null or photo ~ '^https://[^[:space:]]+$');
update hotel.collections set columns = columns || array['photo'] where resource = 'employees';

-- ===== supabase/migrations/20261204100100_report_payroll_proration.sql =====
-- Payroll in reports is prorated to the days in the chosen period (30-day month basis).
create or replace function hotel.report_summary(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare
  from_date date := coalesce(nullif(p->>'from','')::date, date_trunc('month',hotel.today())::date);
  to_date date := coalesce(nullif(p->>'to','')::date, hotel.today());
  month_count int;
  result jsonb;
  months jsonb;
begin
  perform hotel.require_role(array[]::text[]);
  if to_date < from_date or to_date-from_date > 800 then raise exception 'Choose a valid report period.'; end if;
  month_count := (extract(year from to_date)*12+extract(month from to_date))::int-(extract(year from from_date)*12+extract(month from from_date))::int+1;
  select coalesce(jsonb_agg(row_data order by (row_data->>'revenue')::numeric desc),'[]') into result from (
    select jsonb_build_object('branch_id',b.id,'branch',b.name,
      'reservations',(select count(*) from hotel.reservations r where r.branch_id=b.id and r.arrival between from_date and to_date),
      'cancellations',(select count(*) from hotel.reservations r where r.branch_id=b.id and r.arrival between from_date and to_date and r.status='cancelled'),
      'room_nights',booked.nights,'available_nights',avail.nights,
      'occupancy',case when avail.nights=0 then 0 else round(100.0*booked.nights/avail.nights,1) end,
      'revenue',rev.amount,'expenses',exp.amount,'purchases',pur.amount,'maintenance',mnt.amount,'payroll',pay.amount,
      'profit',rev.amount-exp.amount-pur.amount-mnt.amount-pay.amount) row_data
    from hotel.branches b
    cross join lateral (select coalesce(sum(greatest(0,least(h.departure,to_date+1)-greatest(h.arrival,from_date))),0)::int nights
      from hotel.room_holds h join hotel.rooms rm on rm.id=h.room_id join hotel.reservations r on r.id=h.reservation_id
      where rm.branch_id=b.id and r.status in ('confirmed','checked_in','checked_out')) booked
    cross join lateral (select (count(*)*(to_date-from_date+1))::int nights from hotel.rooms rm where rm.branch_id=b.id and rm.active) avail
    cross join lateral (select coalesce(sum(case when y.kind='payment' then y.amount else -y.amount end),0) amount from hotel.payments y
      join hotel.reservations r on r.id=y.reservation_id where r.branch_id=b.id and (y.created_at at time zone 'Asia/Dhaka')::date between from_date and to_date) rev
    cross join lateral (select coalesce(sum(e.amount),0) amount from hotel.expenses e where e.branch_id=b.id and e.spent_on between from_date and to_date) exp
    cross join lateral (select coalesce(sum(q.cost),0) amount from hotel.purchase_requests q join hotel.inventory_items i on i.id=q.item_id
      where i.branch_id=b.id and q.status='received' and (q.received_at at time zone 'Asia/Dhaka')::date between from_date and to_date) pur
    cross join lateral (select coalesce(sum(m.cost),0) amount from hotel.maintenance_requests m where m.branch_id=b.id and m.status='resolved'
      and (m.resolved_at at time zone 'Asia/Dhaka')::date between from_date and to_date) mnt
    cross join lateral (select round(coalesce(sum(e.salary),0)*(to_date-from_date+1)/30.0,2) amount from hotel.employees e where e.branch_id=b.id and e.active) pay
    where b.active and (nullif(p->>'branch_id','') is null or b.id=p->>'branch_id')) x;
  select coalesce(jsonb_agg(m order by m->>'month'),'[]') into months from (
    select jsonb_build_object('month',to_char(d.month,'YYYY-MM'),
      'revenue',(select coalesce(sum(case when y.kind='payment' then y.amount else -y.amount end),0) from hotel.payments y join hotel.reservations r on r.id=y.reservation_id
        where date_trunc('month',y.created_at at time zone 'Asia/Dhaka')=d.month and (nullif(p->>'branch_id','') is null or r.branch_id=p->>'branch_id')),
      'costs',(select coalesce(sum(e.amount),0) from hotel.expenses e where date_trunc('month',e.spent_on)=d.month and (nullif(p->>'branch_id','') is null or e.branch_id=p->>'branch_id'))
        +(select coalesce(sum(m.cost),0) from hotel.maintenance_requests m where m.status='resolved' and date_trunc('month',m.resolved_at at time zone 'Asia/Dhaka')=d.month and (nullif(p->>'branch_id','') is null or m.branch_id=p->>'branch_id'))
        +(select coalesce(sum(q.cost),0) from hotel.purchase_requests q join hotel.inventory_items i on i.id=q.item_id where q.status='received' and date_trunc('month',q.received_at at time zone 'Asia/Dhaka')=d.month and (nullif(p->>'branch_id','') is null or i.branch_id=p->>'branch_id'))
        +(select round(coalesce(sum(e.salary),0)*(least(to_date,(d.month+interval '1 month - 1 day')::date)-greatest(from_date,d.month::date)+1)/30.0,2) from hotel.employees e where e.active and (nullif(p->>'branch_id','') is null or e.branch_id=p->>'branch_id'))) m
    from generate_series(date_trunc('month',from_date),date_trunc('month',to_date),interval '1 month') d(month)) z;
  return jsonb_build_object('from',from_date,'to',to_date,'branches',result,'months',months,
    'totals',jsonb_build_object('reservations',(select coalesce(sum((x->>'reservations')::int),0) from jsonb_array_elements(result) x),
      'cancellations',(select coalesce(sum((x->>'cancellations')::int),0) from jsonb_array_elements(result) x),
      'revenue',(select coalesce(sum((x->>'revenue')::numeric),0) from jsonb_array_elements(result) x),
      'profit',(select coalesce(sum((x->>'profit')::numeric),0) from jsonb_array_elements(result) x),
      'occupancy',(select case when sum((x->>'available_nights')::numeric)=0 then 0 else round(100.0*sum((x->>'room_nights')::numeric)/sum((x->>'available_nights')::numeric),1) end from jsonb_array_elements(result) x)));
end;
$$;

-- ===== supabase/migrations/20261204110100_dashboard_overview.sql =====
-- Analytics for the staff overview: occupancy, availability, reservations, trends and revenue by room type.
create function hotel.period_stats(a date, b date) returns jsonb language plpgsql stable set search_path = '' as $$
declare nights int; res int; avg_stay numeric; guests int; checkins int; returning_pct numeric;
begin
  select coalesce(sum(greatest(0,least(h.departure,b+1)-greatest(h.arrival,a))),0)::int into nights
    from hotel.room_holds h join hotel.reservations r on r.id=h.reservation_id where r.status in ('confirmed','checked_in','checked_out');
  select count(*), coalesce(round(avg(r.departure-r.arrival),1),0), coalesce(sum(r.guests),0)::int,
      coalesce(round(100.0*count(*) filter (where exists(select 1 from hotel.reservations q where q.guest_id=r.guest_id and q.id<>r.id
        and q.arrival<r.arrival and q.status in ('confirmed','checked_in','checked_out')))/nullif(count(*),0),0),0)
    into res, avg_stay, guests, returning_pct
    from hotel.reservations r where r.arrival between a and b and r.status in ('pending','confirmed','checked_in','checked_out');
  select count(*) into checkins from hotel.reservations r where (r.checked_in_at at time zone 'Asia/Dhaka')::date between a and b;
  return jsonb_build_object('nights',nights,'reservations',res,'avg_stay',avg_stay,'guests',guests,'check_ins',checkins,'returning',returning_pct);
end;
$$;

create function hotel.rooms_in_use(day date) returns int language sql stable set search_path = '' as $$
  select count(distinct h.room_id)::int from hotel.room_holds h join hotel.reservations r on r.id=h.reservation_id
  where h.arrival<=day and h.departure>day and r.status in ('confirmed','checked_in');
$$;

create function hotel.dashboard_overview(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare
  period text := case when p->>'period' in ('today','week','month') then p->>'period' else 'week' end;
  t date := hotel.today();
  from_d date; to_d date; prev_from date; prev_to date; trend_from date; trend_to date;
  total int; cur jsonb; prev jsonb; days int; prev_days int;
begin
  perform hotel.require_role(array['front_desk']);
  if period='today' then from_d:=t; to_d:=t; prev_from:=t-1; prev_to:=t-1; trend_from:=t-6; trend_to:=t;
  elsif period='month' then from_d:=date_trunc('month',t)::date; to_d:=(from_d+interval '1 month - 1 day')::date;
    prev_from:=(from_d-interval '1 month')::date; prev_to:=from_d-1; trend_from:=from_d; trend_to:=to_d;
  else from_d:=t-(extract(isodow from t)::int-1); to_d:=from_d+6; prev_from:=from_d-7; prev_to:=from_d-1; trend_from:=from_d; trend_to:=to_d; end if;
  select count(*)::int into total from hotel.rooms where active;
  cur := hotel.period_stats(from_d,to_d); prev := hotel.period_stats(prev_from,prev_to);
  days := to_d-from_d+1; prev_days := prev_to-prev_from+1;
  return jsonb_build_object('period',period,'from',from_d,'to',to_d,'rooms_total',total,
    'occupancy',jsonb_build_object('value',case when total=0 then 0 else round(100.0*(cur->>'nights')::numeric/(total*days),1) end,
      'previous',case when total=0 then 0 else round(100.0*(prev->>'nights')::numeric/(total*prev_days),1) end),
    'available',jsonb_build_object('value',total-hotel.rooms_in_use(t),'previous',total-hotel.rooms_in_use(t-7),'total',total),
    'reservations',jsonb_build_object('value',(cur->>'reservations')::int,'previous',(prev->>'reservations')::int,'capacity',total),
    'trend',(select coalesce(jsonb_agg(jsonb_build_object('date',d::date,'value',case when total=0 then 0 else round(100.0*(
        select count(distinct h.room_id) from hotel.room_holds h join hotel.reservations r on r.id=h.reservation_id
        where h.arrival<=d::date and h.departure>d::date and r.status in ('confirmed','checked_in','checked_out'))/total,1) end) order by d),'[]')
      from generate_series(trend_from,trend_to,interval '1 day') d),
    'revenue_by_type',(select coalesce(jsonb_agg(jsonb_build_object('name',x.name,'amount',x.amount) order by x.price),'[]') from (
      select c.name, c.price, coalesce(sum(h.nightly_rate*greatest(0,least(h.departure,to_d+1)-greatest(h.arrival,from_d))) filter (where r.status in ('confirmed','checked_in','checked_out')),0) amount
      from hotel.categories c left join hotel.rooms rm on rm.category_id=c.id left join hotel.room_holds h on h.room_id=rm.id left join hotel.reservations r on r.id=h.reservation_id
      where c.active group by c.id) x),
    'performance',jsonb_build_object('occupancy',jsonb_build_array(
        case when total=0 then 0 else round(100.0*(cur->>'nights')::numeric/(total*days),1) end,
        case when total=0 then 0 else round(100.0*(prev->>'nights')::numeric/(total*prev_days),1) end),
      'avg_stay',jsonb_build_array(cur->'avg_stay',prev->'avg_stay'),'guests',jsonb_build_array(cur->'guests',prev->'guests'),
      'check_ins',jsonb_build_array(cur->'check_ins',prev->'check_ins')),
    'returning',jsonb_build_object('value',cur->'returning','previous',prev->'returning'),
    'rating',(select jsonb_build_object('average',coalesce(round(avg(rating),1),0),'count',count(*)) from hotel.feedback where kind='review'));
end;
$$;
insert into hotel.actions values ('dashboard_overview');

-- ===== supabase/migrations/20261204120100_employee_photo_blank.sql =====
-- Forms submit an empty photo field as ''; treat that as "no photo".
alter table hotel.employees drop constraint if exists employees_photo_check;
alter table hotel.employees add constraint employees_photo_check check (photo is null or photo = '' or photo ~ '^https://[^[:space:]]+$');

-- ===== supabase/migrations/20261204130100_catalog_blank_fields.sql =====
-- New records skip blank (null) fields so column defaults apply; updates can still clear a field.
create or replace function hotel.catalog(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare
  collection hotel.collections;
  operation text := coalesce(p->>'operation','list');
  record_id text := nullif(p->>'id','');
  record_data jsonb := coalesce(p->'data','{}');
  management boolean := coalesce((p->>'manage')::boolean,false);
  result jsonb;
  names text;
  values_sql text;
  assignments text;
begin
  select * into collection from hotel.collections where resource = p->>'resource';
  if not found then raise exception 'Unknown collection.'; end if;
  if management or operation <> 'list' or not collection.public_listing then
    perform hotel.require_role(array[]::text[]);
  end if;
  if operation = 'list' then
    execute format('select coalesce(jsonb_agg(to_jsonb(r) order by id),''[]'') from hotel.%I r%s',
      collection.resource, case when not management and collection.archive then ' where active' else '' end)
      into result;
  elsif operation = 'save' then
    if jsonb_typeof(record_data) <> 'object' then raise exception 'Enter valid record fields.'; end if;
    select string_agg(format('%I',c),','), string_agg(format('x.%I',c),','), string_agg(format('%1$I = x.%1$I',c),',')
      into names, values_sql, assignments
      from unnest(collection.columns) as allowed(c) where record_data ? c and (record_id is null or c <> 'id')
        and (record_id is not null or jsonb_typeof(record_data->c) is distinct from 'null');
    if names is null then raise exception 'Enter at least one field.'; end if;
    if record_id is null then
      execute format('insert into hotel.%1$I as r (%2$s) select %3$s from jsonb_populate_record(null::hotel.%1$I,$1) x returning to_jsonb(r)',
        collection.resource,names,values_sql) into result using record_data;
    else
      execute format('update hotel.%1$I r set %2$s from jsonb_populate_record(null::hotel.%1$I,$1) x where r.id::text=$2 returning to_jsonb(r)',
        collection.resource,assignments) into result using record_data,record_id;
      if result is null then raise exception 'Record no longer exists.'; end if;
    end if;
  elsif operation = 'remove' then
    execute format('%1$s hotel.%2$I %3$s where id::text=$1',
      case when collection.archive then 'update' else 'delete from' end,
      collection.resource, case when collection.archive then 'set active=false' else '' end) using record_id;
    result := 'null';
  else
    raise exception 'Unknown collection operation.';
  end if;
  return result;
end;
$$;

-- ===== supabase/migrations/20261204140100_people_photos_analytics.sql =====
-- Photos for guests, richer staff-facing lists, and the data behind the Analytics and Revenue pages.
alter table hotel.profiles add column photo text check (photo is null or photo = '' or photo ~ '^https://[^[:space:]]+$');

create or replace function hotel.reservation_json(r hotel.reservations) returns jsonb language sql stable set search_path = '' as $$
  select to_jsonb(r) || jsonb_build_object(
    'branch', b.name, 'guest', coalesce(nullif(g.name,''),g.email), 'guest_photo', g.photo,
    'nights', r.departure-r.arrival,
    'room_total', coalesce((select sum(h.nightly_rate)*(r.departure-r.arrival) from hotel.room_holds h where h.reservation_id=r.id),0),
    'rooms', (select coalesce(jsonb_agg(jsonb_build_object('id',rm.id,'number',rm.number,'category',c.name,'nightly_rate',h.nightly_rate) order by rm.number),'[]')
      from hotel.room_holds h join hotel.rooms rm on rm.id=h.room_id join hotel.categories c on c.id=rm.category_id where h.reservation_id=r.id)
  ) from hotel.branches b join hotel.profiles g on g.id=r.guest_id where b.id=r.branch_id;
$$;

create or replace function hotel.requests_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare staff boolean := coalesce((p->>'staff')::boolean,false);
declare actor uuid := hotel.require_user();
declare result jsonb;
begin
  if staff then perform hotel.require_role(array['front_desk']); end if;
  select coalesce(jsonb_agg(to_jsonb(q) || jsonb_build_object('booking',r.code,'branch',b.name,'guest',coalesce(nullif(g.name,''),g.email),'guest_photo',g.photo) order by q.created_at desc),'[]')
  into result from hotel.guest_requests q join hotel.reservations r on r.id=q.reservation_id join hotel.branches b on b.id=r.branch_id join hotel.profiles g on g.id=r.guest_id
  where (case when staff then hotel.staff_scope(r.branch_id) else actor=r.guest_id end)
    and (p->>'id' is null or q.reservation_id::text=p->>'id');
  return result;
end;
$$;

create or replace function hotel.food_orders_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare staff boolean := coalesce((p->>'staff')::boolean,false);
declare actor uuid := hotel.require_user();
declare result jsonb;
begin
  if staff then perform hotel.require_role(array['restaurant']); end if;
  select coalesce(jsonb_agg(to_jsonb(o) || jsonb_build_object('restaurant',d.name,'room',rm.number,'booking',r.code,'guest',coalesce(nullif(g.name,''),g.email),'guest_photo',g.photo) order by o.created_at desc),'[]')
    into result from hotel.food_orders o join hotel.reservations r on r.id=o.reservation_id join hotel.rooms rm on rm.id=o.room_id join hotel.restaurants d on d.id=o.restaurant_id
      join hotel.profiles g on g.id=r.guest_id
    where (case when staff then hotel.staff_scope(r.branch_id) else r.guest_id=actor end)
      and (p->>'id' is null or o.reservation_id::text=p->>'id');
  return result;
end;
$$;

create or replace function hotel.service_orders_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare staff boolean := coalesce((p->>'staff')::boolean,false);
declare actor uuid := hotel.require_user();
declare result jsonb;
begin
  if staff then perform hotel.require_role(array['front_desk']); end if;
  select coalesce(jsonb_agg(to_jsonb(s) || jsonb_build_object('booking',r.code,'branch',b.name,'guest',coalesce(nullif(g.name,''),g.email),'guest_photo',g.photo) order by s.created_at desc),'[]')
    into result from hotel.service_orders s join hotel.reservations r on r.id=s.reservation_id join hotel.branches b on b.id=r.branch_id join hotel.profiles g on g.id=r.guest_id
    where (case when staff then hotel.staff_scope(r.branch_id) else r.guest_id=actor end)
      and (p->>'id' is null or s.reservation_id::text=p->>'id');
  return result;
end;
$$;

create or replace function hotel.feedback_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_user();
declare staff boolean := coalesce((p->>'staff')::boolean,false);
begin
  if staff then perform hotel.require_role(array[]::text[]); end if;
  return (select coalesce(jsonb_agg(to_jsonb(f) || jsonb_build_object('booking',r.code,'branch',b.name,'guest',coalesce(nullif(g.name,''),g.email),'guest_photo',g.photo)
      order by f.created_at desc),'[]')
    from hotel.feedback f join hotel.reservations r on r.id=f.reservation_id join hotel.branches b on b.id=r.branch_id join hotel.profiles g on g.id=f.guest_id
    where (staff or f.guest_id=actor) and (p->>'id' is null or f.reservation_id::text=p->>'id'));
end;
$$;

create or replace function hotel.payments_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
begin
  perform hotel.require_role(array['front_desk']);
  return (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]') from (
    select pay.*, r.code booking, b.name branch, coalesce(nullif(g.name,''),g.email) guest, g.photo guest_photo
      from hotel.payments pay join hotel.reservations r on r.id=pay.reservation_id join hotel.branches b on b.id=r.branch_id join hotel.profiles g on g.id=r.guest_id
      order by pay.created_at desc limit 200) x);
end;
$$;

create or replace function hotel.maint_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_staff();
declare my_role text := (select pr.role from hotel.profiles pr where pr.id=actor);
begin
  return (select coalesce(jsonb_agg(to_jsonb(m) || jsonb_build_object('branch',b.name,'room',r.number,'assignee',e.name,'assignee_photo',e.photo,
      'reporter',coalesce(nullif(g.name,''),g.email),'reporter_photo',g.photo)
      order by (m.status='resolved'),m.created_at desc),'[]')
    from hotel.maintenance_requests m join hotel.branches b on b.id=m.branch_id left join hotel.rooms r on r.id=m.room_id
      left join hotel.employees e on e.id=m.employee_id join hotel.profiles g on g.id=m.reported_by
    where my_role='admin' or m.reported_by=actor or m.employee_id=hotel.my_employee());
end;
$$;

create or replace function hotel.hk_tasks(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_role(array['housekeeping']);
declare admin boolean := exists(select 1 from hotel.profiles where id=actor and role='admin');
begin
  return (select coalesce(jsonb_agg(to_jsonb(t) || jsonb_build_object('room',r.number,'branch',b.name,'room_status',r.cleaning_status,
      'assignee',e.name,'assignee_photo',e.photo) order by t.due_on,r.number),'[]')
    from hotel.housekeeping_tasks t join hotel.rooms r on r.id=t.room_id join hotel.branches b on b.id=r.branch_id
    left join hotel.employees e on e.id=t.employee_id
    where (admin or t.employee_id=hotel.my_employee()) and (t.status<>'done' or t.completed_at > now()-interval '2 days'));
end;
$$;

-- Revenue page: collections, refunds, outstanding balances and a daily series.
create function hotel.revenue_overview(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare to_d date := coalesce(nullif(p->>'to','')::date, hotel.today());
declare from_d date := coalesce(nullif(p->>'from','')::date, coalesce(nullif(p->>'to','')::date, hotel.today()) - 29);
begin
  perform hotel.require_role(array['front_desk']);
  if to_d < from_d or to_d - from_d > 400 then raise exception 'Choose a valid period.'; end if;
  return jsonb_build_object('from',from_d,'to',to_d,
    'collected',(select coalesce(sum(amount),0) from hotel.payments where kind='payment' and (created_at at time zone 'Asia/Dhaka')::date between from_d and to_d),
    'refunded',(select coalesce(sum(amount),0) from hotel.payments where kind='refund' and (created_at at time zone 'Asia/Dhaka')::date between from_d and to_d),
    'transactions',(select count(*) from hotel.payments where (created_at at time zone 'Asia/Dhaka')::date between from_d and to_d),
    'by_method',(select coalesce(jsonb_agg(jsonb_build_object('method',m.method,'amount',m.amt) order by m.amt desc),'[]') from (
      select method, sum(case when kind='payment' then amount else -amount end) amt from hotel.payments
      where (created_at at time zone 'Asia/Dhaka')::date between from_d and to_d group by method) m),
    'daily',(select coalesce(jsonb_agg(jsonb_build_object('date',d::date,'amount',(select coalesce(sum(case when y.kind='payment' then y.amount else -y.amount end),0)
      from hotel.payments y where (y.created_at at time zone 'Asia/Dhaka')::date = d::date)) order by d),'[]') from generate_series(from_d,to_d,interval '1 day') d),
    'outstanding_total',(select coalesce(sum(greatest((hotel.bill_json(r)->>'balance')::numeric,0)),0) from hotel.reservations r where r.status in ('confirmed','checked_in','checked_out')),
    'outstanding',(select coalesce(jsonb_agg(t.x order by (t.x->>'balance')::numeric desc),'[]') from (
      select jsonb_build_object('id',r.id,'code',r.code,'status',r.status,'branch',b.name,'guest',coalesce(nullif(g.name,''),g.email),'guest_photo',g.photo,
        'balance',(hotel.bill_json(r)->>'balance')::numeric) x
      from hotel.reservations r join hotel.profiles g on g.id=r.guest_id join hotel.branches b on b.id=r.branch_id
      where r.status in ('confirmed','checked_in','checked_out') and (hotel.bill_json(r)->>'balance')::numeric > 0
      order by (hotel.bill_json(r)->>'balance')::numeric desc limit 8) t));
end;
$$;

-- Analytics page: day-by-day revenue, occupancy and bookings, plus room-type revenue and booking status mix.
create function hotel.analytics_daily(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare to_d date := coalesce(nullif(p->>'to','')::date, hotel.today());
declare from_d date := coalesce(nullif(p->>'from','')::date, date_trunc('month',coalesce(nullif(p->>'to','')::date, hotel.today()))::date);
declare property text := nullif(p->>'branch_id','');
declare total int;
begin
  perform hotel.require_role(array[]::text[]);
  if to_d < from_d or to_d - from_d > 400 then raise exception 'Choose a valid report period.'; end if;
  select count(*)::int into total from hotel.rooms where active and (property is null or branch_id=property);
  return jsonb_build_object('from',from_d,'to',to_d,'rooms_total',total,
    'daily',(select coalesce(jsonb_agg(jsonb_build_object('date',d::date,
      'revenue',(select coalesce(sum(case when y.kind='payment' then y.amount else -y.amount end),0) from hotel.payments y join hotel.reservations r on r.id=y.reservation_id
        where (y.created_at at time zone 'Asia/Dhaka')::date = d::date and (property is null or r.branch_id=property)),
      'occupancy',case when total=0 then 0 else round(100.0*(select count(distinct h.room_id) from hotel.room_holds h join hotel.reservations r on r.id=h.reservation_id join hotel.rooms rm on rm.id=h.room_id
        where h.arrival<=d::date and h.departure>d::date and r.status in ('confirmed','checked_in','checked_out') and (property is null or rm.branch_id=property))/total,1) end,
      'bookings',(select count(*) from hotel.reservations r where r.arrival=d::date and r.status<>'rejected' and (property is null or r.branch_id=property))) order by d),'[]')
      from generate_series(from_d,to_d,interval '1 day') d),
    'by_type',(select coalesce(jsonb_agg(jsonb_build_object('name',x.name,'amount',x.amount,'nights',x.nights) order by x.price),'[]') from (
      select c.name, c.price,
        coalesce(sum(h.nightly_rate*greatest(0,least(h.departure,to_d+1)-greatest(h.arrival,from_d))) filter (where r.status in ('confirmed','checked_in','checked_out')),0) amount,
        coalesce(sum(greatest(0,least(h.departure,to_d+1)-greatest(h.arrival,from_d))) filter (where r.status in ('confirmed','checked_in','checked_out')),0) nights
      from hotel.categories c left join hotel.rooms rm on rm.category_id=c.id and (property is null or rm.branch_id=property)
        left join hotel.room_holds h on h.room_id=rm.id left join hotel.reservations r on r.id=h.reservation_id
      where c.active group by c.id) x),
    'status_mix',(select coalesce(jsonb_object_agg(s.status,s.n),'{}') from (
      select r.status, count(*) n from hotel.reservations r where r.arrival between from_d and to_d and (property is null or r.branch_id=property) group by r.status) s));
end;
$$;
insert into hotel.actions values ('revenue_overview'),('analytics_daily');

-- Demo guests get portrait photos when present (set by the sample data).

-- ===== demo data =====
-- Demo-only sample data (local preview and optional Supabase demo). Safe to run more than once: it clears its own earlier rows first.
-- Photos are hotlinked from images.unsplash.com and randomuser.me.

-- 0. Clear earlier demo rows -------------------------------------------------------------
drop table if exists pg_temp.demo_guest;
create temp table demo_guest as select id from hotel.profiles where email like '%@guest.test';
delete from hotel.loyalty_ledger where guest_id in (select id from demo_guest);
delete from hotel.payments where reservation_id in (select id from hotel.reservations where guest_id in (select id from demo_guest));
delete from hotel.food_orders where reservation_id in (select id from hotel.reservations where guest_id in (select id from demo_guest));
delete from hotel.service_orders where reservation_id in (select id from hotel.reservations where guest_id in (select id from demo_guest));
delete from hotel.guest_requests where reservation_id in (select id from hotel.reservations where guest_id in (select id from demo_guest));
delete from hotel.feedback where guest_id in (select id from demo_guest);
delete from hotel.reservations where guest_id in (select id from demo_guest);
delete from hotel.notifications where user_id in (select id from demo_guest);
delete from auth.users where email in ('nadia.karim@guest.test','olivia.martin@guest.test','fatima.noor@guest.test');
delete from hotel.memberships where guest_id in (select id from demo_guest);
delete from hotel.housekeeping_tasks;
update hotel.rooms set cleaning_status = 'clean';
delete from hotel.maintenance_requests where title in ('Air conditioner not cooling','Lobby lamp flickering','Poolside tile cracked','Leaking tap in guest bathroom');
delete from hotel.purchase_requests where item_id in (select id from hotel.inventory_items where branch_id is not null);
delete from hotel.stock_movements;
delete from hotel.inventory_items;
delete from hotel.suppliers where name in ('Fresh Harvest Traders','CleanPro Supplies','Haven Furnishings');
delete from hotel.expenses;
delete from hotel.employees where email like '%@nestora.test';
-- leftovers from manual testing
delete from hotel.maintenance_requests where title like 'Test:%';
delete from hotel.rooms where number like 'QA %';
delete from hotel.categories where name like 'QA %';
delete from hotel.menu_items where name like 'QA %';
delete from hotel.restaurants where name like 'QA %';
delete from hotel.services where name like 'QA %';
delete from hotel.departments where name like 'QA %';
delete from hotel.membership_tiers where id like 'qa-%';
delete from hotel.offers where code like 'QA%';
delete from hotel.facilities where name like 'QA %';
delete from hotel.branches where id like 'qa-%';
delete from hotel.suppliers where name like 'QA %';
delete from hotel.employees where email like 'qa%@test.test';


update hotel.branches set image = case id
  when 'dhaka' then 'https://images.unsplash.com/photo-1566073771259-6a8506099945?auto=format&fit=crop&w=1400&q=80'
  when 'cox-bazar' then 'https://images.unsplash.com/photo-1520250497591-112f2f40a3f4?auto=format&fit=crop&w=1400&q=80'
  when 'sylhet' then 'https://images.unsplash.com/photo-1551882547-ff40c63fe5fa?auto=format&fit=crop&w=1400&q=80' else image end;

-- 1. Employees ----------------------------------------------------------------------------
insert into hotel.employees(name,email,branch_id,department_id,designation,salary,hired_on,photo)
select v.name, v.email, v.branch, d.id, v.designation, v.salary, hotel.today() - v.tenure, 'https://randomuser.me/api/portraits/' || v.pic || '.jpg'
from (values
  ('Fallah Rahman','fallah.rahman@nestora.test','dhaka','Housekeeping','Senior Housekeeper',32000,900,'women/44'),
  ('Hanifa Akter','hanifa.akter@nestora.test','dhaka','Housekeeping','Room Attendant',26000,420,'women/68'),
  ('Ethan Wilson','ethan.wilson@nestora.test','dhaka','Housekeeping','Room Attendant',26000,300,'men/75'),
  ('Nusrat Jahan','nusrat.jahan@nestora.test','dhaka','Housekeeping','Laundry Supervisor',28000,610,'women/12'),
  ('Anastasya Roy','anastasya.roy@nestora.test','dhaka','Front office','Front Desk Lead',42000,1200,'women/26'),
  ('Brian Carter','brian.carter@nestora.test','dhaka','Front office','Receptionist',34000,500,'men/32'),
  ('Imran Hossain','imran.hossain@nestora.test','dhaka','Front office','Night Auditor',36000,700,'men/46'),
  ('Karim Uddin','karim.uddin@nestora.test','dhaka','Maintenance','Chief Engineer',48000,1500,'men/52'),
  ('Sabbir Ahmed','sabbir.ahmed@nestora.test','dhaka','Maintenance','Electrician',33000,380,'men/19'),
  ('Rafiq Islam','rafiq.islam@nestora.test','dhaka','Food and beverage','Head Chef',58000,1800,'men/64'),
  ('Meherun Nessa','meherun.nessa@nestora.test','dhaka','Food and beverage','Restaurant Captain',36000,640,'women/55'),
  ('Tanvir Chowdhury','tanvir.chowdhury@nestora.test','dhaka','Administration','Operations Manager',72000,2100,'men/22'),
  ('Salma Khatun','salma.khatun@nestora.test','cox-bazar','Housekeeping','Room Attendant',25000,260,'women/33'),
  ('Jamal Hossain','jamal.hossain@nestora.test','cox-bazar','Front office','Receptionist',33000,540,'men/41'),
  ('Rina Das','rina.das@nestora.test','sylhet','Front office','Guest Relations',35000,430,'women/17'),
  ('Faruk Mia','faruk.mia@nestora.test','sylhet','Maintenance','Technician',30000,350,'men/12')
) as v(name,email,branch,dept,designation,salary,tenure,pic)
join hotel.departments d on d.name = v.dept;

-- 2. Shifts and attendance for the current week (Monday start) ----------------------------------
do $$
declare monday date := hotel.today() - (extract(isodow from hotel.today())::int - 1);
declare e record; i int; start_t time; end_t time; label text; days int;
begin
  delete from hotel.shifts;
  for e in select emp.id, emp.name, d.name dept from hotel.employees emp join hotel.departments d on d.id = emp.department_id loop
    label := case e.dept when 'Housekeeping' then 'Morning Shift' when 'Front office' then 'Morning & Afternoon Shifts' when 'Maintenance' then 'Workshop Hours'
      when 'Food and beverage' then 'Midday Support' else 'Office Hours' end;
    start_t := case e.dept when 'Food and beverage' then '10:00' when 'Maintenance' then '09:00' when 'Administration' then '09:00' else '08:00' end;
    end_t := case e.dept when 'Food and beverage' then '15:00' when 'Maintenance' then '17:00' when 'Administration' then '17:00' else '16:00' end;
    days := case when e.name = 'Imran Hossain' then 6 when e.dept = 'Housekeeping' then 4 else 5 end;
    for i in 0..days-1 loop
      insert into hotel.shifts(employee_id,shift_date,starts,ends,note) values(e.id, monday + i + case when e.name = 'Hanifa Akter' then 2 else 0 end, start_t, end_t, label) on conflict do nothing;
    end loop;
    if e.name = 'Brian Carter' then
      insert into hotel.shifts(employee_id,shift_date,starts,ends,note) values(e.id, monday + 1, '14:00', '20:00', 'Cover shift');
    end if;
  end loop;
  delete from hotel.attendance;
  insert into hotel.attendance(employee_id,work_date,status,note) select id, monday + 4, 'leave', 'Sick leave' from hotel.employees where name = 'Fallah Rahman';
  insert into hotel.attendance(employee_id,work_date,status,note) select id, monday + 4, 'absent', 'Day off' from hotel.employees where name in ('Ethan Wilson','Meherun Nessa');
  insert into hotel.attendance(employee_id,work_date,status,clock_in) select id, monday, 'late', '08:25' from hotel.employees where name = 'Jamal Hossain';
end $$;

-- 3. Guests ------------------------------------------------------------------------------
insert into auth.users(id,email,raw_user_meta_data) select gen_random_uuid(), v.e, v.m::jsonb from (values
  ('amina.rahman@guest.test','{"name":"Amina Rahman"}'),('daniel.okafor@guest.test','{"name":"Daniel Okafor"}'),
  ('sara.islam@guest.test','{"name":"Sara Islam"}'),('rahim.chowdhury@guest.test','{"name":"Rahim Chowdhury"}'),
  ('nabil.karim@guest.test','{"name":"Nabil Karim"}'),('oliver.martin@guest.test','{"name":"Oliver Martin"}'),
  ('karim.ahmed@guest.test','{"name":"Karim Ahmed"}'),('priya.das@guest.test','{"name":"Priya Das"}'),
  ('james.walker@guest.test','{"name":"James Walker"}'),('fahim.noor@guest.test','{"name":"Fahim Noor"}'),
  ('hasan.mahmud@guest.test','{"name":"Hasan Mahmud"}'),('emily.chen@guest.test','{"name":"Emily Chen"}') ) as v(e,m)
on conflict do nothing;

update hotel.profiles p set photo = 'https://randomuser.me/api/portraits/' || v.pic || '.jpg'
from (values ('amina.rahman@guest.test','women/65'),('daniel.okafor@guest.test','men/36'),('sara.islam@guest.test','women/79'),('rahim.chowdhury@guest.test','men/58'),
  ('nabil.karim@guest.test','men/15'),('oliver.martin@guest.test','men/67'),('karim.ahmed@guest.test','men/71'),('priya.das@guest.test','women/48'),
  ('james.walker@guest.test','men/85'),('fahim.noor@guest.test','men/3'),('hasan.mahmud@guest.test','men/29'),('emily.chen@guest.test','women/9')) as v(email,pic)
where p.email = v.email;
update hotel.profiles set photo = 'https://images.unsplash.com/photo-1560250097-0b93528c311a?auto=format&fit=crop&crop=faces&w=240&h=240&q=80' where email = 'staff@nestora.test';

-- 4. Stays across the branches, from three weeks ago to three weeks ahead ---------------------------
do $$
declare
  guests uuid[] := array(select id from hotel.profiles where email like '%@guest.test' order by email);
  admin_id uuid := coalesce((select id from hotel.profiles where role = 'admin' order by email limit 1), (select id from hotel.profiles where email like '%@guest.test' order by email limit 1));
  t date := hotel.today();
  comments text[] := array['Spotless room, wonderful breakfast and a very helpful front desk team.','Lovely views. Check-in took a little long but the staff were kind.',
    'Quiet, comfortable and beautifully run. We will be back.','Great value and excellent service. The restaurant was a highlight.',
    'Clean and calm. A few small things could be better, but we enjoyed our stay.','Warm welcome, delicious food and a very comfortable bed.'];
  moved uuid[]; rm record; k int := 0; cur int; len int; st text; a int; d int; rid uuid; gid uuid; nightly numeric; total numeric; rest uuid;
begin
  for rm in select r.id, r.branch_id, r.category_id, (row_number() over (partition by r.branch_id order by r.number) - 1)::int n from hotel.rooms r where r.active loop
    cur := -60 + (rm.n * 3) % 5;
    while cur < 21 loop
      k := k + 1;
      len := 1 + (k * 7 + rm.n) % 4;
      a := cur; d := cur + len;
      -- a few rooms stay free on the far side of the window so availability looks realistic
      exit when rm.n % 5 = 4 and a > 3;
      gid := guests[1 + (k * 5) % array_length(guests, 1)];
      st := case when d <= 0 then 'checked_out' when a <= 0 then case when a = 0 and k % 3 = 0 then 'confirmed' else 'checked_in' end
        when k % 11 = 0 then 'cancelled' when k % 7 = 0 then 'pending' else 'confirmed' end;
      insert into hotel.reservations(request_id,guest_id,branch_id,arrival,departure,guests,status,checked_in_at,checked_out_at,created_at)
        values(gen_random_uuid(),gid,rm.branch_id,t+a,t+d,1 + k % 2,st,
          case when st in ('checked_in','checked_out') then (t+a)::timestamptz + interval '8 hours' end,
          case when st = 'checked_out' then (t+d)::timestamptz + interval '5 hours' end,
          least(now(), (t+a)::timestamptz - interval '9 days' + (k % 5) * interval '1 day'))
        returning id into rid;
      select c.price into nightly from hotel.categories c where c.id = rm.category_id;
      insert into hotel.room_holds(room_id,reservation_id,arrival,departure,released,nightly_rate) values(rm.id,rid,t+a,t+d,st in ('checked_out','cancelled'),nightly);
      total := nightly * len;
      if st = 'checked_out' then
        insert into hotel.payments(reservation_id,kind,amount,method,created_by,created_at) values(rid,'payment',total,case when k % 3 = 0 then 'bank_transfer' else 'card' end,admin_id,(t+d)::timestamptz + interval '5 hours');
        if not exists (select 1 from hotel.feedback fb where fb.guest_id = gid) and (select count(*) from hotel.feedback) < 10 then insert into hotel.feedback(reservation_id,guest_id,kind,rating,comment,status,reply) values(rid,gid,'review',3 + k % 3,comments[1 + k % 6],case when k % 4 = 0 then 'resolved' else 'new' end,case when k % 4 = 0 then 'Thank you for staying with us — we hope to see you again soon.' else '' end); end if;
      elsif st = 'checked_in' then
        insert into hotel.payments(reservation_id,kind,amount,method,created_by,created_at) values(rid,'payment',round(total / 2, 2),'card',admin_id,(t+a)::timestamptz + interval '9 hours');
        select id into rest from hotel.restaurants where branch_id = rm.branch_id and active limit 1;
        if rest is not null and k % 2 = 0 then
          insert into hotel.food_orders(reservation_id,restaurant_id,room_id,lines,total,status,note)
            select rid, rest, rm.id, jsonb_agg(jsonb_build_object('name',m.name,'price',m.price,'quantity',1)), sum(m.price), case when k % 3 = 0 then 'preparing' else 'delivered' end, 'Please deliver before 9 pm'
            from (select * from hotel.menu_items where restaurant_id = rest and active limit 2) m;
        end if;
        if k % 3 = 0 then insert into hotel.service_orders(reservation_id,service_id,name,price,note,status) select rid, id, name, price, 'Two shirts and a suit', 'scheduled' from hotel.services where name = 'Laundry'; end if;
        if k % 4 = 0 then insert into hotel.guest_requests(reservation_id,kind,detail,status) values(rid,'extra_bed','One extra bed for a child, please.','submitted'); end if;
      elsif st = 'confirmed' and k % 3 = 0 then
        insert into hotel.payments(reservation_id,kind,amount,method,created_by) values(rid,'payment',round(total / 4, 2),'card',admin_id);
      elsif st = 'pending' and k % 2 = 0 then
        insert into hotel.guest_requests(reservation_id,kind,detail,status) values(rid,'airport_pickup','Flight BG 147 arrives at 18:40.','submitted');
      end if;
      cur := d + case when k % 4 = 0 then 1 else 0 end;
    end loop;
  end loop;

  insert into hotel.memberships(guest_id,points) select id, 640 from hotel.profiles where email = 'amina.rahman@guest.test';
  insert into hotel.memberships(guest_id,points) select id, 2150 from hotel.profiles where email = 'daniel.okafor@guest.test';
  insert into hotel.memberships(guest_id,points) select id, 120 from hotel.profiles where email = 'rahim.chowdhury@guest.test';
  insert into hotel.feedback(reservation_id,guest_id,kind,rating,comment,status,reply)
    select r.id, r.guest_id, 'complaint', null, 'The hot water was slow in the morning.', 'resolved', 'We have serviced the boiler. Thank you for letting us know.'
    from hotel.reservations r where r.status = 'checked_out' and r.guest_id in (select id from hotel.profiles where email like '%@guest.test')
      and not exists (select 1 from hotel.feedback fb where fb.guest_id = r.guest_id) order by r.departure desc limit 1;
  -- a few guests are due to arrive today, so the front desk has check-ins to process
  with pick as (select x.id from hotel.reservations x where x.status = 'checked_in' and x.arrival < t and x.guest_id in (select dg.id from demo_guest dg) order by x.arrival desc, x.id limit 3),
  upd as (update hotel.reservations r set arrival = t, status = 'confirmed', checked_in_at = null from pick where r.id = pick.id returning r.id)
  select array_agg(id) into moved from upd;
  update hotel.room_holds set arrival = t where reservation_id = any(moved);
  delete from hotel.food_orders where reservation_id = any(moved);
  delete from hotel.service_orders where reservation_id = any(moved);
  delete from hotel.guest_requests where reservation_id = any(moved);
  -- checked-out rooms get cleaning tasks
  insert into hotel.housekeeping_tasks(room_id,employee_id,due_on,status,note)
    select h.room_id, (select id from hotel.employees where name = 'Fallah Rahman'), t, 'in_progress', 'Turnover after check-out'
    from hotel.room_holds h join hotel.reservations r on r.id = h.reservation_id where r.status = 'checked_out' and r.departure = t order by h.room_id limit 2 on conflict do nothing;
  insert into hotel.housekeeping_tasks(room_id,employee_id,due_on,note)
    select h.room_id, (select id from hotel.employees where name = 'Hanifa Akter'), t, 'Turnover after check-out'
    from hotel.room_holds h join hotel.reservations r on r.id = h.reservation_id where r.status = 'checked_out' and r.departure = t - 1 order by h.room_id limit 3 on conflict do nothing;
  update hotel.rooms set cleaning_status = 'cleaning' where id in (select room_id from hotel.housekeeping_tasks where status = 'in_progress');
  update hotel.rooms set cleaning_status = 'dirty' where id in (select room_id from hotel.housekeeping_tasks where status = 'pending');
end $$;

update hotel.guest_requests set created_at = now() - random() * interval '3 days';
update hotel.food_orders set created_at = now() - random() * interval '1 day';
update hotel.service_orders set created_at = now() - random() * interval '2 days';

-- 5. Maintenance ---------------------------------------------------------------------------
insert into hotel.maintenance_requests(branch_id,title,detail,priority,status,reported_by,employee_id,cost,resolved_at)
select v.branch, v.title, v.detail, v.priority, v.status,
  coalesce((select id from hotel.profiles where role = 'admin' order by email limit 1),(select id from hotel.profiles order by email limit 1)),
  (select id from hotel.employees where name = v.who), v.cost, case when v.status = 'resolved' then now() - interval '2 days' end
from (values
  ('dhaka','Air conditioner not cooling','Room unit rattles and blows warm air.','high','in_progress','Karim Uddin',0),
  ('dhaka','Lobby lamp flickering','Replace the driver on the central chandelier.','normal','resolved','Sabbir Ahmed',3200),
  ('cox-bazar','Poolside tile cracked','Cracked tile near the shallow end, trip hazard.','urgent','assigned','Karim Uddin',0),
  ('sylhet','Leaking tap in guest bathroom','Slow drip under the basin.','low','open',null,0)
) as v(branch,title,detail,priority,status,who,cost);

-- 6. Suppliers, inventory, purchasing and expenses --------------------------------------------------
insert into hotel.suppliers(name,contact_name,phone,email,supplies) values
  ('Fresh Harvest Traders','Mahbub Alam','+880 1711 000 111','orders@freshharvest.test','Produce, rice, dairy'),
  ('CleanPro Supplies','Sadia Haque','+880 1811 222 333','sales@cleanpro.test','Detergents, linen care, paper goods'),
  ('Haven Furnishings','Zahid Hasan','+880 1911 444 555','hello@havenfurnish.test','Furniture, bedding, fixtures')
on conflict do nothing;
insert into hotel.inventory_items(branch_id,name,category,unit,quantity,reorder_level,supplier_id)
select v.branch, v.name, v.cat, v.unit, v.qty, v.reorder, (select id from hotel.suppliers where name = v.supplier)
from (values
  ('dhaka','Basmati rice','food','kg',18,25,'Fresh Harvest Traders'),('dhaka','Fresh milk','food','litre',60,30,'Fresh Harvest Traders'),
  ('dhaka','Floor cleaner','cleaning','bottle',14,20,'CleanPro Supplies'),('dhaka','Bath towels','linen','piece',220,120,'CleanPro Supplies'),
  ('cox-bazar','Bed sheets (queen)','linen','set',80,50,'Haven Furnishings'),('sylhet','Tea leaves','food','kg',35,15,'Fresh Harvest Traders')
) as v(branch,name,cat,unit,qty,reorder,supplier);
insert into hotel.purchase_requests(item_id,quantity,status) select id, 32, 'ordered' from hotel.inventory_items where name = 'Basmati rice';
insert into hotel.expenses(branch_id,category,amount,spent_on,note) values
  ('dhaka','utilities',86500,greatest(date_trunc('month',hotel.today())::date, hotel.today()-6),'Electricity and gas'),('dhaka','marketing',24000,greatest(date_trunc('month',hotel.today())::date, hotel.today()-10),'Social media campaign'),
  ('cox-bazar','utilities',64200,greatest(date_trunc('month',hotel.today())::date, hotel.today()-5),'Electricity and water'),('cox-bazar','rent',120000,greatest(date_trunc('month',hotel.today())::date, hotel.today()-14),'Beach access lease'),
  ('sylhet','supplies',18800,greatest(date_trunc('month',hotel.today())::date, hotel.today()-4),'Garden and grounds'),('sylhet','utilities',41300,greatest(date_trunc('month',hotel.today())::date, hotel.today()-7),'Electricity');
