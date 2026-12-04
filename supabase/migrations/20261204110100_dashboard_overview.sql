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
