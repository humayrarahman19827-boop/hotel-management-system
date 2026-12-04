create table hotel.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references hotel.profiles(id) on delete cascade,
  title text not null,
  body text not null default '',
  link text,
  read boolean not null default false,
  created_at timestamptz not null default now()
);
create index notifications_user on hotel.notifications(user_id, created_at desc);

create function hotel.notify_reservation() returns trigger language plpgsql security definer set search_path = '' as $$
declare note text := case when tg_op='INSERT' then 'Booking request received'
  else case new.status when 'confirmed' then 'Booking confirmed' when 'rejected' then 'Booking declined'
    when 'cancel_requested' then 'Cancellation requested' when 'cancelled' then 'Booking cancelled'
    when 'checked_in' then 'Welcome — you are checked in' when 'checked_out' then 'Thank you for staying with us' end end;
begin
  if note is not null and (tg_op='INSERT' or old.status is distinct from new.status) then
    insert into hotel.notifications(user_id,title,body,link) values(new.guest_id,note,'Booking '||new.code||', '||new.arrival||' to '||new.departure||'.','/account/stays/'||new.id);
  end if;
  return new;
end;
$$;
create trigger reservation_notify after insert or update of status on hotel.reservations for each row execute function hotel.notify_reservation();

create function hotel.notify_payment() returns trigger language plpgsql security definer set search_path = '' as $$
declare r hotel.reservations;
begin
  select * into r from hotel.reservations where id=new.reservation_id;
  insert into hotel.notifications(user_id,title,body,link) values(r.guest_id,
    case when new.kind='payment' then 'Payment received' else 'Refund issued' end,
    'BDT '||new.amount||' for booking '||r.code||'. Receipt '||new.receipt_no||'.','/account/stays/'||r.id);
  return new;
end;
$$;
create trigger payment_notify after insert on hotel.payments for each row execute function hotel.notify_payment();

create function hotel.notifications_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_user();
begin
  return jsonb_build_object('unread',(select count(*) from hotel.notifications where user_id=actor and not read),
    'items',(select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at desc),'[]') from (select * from hotel.notifications where user_id=actor order by created_at desc limit 50) n));
end;
$$;

create function hotel.notifications_read(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_user();
begin
  update hotel.notifications set read=true where user_id=actor and (p->>'id' is null or id::text=p->>'id');
  return hotel.notifications_list(p);
end;
$$;

create table hotel.feedback (
  id uuid primary key default gen_random_uuid(),
  reservation_id uuid not null references hotel.reservations(id),
  guest_id uuid not null references hotel.profiles(id),
  kind text not null check (kind in ('review','complaint')),
  rating int check (rating between 1 and 5),
  comment text not null check (length(trim(comment)) between 1 and 2000),
  status text not null default 'new' check (status in ('new','resolved')),
  reply text not null default '' check (length(reply) <= 1500),
  created_at timestamptz not null default now(),
  check (kind <> 'review' or rating is not null)
);
create unique index feedback_one_review on hotel.feedback(reservation_id) where kind='review';

create function hotel.feedback_create(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.guest_stay((p->>'id')::uuid);
declare kind text := p->>'kind';
declare saved hotel.feedback;
begin
  if kind='review' and r.status<>'checked_out' then raise exception 'Reviews open after check-out.'; end if;
  if kind='complaint' and r.status not in ('checked_in','checked_out') then raise exception 'Complaints open once you have checked in.'; end if;
  if kind not in ('review','complaint') then raise exception 'Choose a feedback type.'; end if;
  insert into hotel.feedback(reservation_id,guest_id,kind,rating,comment)
    values(r.id,r.guest_id,kind,nullif(p->>'rating','')::int,trim(coalesce(p->>'comment',''))) returning * into saved;
  return to_jsonb(saved);
end;
$$;

create function hotel.feedback_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_user();
declare staff boolean := coalesce((p->>'staff')::boolean,false);
begin
  if staff then perform hotel.require_role(array[]::text[]); end if;
  return (select coalesce(jsonb_agg(to_jsonb(f) || jsonb_build_object('booking',r.code,'branch',b.name,'guest',coalesce(nullif(g.name,''),g.email))
      order by f.created_at desc),'[]')
    from hotel.feedback f join hotel.reservations r on r.id=f.reservation_id join hotel.branches b on b.id=r.branch_id join hotel.profiles g on g.id=f.guest_id
    where (staff or f.guest_id=actor) and (p->>'id' is null or f.reservation_id::text=p->>'id'));
end;
$$;

create function hotel.feedback_reply(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare saved hotel.feedback;
begin
  perform hotel.require_role(array[]::text[]);
  update hotel.feedback set reply=left(coalesce(p->>'reply',''),1500),status='resolved' where id=(p->>'id')::uuid returning * into saved;
  if not found then raise exception 'Feedback unavailable.'; end if;
  return to_jsonb(saved);
end;
$$;

create function hotel.branch_ratings(p jsonb) returns jsonb language sql stable set search_path = '' as $$
  select coalesce(jsonb_object_agg(x.branch_id,jsonb_build_object('average',x.average,'count',x.count)),'{}') from (
    select r.branch_id, round(avg(f.rating),1) average, count(*) count from hotel.feedback f join hotel.reservations r on r.id=f.reservation_id
    where f.kind='review' group by r.branch_id) x;
$$;

create table hotel.expenses (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references hotel.branches(id),
  category text not null check (category in ('utilities','supplies','marketing','rent','other')),
  amount numeric(12,2) not null check (amount > 0),
  spent_on date not null default (now() at time zone 'Asia/Dhaka')::date,
  note text not null default '' check (length(note) <= 300)
);
insert into hotel.collections values ('expenses',array['branch_id','category','amount','spent_on','note'],false,false);

-- Branch-wise financial and operational report over a date range (inclusive).
create function hotel.report_summary(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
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
    cross join lateral (select coalesce(sum(e.salary),0)*month_count amount from hotel.employees e where e.branch_id=b.id and e.active) pay
    where b.active and (nullif(p->>'branch_id','') is null or b.id=p->>'branch_id')) x;
  select coalesce(jsonb_agg(m order by m->>'month'),'[]') into months from (
    select jsonb_build_object('month',to_char(d.month,'YYYY-MM'),
      'revenue',(select coalesce(sum(case when y.kind='payment' then y.amount else -y.amount end),0) from hotel.payments y join hotel.reservations r on r.id=y.reservation_id
        where date_trunc('month',y.created_at at time zone 'Asia/Dhaka')=d.month and (nullif(p->>'branch_id','') is null or r.branch_id=p->>'branch_id')),
      'costs',(select coalesce(sum(e.amount),0) from hotel.expenses e where date_trunc('month',e.spent_on)=d.month and (nullif(p->>'branch_id','') is null or e.branch_id=p->>'branch_id'))
        +(select coalesce(sum(m.cost),0) from hotel.maintenance_requests m where m.status='resolved' and date_trunc('month',m.resolved_at at time zone 'Asia/Dhaka')=d.month and (nullif(p->>'branch_id','') is null or m.branch_id=p->>'branch_id'))
        +(select coalesce(sum(q.cost),0) from hotel.purchase_requests q join hotel.inventory_items i on i.id=q.item_id where q.status='received' and date_trunc('month',q.received_at at time zone 'Asia/Dhaka')=d.month and (nullif(p->>'branch_id','') is null or i.branch_id=p->>'branch_id'))
        +(select coalesce(sum(e.salary),0) from hotel.employees e where e.active and (nullif(p->>'branch_id','') is null or e.branch_id=p->>'branch_id'))) m
    from generate_series(date_trunc('month',from_date),date_trunc('month',to_date),interval '1 month') d(month)) z;
  return jsonb_build_object('from',from_date,'to',to_date,'branches',result,'months',months,
    'totals',jsonb_build_object('reservations',(select coalesce(sum((x->>'reservations')::int),0) from jsonb_array_elements(result) x),
      'cancellations',(select coalesce(sum((x->>'cancellations')::int),0) from jsonb_array_elements(result) x),
      'revenue',(select coalesce(sum((x->>'revenue')::numeric),0) from jsonb_array_elements(result) x),
      'profit',(select coalesce(sum((x->>'profit')::numeric),0) from jsonb_array_elements(result) x),
      'occupancy',(select case when sum((x->>'available_nights')::numeric)=0 then 0 else round(100.0*sum((x->>'room_nights')::numeric)/sum((x->>'available_nights')::numeric),1) end from jsonb_array_elements(result) x)));
end;
$$;
insert into hotel.actions values ('notifications_list'),('notifications_read'),('feedback_create'),('feedback_list'),('feedback_reply'),('branch_ratings'),('report_summary');
