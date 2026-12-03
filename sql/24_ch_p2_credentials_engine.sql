-- Path 2, managed credentials (b): the permanent table, again without a password in the DDL.
CREATE TABLE IF NOT EXISTS ${CH_DB}.p2_cred_beer_sales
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
ENGINE = PostgreSQL(`${CRED_COLLECTION}`, database = '${PG_DB}', table = 'beer_sales', schema = '${PG_SCHEMA}');
