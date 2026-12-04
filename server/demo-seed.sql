-- Demo-only sample data (local preview and optional Supabase demo). Safe to run more than once: it clears its own earlier rows first.
-- Photos are hotlinked from images.unsplash.com and randomuser.me.

-- 0. Clear earlier demo rows -------------------------------------------------------------
drop table if exists pg_temp.demo_guest;
create temp table demo_guest as select id from hotel.profiles where email like '%@guest.test';
delete from hotel.loyalty_ledger where guest_id in (select id from demo_guest);
delete from hotel.payments where reservation_id in (select id from hotel.reservations where guest_id in (select id from demo_guest));
delete from hotel.food_orders where reservation_id in (select id from hotel.reservations where guest_id in (select id from demo_guest));
delete from hotel.service_orders where reservation_id in (select id from hotel.reservations where guest_id in (select id from demo_guest));
delete from hotel.guest_requests where reservation_id in (select id from hotel.reservations where guest_id in (select id from demo_guest));
delete from hotel.feedback where guest_id in (select id from demo_guest);
delete from hotel.reservations where guest_id in (select id from demo_guest);
delete from hotel.notifications where user_id in (select id from demo_guest);
delete from auth.users where email in ('nadia.karim@guest.test','olivia.martin@guest.test','fatima.noor@guest.test');
delete from hotel.memberships where guest_id in (select id from demo_guest);
delete from hotel.housekeeping_tasks;
update hotel.rooms set cleaning_status = 'clean';
delete from hotel.maintenance_requests where title in ('Air conditioner not cooling','Lobby lamp flickering','Poolside tile cracked','Leaking tap in guest bathroom');
delete from hotel.purchase_requests where item_id in (select id from hotel.inventory_items where branch_id is not null);
delete from hotel.stock_movements;
delete from hotel.inventory_items;
delete from hotel.suppliers where name in ('Fresh Harvest Traders','CleanPro Supplies','Haven Furnishings');
delete from hotel.expenses;
delete from hotel.employees where email like '%@nestora.test';
-- leftovers from manual testing
delete from hotel.maintenance_requests where title like 'Test:%';
delete from hotel.rooms where number like 'QA %';
delete from hotel.categories where name like 'QA %';
delete from hotel.menu_items where name like 'QA %';
delete from hotel.restaurants where name like 'QA %';
delete from hotel.services where name like 'QA %';
delete from hotel.departments where name like 'QA %';
delete from hotel.membership_tiers where id like 'qa-%';
delete from hotel.offers where code like 'QA%';
delete from hotel.facilities where name like 'QA %';
delete from hotel.branches where id like 'qa-%';
delete from hotel.suppliers where name like 'QA %';
delete from hotel.employees where email like 'qa%@test.test';


update hotel.branches set image = case id
  when 'dhaka' then 'https://images.unsplash.com/photo-1566073771259-6a8506099945?auto=format&fit=crop&w=1400&q=80'
  when 'cox-bazar' then 'https://images.unsplash.com/photo-1520250497591-112f2f40a3f4?auto=format&fit=crop&w=1400&q=80'
  when 'sylhet' then 'https://images.unsplash.com/photo-1551882547-ff40c63fe5fa?auto=format&fit=crop&w=1400&q=80' else image end;

-- 1. Employees ----------------------------------------------------------------------------
insert into hotel.employees(name,email,branch_id,department_id,designation,salary,hired_on,photo)
select v.name, v.email, v.branch, d.id, v.designation, v.salary, hotel.today() - v.tenure, 'https://randomuser.me/api/portraits/' || v.pic || '.jpg'
from (values
  ('Fallah Rahman','fallah.rahman@nestora.test','dhaka','Housekeeping','Senior Housekeeper',32000,900,'women/44'),
  ('Hanifa Akter','hanifa.akter@nestora.test','dhaka','Housekeeping','Room Attendant',26000,420,'women/68'),
  ('Ethan Wilson','ethan.wilson@nestora.test','dhaka','Housekeeping','Room Attendant',26000,300,'men/75'),
  ('Nusrat Jahan','nusrat.jahan@nestora.test','dhaka','Housekeeping','Laundry Supervisor',28000,610,'women/12'),
  ('Anastasya Roy','anastasya.roy@nestora.test','dhaka','Front office','Front Desk Lead',42000,1200,'women/26'),
  ('Brian Carter','brian.carter@nestora.test','dhaka','Front office','Receptionist',34000,500,'men/32'),
  ('Imran Hossain','imran.hossain@nestora.test','dhaka','Front office','Night Auditor',36000,700,'men/46'),
  ('Karim Uddin','karim.uddin@nestora.test','dhaka','Maintenance','Chief Engineer',48000,1500,'men/52'),
  ('Sabbir Ahmed','sabbir.ahmed@nestora.test','dhaka','Maintenance','Electrician',33000,380,'men/19'),
  ('Rafiq Islam','rafiq.islam@nestora.test','dhaka','Food and beverage','Head Chef',58000,1800,'men/64'),
  ('Meherun Nessa','meherun.nessa@nestora.test','dhaka','Food and beverage','Restaurant Captain',36000,640,'women/55'),
  ('Tanvir Chowdhury','tanvir.chowdhury@nestora.test','dhaka','Administration','Operations Manager',72000,2100,'men/22'),
  ('Salma Khatun','salma.khatun@nestora.test','cox-bazar','Housekeeping','Room Attendant',25000,260,'women/33'),
  ('Jamal Hossain','jamal.hossain@nestora.test','cox-bazar','Front office','Receptionist',33000,540,'men/41'),
  ('Rina Das','rina.das@nestora.test','sylhet','Front office','Guest Relations',35000,430,'women/17'),
  ('Faruk Mia','faruk.mia@nestora.test','sylhet','Maintenance','Technician',30000,350,'men/12')
) as v(name,email,branch,dept,designation,salary,tenure,pic)
join hotel.departments d on d.name = v.dept;

-- 2. Shifts and attendance for the current week (Monday start) ----------------------------------
do $$
declare monday date := hotel.today() - (extract(isodow from hotel.today())::int - 1);
declare e record; i int; start_t time; end_t time; label text; days int;
begin
  delete from hotel.shifts;
  for e in select emp.id, emp.name, d.name dept from hotel.employees emp join hotel.departments d on d.id = emp.department_id loop
    label := case e.dept when 'Housekeeping' then 'Morning Shift' when 'Front office' then 'Morning & Afternoon Shifts' when 'Maintenance' then 'Workshop Hours'
      when 'Food and beverage' then 'Midday Support' else 'Office Hours' end;
    start_t := case e.dept when 'Food and beverage' then '10:00' when 'Maintenance' then '09:00' when 'Administration' then '09:00' else '08:00' end;
    end_t := case e.dept when 'Food and beverage' then '15:00' when 'Maintenance' then '17:00' when 'Administration' then '17:00' else '16:00' end;
    days := case when e.name = 'Imran Hossain' then 6 when e.dept = 'Housekeeping' then 4 else 5 end;
    for i in 0..days-1 loop
      insert into hotel.shifts(employee_id,shift_date,starts,ends,note) values(e.id, monday + i + case when e.name = 'Hanifa Akter' then 2 else 0 end, start_t, end_t, label) on conflict do nothing;
    end loop;
    if e.name = 'Brian Carter' then
      insert into hotel.shifts(employee_id,shift_date,starts,ends,note) values(e.id, monday + 1, '14:00', '20:00', 'Cover shift');
    end if;
  end loop;
  delete from hotel.attendance;
  insert into hotel.attendance(employee_id,work_date,status,note) select id, monday + 4, 'leave', 'Sick leave' from hotel.employees where name = 'Fallah Rahman';
  insert into hotel.attendance(employee_id,work_date,status,note) select id, monday + 4, 'absent', 'Day off' from hotel.employees where name in ('Ethan Wilson','Meherun Nessa');
  insert into hotel.attendance(employee_id,work_date,status,clock_in) select id, monday, 'late', '08:25' from hotel.employees where name = 'Jamal Hossain';
end $$;

-- 3. Guests ------------------------------------------------------------------------------
insert into auth.users(id,email,raw_user_meta_data) select gen_random_uuid(), v.e, v.m::jsonb from (values
  ('amina.rahman@guest.test','{"name":"Amina Rahman"}'),('daniel.okafor@guest.test','{"name":"Daniel Okafor"}'),
  ('sara.islam@guest.test','{"name":"Sara Islam"}'),('rahim.chowdhury@guest.test','{"name":"Rahim Chowdhury"}'),
  ('nabil.karim@guest.test','{"name":"Nabil Karim"}'),('oliver.martin@guest.test','{"name":"Oliver Martin"}'),
  ('karim.ahmed@guest.test','{"name":"Karim Ahmed"}'),('priya.das@guest.test','{"name":"Priya Das"}'),
  ('james.walker@guest.test','{"name":"James Walker"}'),('fahim.noor@guest.test','{"name":"Fahim Noor"}'),
  ('hasan.mahmud@guest.test','{"name":"Hasan Mahmud"}'),('emily.chen@guest.test','{"name":"Emily Chen"}') ) as v(e,m)
on conflict do nothing;

update hotel.profiles p set photo = 'https://randomuser.me/api/portraits/' || v.pic || '.jpg'
from (values ('amina.rahman@guest.test','women/65'),('daniel.okafor@guest.test','men/36'),('sara.islam@guest.test','women/79'),('rahim.chowdhury@guest.test','men/58'),
  ('nabil.karim@guest.test','men/15'),('oliver.martin@guest.test','men/67'),('karim.ahmed@guest.test','men/71'),('priya.das@guest.test','women/48'),
  ('james.walker@guest.test','men/85'),('fahim.noor@guest.test','men/3'),('hasan.mahmud@guest.test','men/29'),('emily.chen@guest.test','women/9')) as v(email,pic)
where p.email = v.email;
update hotel.profiles set photo = 'https://images.unsplash.com/photo-1560250097-0b93528c311a?auto=format&fit=crop&crop=faces&w=240&h=240&q=80' where email = 'staff@nestora.test';

-- 4. Stays across the branches, from three weeks ago to three weeks ahead ---------------------------
do $$
declare
  guests uuid[] := array(select id from hotel.profiles where email like '%@guest.test' order by email);
  admin_id uuid := coalesce((select id from hotel.profiles where role = 'admin' order by email limit 1), (select id from hotel.profiles where email like '%@guest.test' order by email limit 1));
  t date := hotel.today();
  comments text[] := array['Spotless room, wonderful breakfast and a very helpful front desk team.','Lovely views. Check-in took a little long but the staff were kind.',
    'Quiet, comfortable and beautifully run. We will be back.','Great value and excellent service. The restaurant was a highlight.',
    'Clean and calm. A few small things could be better, but we enjoyed our stay.','Warm welcome, delicious food and a very comfortable bed.'];
  moved uuid[]; rm record; k int := 0; cur int; len int; st text; a int; d int; rid uuid; gid uuid; nightly numeric; total numeric; rest uuid;
begin
  for rm in select r.id, r.branch_id, r.category_id, (row_number() over (partition by r.branch_id order by r.number) - 1)::int n from hotel.rooms r where r.active loop
    cur := -60 + (rm.n * 3) % 5;
    while cur < 21 loop
      k := k + 1;
      len := 1 + (k * 7 + rm.n) % 4;
      a := cur; d := cur + len;
      -- a few rooms stay free on the far side of the window so availability looks realistic
      exit when rm.n % 5 = 4 and a > 3;
      gid := guests[1 + (k * 5) % array_length(guests, 1)];
      st := case when d <= 0 then 'checked_out' when a <= 0 then case when a = 0 and k % 3 = 0 then 'confirmed' else 'checked_in' end
        when k % 11 = 0 then 'cancelled' when k % 7 = 0 then 'pending' else 'confirmed' end;
      insert into hotel.reservations(request_id,guest_id,branch_id,arrival,departure,guests,status,checked_in_at,checked_out_at,created_at)
        values(gen_random_uuid(),gid,rm.branch_id,t+a,t+d,1 + k % 2,st,
          case when st in ('checked_in','checked_out') then (t+a)::timestamptz + interval '8 hours' end,
          case when st = 'checked_out' then (t+d)::timestamptz + interval '5 hours' end,
          least(now(), (t+a)::timestamptz - interval '9 days' + (k % 5) * interval '1 day'))
        returning id into rid;
      select c.price into nightly from hotel.categories c where c.id = rm.category_id;
      insert into hotel.room_holds(room_id,reservation_id,arrival,departure,released,nightly_rate) values(rm.id,rid,t+a,t+d,st in ('checked_out','cancelled'),nightly);
      total := nightly * len;
      if st = 'checked_out' then
        insert into hotel.payments(reservation_id,kind,amount,method,created_by,created_at) values(rid,'payment',total,case when k % 3 = 0 then 'bank_transfer' else 'card' end,admin_id,(t+d)::timestamptz + interval '5 hours');
        if not exists (select 1 from hotel.feedback fb where fb.guest_id = gid) and (select count(*) from hotel.feedback) < 10 then insert into hotel.feedback(reservation_id,guest_id,kind,rating,comment,status,reply) values(rid,gid,'review',3 + k % 3,comments[1 + k % 6],case when k % 4 = 0 then 'resolved' else 'new' end,case when k % 4 = 0 then 'Thank you for staying with us — we hope to see you again soon.' else '' end); end if;
      elsif st = 'checked_in' then
        insert into hotel.payments(reservation_id,kind,amount,method,created_by,created_at) values(rid,'payment',round(total / 2, 2),'card',admin_id,(t+a)::timestamptz + interval '9 hours');
        select id into rest from hotel.restaurants where branch_id = rm.branch_id and active limit 1;
        if rest is not null and k % 2 = 0 then
          insert into hotel.food_orders(reservation_id,restaurant_id,room_id,lines,total,status,note)
            select rid, rest, rm.id, jsonb_agg(jsonb_build_object('name',m.name,'price',m.price,'quantity',1)), sum(m.price), case when k % 3 = 0 then 'preparing' else 'delivered' end, 'Please deliver before 9 pm'
            from (select * from hotel.menu_items where restaurant_id = rest and active limit 2) m;
        end if;
        if k % 3 = 0 then insert into hotel.service_orders(reservation_id,service_id,name,price,note,status) select rid, id, name, price, 'Two shirts and a suit', 'scheduled' from hotel.services where name = 'Laundry'; end if;
        if k % 4 = 0 then insert into hotel.guest_requests(reservation_id,kind,detail,status) values(rid,'extra_bed','One extra bed for a child, please.','submitted'); end if;
      elsif st = 'confirmed' and k % 3 = 0 then
        insert into hotel.payments(reservation_id,kind,amount,method,created_by) values(rid,'payment',round(total / 4, 2),'card',admin_id);
      elsif st = 'pending' and k % 2 = 0 then
        insert into hotel.guest_requests(reservation_id,kind,detail,status) values(rid,'airport_pickup','Flight BG 147 arrives at 18:40.','submitted');
      end if;
      cur := d + case when k % 4 = 0 then 1 else 0 end;
    end loop;
  end loop;

  insert into hotel.memberships(guest_id,points) select id, 640 from hotel.profiles where email = 'amina.rahman@guest.test';
  insert into hotel.memberships(guest_id,points) select id, 2150 from hotel.profiles where email = 'daniel.okafor@guest.test';
  insert into hotel.memberships(guest_id,points) select id, 120 from hotel.profiles where email = 'rahim.chowdhury@guest.test';
  insert into hotel.feedback(reservation_id,guest_id,kind,rating,comment,status,reply)
    select r.id, r.guest_id, 'complaint', null, 'The hot water was slow in the morning.', 'resolved', 'We have serviced the boiler. Thank you for letting us know.'
    from hotel.reservations r where r.status = 'checked_out' and r.guest_id in (select id from hotel.profiles where email like '%@guest.test')
      and not exists (select 1 from hotel.feedback fb where fb.guest_id = r.guest_id) order by r.departure desc limit 1;
  -- a few guests are due to arrive today, so the front desk has check-ins to process
  with pick as (select x.id from hotel.reservations x where x.status = 'checked_in' and x.arrival < t and x.guest_id in (select dg.id from demo_guest dg) order by x.arrival desc, x.id limit 3),
  upd as (update hotel.reservations r set arrival = t, status = 'confirmed', checked_in_at = null from pick where r.id = pick.id returning r.id)
  select array_agg(id) into moved from upd;
  update hotel.room_holds set arrival = t where reservation_id = any(moved);
  delete from hotel.food_orders where reservation_id = any(moved);
  delete from hotel.service_orders where reservation_id = any(moved);
  delete from hotel.guest_requests where reservation_id = any(moved);
  -- checked-out rooms get cleaning tasks
  insert into hotel.housekeeping_tasks(room_id,employee_id,due_on,status,note)
    select h.room_id, (select id from hotel.employees where name = 'Fallah Rahman'), t, 'in_progress', 'Turnover after check-out'
    from hotel.room_holds h join hotel.reservations r on r.id = h.reservation_id where r.status = 'checked_out' and r.departure = t order by h.room_id limit 2 on conflict do nothing;
  insert into hotel.housekeeping_tasks(room_id,employee_id,due_on,note)
    select h.room_id, (select id from hotel.employees where name = 'Hanifa Akter'), t, 'Turnover after check-out'
    from hotel.room_holds h join hotel.reservations r on r.id = h.reservation_id where r.status = 'checked_out' and r.departure = t - 1 order by h.room_id limit 3 on conflict do nothing;
  update hotel.rooms set cleaning_status = 'cleaning' where id in (select room_id from hotel.housekeeping_tasks where status = 'in_progress');
  update hotel.rooms set cleaning_status = 'dirty' where id in (select room_id from hotel.housekeeping_tasks where status = 'pending');
end $$;

update hotel.guest_requests set created_at = now() - random() * interval '3 days';
update hotel.food_orders set created_at = now() - random() * interval '1 day';
update hotel.service_orders set created_at = now() - random() * interval '2 days';

-- 5. Maintenance ---------------------------------------------------------------------------
insert into hotel.maintenance_requests(branch_id,title,detail,priority,status,reported_by,employee_id,cost,resolved_at)
select v.branch, v.title, v.detail, v.priority, v.status,
  coalesce((select id from hotel.profiles where role = 'admin' order by email limit 1),(select id from hotel.profiles order by email limit 1)),
  (select id from hotel.employees where name = v.who), v.cost, case when v.status = 'resolved' then now() - interval '2 days' end
from (values
  ('dhaka','Air conditioner not cooling','Room unit rattles and blows warm air.','high','in_progress','Karim Uddin',0),
  ('dhaka','Lobby lamp flickering','Replace the driver on the central chandelier.','normal','resolved','Sabbir Ahmed',3200),
  ('cox-bazar','Poolside tile cracked','Cracked tile near the shallow end, trip hazard.','urgent','assigned','Karim Uddin',0),
  ('sylhet','Leaking tap in guest bathroom','Slow drip under the basin.','low','open',null,0)
) as v(branch,title,detail,priority,status,who,cost);

-- 6. Suppliers, inventory, purchasing and expenses --------------------------------------------------
insert into hotel.suppliers(name,contact_name,phone,email,supplies) values
  ('Fresh Harvest Traders','Mahbub Alam','+880 1711 000 111','orders@freshharvest.test','Produce, rice, dairy'),
  ('CleanPro Supplies','Sadia Haque','+880 1811 222 333','sales@cleanpro.test','Detergents, linen care, paper goods'),
  ('Haven Furnishings','Zahid Hasan','+880 1911 444 555','hello@havenfurnish.test','Furniture, bedding, fixtures')
on conflict do nothing;
insert into hotel.inventory_items(branch_id,name,category,unit,quantity,reorder_level,supplier_id)
select v.branch, v.name, v.cat, v.unit, v.qty, v.reorder, (select id from hotel.suppliers where name = v.supplier)
from (values
  ('dhaka','Basmati rice','food','kg',18,25,'Fresh Harvest Traders'),('dhaka','Fresh milk','food','litre',60,30,'Fresh Harvest Traders'),
  ('dhaka','Floor cleaner','cleaning','bottle',14,20,'CleanPro Supplies'),('dhaka','Bath towels','linen','piece',220,120,'CleanPro Supplies'),
  ('cox-bazar','Bed sheets (queen)','linen','set',80,50,'Haven Furnishings'),('sylhet','Tea leaves','food','kg',35,15,'Fresh Harvest Traders')
) as v(branch,name,cat,unit,qty,reorder,supplier);
insert into hotel.purchase_requests(item_id,quantity,status) select id, 32, 'ordered' from hotel.inventory_items where name = 'Basmati rice';
insert into hotel.expenses(branch_id,category,amount,spent_on,note) values
  ('dhaka','utilities',86500,greatest(date_trunc('month',hotel.today())::date, hotel.today()-6),'Electricity and gas'),('dhaka','marketing',24000,greatest(date_trunc('month',hotel.today())::date, hotel.today()-10),'Social media campaign'),
  ('cox-bazar','utilities',64200,greatest(date_trunc('month',hotel.today())::date, hotel.today()-5),'Electricity and water'),('cox-bazar','rent',120000,greatest(date_trunc('month',hotel.today())::date, hotel.today()-14),'Beach access lease'),
  ('sylhet','supplies',18800,greatest(date_trunc('month',hotel.today())::date, hotel.today()-4),'Garden and grounds'),('sylhet','utilities',41300,greatest(date_trunc('month',hotel.today())::date, hotel.today()-7),'Electricity');
