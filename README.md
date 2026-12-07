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

## Alcance del MVP

### Qué entra en la demo
- Base de datos transaccional normalizada en **PostgreSQL** con 5 tablas de PUDL (EIA-860 y EIA-923), relación N:N entre plantas y combustibles, y registros desde **2021**.
- Script reproducible de ingesta en Python (`cargar_datos.py`) desde archivos `.parquet`.
- Desnormalización y creación del **modelo estrella** en un schema analítico separado (`analytics`).
- Dashboard interactivo en **Metabase** con pestañas de KPIs, tendencias temporales, rankings y segmentación geográfica (mapa), más filtros globales.
- Despliegue en **AWS EC2** con **Docker Compose** y acceso público por IP + Security Group.

### Qué queda afuera del MVP
- Histórico completo anterior a 2021 (recortado para ajustarse a la instancia *free tier* de 2 GB de RAM).
- Configuración de dominio propio, certificado SSL/HTTPS y Elastic IP fija.
- Orquestación automática de recargas periódicas (ej. Airflow/cron) y tablas adicionales de PUDL (costos de combustible o emisiones horarias CEMS).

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