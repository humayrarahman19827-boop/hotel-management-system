-- ===== supabase/migrations/20261203000100_accounts.sql =====
create schema hotel;
revoke all on schema hotel from public;

create table hotel.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  name text not null default '',
  phone text not null default '',
  role text not null default 'guest' check (role in ('guest','admin','front_desk','restaurant','housekeeping','maintenance','employee'))
);

create function hotel.new_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into hotel.profiles(id, email, name)
  values (new.id, coalesce(new.email, ''), left(coalesce(new.raw_user_meta_data->>'name', ''), 100));
  return new;
end;
$$;

create trigger redmere_profile after insert on auth.users for each row execute function hotel.new_profile();
insert into hotel.profiles(id, email, name)
select id, coalesce(email, ''), left(coalesce(raw_user_meta_data->>'name', ''), 100) from auth.users
on conflict do nothing;

create function hotel.require_user() returns uuid language plpgsql stable set search_path = '' as $$
declare actor uuid := auth.uid();
begin
  if actor is null then raise exception 'Please sign in first.' using errcode = '42501'; end if;
  return actor;
end;
$$;

create function hotel.require_role(allowed text[]) returns uuid language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_user();
begin
  if not exists(select 1 from hotel.profiles where id = actor and (role = 'admin' or role = any(allowed))) then
    raise exception 'You do not have permission for this operation.' using errcode = '42501';
  end if;
  return actor;
end;
$$;

create function hotel.me(p jsonb) returns jsonb language sql stable set search_path = '' as $$
  select to_jsonb(profiles) from hotel.profiles where id = auth.uid();
$$;

create function hotel.save_profile(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare record hotel.profiles;
begin
  update hotel.profiles set name = left(trim(coalesce(p->>'name','')),100), phone = left(trim(coalesce(p->>'phone','')),40)
    where id = hotel.require_user() returning * into record;
  return to_jsonb(record);
end;
$$;

create table hotel.actions (name text primary key);
insert into hotel.actions values ('me'),('save_profile');

create function public.hotel_api(action text, payload jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  if not exists(select 1 from hotel.actions where name = action) then
    raise exception 'Unknown hotel operation.' using errcode = '22023';
  end if;
  execute format('select hotel.%I($1)', action) into result using coalesce(payload, '{}');
  return result;
end;
$$;

revoke all on function public.hotel_api(text,jsonb) from public;
grant execute on function public.hotel_api(text,jsonb) to anon, authenticated;
-- ===== supabase/migrations/20261203020100_branches.sql =====
create table hotel.branches (
  id text primary key check (id ~ '^[a-z0-9][a-z0-9-]{0,49}$'),
  name text not null check (length(trim(name)) between 1 and 120),
  city text not null check (length(trim(city)) between 1 and 100),
  address text not null,
  phone text not null default '',
  email text not null default '',
  description text not null default '',
  image text not null default '/images/lobby.webp' check (image ~ '^(/images/[a-z0-9.-]+|https://[^[:space:]]+)$'),
  active boolean not null default true
);

create table hotel.collections (
  resource text primary key,
  columns text[] not null,
  public_listing boolean not null default false,
  archive boolean not null default true
);

insert into hotel.collections values
  ('branches',array['id','name','city','address','phone','email','description','image','active'],true,true);

create function hotel.catalog(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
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
      from unnest(collection.columns) as allowed(c) where record_data ? c and (record_id is null or c <> 'id');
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

insert into hotel.actions values ('catalog');

insert into hotel.branches values
  ('dhaka','Redmere City House','Dhaka','Gulshan, Dhaka','','','A quiet address in the heart of the city.','/images/dhaka.webp',true),
  ('cox-bazar','Redmere Bay House','Cox’s Bazar','Kolatoli, Cox’s Bazar','','','Sea air, long afternoons, and the Bay of Bengal.','/images/bay.webp',true),
  ('sylhet','Redmere Tea Estate','Sylhet','Malnichara, Sylhet','','','Slow mornings above the tea gardens.','/images/sylhet.webp',true);

-- ===== supabase/migrations/20261203030100_rooms.sql =====
create table hotel.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) between 1 and 100),
  description text not null default '',
  capacity integer not null check (capacity between 1 and 12),
  price numeric(10,2) not null check (price >= 0),
  active boolean not null default true
);

create table hotel.rooms (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references hotel.branches(id),
  category_id uuid not null references hotel.categories(id),
  number text not null check (length(trim(number)) between 1 and 30),
  active boolean not null default true,
  unique(branch_id, number)
);

insert into hotel.collections values
  ('categories',array['name','description','capacity','price','active'],true,true),
  ('rooms',array['branch_id','category_id','number','active'],false,true);

insert into hotel.categories(id,name,description,capacity,price) values
  ('00000000-0000-4000-8000-000000000001','Courtyard room','A king bed, a reading chair, and a view of the courtyard.',2,6300),
  ('00000000-0000-4000-8000-000000000002','Garden suite','A separate sitting area and room for up to three guests.',3,9200),
  ('00000000-0000-4000-8000-000000000003','Family residence','Two sleeping areas, a bright sitting room, and space for the family.',5,13500);

insert into hotel.rooms(branch_id,category_id,number)
select b.id, x.category_id::uuid, x.number from hotel.branches b cross join (values
 ('00000000-0000-4000-8000-000000000001','101'), ('00000000-0000-4000-8000-000000000001','102'),
 ('00000000-0000-4000-8000-000000000002','201'), ('00000000-0000-4000-8000-000000000003','301')
) x(category_id,number);

-- ===== supabase/migrations/20261203040100_facilities.sql =====
create table hotel.facilities (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) between 1 and 100),
  description text not null default '',
  active boolean not null default true
);

alter table hotel.categories add column facility_ids uuid[] not null default '{}';

create function hotel.check_facilities() returns trigger language plpgsql set search_path = '' as $$
begin
  if exists(select 1 from unnest(new.facility_ids) x where not exists(select 1 from hotel.facilities where id = x)) then
    raise exception 'Select existing facilities.';
  end if;
  return new;
end;
$$;
create trigger category_facilities before insert or update of facility_ids on hotel.categories for each row execute function hotel.check_facilities();

insert into hotel.collections values ('facilities',array['name','description','active'],true,true);
update hotel.collections set columns = columns || 'facility_ids'::text where resource = 'categories';

insert into hotel.facilities(name,description) values
  ('Wi-Fi','Wireless internet'),('Air conditioning','In-room climate control'),
  ('Television','Flat-screen television'),('Attached bathroom','Private bathroom');
update hotel.categories set facility_ids = (select array_agg(id) from hotel.facilities);
-- ===== supabase/migrations/20261203050100_availability.sql =====
create table hotel.room_holds (
  room_id uuid not null references hotel.rooms(id),
  reservation_id uuid not null,
  arrival date not null,
  departure date not null,
  released boolean not null default false,
  primary key (room_id,reservation_id),
  check (departure > arrival)
);
create index room_holds_dates on hotel.room_holds(room_id,arrival,departure) where not released;

create function hotel.today() returns date language sql stable set search_path = '' as $$
  select (now() at time zone 'Asia/Dhaka')::date;
$$;

create function hotel.validate_dates(arrival date, departure date) returns void language plpgsql stable set search_path = '' as $$
begin
  if arrival is null or departure is null or arrival < hotel.today() or departure <= arrival or departure-arrival > 90 then
    raise exception 'Choose valid dates for a stay of up to 90 nights.';
  end if;
end;
$$;

create function hotel.editable_hold(p jsonb) returns uuid language sql stable set search_path = '' as $$
  select null::uuid;
$$;

create function hotel.availability(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare
  arrival_date date := nullif(p->>'from','')::date;
  departure_date date := nullif(p->>'to','')::date;
  ignored uuid := hotel.editable_hold(p);
  result jsonb;
begin
  if arrival_date is not null or departure_date is not null then perform hotel.validate_dates(arrival_date,departure_date); end if;
  if coalesce(nullif(p->>'budget','')::numeric,0) < 0 or coalesce(nullif(p->>'capacity','')::int,1) not between 1 and 12 then
    raise exception 'Choose a valid budget and room capacity.';
  end if;
  select coalesce(jsonb_agg(to_jsonb(matches) order by price,branch_id,category), '[]') into result from (
    select
      b.id branch_id, b.name branch, b.city, b.address, b.phone, b.email,
      c.id category_id, c.name category, c.description, c.capacity, c.price, b.image,
      array_agg(r.id order by r.number) room_ids,
      array(select name from hotel.facilities f where f.id = any(c.facility_ids) and f.active order by name) facilities
    from hotel.rooms r join hotel.branches b on b.id = r.branch_id join hotel.categories c on c.id = r.category_id
    where r.active and b.active and c.active
      and (nullif(p->>'location','') is null or b.id = p->>'location' or lower(b.city) = lower(p->>'location'))
      and (nullif(p->>'category','') is null or c.id::text = p->>'category')
      and (nullif(p->>'budget','') is null or c.price <= (p->>'budget')::numeric)
      and c.capacity >= coalesce(nullif(p->>'capacity','')::int,1)
      and (arrival_date is null or not exists(
        select 1 from hotel.room_holds h where h.room_id = r.id and not h.released
          and h.arrival < departure_date and arrival_date < h.departure
          and h.reservation_id is distinct from ignored))
    group by b.id,c.id
  ) matches;
  return result;
end;
$$;
insert into hotel.actions values ('availability');
-- ===== supabase/migrations/20261203060100_reservations.sql =====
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
-- ===== supabase/migrations/20261203070100_booking_changes.sql =====
alter table hotel.reservations add column status_before_cancel text;

create or replace function hotel.editable_hold(p jsonb) returns uuid language sql stable set search_path = '' as $$
  select id from hotel.reservations where id::text=p->>'edit' and guest_id=auth.uid()
    and status in ('pending','confirmed') and arrival > hotel.today();
$$;

create function hotel.booking_locked(p jsonb) returns hotel.reservations language plpgsql set search_path = '' as $$
declare r hotel.reservations;
begin
  select * into r from hotel.reservations where id=(p->>'id')::uuid for update;
  if not found then raise exception 'Reservation not found.'; end if;
  return r;
end;
$$;

create function hotel.modify_reservation(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.booking_locked(p);
begin
  if r.guest_id <> hotel.require_user() then raise exception 'This reservation belongs to another guest.' using errcode='42501'; end if;
  if r.status not in ('pending','confirmed') or r.arrival <= hotel.today() then raise exception 'This stay can no longer be modified.'; end if;
  if r.branch_id is distinct from p->>'branch_id' then raise exception 'Choose rooms at the reservation’s original branch.'; end if;
  r := hotel.reserve_rooms(r,p);
  return hotel.reservation_json(r);
end;
$$;

create function hotel.cancel_reservation(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.booking_locked(p);
declare next_status text;
declare decision text := p->>'decision';
begin
  if coalesce((p->>'review')::boolean,false) then
    perform hotel.require_role(array['front_desk']);
    perform hotel.require_scope(r.branch_id);
    if r.status <> 'cancel_requested' or decision is null or decision not in ('approve','decline') then raise exception 'A cancellation request is required.'; end if;
    next_status := case when decision='approve' then 'cancelled' else r.status_before_cancel end;
  else
    if r.guest_id <> hotel.require_user() then raise exception 'This reservation belongs to another guest.' using errcode='42501'; end if;
    if r.status not in ('pending','confirmed') or r.departure <= hotel.today() then raise exception 'This reservation cannot be cancelled here.'; end if;
    next_status := case when r.status='pending' or r.arrival-hotel.today() >= 2 then 'cancelled' else 'cancel_requested' end;
  end if;

  update hotel.reservations set status=next_status,
    status_before_cancel=case when next_status='cancel_requested' then r.status else null end
    where id=r.id returning * into r;
  if next_status='cancelled' then update hotel.room_holds set released=true where reservation_id=r.id; end if;
  return hotel.reservation_json(r);
end;
$$;
insert into hotel.actions values ('modify_reservation'),('cancel_reservation');
-- ===== supabase/migrations/20261203080100_check_in.sql =====
alter table hotel.reservations add column checked_in_at timestamptz, add column checked_out_at timestamptz;
create function hotel.record_stay(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.booking_locked(p);
declare event text := p->>'event';
begin
  perform hotel.require_role(array['front_desk']);
  perform hotel.require_scope(r.branch_id);
  if event='check_in' and r.status='confirmed' and hotel.today()>=r.arrival and hotel.today()<r.departure then
    update hotel.reservations set status='checked_in',checked_in_at=now() where id=r.id returning * into r;
  elsif event='check_out' and r.status='checked_in' and r.checked_in_at is not null then
    update hotel.reservations set status='checked_out',checked_out_at=now() where id=r.id returning * into r;
    update hotel.room_holds set released=true where reservation_id=r.id;
  else
    raise exception 'Verify the reservation status and check-in dates before continuing.';
  end if;
  return hotel.reservation_json(r);
end;
$$;
insert into hotel.actions values ('record_stay');
-- ===== supabase/migrations/20261203090100_guest_requests.sql =====
create table hotel.guest_requests (
  id uuid primary key default gen_random_uuid(),
  reservation_id uuid not null references hotel.reservations(id),
  kind text not null check (kind in ('extra_bed','room_preference','airport_pickup','special_assistance','lost_item','found_item')),
  detail text not null check (length(trim(detail)) between 1 and 1500),
  status text not null default 'submitted' check (status in ('submitted','in_progress','completed','declined')),
  staff_note text not null default '',
  created_at timestamptz not null default now()
);

create function hotel.guest_stay(stay_id uuid) returns hotel.reservations language plpgsql stable set search_path = '' as $$
declare r hotel.reservations;
begin
  select * into r from hotel.reservations where id=stay_id and guest_id=hotel.require_user();
  if not found then raise exception 'Reservation unavailable.' using errcode='42501'; end if;
  return r;
end;
$$;

create function hotel.request_create(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.guest_stay((p->>'id')::uuid);
declare kind text := p->>'kind';
declare created hotel.guest_requests;
begin
  if r.status not in ('pending','confirmed','checked_in')
    and not (r.status='checked_out' and kind in ('lost_item','found_item')) then
    raise exception 'This request is unavailable for the reservation status.';
  end if;
  insert into hotel.guest_requests(reservation_id,kind,detail) values (r.id,kind,trim(p->>'detail')) returning * into created;
  return to_jsonb(created);
end;
$$;

create function hotel.requests_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare staff boolean := coalesce((p->>'staff')::boolean,false);
declare actor uuid := hotel.require_user();
declare result jsonb;
begin
  if staff then perform hotel.require_role(array['front_desk']); end if;
  select coalesce(jsonb_agg(to_jsonb(q) || jsonb_build_object('booking',r.code,'branch',b.name) order by q.created_at desc),'[]')
  into result from hotel.guest_requests q join hotel.reservations r on r.id=q.reservation_id join hotel.branches b on b.id=r.branch_id
  where (case when staff then hotel.staff_scope(r.branch_id) else actor=r.guest_id end)
    and (p->>'id' is null or q.reservation_id::text=p->>'id');
  return result;
end;
$$;

create function hotel.request_update(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare q hotel.guest_requests;
declare next_status text := p->>'status';
begin
  perform hotel.require_role(array['front_desk']);
  select * into q from hotel.guest_requests where id=(p->>'id')::uuid for update;
  if not found then raise exception 'Request unavailable.'; end if;
  perform hotel.require_scope((select branch_id from hotel.reservations where id=q.reservation_id));
  if q.status not in ('submitted','in_progress') or next_status is null or next_status not in ('in_progress','completed','declined') then
    raise exception 'Choose a valid request status.';
  end if;
  update hotel.guest_requests set status=next_status, staff_note=left(coalesce(p->>'staff_note',''),1500) where id=q.id returning * into q;
  return to_jsonb(q);
end;
$$;
insert into hotel.actions values ('request_create'),('requests_list'),('request_update');
-- ===== supabase/migrations/20261203100100_dining.sql =====
create table hotel.restaurants (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references hotel.branches(id),
  name text not null check (length(trim(name)) between 1 and 100),
  description text not null default '',
  hours text not null default '',
  active boolean not null default true
);
create table hotel.menu_items (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references hotel.restaurants(id),
  name text not null check (length(trim(name)) between 1 and 100),
  description text not null default '',
  price numeric(10,2) not null check (price>=0),
  active boolean not null default true
);
insert into hotel.collections values
  ('restaurants',array['branch_id','name','description','hours','active'],false,true),
  ('menu_items',array['restaurant_id','name','description','price','active'],false,true);

create function hotel.dining_menu(p jsonb) returns jsonb language sql stable set search_path = '' as $$
  select coalesce(jsonb_agg(to_jsonb(r) || jsonb_build_object('branch',b.name,'city',b.city,'items',
    (select coalesce(jsonb_agg(to_jsonb(m) order by m.name),'[]') from hotel.menu_items m where m.restaurant_id=r.id and m.active)) order by r.name),'[]')
  from hotel.restaurants r join hotel.branches b on b.id=r.branch_id where r.active and b.active
    and (p->>'branch_id' is null or b.id=p->>'branch_id');
$$;
insert into hotel.actions values ('dining_menu');

insert into hotel.restaurants(branch_id,name,description,hours) values
  ('dhaka','The Courtyard Table','Seasonal plates from the city and beyond.','07:00–22:00'),
  ('cox-bazar','Salt & Palm','Seafood and market vegetables from the coast.','07:00–22:00'),
  ('sylhet','The Tea Room','Sylheti cooking and fresh tea from the hills.','07:00–21:00');
insert into hotel.menu_items(restaurant_id,name,description,price)
select r.id,dish.name,dish.description,dish.price from hotel.restaurants r cross join (values
  ('Garden breakfast','Seasonal fruit, eggs, and warm toast.',580),
  ('Chicken bhuna','Slow-cooked chicken, steamed rice, and cucumber salad.',750),
  ('Black tea','Loose-leaf tea from Sylhet.',160)
) dish(name,description,price);
-- ===== supabase/migrations/20261203110100_food_orders.sql =====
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
-- ===== supabase/migrations/20261203120100_services.sql =====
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
-- ===== supabase/migrations/20261203130100_stayra_brand.sql =====
-- The hotel group is now called Nestora.
update hotel.branches set name = replace(name, 'Redmere', 'Nestora') where name like 'Redmere%';

-- ===== supabase/migrations/20261203140100_nestora_brand.sql =====
-- The hotel group is now called Nestora.
update hotel.branches set name = replace(name, 'Stayra', 'Nestora') where name like 'Stayra%';

-- ===== supabase/migrations/20261204010100_billing.sql =====
create table hotel.payments (
  id uuid primary key default gen_random_uuid(),
  reservation_id uuid not null references hotel.reservations(id),
  kind text not null check (kind in ('payment','refund')),
  amount numeric(12,2) not null check (amount > 0),
  method text not null check (method in ('card','cash','bank_transfer')),
  receipt_no text not null unique default ('RC-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,10))),
  note text not null default '',
  created_by uuid not null references hotel.profiles(id),
  created_at timestamptz not null default now()
);
create index payments_reservation on hotel.payments(reservation_id);

-- Replaced by the membership & offers feature; billing applies whatever discount it returns.
create function hotel.discount_for(r hotel.reservations, subtotal numeric) returns numeric
language plpgsql stable set search_path = '' as $$
begin
  return 0;
end;
$$;

create function hotel.is_front_office(actor uuid) returns boolean language sql stable set search_path = '' as $$
  select exists(select 1 from hotel.profiles where id = actor and role in ('admin','front_desk'));
$$;

create function hotel.bill_json(r hotel.reservations) returns jsonb language plpgsql stable set search_path = '' as $$
declare rooms numeric; food numeric; svc numeric; sub numeric; disc numeric; total numeric; paid numeric; refunded numeric;
begin
  select coalesce(sum(h.nightly_rate),0)*(r.departure-r.arrival) into rooms from hotel.room_holds h where h.reservation_id=r.id;
  select coalesce(sum(f.total),0) into food from hotel.food_orders f where f.reservation_id=r.id and f.status<>'declined';
  select coalesce(sum(s.price),0) into svc from hotel.service_orders s where s.reservation_id=r.id and s.status<>'declined';
  sub := round(rooms+food+svc,2);
  disc := round(least(greatest(hotel.discount_for(r,sub),0),sub),2);
  total := sub-disc;
  select coalesce(sum(y.amount) filter (where y.kind='payment'),0), coalesce(sum(y.amount) filter (where y.kind='refund'),0)
    into paid, refunded from hotel.payments y where y.reservation_id=r.id;
  return jsonb_build_object('reservation_id',r.id,'code',r.code,'status',r.status,'rooms',rooms,'food',food,'services',svc,
    'subtotal',sub,'discount',disc,'total',total,'paid',paid,'refunded',refunded,'balance',total-(paid-refunded),
    'payments',(select coalesce(jsonb_agg(to_jsonb(p) order by p.created_at),'[]') from hotel.payments p where p.reservation_id=r.id));
end;
$$;

create function hotel.bill_reservation(p jsonb, lock_row boolean default false) returns hotel.reservations
language plpgsql set search_path = '' as $$
declare r hotel.reservations; actor uuid := hotel.require_user();
begin
  if lock_row then select * into r from hotel.reservations where id=(p->>'id')::uuid for update;
  else select * into r from hotel.reservations where id=(p->>'id')::uuid; end if;
  if not found or (r.guest_id <> actor and not hotel.is_front_office(actor)) then
    raise exception 'Reservation unavailable.' using errcode='42501';
  end if;
  return r;
end;
$$;

create function hotel.bill_get(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
begin return hotel.bill_json(hotel.bill_reservation(p)); end;
$$;

create function hotel.payment_create(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.bill_reservation(p,true);
declare actor uuid := hotel.require_user();
declare staff boolean := hotel.is_front_office(actor);
declare amount numeric := round(coalesce((p->>'amount')::numeric,0),2);
declare method text := coalesce(p->>'method','card');
declare due numeric := (hotel.bill_json(r)->>'balance')::numeric;
declare saved hotel.payments;
begin
  if r.status not in ('confirmed','checked_in','checked_out') then raise exception 'Payment opens once the reservation is confirmed.'; end if;
  if method not in ('card','bank_transfer') and not (staff and method='cash') then raise exception 'Choose a payment method.'; end if;
  if amount <= 0 or amount > due then raise exception 'Enter an amount between 0.01 and the balance due.'; end if;
  insert into hotel.payments(reservation_id,kind,amount,method,note,created_by)
    values(r.id,'payment',amount,method,left(coalesce(p->>'note',''),300),actor) returning * into saved;
  return to_jsonb(saved);
end;
$$;

create function hotel.refund_create(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_role(array['front_desk']);
declare r hotel.reservations := hotel.bill_reservation(p,true);
declare amount numeric := round(coalesce((p->>'amount')::numeric,0),2);
declare bill jsonb := hotel.bill_json(r);
declare saved hotel.payments;
begin
  if amount <= 0 or amount > (bill->>'paid')::numeric-(bill->>'refunded')::numeric then raise exception 'Refund cannot exceed the amount paid.'; end if;
  insert into hotel.payments(reservation_id,kind,amount,method,note,created_by)
    values(r.id,'refund',amount,coalesce(nullif(p->>'method',''),'bank_transfer'),left(coalesce(p->>'note',''),300),actor) returning * into saved;
  return to_jsonb(saved);
end;
$$;

create function hotel.receipt_get(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare pay hotel.payments; r hotel.reservations;
begin
  select * into pay from hotel.payments where id=(p->>'id')::uuid;
  if not found then raise exception 'Receipt unavailable.' using errcode='42501'; end if;
  r := hotel.bill_reservation(jsonb_build_object('id',pay.reservation_id));
  return jsonb_build_object('payment',to_jsonb(pay),'booking',r.code,'branch',(select name from hotel.branches where id=r.branch_id),
    'guest',(select coalesce(nullif(name,''),email) from hotel.profiles where id=r.guest_id),'bill',hotel.bill_json(r));
end;
$$;

create function hotel.payments_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_role(array['front_desk']);
begin
  return (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]') from (
    select pay.*, r.code booking, b.name branch from hotel.payments pay join hotel.reservations r on r.id=pay.reservation_id
      join hotel.branches b on b.id=r.branch_id order by pay.created_at desc limit 200) x);
end;
$$;
insert into hotel.actions values ('bill_get'),('payment_create'),('refund_create'),('receipt_get'),('payments_list');

-- ===== supabase/migrations/20261204020100_employees.sql =====
create table hotel.departments (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) between 1 and 100),
  role text not null default 'employee' check (role in ('front_desk','restaurant','housekeeping','maintenance','employee')),
  description text not null default '',
  active boolean not null default true
);

create table hotel.employees (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid unique references hotel.profiles(id) on delete set null,
  name text not null check (length(trim(name)) between 1 and 120),
  email text not null check (email ~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'),
  branch_id text not null references hotel.branches(id),
  department_id uuid not null references hotel.departments(id),
  designation text not null default '' check (length(designation) <= 100),
  salary numeric(12,2) not null default 0 check (salary >= 0),
  hired_on date not null default (now() at time zone 'Asia/Dhaka')::date,
  active boolean not null default true
);
create index employees_branch on hotel.employees(branch_id);

-- Link an employee record to the matching sign-in account, and give that account the department's portal role.
create function hotel.employee_sync() returns trigger language plpgsql security definer set search_path = '' as $$
declare dept_role text;
begin
  new.email := lower(trim(new.email));
  new.profile_id := (select id from hotel.profiles where lower(email)=new.email);
  return new;
end;
$$;
create trigger employee_link before insert or update of email on hotel.employees for each row execute function hotel.employee_sync();

create function hotel.employee_role() returns trigger language plpgsql security definer set search_path = '' as $$
declare dept_role text := (select role from hotel.departments where id=new.department_id);
begin
  if new.profile_id is not null then
    update hotel.profiles set role=case when new.active then dept_role else 'guest' end where id=new.profile_id and role<>'admin';
  end if;
  if tg_op='UPDATE' then
    if old.profile_id is not null and old.profile_id is distinct from new.profile_id then
      update hotel.profiles set role='guest' where id=old.profile_id and role<>'admin';
    end if;
  end if;
  return new;
end;
$$;
create trigger employee_access after insert or update on hotel.employees for each row execute function hotel.employee_role();

create function hotel.my_employee() returns uuid language sql stable security definer set search_path = '' as $$
  select id from hotel.employees where profile_id=auth.uid() and active;
$$;

insert into hotel.collections values
  ('departments',array['name','role','description','active'],false,true),
  ('employees',array['name','email','branch_id','department_id','designation','salary','hired_on','active'],false,true);
insert into hotel.departments(name,role,description) values
  ('Front office','front_desk','Reservations, check-in and guest services.'),
  ('Housekeeping','housekeeping','Room cleaning and turnover.'),
  ('Maintenance','maintenance','Repairs and equipment care.'),
  ('Food and beverage','restaurant','Restaurants and in-room dining.'),
  ('Administration','employee','Management and back office.');

-- ===== supabase/migrations/20261204030100_attendance.sql =====
create table hotel.shifts (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references hotel.employees(id) on delete cascade,
  shift_date date not null,
  starts time not null,
  ends time not null,
  note text not null default '' check (length(note) <= 300),
  check (starts <> ends),
  unique(employee_id, shift_date, starts)
);
create table hotel.attendance (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references hotel.employees(id) on delete cascade,
  work_date date not null,
  status text not null check (status in ('present','late','absent','leave')),
  clock_in time,
  clock_out time,
  note text not null default '' check (length(note) <= 300),
  unique(employee_id, work_date)
);
insert into hotel.collections values
  ('shifts',array['employee_id','shift_date','starts','ends','note'],false,false),
  ('attendance',array['employee_id','work_date','status','clock_in','clock_out','note'],false,false);

create function hotel.my_schedule(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare me uuid := hotel.my_employee();
begin
  perform hotel.require_user();
  if me is null then return jsonb_build_object('employee',null,'shifts','[]'::jsonb,'attendance','[]'::jsonb); end if;
  return jsonb_build_object(
    'employee',(select jsonb_build_object('name',e.name,'designation',e.designation,'branch',b.name,'department',d.name)
      from hotel.employees e join hotel.branches b on b.id=e.branch_id join hotel.departments d on d.id=e.department_id where e.id=me),
    'shifts',(select coalesce(jsonb_agg(to_jsonb(s) order by s.shift_date,s.starts),'[]') from hotel.shifts s where s.employee_id=me and s.shift_date>=hotel.today()),
    'attendance',(select coalesce(jsonb_agg(to_jsonb(a) order by a.work_date desc),'[]') from hotel.attendance a where a.employee_id=me and a.work_date>=hotel.today()-30));
end;
$$;
insert into hotel.actions values ('my_schedule');

-- ===== supabase/migrations/20261204040100_housekeeping.sql =====
alter table hotel.rooms add column cleaning_status text not null default 'clean' check (cleaning_status in ('clean','dirty','cleaning'));

create table hotel.housekeeping_tasks (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references hotel.rooms(id),
  employee_id uuid references hotel.employees(id) on delete set null,
  due_on date not null default (now() at time zone 'Asia/Dhaka')::date,
  status text not null default 'pending' check (status in ('pending','in_progress','done')),
  note text not null default '' check (length(note) <= 500),
  created_at timestamptz not null default now(),
  completed_at timestamptz
);
create unique index housekeeping_one_open_task on hotel.housekeeping_tasks(room_id) where status <> 'done';

-- A checked-out room is dirty and gets a cleaning task automatically.
create function hotel.checkout_cleaning() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status='checked_out' and old.status is distinct from 'checked_out' then
    update hotel.rooms set cleaning_status='dirty' where id in (select room_id from hotel.room_holds where reservation_id=new.id);
    insert into hotel.housekeeping_tasks(room_id,note) select room_id,'Turnover after check-out '||new.code from hotel.room_holds where reservation_id=new.id
      on conflict do nothing;
  end if;
  return new;
end;
$$;
create trigger checkout_cleaning after update of status on hotel.reservations for each row execute function hotel.checkout_cleaning();

create function hotel.hk_tasks(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_role(array['housekeeping']);
declare admin boolean := exists(select 1 from hotel.profiles where id=actor and role='admin');
begin
  return (select coalesce(jsonb_agg(to_jsonb(t) || jsonb_build_object('room',r.number,'branch',b.name,'room_status',r.cleaning_status,
      'assignee',e.name) order by t.due_on,r.number),'[]')
    from hotel.housekeeping_tasks t join hotel.rooms r on r.id=t.room_id join hotel.branches b on b.id=r.branch_id
    left join hotel.employees e on e.id=t.employee_id
    where (admin or t.employee_id=hotel.my_employee()) and (t.status<>'done' or t.completed_at > now()-interval '2 days'));
end;
$$;

create function hotel.hk_task_save(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_role(array['housekeeping']);
declare admin boolean := exists(select 1 from hotel.profiles where id=actor and role='admin');
declare assignee uuid := case when admin then nullif(p->>'employee_id','')::uuid else hotel.my_employee() end;
declare saved hotel.housekeeping_tasks;
begin
  if assignee is not null and not exists(select 1 from hotel.employees e join hotel.departments d on d.id=e.department_id
    where e.id=assignee and e.active and d.role='housekeeping') then raise exception 'Choose a housekeeping employee.'; end if;
  if p->>'id' is null then
    insert into hotel.housekeeping_tasks(room_id,employee_id,due_on,note)
      values((p->>'room_id')::uuid,assignee,coalesce(nullif(p->>'due_on','')::date,hotel.today()),left(coalesce(p->>'note',''),500)) returning * into saved;
    update hotel.rooms set cleaning_status='dirty' where id=saved.room_id and cleaning_status='clean';
  else
    update hotel.housekeeping_tasks set due_on=coalesce(nullif(p->>'due_on','')::date,due_on), note=left(coalesce(p->>'note',note),500),
      employee_id=case when admin then assignee else employee_id end
      where id=(p->>'id')::uuid and status<>'done' and (admin or employee_id=assignee) returning * into saved;
    if not found then raise exception 'Cleaning task unavailable.'; end if;
  end if;
  return to_jsonb(saved);
end;
$$;

create function hotel.hk_task_update(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_role(array['housekeeping']);
declare admin boolean := exists(select 1 from hotel.profiles where id=actor and role='admin');
declare t hotel.housekeeping_tasks;
declare next_status text := p->>'status';
begin
  select * into t from hotel.housekeeping_tasks where id=(p->>'id')::uuid for update;
  if not found or not (admin or t.employee_id=hotel.my_employee()) then raise exception 'Cleaning task unavailable.' using errcode='42501'; end if;
  if not coalesce((t.status='pending' and next_status='in_progress') or (t.status='in_progress' and next_status='done'),false) then
    raise exception 'Choose the next cleaning status.';
  end if;
  update hotel.housekeeping_tasks set status=next_status, completed_at=case when next_status='done' then now() end where id=t.id returning * into t;
  update hotel.rooms set cleaning_status=case when next_status='done' then 'clean' else 'cleaning' end where id=t.room_id;
  return to_jsonb(t);
end;
$$;
insert into hotel.actions values ('hk_tasks'),('hk_task_save'),('hk_task_update');

-- ===== supabase/migrations/20261204050100_maintenance.sql =====
create function hotel.require_staff() returns uuid language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_user();
begin
  if not exists(select 1 from hotel.profiles where id=actor and role<>'guest') then
    raise exception 'You do not have permission for this operation.' using errcode='42501';
  end if;
  return actor;
end;
$$;

create table hotel.maintenance_requests (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references hotel.branches(id),
  room_id uuid references hotel.rooms(id),
  title text not null check (length(trim(title)) between 1 and 150),
  detail text not null default '' check (length(detail) <= 1500),
  priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  status text not null default 'open' check (status in ('open','assigned','in_progress','resolved')),
  reported_by uuid not null references hotel.profiles(id),
  employee_id uuid references hotel.employees(id) on delete set null,
  cost numeric(12,2) not null default 0 check (cost >= 0),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);

create function hotel.maint_report(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_staff();
declare saved hotel.maintenance_requests;
declare room uuid := nullif(p->>'room_id','')::uuid;
declare property text := p->>'branch_id';
begin
  if room is not null then property := (select branch_id from hotel.rooms where id=room); end if;
  insert into hotel.maintenance_requests(branch_id,room_id,title,detail,priority,reported_by)
    values(property,room,trim(coalesce(p->>'title','')),left(coalesce(p->>'detail',''),1500),coalesce(nullif(p->>'priority',''),'normal'),actor) returning * into saved;
  return to_jsonb(saved);
end;
$$;

create function hotel.maint_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_staff();
declare my_role text := (select pr.role from hotel.profiles pr where pr.id=actor);
begin
  return (select coalesce(jsonb_agg(to_jsonb(m) || jsonb_build_object('branch',b.name,'room',r.number,'assignee',e.name,'reporter',coalesce(nullif(g.name,''),g.email))
      order by (m.status='resolved'),m.created_at desc),'[]')
    from hotel.maintenance_requests m join hotel.branches b on b.id=m.branch_id left join hotel.rooms r on r.id=m.room_id
      left join hotel.employees e on e.id=m.employee_id join hotel.profiles g on g.id=m.reported_by
    where my_role='admin' or m.reported_by=actor or m.employee_id=hotel.my_employee());
end;
$$;

create function hotel.maint_assign(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare m hotel.maintenance_requests;
begin
  perform hotel.require_role(array[]::text[]);
  if not exists(select 1 from hotel.employees e join hotel.departments d on d.id=e.department_id
    where e.id=(p->>'employee_id')::uuid and e.active and d.role='maintenance') then raise exception 'Choose a maintenance employee.'; end if;
  update hotel.maintenance_requests set employee_id=(p->>'employee_id')::uuid, status='assigned'
    where id=(p->>'id')::uuid and status in ('open','assigned') returning * into m;
  if not found then raise exception 'This request cannot be assigned.'; end if;
  return to_jsonb(m);
end;
$$;

create function hotel.maint_update(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_staff();
declare admin boolean := exists(select 1 from hotel.profiles where id=actor and role='admin');
declare m hotel.maintenance_requests;
declare next_status text := p->>'status';
declare repair_cost numeric := coalesce(nullif(p->>'cost','')::numeric,0);
begin
  select * into m from hotel.maintenance_requests where id=(p->>'id')::uuid for update;
  if not found or not (admin or m.employee_id=hotel.my_employee()) then raise exception 'Maintenance request unavailable.' using errcode='42501'; end if;
  if repair_cost < 0 then raise exception 'Repair cost cannot be negative.'; end if;
  if not coalesce((m.status='assigned' and next_status='in_progress') or (m.status='in_progress' and next_status in ('in_progress','resolved')),false) then
    raise exception 'Choose the next maintenance status.';
  end if;
  update hotel.maintenance_requests set status=next_status, cost=repair_cost,
    resolved_at=case when next_status='resolved' then now() end where id=m.id returning * into m;
  return to_jsonb(m);
end;
$$;
insert into hotel.actions values ('maint_report'),('maint_list'),('maint_assign'),('maint_update');

-- ===== supabase/migrations/20261204060100_inventory.sql =====
create table hotel.suppliers (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) between 1 and 120),
  contact_name text not null default '',
  phone text not null default '',
  email text not null default '',
  supplies text not null default '',
  active boolean not null default true
);

create table hotel.inventory_items (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references hotel.branches(id),
  name text not null check (length(trim(name)) between 1 and 120),
  category text not null check (category in ('food','cleaning','furniture','linen','other')),
  unit text not null default 'unit' check (length(trim(unit)) between 1 and 30),
  quantity numeric(12,2) not null default 0 check (quantity >= 0),
  reorder_level numeric(12,2) not null default 0 check (reorder_level >= 0),
  supplier_id uuid references hotel.suppliers(id),
  active boolean not null default true,
  unique(branch_id, name)
);

create table hotel.stock_movements (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references hotel.inventory_items(id),
  delta numeric(12,2) not null check (delta <> 0),
  reason text not null check (reason in ('purchase','usage','adjustment')),
  note text not null default '',
  created_by uuid not null references hotel.profiles(id),
  created_at timestamptz not null default now()
);

create table hotel.purchase_requests (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references hotel.inventory_items(id),
  quantity numeric(12,2) not null check (quantity > 0),
  status text not null default 'requested' check (status in ('requested','ordered','received','cancelled')),
  cost numeric(12,2) not null default 0 check (cost >= 0),
  created_at timestamptz not null default now(),
  received_at timestamptz
);
create unique index purchase_one_open on hotel.purchase_requests(item_id) where status in ('requested','ordered');

insert into hotel.collections values
  ('suppliers',array['name','contact_name','phone','email','supplies','active'],false,true),
  ('inventory_items',array['branch_id','name','category','unit','reorder_level','supplier_id','active'],false,true);

create function hotel.apply_stock(item uuid, change numeric, reason text, note text, actor uuid) returns hotel.inventory_items
language plpgsql set search_path = '' as $$
declare saved hotel.inventory_items;
begin
  update hotel.inventory_items set quantity=quantity+change where id=item and quantity+change >= 0 returning * into saved;
  if not found then raise exception 'Not enough stock for that adjustment.'; end if;
  insert into hotel.stock_movements(item_id,delta,reason,note,created_by) values(item,change,reason,note,actor);
  return saved;
end;
$$;

create function hotel.stock_move(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_role(array[]::text[]);
declare reason text := p->>'reason';
declare amount numeric := coalesce((p->>'quantity')::numeric,0);
begin
  if reason not in ('purchase','usage','adjustment') or amount = 0 or (reason<>'adjustment' and amount < 0) then raise exception 'Enter a valid stock change.'; end if;
  return to_jsonb(hotel.apply_stock((p->>'id')::uuid, case when reason='usage' then -amount else amount end, reason, left(coalesce(p->>'note',''),300), actor));
end;
$$;

create function hotel.inventory_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
begin
  perform hotel.require_role(array[]::text[]);
  return (select coalesce(jsonb_agg(to_jsonb(i) || jsonb_build_object('branch',b.name,'supplier',s.name,'low',i.quantity<=i.reorder_level,
      'open_request',exists(select 1 from hotel.purchase_requests q where q.item_id=i.id and q.status in ('requested','ordered')))
      order by (i.quantity<=i.reorder_level) desc,b.name,i.name),'[]')
    from hotel.inventory_items i join hotel.branches b on b.id=i.branch_id left join hotel.suppliers s on s.id=i.supplier_id
    where i.active and (nullif(p->>'branch_id','') is null or i.branch_id=p->>'branch_id'));
end;
$$;

create function hotel.purchase_generate(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare made int;
begin
  perform hotel.require_role(array[]::text[]);
  with created as (
    insert into hotel.purchase_requests(item_id,quantity)
      select i.id, greatest(i.reorder_level*2-i.quantity,1) from hotel.inventory_items i
      where i.active and i.quantity<=i.reorder_level
      on conflict do nothing returning 1)
  select count(*) into made from created;
  return jsonb_build_object('created',made);
end;
$$;

create function hotel.purchase_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
begin
  perform hotel.require_role(array[]::text[]);
  return (select coalesce(jsonb_agg(to_jsonb(q) || jsonb_build_object('item',i.name,'unit',i.unit,'branch',b.name,'supplier',s.name)
      order by (q.status in ('received','cancelled')),q.created_at desc),'[]')
    from hotel.purchase_requests q join hotel.inventory_items i on i.id=q.item_id join hotel.branches b on b.id=i.branch_id
      left join hotel.suppliers s on s.id=i.supplier_id);
end;
$$;

create function hotel.purchase_update(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_role(array[]::text[]);
declare q hotel.purchase_requests;
declare next_status text := p->>'status';
declare paid numeric := coalesce(nullif(p->>'cost','')::numeric,0);
begin
  select * into q from hotel.purchase_requests where id=(p->>'id')::uuid for update;
  if not found then raise exception 'Purchase request unavailable.'; end if;
  if not coalesce((q.status='requested' and next_status in ('ordered','cancelled')) or (q.status='ordered' and next_status in ('received','cancelled')),false) then
    raise exception 'Choose the next purchase status.';
  end if;
  if paid < 0 then raise exception 'Cost cannot be negative.'; end if;
  if next_status='received' then
    perform hotel.apply_stock(q.item_id,q.quantity,'purchase','Received purchase request',actor);
    update hotel.purchase_requests set status='received', cost=paid, received_at=now() where id=q.id returning * into q;
  else
    update hotel.purchase_requests set status=next_status where id=q.id returning * into q;
  end if;
  return to_jsonb(q);
end;
$$;
insert into hotel.actions values ('stock_move'),('inventory_list'),('purchase_generate'),('purchase_list'),('purchase_update');

-- ===== supabase/migrations/20261204070100_membership.sql =====
create table hotel.membership_tiers (
  id text primary key check (id ~ '^[a-z0-9][a-z0-9-]{0,29}$'),
  name text not null check (length(trim(name)) between 1 and 60),
  min_points int not null check (min_points >= 0) unique,
  discount_percent numeric(5,2) not null default 0 check (discount_percent between 0 and 50),
  benefits text not null default '',
  active boolean not null default true
);
create table hotel.memberships (
  guest_id uuid primary key references hotel.profiles(id) on delete cascade,
  points int not null default 0 check (points >= 0),
  joined_at timestamptz not null default now()
);
create table hotel.loyalty_ledger (
  id uuid primary key default gen_random_uuid(),
  guest_id uuid not null references hotel.profiles(id) on delete cascade,
  points int not null,
  reason text not null,
  payment_id uuid references hotel.payments(id),
  created_at timestamptz not null default now()
);
create table hotel.offers (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[A-Z0-9]{3,20}$'),
  title text not null check (length(trim(title)) between 1 and 120),
  description text not null default '',
  percent numeric(5,2) not null check (percent > 0 and percent <= 50),
  valid_from date not null default (now() at time zone 'Asia/Dhaka')::date,
  valid_until date not null,
  member_only boolean not null default false,
  active boolean not null default true,
  check (valid_until >= valid_from)
);
alter table hotel.reservations add column discount_code text;

insert into hotel.collections values
  ('membership_tiers',array['id','name','min_points','discount_percent','benefits','active'],true,true),
  ('offers',array['code','title','description','percent','valid_from','valid_until','member_only','active'],false,true);
insert into hotel.membership_tiers values
  ('bronze','Bronze',0,3,'3% off every stay and purchase.',true),
  ('silver','Silver',500,5,'5% off, plus late checkout on request.',true),
  ('gold','Gold',2000,8,'8% off, plus room upgrades when available.',true);
insert into hotel.offers(code,title,description,percent,valid_until,member_only) values
  ('WELCOME10','Welcome offer','10% off your bill for new guests.',10,(now() at time zone 'Asia/Dhaka')::date + 365,false),
  ('MEMBER5','Member thank-you','An extra 5% for loyalty members.',5,(now() at time zone 'Asia/Dhaka')::date + 365,true);

create function hotel.member_tier(points int) returns hotel.membership_tiers language sql stable set search_path = '' as $$
  select t from hotel.membership_tiers t where t.active and t.min_points <= points order by t.min_points desc limit 1;
$$;

create or replace function hotel.discount_for(r hotel.reservations, subtotal numeric) returns numeric
language plpgsql stable set search_path = '' as $$
declare percent numeric := 0; member hotel.memberships; offer hotel.offers;
begin
  select * into member from hotel.memberships where guest_id=r.guest_id;
  if found then percent := percent + coalesce((hotel.member_tier(member.points)).discount_percent,0); end if;
  if r.discount_code is not null then
    select * into offer from hotel.offers where code=r.discount_code and active;
    if found and (not offer.member_only or member.guest_id is not null) then percent := percent + offer.percent; end if;
  end if;
  return round(subtotal*least(percent,50)/100,2);
end;
$$;

create function hotel.membership_join(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
begin
  insert into hotel.memberships(guest_id) values(hotel.require_user()) on conflict do nothing;
  return hotel.membership_get(p);
end;
$$;

create function hotel.membership_get(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_user();
declare m hotel.memberships;
begin
  select * into m from hotel.memberships where guest_id=actor;
  if not found then return jsonb_build_object('member',false); end if;
  return jsonb_build_object('member',true,'points',m.points,'joined_at',m.joined_at,
    'tier',to_jsonb(hotel.member_tier(m.points)),
    'next_tier',(select to_jsonb(t) from hotel.membership_tiers t where t.active and t.min_points > m.points order by t.min_points limit 1),
    'ledger',(select coalesce(jsonb_agg(to_jsonb(l) order by l.created_at desc),'[]') from (select * from hotel.loyalty_ledger where guest_id=actor order by created_at desc limit 20) l));
end;
$$;

create function hotel.offers_list(p jsonb) returns jsonb language sql stable set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('code',o.code,'title',o.title,'description',o.description,'percent',o.percent,
    'valid_until',o.valid_until,'member_only',o.member_only) order by o.valid_until),'[]')
  from hotel.offers o where o.active and hotel.today() between o.valid_from and o.valid_until;
$$;

create function hotel.offer_apply(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.booking_locked(p);
declare entered text := nullif(upper(trim(coalesce(p->>'code',''))),'');
declare offer hotel.offers;
begin
  if r.guest_id <> hotel.require_user() then raise exception 'Reservation unavailable.' using errcode='42501'; end if;
  if r.status not in ('pending','confirmed','checked_in') then raise exception 'Offers can only be applied to active reservations.'; end if;
  if exists(select 1 from hotel.payments where reservation_id=r.id) then raise exception 'Apply offers before making a payment.'; end if;
  if entered is not null then
    select * into offer from hotel.offers where code=entered and active and hotel.today() between valid_from and valid_until;
    if not found then raise exception 'That offer code is not valid.'; end if;
    if offer.member_only and not exists(select 1 from hotel.memberships where guest_id=r.guest_id) then raise exception 'This offer is for loyalty members. Join to use it.'; end if;
  end if;
  update hotel.reservations set discount_code=entered where id=r.id returning * into r;
  return hotel.bill_json(r);
end;
$$;

-- Guests earn one point per 100 BDT paid; refunds take points back.
create function hotel.earn_points() returns trigger language plpgsql security definer set search_path = '' as $$
declare guest uuid := (select guest_id from hotel.reservations where id=new.reservation_id);
declare earned int := floor(new.amount/100)::int * case when new.kind='payment' then 1 else -1 end;
begin
  if earned <> 0 and exists(select 1 from hotel.memberships where guest_id=guest) then
    update hotel.memberships set points=greatest(points+earned,0) where guest_id=guest;
    insert into hotel.loyalty_ledger(guest_id,points,reason,payment_id)
      values(guest,earned,case when new.kind='payment' then 'Points for payment ' else 'Points reversed for refund ' end || new.receipt_no,new.id);
  end if;
  return new;
end;
$$;
create trigger payments_loyalty after insert on hotel.payments for each row execute function hotel.earn_points();
insert into hotel.actions values ('membership_join'),('membership_get'),('offers_list'),('offer_apply');

-- ===== supabase/migrations/20261204080100_feedback_reports.sql =====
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

