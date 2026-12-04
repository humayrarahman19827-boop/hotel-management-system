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
