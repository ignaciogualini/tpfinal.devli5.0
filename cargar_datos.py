# Importación de librerías
from pathlib import Path  # manejo de rutas de carpetas y files
from urllib.request import urlretrieve  # descarga de archivos desde AWS S3
import pandas as pd  # manejo de dataframes
from sqlalchemy import create_engine, text  # conexión entre python y psql

# Lectura de credenciales desde .env
def leer_env(ruta='.env'):
    env = {}
    for linea in Path(ruta).read_text(encoding='utf-8').splitlines():
        linea = linea.strip()
        # Ignora líneas vacías, comentarios o sin el signo '='
        if not linea or linea.startswith("#") or '=' not in linea:
            continue
        clave, valor = linea.split('=', 1)  # Divide solo en el primer signo '='
        env[clave.strip()] = valor.strip()
    return env

env = leer_env()

# URL base del bucket S3 (solo lectura pública)
S3_BASE_URL = env.get(
    "S3_BASE_URL",
    "https://bucket-tpfinaldevli.s3.us-east-2.amazonaws.com/parquet",
).rstrip("/")

# Conexión con psql
engine = create_engine(
    f"postgresql+psycopg2://{env['POSTGRES_USER']}:{env['POSTGRES_PASSWORD']}"
    f"@localhost:{env.get('POSTGRES_PORT', '5432')}/{env['POSTGRES_DB']}"
)

# Manipulación de tablas y carga de parquet a psql
DATA_DIR = Path('data')
DATA_DIR.mkdir(exist_ok=True)  # Crea la carpeta data/ si no existe

# Lista de tuplas = [(nombre_en_psql, archivo_parquet, filtrar_desde_2021?), ...]
TABLAS = [
    ("plants", "core_eia__entity_plants.parquet", False),
    ("plants_yearly", "core_eia860__scd_plants.parquet", True),
    ("utilities_yearly", "core_eia860__scd_utilities.parquet", True),
    ("energy_sources", "core_eia__codes_energy_sources.parquet", False),
    ("monthly_generation_fuel", "core_eia923__monthly_generation_fuel.parquet", True),
    ("monthly_generation_fuel_nuclear", "core_eia923__monthly_generation_fuel_nuclear.parquet", True),
]

# Descarga automática desde AWS S3 solo si falta algún archivo en data/
for _, archivo, _ in TABLAS:
    ruta = DATA_DIR / archivo
    if not ruta.exists():
        url = f"{S3_BASE_URL}/{archivo}"
        print(f"[S3] Descargando {archivo}...")
        urlretrieve(url, ruta)
        print(f"[OK] Guardado en {ruta}")

with engine.begin() as conn:
    conn.execute(text(
        "DROP TABLE IF EXISTS public.monthly_generation_fuel_nuclear, "
        "public.monthly_generation_fuel, public.plants_yearly, "
        "public.utilities_yearly, public.plants, public.energy_sources CASCADE;"
    ))

for nombre_tabla, archivo, filtrar_fecha in TABLAS:
    ruta = DATA_DIR / archivo

    # Lee el archivo Parquet (usa pyarrow por debajo) y lo carga en un DataFrame
    df = pd.read_parquet(ruta)

    # Recorta el histórico desde 2021 para mantener un volumen ágil en AWS (2 GB RAM)
    if filtrar_fecha and "report_date" in df.columns:
        df["report_date"] = pd.to_datetime(df["report_date"])
        df = df[df["report_date"] >= "2021-01-01"]

    # Crea/reemplaza la tabla en el schema 'public' y sube los datos en lotes de 5.000 filas
    df.to_sql(
        nombre_tabla,
        engine,
        schema="public",
        if_exists="replace",
        index=False,      # No guarda el índice numérico automático de pandas
        chunksize=5000,   # Inserta de a bloques para consumir menos memoria
    )
    print(f"[OK] {nombre_tabla}: {len(df):,} filas cargadas")


## Limpieza y aplicación de constraints
sql_limpieza_const = Path('sql/01_limpiar_y_constraints.sql').read_text(encoding='utf-8')
with engine.begin() as conn:
    conn.execute(text(sql_limpieza_const))
print("[OK] Limpieza y constraints aplicadas desde sql/01_limpiar_y_constraints.sql")


## Creación del modelo estrella
sql_estrella_path = Path("sql/03_modelo_estrella.sql")
sql_estrella = sql_estrella_path.read_text(encoding="utf-8")

with engine.begin() as conn:
    conn.execute(text(sql_estrella))

print(f"[OK] Modelo estrella creado desde {sql_estrella_path}")