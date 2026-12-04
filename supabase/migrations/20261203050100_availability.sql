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