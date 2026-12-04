-- Payroll in reports is prorated to the days in the chosen period (30-day month basis).
create or replace function hotel.report_summary(p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare
  from_date date := coalesce(nullif(p->>'from','')::date, date_trunc('month',hotel.today())::date);
  to_date date := coalesce(nullif(p->>'to','')::date, hotel.today());
  month_count int;
  result jsonb;
  months jsonb;
begin
  perform hotel.require_role(array[]::text[]);
  if to_date < from_date or to_date-from_date > 800 then raise exception 'Choose a valid report period.'; end if;
  month_count := (extract(year from to_date)*12+extract(month from to_date))::int-(extract(year from from_date)*12+extract(month from from_date))::int+1;
  select coalesce(jsonb_agg(row_data order by (row_data->>'revenue')::numeric desc),'[]') into result from (
    select jsonb_build_object('branch_id',b.id,'branch',b.name,
      'reservations',(select count(*) from hotel.reservations r where r.branch_id=b.id and r.arrival between from_date and to_date),
      'cancellations',(select count(*) from hotel.reservations r where r.branch_id=b.id and r.arrival between from_date and to_date and r.status='cancelled'),
      'room_nights',booked.nights,'available_nights',avail.nights,
      'occupancy',case when avail.nights=0 then 0 else round(100.0*booked.nights/avail.nights,1) end,
      'revenue',rev.amount,'expenses',exp.amount,'purchases',pur.amount,'maintenance',mnt.amount,'payroll',pay.amount,
      'profit',rev.amount-exp.amount-pur.amount-mnt.amount-pay.amount) row_data
    from hotel.branches b
    cross join lateral (select coalesce(sum(greatest(0,least(h.departure,to_date+1)-greatest(h.arrival,from_date))),0)::int nights
      from hotel.room_holds h join hotel.rooms rm on rm.id=h.room_id join hotel.reservations r on r.id=h.reservation_id
      where rm.branch_id=b.id and r.status in ('confirmed','checked_in','checked_out')) booked
    cross join lateral (select (count(*)*(to_date-from_date+1))::int nights from hotel.rooms rm where rm.branch_id=b.id and rm.active) avail
    cross join lateral (select coalesce(sum(case when y.kind='payment' then y.amount else -y.amount end),0) amount from hotel.payments y
      join hotel.reservations r on r.id=y.reservation_id where r.branch_id=b.id and (y.created_at at time zone 'Asia/Dhaka')::date between from_date and to_date) rev
    cross join lateral (select coalesce(sum(e.amount),0) amount from hotel.expenses e where e.branch_id=b.id and e.spent_on between from_date and to_date) exp
    cross join lateral (select coalesce(sum(q.cost),0) amount from hotel.purchase_requests q join hotel.inventory_items i on i.id=q.item_id
      where i.branch_id=b.id and q.status='received' and (q.received_at at time zone 'Asia/Dhaka')::date between from_date and to_date) pur
    cross join lateral (select coalesce(sum(m.cost),0) amount from hotel.maintenance_requests m where m.branch_id=b.id and m.status='resolved'
      and (m.resolved_at at time zone 'Asia/Dhaka')::date between from_date and to_date) mnt
    cross join lateral (select round(coalesce(sum(e.salary),0)*(to_date-from_date+1)/30.0,2) amount from hotel.employees e where e.branch_id=b.id and e.active) pay
    where b.active and (nullif(p->>'branch_id','') is null or b.id=p->>'branch_id')) x;
  select coalesce(jsonb_agg(m order by m->>'month'),'[]') into months from (
    select jsonb_build_object('month',to_char(d.month,'YYYY-MM'),
      'revenue',(select coalesce(sum(case when y.kind='payment' then y.amount else -y.amount end),0) from hotel.payments y join hotel.reservations r on r.id=y.reservation_id
        where date_trunc('month',y.created_at at time zone 'Asia/Dhaka')=d.month and (nullif(p->>'branch_id','') is null or r.branch_id=p->>'branch_id')),
      'costs',(select coalesce(sum(e.amount),0) from hotel.expenses e where date_trunc('month',e.spent_on)=d.month and (nullif(p->>'branch_id','') is null or e.branch_id=p->>'branch_id'))
        +(select coalesce(sum(m.cost),0) from hotel.maintenance_requests m where m.status='resolved' and date_trunc('month',m.resolved_at at time zone 'Asia/Dhaka')=d.month and (nullif(p->>'branch_id','') is null or m.branch_id=p->>'branch_id'))
        +(select coalesce(sum(q.cost),0) from hotel.purchase_requests q join hotel.inventory_items i on i.id=q.item_id where q.status='received' and date_trunc('month',q.received_at at time zone 'Asia/Dhaka')=d.month and (nullif(p->>'branch_id','') is null or i.branch_id=p->>'branch_id'))
        +(select round(coalesce(sum(e.salary),0)*(least(to_date,(d.month+interval '1 month - 1 day')::date)-greatest(from_date,d.month::date)+1)/30.0,2) from hotel.employees e where e.active and (nullif(p->>'branch_id','') is null or e.branch_id=p->>'branch_id'))) m
    from generate_series(date_trunc('month',from_date),date_trunc('month',to_date),interval '1 month') d(month)) z;
  return jsonb_build_object('from',from_date,'to',to_date,'branches',result,'months',months,
    'totals',jsonb_build_object('reservations',(select coalesce(sum((x->>'reservations')::int),0) from jsonb_array_elements(result) x),
      'cancellations',(select coalesce(sum((x->>'cancellations')::int),0) from jsonb_array_elements(result) x),
      'revenue',(select coalesce(sum((x->>'revenue')::numeric),0) from jsonb_array_elements(result) x),
      'profit',(select coalesce(sum((x->>'profit')::numeric),0) from jsonb_array_elements(result) x),
      'occupancy',(select case when sum((x->>'available_nights')::numeric)=0 then 0 else round(100.0*sum((x->>'room_nights')::numeric)/sum((x->>'available_nights')::numeric),1) end from jsonb_array_elements(result) x)));
end;
$$;
