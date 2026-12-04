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
