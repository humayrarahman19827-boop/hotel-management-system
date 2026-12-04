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