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
