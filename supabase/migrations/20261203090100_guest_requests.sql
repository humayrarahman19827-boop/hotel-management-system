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