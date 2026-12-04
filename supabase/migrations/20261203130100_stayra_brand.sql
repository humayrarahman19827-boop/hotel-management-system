-- The hotel group is now called Nestora.
update hotel.branches set name = replace(name, 'Redmere', 'Nestora') where name like 'Redmere%';
