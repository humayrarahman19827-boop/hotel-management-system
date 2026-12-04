-- The hotel group is now called Nestora.
update hotel.branches set name = replace(name, 'Stayra', 'Nestora') where name like 'Stayra%';
