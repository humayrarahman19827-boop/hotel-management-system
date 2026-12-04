create table hotel.food_orders (
  id uuid primary key default gen_random_uuid(),
  reservation_id uuid not null references hotel.reservations(id),
  restaurant_id uuid not null references hotel.restaurants(id),
  room_id uuid not null references hotel.rooms(id),
  lines jsonb not null,
  total numeric(12,2) not null check (total>=0),
  note text not null default '',
  status text not null default 'submitted' check (status in ('submitted','accepted','preparing','out_for_delivery','delivered','declined')),
  created_at timestamptz not null default now()
);

create function hotel.food_order_create(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare
  r hotel.reservations := hotel.booking_locked(p);
  restaurant uuid := (p->>'restaurant_id')::uuid;
  room uuid := (p->>'room_id')::uuid;
  line_items jsonb;
  total_cost numeric;
  valid_count int;
  saved hotel.food_orders;
begin
  if r.guest_id <> hotel.require_user() or r.status <> 'checked_in' then
    raise exception 'Food delivery is available for checked-in guests only.' using errcode='42501';
  end if;
  if not exists(select 1 from hotel.room_holds where reservation_id=r.id and room_id=room and not released) then raise exception 'Choose a room on this reservation.'; end if;
  if not exists(select 1 from hotel.restaurants where id=restaurant and branch_id=r.branch_id and active) then raise exception 'Restaurant unavailable for this stay.'; end if;
  if jsonb_typeof(p->'items') is distinct from 'object' then raise exception 'Choose items from this restaurant.'; end if;
  select jsonb_agg(jsonb_build_object('name',m.name,'price',m.price,'quantity',l.value::int) order by m.name),sum(m.price*l.value::int),count(*)
    into line_items,total_cost,valid_count
    from jsonb_each_text(p->'items') l join hotel.menu_items m on m.id::text=l.key and m.restaurant_id=restaurant and m.active
    where l.value::int between 1 and 20;
  if valid_count=0 or valid_count>30 or valid_count<>(select count(*) from jsonb_object_keys(p->'items')) then raise exception 'Choose valid menu items and quantities (1–20 per item).'; end if;
  insert into hotel.food_orders(reservation_id,restaurant_id,room_id,lines,total,note)
  values(r.id,restaurant,room,line_items,total_cost,left(coalesce(p->>'note',''),500)) returning * into saved;
  return to_jsonb(saved);
end;
$$;

create function hotel.food_orders_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare staff boolean := coalesce((p->>'staff')::boolean,false);
declare actor uuid := hotel.require_user();
declare result jsonb;
begin
  if staff then perform hotel.require_role(array['restaurant']); end if;
  select coalesce(jsonb_agg(to_jsonb(o) || jsonb_build_object('restaurant',d.name,'room',rm.number,'booking',r.code) order by o.created_at desc),'[]')
    into result from hotel.food_orders o join hotel.reservations r on r.id=o.reservation_id join hotel.rooms rm on rm.id=o.room_id join hotel.restaurants d on d.id=o.restaurant_id
    where (case when staff then hotel.staff_scope(r.branch_id) else r.guest_id=actor end)
      and (p->>'id' is null or o.reservation_id::text=p->>'id');
  return result;
end;
$$;

create function hotel.food_order_update(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare o hotel.food_orders;
declare next_status text := p->>'status';
begin
  perform hotel.require_role(array['restaurant']);
  select * into o from hotel.food_orders where id=(p->>'id')::uuid for update;
  if not found then raise exception 'Food order unavailable.'; end if;
  perform hotel.require_scope((select branch_id from hotel.reservations where id=o.reservation_id));
  if not coalesce((o.status='submitted' and next_status in ('accepted','declined'))
    or (o.status='accepted' and next_status in ('preparing','declined'))
    or (o.status='preparing' and next_status='out_for_delivery')
    or (o.status='out_for_delivery' and next_status='delivered'),false) then raise exception 'Choose the next order status.'; end if;
  update hotel.food_orders set status=next_status where id=o.id returning * into o;
  return to_jsonb(o);
end;
$$;
insert into hotel.actions values ('food_order_create'),('food_orders_list'),('food_order_update');