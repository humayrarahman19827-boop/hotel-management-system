create table hotel.restaurants (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references hotel.branches(id),
  name text not null check (length(trim(name)) between 1 and 100),
  description text not null default '',
  hours text not null default '',
  active boolean not null default true
);
create table hotel.menu_items (
  id uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references hotel.restaurants(id),
  name text not null check (length(trim(name)) between 1 and 100),
  description text not null default '',
  price numeric(10,2) not null check (price>=0),
  active boolean not null default true
);
insert into hotel.collections values
  ('restaurants',array['branch_id','name','description','hours','active'],false,true),
  ('menu_items',array['restaurant_id','name','description','price','active'],false,true);

create function hotel.dining_menu(p jsonb) returns jsonb language sql stable set search_path = '' as $$
  select coalesce(jsonb_agg(to_jsonb(r) || jsonb_build_object('branch',b.name,'city',b.city,'items',
    (select coalesce(jsonb_agg(to_jsonb(m) order by m.name),'[]') from hotel.menu_items m where m.restaurant_id=r.id and m.active)) order by r.name),'[]')
  from hotel.restaurants r join hotel.branches b on b.id=r.branch_id where r.active and b.active
    and (p->>'branch_id' is null or b.id=p->>'branch_id');
$$;
insert into hotel.actions values ('dining_menu');

insert into hotel.restaurants(branch_id,name,description,hours) values
  ('dhaka','The Courtyard Table','Seasonal plates from the city and beyond.','07:00–22:00'),
  ('cox-bazar','Salt & Palm','Seafood and market vegetables from the coast.','07:00–22:00'),
  ('sylhet','The Tea Room','Sylheti cooking and fresh tea from the hills.','07:00–21:00');
insert into hotel.menu_items(restaurant_id,name,description,price)
select r.id,dish.name,dish.description,dish.price from hotel.restaurants r cross join (values
  ('Garden breakfast','Seasonal fruit, eggs, and warm toast.',580),
  ('Chicken bhuna','Slow-cooked chicken, steamed rice, and cucumber salad.',750),
  ('Black tea','Loose-leaf tea from Sylhet.',160)
) dish(name,description,price);