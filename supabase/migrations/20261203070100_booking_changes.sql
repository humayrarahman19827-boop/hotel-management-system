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