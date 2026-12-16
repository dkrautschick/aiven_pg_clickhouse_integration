-- PostgreSQL: a read-only role for the federation by hand (listings 23 and 24). The two integrations do not need it.
-- Choose a password and use the same one for <PG_RO_PASSWORD> in listings 23 and 24.
CREATE ROLE ch_reader LOGIN PASSWORD '<PG_RO_PASSWORD>';
GRANT USAGE ON SCHEMA public TO ch_reader;
GRANT SELECT ON beer_sales TO ch_reader;
