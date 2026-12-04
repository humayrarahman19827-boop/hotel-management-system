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