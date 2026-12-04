create table hotel.reservations (
  id uuid primary key default gen_random_uuid(),
  request_id uuid unique not null,
  code text unique not null default ('RM-' || upper(replace(gen_random_uuid()::text,'-',''))),
  guest_id uuid not null references hotel.profiles(id),
  branch_id text not null references hotel.branches(id),
  arrival date not null,
  departure date not null,
  guests int not null check (guests between 1 and 12),
  status text not null default 'pending' check (status in ('pending','confirmed','rejected','cancel_requested','cancelled','checked_in','checked_out')),
  created_at timestamptz not null default now(),
  check (departure > arrival)
);
alter table hotel.room_holds add constraint room_holds_reservation_fk foreign key(reservation_id) references hotel.reservations(id) on delete cascade;
alter table hotel.room_holds add column nightly_rate numeric(10,2) not null default 0;
create index reservations_guest on hotel.reservations(guest_id);
create index reservations_branch on hotel.reservations(branch_id, arrival, departure);

create function hotel.staff_scope(property text) returns boolean language sql stable set search_path = '' as $$
  select exists(select 1 from hotel.profiles where id = auth.uid() and role = 'admin');
$$;

create function hotel.require_scope(property text) returns void language plpgsql stable set search_path = '' as $$
begin
  if not hotel.staff_scope(property) then raise exception 'You do not have access to this branch.' using errcode = '42501'; end if;
end;
$$;

create function hotel.reservation_json(r hotel.reservations) returns jsonb language sql stable set search_path = '' as $$
  select to_jsonb(r) || jsonb_build_object(
    'branch', b.name, 'guest', coalesce(nullif(g.name,''),g.email),
    'nights', r.departure-r.arrival,
    'room_total', coalesce((select sum(h.nightly_rate)*(r.departure-r.arrival) from hotel.room_holds h where h.reservation_id=r.id),0),
    'rooms', (select coalesce(jsonb_agg(jsonb_build_object('id',rm.id,'number',rm.number,'category',c.name,'nightly_rate',h.nightly_rate) order by rm.number),'[]')
      from hotel.room_holds h join hotel.rooms rm on rm.id=h.room_id join hotel.categories c on c.id=rm.category_id where h.reservation_id=r.id)
  ) from hotel.branches b join hotel.profiles g on g.id=r.guest_id where b.id=r.branch_id;
$$;

create function hotel.reserve_rooms(existing hotel.reservations, p jsonb) returns hotel.reservations
language plpgsql set search_path = '' as $$
declare
  start_date date := nullif(p->>'from','')::date;
  end_date date := nullif(p->>'to','')::date;
  property text := p->>'branch_id';
  occupancy int := coalesce((p->>'guests')::int, 1);
  rooms uuid[];
  selected_count int;
  selected_capacity int;

begin
  perform hotel.validate_dates(start_date,end_date);
  if occupancy not between 1 and 12 or jsonb_typeof(p->'room_ids') is distinct from 'array' then raise exception 'Choose rooms for your guests.'; end if;
  select array_agg(distinct id::uuid) into rooms from jsonb_array_elements_text(p->'room_ids') x(id);
  if coalesce(cardinality(rooms),0) not between 1 and 12 then raise exception 'Select between 1 and 12 rooms.'; end if;

  perform 1 from hotel.branches where id=property and active for update;
  if not found then raise exception 'Select an active branch.'; end if;
  perform 1 from hotel.rooms rm where rm.id=any(rooms) order by rm.id for update;
  select count(*),sum(c.capacity) into selected_count,selected_capacity
  from hotel.rooms rm join hotel.categories c on c.id=rm.category_id
  where rm.id=any(rooms) and rm.branch_id=property and rm.active and c.active
    and not exists(select 1 from hotel.room_holds h where h.room_id=rm.id and not h.released
      and h.arrival<end_date and h.departure>start_date and h.reservation_id is distinct from existing.id);
  if selected_count <> cardinality(rooms) then raise exception 'A selected room is no longer available. Search again.'; end if;
  if selected_capacity < occupancy then raise exception 'Select rooms with enough space for all guests.'; end if;

  if existing.id is null then
    insert into hotel.reservations(request_id,guest_id,branch_id,arrival,departure,guests)
    values (coalesce((p->>'request_id')::uuid,gen_random_uuid()),hotel.require_user(),property,start_date,end_date,occupancy)
    returning * into existing;
  else
    update hotel.reservations set arrival=start_date,departure=end_date,guests=occupancy,status='pending' where id=existing.id returning * into existing;
    delete from hotel.room_holds where reservation_id=existing.id;
  end if;

  insert into hotel.room_holds(room_id,reservation_id,arrival,departure,nightly_rate)
  select rm.id,existing.id,start_date,end_date,c.price from hotel.rooms rm join hotel.categories c on c.id=rm.category_id where rm.id=any(rooms);
  return existing;
end;
$$;

create function hotel.create_reservation(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare existing hotel.reservations;
declare actor uuid := hotel.require_user();
declare request_key uuid := (p->>'request_id')::uuid;
begin
  if request_key is not null then
    perform pg_advisory_xact_lock(hashtext(request_key::text));
    select * into existing from hotel.reservations where request_id=request_key and guest_id=actor;
    if found then return hotel.reservation_json(existing); end if;
  end if;
  existing := hotel.reserve_rooms(null::hotel.reservations,p);
  return hotel.reservation_json(existing);
end;
$$;

create function hotel.reservation_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_user();
declare staff boolean := coalesce((p->>'staff')::boolean,false);
declare result jsonb;
begin
  if staff then perform hotel.require_role(array['front_desk']); end if;
  select coalesce(jsonb_agg(hotel.reservation_json(r) order by r.created_at desc), '[]') into result
  from hotel.reservations r where (case when staff then hotel.staff_scope(r.branch_id) else r.guest_id=actor end)
    and (p->>'id' is null or r.id::text=p->>'id');
  return result;
end;
$$;

create function hotel.reservation_admin(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations;
declare decision text := p->>'decision';
begin
  perform hotel.require_role(array['front_desk']);
  select * into r from hotel.reservations where id=(p->>'id')::uuid for update;
  if not found then raise exception 'Reservation not found.'; end if;
  perform hotel.require_scope(r.branch_id);
  if r.status <> 'pending' or decision is null or decision not in ('confirmed','rejected') then raise exception 'This reservation cannot be changed to that status.'; end if;
  if decision='confirmed' and r.departure <= hotel.today() then raise exception 'These dates have already passed.'; end if;
  update hotel.reservations set status=decision where id=r.id returning * into r;
  if decision='rejected' then update hotel.room_holds set released=true where reservation_id=r.id; end if;
  return hotel.reservation_json(r);
end;
$$;
insert into hotel.actions values ('create_reservation'),('reservation_list'),('reservation_admin');