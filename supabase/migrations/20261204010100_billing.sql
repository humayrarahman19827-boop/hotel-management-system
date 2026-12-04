create table hotel.payments (
  id uuid primary key default gen_random_uuid(),
  reservation_id uuid not null references hotel.reservations(id),
  kind text not null check (kind in ('payment','refund')),
  amount numeric(12,2) not null check (amount > 0),
  method text not null check (method in ('card','cash','bank_transfer')),
  receipt_no text not null unique default ('RC-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,10))),
  note text not null default '',
  created_by uuid not null references hotel.profiles(id),
  created_at timestamptz not null default now()
);
create index payments_reservation on hotel.payments(reservation_id);

-- Replaced by the membership & offers feature; billing applies whatever discount it returns.
create function hotel.discount_for(r hotel.reservations, subtotal numeric) returns numeric
language plpgsql stable set search_path = '' as $$
begin
  return 0;
end;
$$;

create function hotel.is_front_office(actor uuid) returns boolean language sql stable set search_path = '' as $$
  select exists(select 1 from hotel.profiles where id = actor and role in ('admin','front_desk'));
$$;

create function hotel.bill_json(r hotel.reservations) returns jsonb language plpgsql stable set search_path = '' as $$
declare rooms numeric; food numeric; svc numeric; sub numeric; disc numeric; total numeric; paid numeric; refunded numeric;
begin
  select coalesce(sum(h.nightly_rate),0)*(r.departure-r.arrival) into rooms from hotel.room_holds h where h.reservation_id=r.id;
  select coalesce(sum(f.total),0) into food from hotel.food_orders f where f.reservation_id=r.id and f.status<>'declined';
  select coalesce(sum(s.price),0) into svc from hotel.service_orders s where s.reservation_id=r.id and s.status<>'declined';
  sub := round(rooms+food+svc,2);
  disc := round(least(greatest(hotel.discount_for(r,sub),0),sub),2);
  total := sub-disc;
  select coalesce(sum(y.amount) filter (where y.kind='payment'),0), coalesce(sum(y.amount) filter (where y.kind='refund'),0)
    into paid, refunded from hotel.payments y where y.reservation_id=r.id;
  return jsonb_build_object('reservation_id',r.id,'code',r.code,'status',r.status,'rooms',rooms,'food',food,'services',svc,
    'subtotal',sub,'discount',disc,'total',total,'paid',paid,'refunded',refunded,'balance',total-(paid-refunded),
    'payments',(select coalesce(jsonb_agg(to_jsonb(p) order by p.created_at),'[]') from hotel.payments p where p.reservation_id=r.id));
end;
$$;

create function hotel.bill_reservation(p jsonb, lock_row boolean default false) returns hotel.reservations
language plpgsql set search_path = '' as $$
declare r hotel.reservations; actor uuid := hotel.require_user();
begin
  if lock_row then select * into r from hotel.reservations where id=(p->>'id')::uuid for update;
  else select * into r from hotel.reservations where id=(p->>'id')::uuid; end if;
  if not found or (r.guest_id <> actor and not hotel.is_front_office(actor)) then
    raise exception 'Reservation unavailable.' using errcode='42501';
  end if;
  return r;
end;
$$;

create function hotel.bill_get(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
begin return hotel.bill_json(hotel.bill_reservation(p)); end;
$$;

create function hotel.payment_create(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.bill_reservation(p,true);
declare actor uuid := hotel.require_user();
declare staff boolean := hotel.is_front_office(actor);
declare amount numeric := round(coalesce((p->>'amount')::numeric,0),2);
declare method text := coalesce(p->>'method','card');
declare due numeric := (hotel.bill_json(r)->>'balance')::numeric;
declare saved hotel.payments;
begin
  if r.status not in ('confirmed','checked_in','checked_out') then raise exception 'Payment opens once the reservation is confirmed.'; end if;
  if method not in ('card','bank_transfer') and not (staff and method='cash') then raise exception 'Choose a payment method.'; end if;
  if amount <= 0 or amount > due then raise exception 'Enter an amount between 0.01 and the balance due.'; end if;
  insert into hotel.payments(reservation_id,kind,amount,method,note,created_by)
    values(r.id,'payment',amount,method,left(coalesce(p->>'note',''),300),actor) returning * into saved;
  return to_jsonb(saved);
end;
$$;

create function hotel.refund_create(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_role(array['front_desk']);
declare r hotel.reservations := hotel.bill_reservation(p,true);
declare amount numeric := round(coalesce((p->>'amount')::numeric,0),2);
declare bill jsonb := hotel.bill_json(r);
declare saved hotel.payments;
begin
  if amount <= 0 or amount > (bill->>'paid')::numeric-(bill->>'refunded')::numeric then raise exception 'Refund cannot exceed the amount paid.'; end if;
  insert into hotel.payments(reservation_id,kind,amount,method,note,created_by)
    values(r.id,'refund',amount,coalesce(nullif(p->>'method',''),'bank_transfer'),left(coalesce(p->>'note',''),300),actor) returning * into saved;
  return to_jsonb(saved);
end;
$$;

create function hotel.receipt_get(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare pay hotel.payments; r hotel.reservations;
begin
  select * into pay from hotel.payments where id=(p->>'id')::uuid;
  if not found then raise exception 'Receipt unavailable.' using errcode='42501'; end if;
  r := hotel.bill_reservation(jsonb_build_object('id',pay.reservation_id));
  return jsonb_build_object('payment',to_jsonb(pay),'booking',r.code,'branch',(select name from hotel.branches where id=r.branch_id),
    'guest',(select coalesce(nullif(name,''),email) from hotel.profiles where id=r.guest_id),'bill',hotel.bill_json(r));
end;
$$;

create function hotel.payments_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_role(array['front_desk']);
begin
  return (select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]') from (
    select pay.*, r.code booking, b.name branch from hotel.payments pay join hotel.reservations r on r.id=pay.reservation_id
      join hotel.branches b on b.id=r.branch_id order by pay.created_at desc limit 200) x);
end;
$$;
insert into hotel.actions values ('bill_get'),('payment_create'),('refund_create'),('receipt_get'),('payments_list');
