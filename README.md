# TP Final – Bootcamp 5.0 Data & Cloud (Devlights)

## Descripción del proyecto
Proyecto de ingeniería y análisis de datos aplicado al sector energético (generación eléctrica, consumo de combustibles y transición energética). A partir de una base de datos transaccional normalizada en **PostgreSQL**, se construye un modelo analítico (esquema estrella) para analizar generación neta (MWh), consumo térmico (MMBtu), eficiencia y distribución geográfica de plantas en **Metabase**, desplegado con **Docker** en **AWS EC2**.

## Fuente de datos
Los datos provienen del **[Public Utility Data Liberation Project (PUDL)](https://catalyst.coop/pudl/)** de *Catalyst Cooperative*, descargados desde el **[PUDL Data Viewer](https://data.catalyst.coop/)** (datos públicos estandarizados de los formularios EIA-860 y EIA-923 de EE. UU.).

Se utilizan 5 tablas normalizadas (`core_*`) en formato `.parquet`, que **no se versionan en Git** (están ignoradas en `.gitignore`) para mantener el repositorio liviano:
- `core_eia__entity_plants.parquet`: datos fijos y geolocalización de plantas.
- `core_eia860__scd_plants.parquet`: atributos anuales de plantas y relación con operadoras.
- `core_eia860__scd_utilities.parquet`: empresas eléctricas operadoras/propietarias.
- `core_eia__codes_energy_sources.parquet`: catálogo de combustibles y fuentes de energía.
- `core_eia923__monthly_generation_fuel.parquet`: generación neta y consumo de combustible mensual (relación N:N entre plantas y combustibles).

## Flujo de carga (`.parquet` → PostgreSQL)
El script `cargar_datos.py` lee las credenciales desde `.env`, carga los 5 archivos `.parquet` de la carpeta `data/` sin modificarlos, filtra los registros históricos desde **2021** para optimizar el consumo de recursos en la instancia EC2, y crea las tablas en el schema `public` de PostgreSQL.

## Cómo levantarlo en local
1. Copiar `.env.sample` a `.env` y completar con contraseñas seguras (solo caracteres alfanuméricos):
   ```bash
   cp .env.sample .env
   ```
2. Levantar PostgreSQL, pgAdmin y Metabase con Docker:
   ```bash
   docker compose up -d
   ```
3. Crear el entorno virtual, instalar dependencias y cargar los `.parquet` en PostgreSQL:
   ```bash
   python -m venv .venv
   # En PowerShell: .\.venv\Scripts\Activate.ps1
   # En Git Bash / Linux / Mac: source .venv/Scripts/activate
   pip install -r requirements.txt
   python cargar_datos.py
   ```
4. Acceder a **pgAdmin** en `http://localhost:8080` y a **Metabase** en `http://localhost:4000`.

## Stack utilizado
- **Datos y ETL:** Python (`pandas`, `pyarrow`, `SQLAlchemy`, `psycopg2`), PostgreSQL, SQL
- **BI y administración:** Metabase, pgAdmin
- **Infraestructura:** Docker, Docker Compose, Git/GitHub, AWS EC2 (Linux)