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