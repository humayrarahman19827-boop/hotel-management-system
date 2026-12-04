create table hotel.suppliers (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) between 1 and 120),
  contact_name text not null default '',
  phone text not null default '',
  email text not null default '',
  supplies text not null default '',
  active boolean not null default true
);

create table hotel.inventory_items (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references hotel.branches(id),
  name text not null check (length(trim(name)) between 1 and 120),
  category text not null check (category in ('food','cleaning','furniture','linen','other')),
  unit text not null default 'unit' check (length(trim(unit)) between 1 and 30),
  quantity numeric(12,2) not null default 0 check (quantity >= 0),
  reorder_level numeric(12,2) not null default 0 check (reorder_level >= 0),
  supplier_id uuid references hotel.suppliers(id),
  active boolean not null default true,
  unique(branch_id, name)
);

create table hotel.stock_movements (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references hotel.inventory_items(id),
  delta numeric(12,2) not null check (delta <> 0),
  reason text not null check (reason in ('purchase','usage','adjustment')),
  note text not null default '',
  created_by uuid not null references hotel.profiles(id),
  created_at timestamptz not null default now()
);

create table hotel.purchase_requests (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references hotel.inventory_items(id),
  quantity numeric(12,2) not null check (quantity > 0),
  status text not null default 'requested' check (status in ('requested','ordered','received','cancelled')),
  cost numeric(12,2) not null default 0 check (cost >= 0),
  created_at timestamptz not null default now(),
  received_at timestamptz
);
create unique index purchase_one_open on hotel.purchase_requests(item_id) where status in ('requested','ordered');

insert into hotel.collections values
  ('suppliers',array['name','contact_name','phone','email','supplies','active'],false,true),
  ('inventory_items',array['branch_id','name','category','unit','reorder_level','supplier_id','active'],false,true);

create function hotel.apply_stock(item uuid, change numeric, reason text, note text, actor uuid) returns hotel.inventory_items
language plpgsql set search_path = '' as $$
declare saved hotel.inventory_items;
begin
  update hotel.inventory_items set quantity=quantity+change where id=item and quantity+change >= 0 returning * into saved;
  if not found then raise exception 'Not enough stock for that adjustment.'; end if;
  insert into hotel.stock_movements(item_id,delta,reason,note,created_by) values(item,change,reason,note,actor);
  return saved;
end;
$$;

create function hotel.stock_move(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_role(array[]::text[]);
declare reason text := p->>'reason';
declare amount numeric := coalesce((p->>'quantity')::numeric,0);
begin
  if reason not in ('purchase','usage','adjustment') or amount = 0 or (reason<>'adjustment' and amount < 0) then raise exception 'Enter a valid stock change.'; end if;
  return to_jsonb(hotel.apply_stock((p->>'id')::uuid, case when reason='usage' then -amount else amount end, reason, left(coalesce(p->>'note',''),300), actor));
end;
$$;

create function hotel.inventory_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
begin
  perform hotel.require_role(array[]::text[]);
  return (select coalesce(jsonb_agg(to_jsonb(i) || jsonb_build_object('branch',b.name,'supplier',s.name,'low',i.quantity<=i.reorder_level,
      'open_request',exists(select 1 from hotel.purchase_requests q where q.item_id=i.id and q.status in ('requested','ordered')))
      order by (i.quantity<=i.reorder_level) desc,b.name,i.name),'[]')
    from hotel.inventory_items i join hotel.branches b on b.id=i.branch_id left join hotel.suppliers s on s.id=i.supplier_id
    where i.active and (nullif(p->>'branch_id','') is null or i.branch_id=p->>'branch_id'));
end;
$$;

create function hotel.purchase_generate(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare made int;
begin
  perform hotel.require_role(array[]::text[]);
  with created as (
    insert into hotel.purchase_requests(item_id,quantity)
      select i.id, greatest(i.reorder_level*2-i.quantity,1) from hotel.inventory_items i
      where i.active and i.quantity<=i.reorder_level
      on conflict do nothing returning 1)
  select count(*) into made from created;
  return jsonb_build_object('created',made);
end;
$$;

create function hotel.purchase_list(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
begin
  perform hotel.require_role(array[]::text[]);
  return (select coalesce(jsonb_agg(to_jsonb(q) || jsonb_build_object('item',i.name,'unit',i.unit,'branch',b.name,'supplier',s.name)
      order by (q.status in ('received','cancelled')),q.created_at desc),'[]')
    from hotel.purchase_requests q join hotel.inventory_items i on i.id=q.item_id join hotel.branches b on b.id=i.branch_id
      left join hotel.suppliers s on s.id=i.supplier_id);
end;
$$;

create function hotel.purchase_update(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare actor uuid := hotel.require_role(array[]::text[]);
declare q hotel.purchase_requests;
declare next_status text := p->>'status';
declare paid numeric := coalesce(nullif(p->>'cost','')::numeric,0);
begin
  select * into q from hotel.purchase_requests where id=(p->>'id')::uuid for update;
  if not found then raise exception 'Purchase request unavailable.'; end if;
  if not coalesce((q.status='requested' and next_status in ('ordered','cancelled')) or (q.status='ordered' and next_status in ('received','cancelled')),false) then
    raise exception 'Choose the next purchase status.';
  end if;
  if paid < 0 then raise exception 'Cost cannot be negative.'; end if;
  if next_status='received' then
    perform hotel.apply_stock(q.item_id,q.quantity,'purchase','Received purchase request',actor);
    update hotel.purchase_requests set status='received', cost=paid, received_at=now() where id=q.id returning * into q;
  else
    update hotel.purchase_requests set status=next_status where id=q.id returning * into q;
  end if;
  return to_jsonb(q);
end;
$$;
insert into hotel.actions values ('stock_move'),('inventory_list'),('purchase_generate'),('purchase_list'),('purchase_update');
