
from pathlib import Path
from getpass import getpass
import re
import io
import time

import polars as pl
import psycopg2
from psycopg2 import sql


# 1. Project configuration

ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = ROOT / "data/processed/scada_clean.parquet"

DB_HOST = "localhost"
DB_PORT = 5432
DB_NAME = "wind_energy_db"
DB_USER = "postgres"

SCHEMA = "staging"
TABLE = "scada_clean"

start_time = time.time()


# 2. Load cleaned Parquet data

print("Loading cleaned SCADA data...")

df = pl.read_parquet(DATA_PATH)

print(f"Rows: {df.height:,}")
print(f"Columns: {df.width}")


# 3. Standardize column names

def to_snake_case(name):
    name = re.sub(r"(.)([A-Z][a-z]+)", r"\1_\2", name)
    name = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name)
    return name.lower()


df = df.rename({
    col: to_snake_case(col)
    for col in df.columns
})


# 4. Map Polars types to PostgreSQL types

def postgres_type(dtype):

    if dtype == pl.Boolean:
        return "BOOLEAN"

    if dtype == pl.Date:
        return "DATE"

    if isinstance(dtype, pl.Datetime):
        return "TIMESTAMP"

    if dtype.is_integer():
        return "BIGINT"

    if dtype.is_float():
        return "DOUBLE PRECISION"

    return "TEXT"


column_definitions = [
    sql.SQL("{} {}").format(
        sql.Identifier(name),
        sql.SQL(postgres_type(dtype))
    )
    for name, dtype in df.schema.items()
]

table_name = sql.Identifier(SCHEMA, TABLE)


# 5. Secure database connection

password = getpass("PostgreSQL password: ")

conn = psycopg2.connect(
    host=DB_HOST,
    port=DB_PORT,
    dbname=DB_NAME,
    user=DB_USER,
    password=password
)

del password

print("Connected to PostgreSQL successfully.")


# 6. Create table and bulk load data

try:

    with conn.cursor() as cur:

        cur.execute(
            sql.SQL("CREATE SCHEMA IF NOT EXISTS {}")
            .format(sql.Identifier(SCHEMA))
        )

        cur.execute(
            sql.SQL("DROP TABLE IF EXISTS {}")
            .format(table_name)
        )

        cur.execute(
            sql.SQL("CREATE TABLE {} ({})").format(
                table_name,
                sql.SQL(", ").join(column_definitions)
            )
        )

        print("Staging table created.")

        buffer = io.StringIO()

        df.write_csv(
            buffer,
            include_header=False,
            null_value="\\N"
        )

        buffer.seek(0)

        print("Bulk loading SCADA records...")

        copy_query = sql.SQL(
            "COPY {} ({}) FROM STDIN "
            "WITH (FORMAT CSV, NULL '\\N')"
        ).format(
            table_name,
            sql.SQL(", ").join(
                sql.Identifier(col)
                for col in df.columns
            )
        )

        cur.copy_expert(
            copy_query.as_string(conn),
            buffer
        )

        buffer.close()


        # 7. Validate imported records

        cur.execute(
            sql.SQL("SELECT COUNT(*) FROM {}")
            .format(table_name)
        )

        loaded_rows = cur.fetchone()[0]

        if loaded_rows != df.height:
            raise ValueError("Row count mismatch!")

        conn.commit()

        print("\n" + "=" * 50)
        print("POSTGRESQL LOAD REPORT")
        print("=" * 50)

        print(f"Source rows: {df.height:,}")
        print(f"Loaded rows: {loaded_rows:,}")
        print(f"Columns: {df.width}")
        print(f"Target: {SCHEMA}.{TABLE}")
        print("Validation: PASSED")
        print(f"Duration: {time.time() - start_time:.2f} seconds")
        print("=" * 50)

except Exception:

    conn.rollback()
    raise

finally:

    conn.close()
    print("Database connection closed.")
