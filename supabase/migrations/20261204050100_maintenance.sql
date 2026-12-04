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
