-- OUR WORLD IN DATA - CO2 EMISSIONS
CREATE TABLE owid_co2 AS --SELECT tambien funcionaria
    SELECT *
    FROM read_csv_auto ('https://raw.githubusercontent.com/owid/co2-data/master/owid-co2-data.csv');

-- OUR WORLD IN DATA - ENERGY
SELECT * FROM read_csv_auto('https://raw.githubusercontent.com/owid/energy-data/master/owid-energy-data.csv');