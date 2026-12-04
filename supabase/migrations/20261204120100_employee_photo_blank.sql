-- Forms submit an empty photo field as ''; treat that as "no photo".
alter table hotel.employees drop constraint if exists employees_photo_check;
alter table hotel.employees add constraint employees_photo_check check (photo is null or photo = '' or photo ~ '^https://[^[:space:]]+$');
