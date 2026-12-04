-- New records skip blank (null) fields so column defaults apply; updates can still clear a field.
create or replace function hotel.catalog(p jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare
  collection hotel.collections;
  operation text := coalesce(p->>'operation','list');
  record_id text := nullif(p->>'id','');
  record_data jsonb := coalesce(p->'data','{}');
  management boolean := coalesce((p->>'manage')::boolean,false);
  result jsonb;
  names text;
  values_sql text;
  assignments text;
begin
  select * into collection from hotel.collections where resource = p->>'resource';
  if not found then raise exception 'Unknown collection.'; end if;
  if management or operation <> 'list' or not collection.public_listing then
    perform hotel.require_role(array[]::text[]);
  end if;
  if operation = 'list' then
    execute format('select coalesce(jsonb_agg(to_jsonb(r) order by id),''[]'') from hotel.%I r%s',
      collection.resource, case when not management and collection.archive then ' where active' else '' end)
      into result;
  elsif operation = 'save' then
    if jsonb_typeof(record_data) <> 'object' then raise exception 'Enter valid record fields.'; end if;
    select string_agg(format('%I',c),','), string_agg(format('x.%I',c),','), string_agg(format('%1$I = x.%1$I',c),',')
      into names, values_sql, assignments
      from unnest(collection.columns) as allowed(c) where record_data ? c and (record_id is null or c <> 'id')
        and (record_id is not null or jsonb_typeof(record_data->c) is distinct from 'null');
    if names is null then raise exception 'Enter at least one field.'; end if;
    if record_id is null then
      execute format('insert into hotel.%1$I as r (%2$s) select %3$s from jsonb_populate_record(null::hotel.%1$I,$1) x returning to_jsonb(r)',
        collection.resource,names,values_sql) into result using record_data;
    else
      execute format('update hotel.%1$I r set %2$s from jsonb_populate_record(null::hotel.%1$I,$1) x where r.id::text=$2 returning to_jsonb(r)',
        collection.resource,assignments) into result using record_data,record_id;
      if result is null then raise exception 'Record no longer exists.'; end if;
    end if;
  elsif operation = 'remove' then
    execute format('%1$s hotel.%2$I %3$s where id::text=$1',
      case when collection.archive then 'update' else 'delete from' end,
      collection.resource, case when collection.archive then 'set active=false' else '' end) using record_id;
    result := 'null';
  else
    raise exception 'Unknown collection operation.';
  end if;
  return result;
end;
$$;
