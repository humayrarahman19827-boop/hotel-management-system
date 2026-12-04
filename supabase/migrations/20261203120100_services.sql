create table hotel.services (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) between 1 and 100),
  description text not null default '',
  price numeric(10,2) not null check (price >= 0),
  active boolean not null default true
);
create table hotel.service_orders (
  id uuid primary key default gen_random_uuid(),
  reservation_id uuid not null references hotel.reservations(id),
  service_id uuid not null references hotel.services(id),
  name text not null,
  price numeric(10,2) not null,
  note text not null default '',
  status text not null default 'submitted' check(status in ('submitted','scheduled','completed','declined')),
  created_at timestamptz not null default now()
);
insert into hotel.collections values ('services',array['name','description','price','active'],true,true);
insert into hotel.services(name,description,price) values
  ('Laundry','One standard bag, washed and folded.',450),
  ('Transportation','Arrange a local hotel car pickup.',1200),
  ('Room service','An in-room setup or assistance request.',0);

create function hotel.service_order_create(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.booking_locked(p);
declare s hotel.services;
declare saved hotel.service_orders;
begin
  if r.guest_id <> hotel.require_user() then raise exception 'Reservation unavailable.' using errcode='42501'; end if;
  if r.status not in ('confirmed','checked_in') then raise exception 'A confirmed or active stay is required.'; end if;
  select * into s from hotel.services where id=(p->>'service_id')::uuid and active;
  if not found then raise exception 'Service unavailable.'; end if;
  insert into hotel.service_orders(reservation_id,service_id,name,price,note)
    values(r.id,s.id,s.name,s.price,left(coalesce(p->>'note',''),800)) returning * into saved;
  return to_jsonb(saved);
end;
$$;

create function hotel.service_orders_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare staff boolean := coalesce((p->>'staff')::boolean,false);
declare actor uuid := hotel.require_user();
declare result jsonb;
begin
  if staff then perform hotel.require_role(array['front_desk']); end if;
  select coalesce(jsonb_agg(to_jsonb(s) || jsonb_build_object('booking',r.code,'branch',b.name) order by s.created_at desc),'[]')
    into result from hotel.service_orders s join hotel.reservations r on r.id=s.reservation_id join hotel.branches b on b.id=r.branch_id
    where (case when staff then hotel.staff_scope(r.branch_id) else r.guest_id=actor end)
      and (p->>'id' is null or s.reservation_id::text=p->>'id');
  return result;
end;
$$;

create function hotel.service_order_update(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare s hotel.service_orders;
declare next_status text := p->>'status';
begin
  perform hotel.require_role(array['front_desk']);
  select * into s from hotel.service_orders where id=(p->>'id')::uuid for update;
  if not found then raise exception 'Service request unavailable.'; end if;
  perform hotel.require_scope((select branch_id from hotel.reservations where id=s.reservation_id));
  if not coalesce((s.status='submitted' and next_status in ('scheduled','declined'))
    or (s.status='scheduled' and next_status in ('completed','declined')),false) then raise exception 'Choose the next service status.'; end if;
  update hotel.service_orders set status=next_status where id=s.id returning * into s;
  return to_jsonb(s);
end;
$$;
insert into hotel.actions values ('service_order_create'),('service_orders_list'),('service_order_update');