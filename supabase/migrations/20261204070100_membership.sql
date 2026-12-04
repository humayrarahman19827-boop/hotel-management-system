create table hotel.membership_tiers (
  id text primary key check (id ~ '^[a-z0-9][a-z0-9-]{0,29}$'),
  name text not null check (length(trim(name)) between 1 and 60),
  min_points int not null check (min_points >= 0) unique,
  discount_percent numeric(5,2) not null default 0 check (discount_percent between 0 and 50),
  benefits text not null default '',
  active boolean not null default true
);
create table hotel.memberships (
  guest_id uuid primary key references hotel.profiles(id) on delete cascade,
  points int not null default 0 check (points >= 0),
  joined_at timestamptz not null default now()
);
create table hotel.loyalty_ledger (
  id uuid primary key default gen_random_uuid(),
  guest_id uuid not null references hotel.profiles(id) on delete cascade,
  points int not null,
  reason text not null,
  payment_id uuid references hotel.payments(id),
  created_at timestamptz not null default now()
);
create table hotel.offers (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[A-Z0-9]{3,20}$'),
  title text not null check (length(trim(title)) between 1 and 120),
  description text not null default '',
  percent numeric(5,2) not null check (percent > 0 and percent <= 50),
  valid_from date not null default (now() at time zone 'Asia/Dhaka')::date,
  valid_until date not null,
  member_only boolean not null default false,
  active boolean not null default true,
  check (valid_until >= valid_from)
);
alter table hotel.reservations add column discount_code text;

insert into hotel.collections values
  ('membership_tiers',array['id','name','min_points','discount_percent','benefits','active'],true,true),
  ('offers',array['code','title','description','percent','valid_from','valid_until','member_only','active'],false,true);
insert into hotel.membership_tiers values
  ('bronze','Bronze',0,3,'3% off every stay and purchase.',true),
  ('silver','Silver',500,5,'5% off, plus late checkout on request.',true),
  ('gold','Gold',2000,8,'8% off, plus room upgrades when available.',true);
insert into hotel.offers(code,title,description,percent,valid_until,member_only) values
  ('WELCOME10','Welcome offer','10% off your bill for new guests.',10,(now() at time zone 'Asia/Dhaka')::date + 365,false),
  ('MEMBER5','Member thank-you','An extra 5% for loyalty members.',5,(now() at time zone 'Asia/Dhaka')::date + 365,true);

create function hotel.member_tier(points int) returns hotel.membership_tiers language sql stable set search_path = '' as $$
  select t from hotel.membership_tiers t where t.active and t.min_points <= points order by t.min_points desc limit 1;
$$;

create or replace function hotel.discount_for(r hotel.reservations, subtotal numeric) returns numeric
language plpgsql stable set search_path = '' as $$
declare percent numeric := 0; member hotel.memberships; offer hotel.offers;
begin
  select * into member from hotel.memberships where guest_id=r.guest_id;
  if found then percent := percent + coalesce((hotel.member_tier(member.points)).discount_percent,0); end if;
  if r.discount_code is not null then
    select * into offer from hotel.offers where code=r.discount_code and active;
    if found and (not offer.member_only or member.guest_id is not null) then percent := percent + offer.percent; end if;
  end if;
  return round(subtotal*least(percent,50)/100,2);
end;
$$;

create function hotel.membership_join(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
begin
  insert into hotel.memberships(guest_id) values(hotel.require_user()) on conflict do nothing;
  return hotel.membership_get(p);
end;
$$;

create function hotel.membership_get(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare actor uuid := hotel.require_user();
declare m hotel.memberships;
begin
  select * into m from hotel.memberships where guest_id=actor;
  if not found then return jsonb_build_object('member',false); end if;
  return jsonb_build_object('member',true,'points',m.points,'joined_at',m.joined_at,
    'tier',to_jsonb(hotel.member_tier(m.points)),
    'next_tier',(select to_jsonb(t) from hotel.membership_tiers t where t.active and t.min_points > m.points order by t.min_points limit 1),
    'ledger',(select coalesce(jsonb_agg(to_jsonb(l) order by l.created_at desc),'[]') from (select * from hotel.loyalty_ledger where guest_id=actor order by created_at desc limit 20) l));
end;
$$;

create function hotel.offers_list(p jsonb) returns jsonb language sql stable set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('code',o.code,'title',o.title,'description',o.description,'percent',o.percent,
    'valid_until',o.valid_until,'member_only',o.member_only) order by o.valid_until),'[]')
  from hotel.offers o where o.active and hotel.today() between o.valid_from and o.valid_until;
$$;

create function hotel.offer_apply(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare r hotel.reservations := hotel.booking_locked(p);
declare entered text := nullif(upper(trim(coalesce(p->>'code',''))),'');
declare offer hotel.offers;
begin
  if r.guest_id <> hotel.require_user() then raise exception 'Reservation unavailable.' using errcode='42501'; end if;
  if r.status not in ('pending','confirmed','checked_in') then raise exception 'Offers can only be applied to active reservations.'; end if;
  if exists(select 1 from hotel.payments where reservation_id=r.id) then raise exception 'Apply offers before making a payment.'; end if;
  if entered is not null then
    select * into offer from hotel.offers where code=entered and active and hotel.today() between valid_from and valid_until;
    if not found then raise exception 'That offer code is not valid.'; end if;
    if offer.member_only and not exists(select 1 from hotel.memberships where guest_id=r.guest_id) then raise exception 'This offer is for loyalty members. Join to use it.'; end if;
  end if;
  update hotel.reservations set discount_code=entered where id=r.id returning * into r;
  return hotel.bill_json(r);
end;
$$;

-- Guests earn one point per 100 BDT paid; refunds take points back.
create function hotel.earn_points() returns trigger language plpgsql security definer set search_path = '' as $$
declare guest uuid := (select guest_id from hotel.reservations where id=new.reservation_id);
declare earned int := floor(new.amount/100)::int * case when new.kind='payment' then 1 else -1 end;
begin
  if earned <> 0 and exists(select 1 from hotel.memberships where guest_id=guest) then
    update hotel.memberships set points=greatest(points+earned,0) where guest_id=guest;
    insert into hotel.loyalty_ledger(guest_id,points,reason,payment_id)
      values(guest,earned,case when new.kind='payment' then 'Points for payment ' else 'Points reversed for refund ' end || new.receipt_no,new.id);
  end if;
  return new;
end;
$$;
create trigger payments_loyalty after insert on hotel.payments for each row execute function hotel.earn_points();
insert into hotel.actions values ('membership_join'),('membership_get'),('offers_list'),('offer_apply');
