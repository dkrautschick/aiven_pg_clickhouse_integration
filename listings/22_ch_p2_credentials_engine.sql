-- Path 2 with managed credentials (b): a permanent table of your own design, again without a password in the DDL.
CREATE TABLE IF NOT EXISTS beer.p2_cred_beer_sales
(
    id          Int64,
    sold_at     DateTime64(6, 'UTC'),
    country     String,
    beer_name   String,
    channel     String,
    customer_id Int32,
    liters      Float64,
    price_eur   Float64,
    updated_at  DateTime64(6, 'UTC')
)
ENGINE = PostgreSQL(`service_beer-pg`, database = 'defaultdb', table = 'beer_sales', schema = 'public');
