alter table hotel.employees add column photo text check (photo is null or photo ~ '^https://[^[:space:]]+$');
update hotel.collections set columns = columns || array['photo'] where resource = 'employees';
