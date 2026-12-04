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
