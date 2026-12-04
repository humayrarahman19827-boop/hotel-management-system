create table hotel.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(trim(name)) between 1 and 100),
  description text not null default '',
  capacity integer not null check (capacity between 1 and 12),
  price numeric(10,2) not null check (price >= 0),
  active boolean not null default true
);

create table hotel.rooms (
  id uuid primary key default gen_random_uuid(),
  branch_id text not null references hotel.branches(id),
  category_id uuid not null references hotel.categories(id),
  number text not null check (length(trim(number)) between 1 and 30),
  active boolean not null default true,
  unique(branch_id, number)
);

insert into hotel.collections values
  ('categories',array['name','description','capacity','price','active'],true,true),
  ('rooms',array['branch_id','category_id','number','active'],false,true);

insert into hotel.categories(id,name,description,capacity,price) values
  ('00000000-0000-4000-8000-000000000001','Courtyard room','A king bed, a reading chair, and a view of the courtyard.',2,6300),
  ('00000000-0000-4000-8000-000000000002','Garden suite','A separate sitting area and room for up to three guests.',3,9200),
  ('00000000-0000-4000-8000-000000000003','Family residence','Two sleeping areas, a bright sitting room, and space for the family.',5,13500);

insert into hotel.rooms(branch_id,category_id,number)
select b.id, x.category_id::uuid, x.number from hotel.branches b cross join (values
 ('00000000-0000-4000-8000-000000000001','101'), ('00000000-0000-4000-8000-000000000001','102'),
 ('00000000-0000-4000-8000-000000000002','201'), ('00000000-0000-4000-8000-000000000003','301')
) x(category_id,number);
