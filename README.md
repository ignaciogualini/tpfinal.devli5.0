# TP Final – Bootcamp 5.0 Data & Cloud (Devlights)

## Descripción del proyecto
Proyecto de ingeniería y análisis de datos aplicado al sector energético (generación eléctrica, consumo de combustibles, eficiencia térmica y transición energética). A partir de una base de datos transaccional normalizada en PostgreSQL, se realiza una limpieza y validación de integridad referencial y se construye un modelo analítico (esquema estrella) para analizar generación neta (MWh/TWh), consumo térmico (MMBtu), eficiencia ponderada y distribución geográfica de plantas en Metabase, desplegado con Docker en AWS EC2 y respaldado con AWS S3.

## Fuente de datos
Los datos provienen del [Public Utility Data Liberation Project (PUDL)](https://catalyst.coop/pudl/) de Catalyst Cooperative, descargados desde el [PUDL Data Viewer](https://data.catalyst.coop/) (datos públicos estandarizados de los formularios EIA-860 y EIA-923 de EE. UU.).

Se utilizan 6 tablas normalizadas (`core_*`) en formato `.parquet`, que no se versionan en Git (están ignoradas en `.gitignore`) sino que se alojan en AWS S3 (`bucket-tpfinaldevli`, región `us-east-2`) para mantener el repositorio liviano y reproducible:
- `core_eia__entity_plants.parquet`: datos fijos y geolocalización de plantas (`20.107` filas).
- `core_eia860__scd_plants.parquet`: atributos anuales de plantas y relación con operadoras (`94.654` filas).
- `core_eia860__scd_utilities.parquet`: empresas eléctricas operadoras/propietarias (`47.325` filas).
- `core_eia__codes_energy_sources.parquet`: catálogo de combustibles y fuentes de energía (`42` filas).
- `core_eia923__monthly_generation_fuel.parquet`: generación neta y consumo de combustible mensual para centrales no nucleares — relación N:N entre plantas y combustibles (`1.039.998` filas desde 2021).
- `core_eia923__monthly_generation_fuel_nuclear.parquet`: generación neta y consumo térmico mensual de centrales nucleares por unidad nuclear (`6.349` filas desde 2021).

## Alcance del MVP

### Qué entra en la demo
- Base de datos transaccional normalizada (`public`) en PostgreSQL 16 con las 6 tablas de PUDL desde 2021 (incluyendo generación nuclear EIA-923), limpieza de nulos, 6 claves primarias, 6 claves foráneas y 0 registros huérfanos.
- Pipeline ETL reproducible en Python (`cargar_datos.py`) con descarga automática de `.parquet` desde AWS S3 y ejecución integrada de limpieza y modelado SQL.
- Desnormalización y creación del modelo estrella en un schema analítico separado (`analytics`) que unifica la generación convencional y nuclear (`UNION ALL` + agregación por planta, fecha, fuente y tecnología) con métricas energéticas derivadas (`heat_rate_mmbtu_per_mwh` y `thermal_efficiency_pct`).
- Respaldo completo (`pudl_completo.sql`, ~144 MB) generado con `pg_dump` y alojado en AWS S3 para despliegues livianos sin ejecutar `pandas` en producción.
- Dashboard interactivo en Metabase con 2 pestañas (KPIs, evolución anual con 2026 marcado como parcial, Pareto 80/20, estacionalidad, mapas paralelos y rankings Top 10), filtros globales y usuario dedicado de solo lectura para evaluación.
- Despliegue en AWS EC2 (`t3.small`, Amazon Linux 2023) con Docker Compose, memoria swap de 2 GB, puerto `5432` aislado en red interna y Security Group configurado (`pgAdmin` restringido por IP).

### Qué queda afuera del MVP
- Histórico completo anterior a 2021 (recortado para ajustarse a la instancia de 2 GB de RAM).
- Configuración de dominio propio, certificado SSL/HTTPS y Elastic IP fija.
- Orquestación automática de recargas periódicas (ej. Airflow/cron) y tablas adicionales de PUDL (costos de combustible o emisiones horarias CEMS).

## Estructura del repositorio
```text
tpfinal.devli5.0/
├── cargar_datos.py                  # Pipeline ETL local (S3 → public → limpieza → analytics)
├── docker-compose.yml               # Servicios: postgres-db, pgadmin y metabase
├── .env.sample                      # Plantilla de variables de entorno
├── .gitignore                       # Excluye .env, .venv/, data/*.parquet y dataset/*.sql
├── requirements.txt                 # Dependencias Python
├── sql/
│   ├── 01_limpiar_y_constraints.sql # Eliminación de columnas >90% nulas, imputaciones, PKs y FKs
│   ├── 02_validacion_de_datos.sql   # Consultas de auditoría de nulos e integridad referencial
│   └── 03_modelo_estrella.sql       # Creación del esquema analytics (fact + 4 dims + índices)
├── data/                            # (Gitignored) Archivos .parquet descargados desde S3
└── dataset/                         # (Gitignored) Dump pudl_completo.sql para restore en EC2
```

## Flujo de trabajo y modelo analítico
El proyecto separa el procesamiento pesado del despliegue en la nube usando AWS S3 como almacenamiento intermedio:

1. **ETL local (`cargar_datos.py`)**: lee `.env`, descarga automáticamente los `.parquet` faltantes desde S3 (`parquet/`), filtra registros desde `2021-01-01`, carga las 6 tablas en `public`, ejecuta `sql/01_limpiar_y_constraints.sql` y construye el esquema `analytics` con `sql/03_modelo_estrella.sql`:
   - `analytics.fact_generation_fuel`: unifica generación convencional y nuclear (`UNION ALL` agrupado al grano planta-fecha-fuente-tecnología) con métricas de generación (MWh), consumo (MMBtu), heat rate y eficiencia térmica (`1 MWh = 3,41214 MMBtu`).
   - `analytics.dim_plant`: dimensión desnormalizada (`plants` + último registro de `plants_yearly` y `utilities_yearly`).
   - `analytics.dim_date`, `analytics.dim_energy_source` y `analytics.dim_prime_mover`.
2. **Backup hacia S3**: se exportan ambos esquemas (`public` y `analytics`) en `dataset/pudl_completo.sql` con `pg_dump` y se sube a S3 (`db/`).
3. **Despliegue en EC2**: la instancia descarga únicamente `pudl_completo.sql` desde S3 en `dataset/` y PostgreSQL lo restaura automáticamente al iniciar mediante `/docker-entrypoint-initdb.d`.

## Cómo levantarlo en local
1. Clonar el repositorio, copiar `.env.sample` a `.env` y completar con contraseñas seguras (solo caracteres alfanuméricos):
   ```bash
   git clone [https://github.com/ignaciogualini/tpfinal.devli5.0.git](https://github.com/ignaciogualini/tpfinal.devli5.0.git)
   cd tpfinal.devli5.0
   cp .env.sample .env
   ```
2. Levantar PostgreSQL, pgAdmin y Metabase con Docker:
   ```bash
   docker compose up -d
   ```
3. Crear el entorno virtual, instalar dependencias y ejecutar el pipeline completo (descarga `.parquet` desde S3 + carga `public` + limpieza + creación de `analytics`):
   ```bash
   python -m venv .venv
   # En PowerShell: .\.venv\Scripts\Activate.ps1
   # En Git Bash / Linux / Mac: source .venv/bin/activate
   pip install -r requirements.txt
   python cargar_datos.py
   ```
4. Acceder a pgAdmin en `http://localhost:8080` y a Metabase en `http://localhost:4000`.

(Opcional) Generar el dump completo para despliegue en la nube:
```bash
docker exec tp_final_postgres pg_dump -U pudl_admin -d pudl_db --clean --if-exists -f /tmp/pudl_completo.sql
docker cp tp_final_postgres:/tmp/pudl_completo.sql ./dataset/pudl_completo.sql
```

## Despliegue en AWS EC2
Instancia: Amazon Linux 2023, tipo `t3.small` (2 GB RAM), volumen 8 GiB EBS (`gp3`), región Ohio (`us-east-2`).

1. **Instalar Git, Docker y Docker Compose**:
   ```bash
   sudo dnf update -y
   sudo dnf install git docker -y
   sudo systemctl enable --now docker
   sudo usermod -aG docker ec2-user

   sudo mkdir -p /usr/local/lib/docker/cli-plugins
   sudo curl -SL [https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64](https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64) -o /usr/local/lib/docker/cli-plugins/docker-compose
   sudo chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
   ```
2. **Habilitar 2 GB de swap en disco** (estabilidad de memoria para Metabase + PostgreSQL en 2 GB RAM):
   ```bash
   sudo dd if=/dev/zero of=/swapfile bs=128M count=16
   sudo chmod 600 /swapfile
   sudo mkswap /swapfile
   sudo swapon /swapfile
   echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
   ```
3. **Clonar el repo, configurar `.env` y descargar `pudl_completo.sql` desde S3**:
   ```bash
   git clone [https://github.com/ignaciogualini/tpfinal.devli5.0.git](https://github.com/ignaciogualini/tpfinal.devli5.0.git)
   cd tpfinal.devli5.0
   cp .env.sample .env
   nano .env   # Configurar contraseñas seguras solo alfanuméricas

   mkdir -p dataset
   curl -L -o dataset/pudl_completo.sql [https://bucket-tpfinaldevli.s3.us-east-2.amazonaws.com/db/pudl_completo.sql](https://bucket-tpfinaldevli.s3.us-east-2.amazonaws.com/db/pudl_completo.sql)
   ```
4. **Aislar PostgreSQL y levantar contenedores**:
   Comentar la sección `ports:` de `postgres-db` en `docker-compose.yml` para que el puerto `5432` solo sea accesible dentro de la red interna de Docker, y ejecutar:
   ```bash
   sudo docker compose up -d
   sudo docker ps
   ```
5. **Security Group (Inbound rules)**:
   - Puerto `22` (SSH): restringido a `My IP`.
   - Puerto `4000` (Metabase): abierto (`0.0.0.0/0`), acceso por `http://<IP_PUBLICA>:4000` con usuario dedicado de solo lectura para evaluación.
   - Puerto `8080` (pgAdmin): restringido a `My IP` (y contenedor pausado con `sudo docker stop tp_final_pgadmin` mientras no se usa para liberar RAM).
   - Puerto `5432` (PostgreSQL): cerrado hacia internet.

## Stack utilizado
- **Datos y ETL:** Python (`pandas`, `pyarrow`, `SQLAlchemy`, `psycopg2-binary`), PostgreSQL 16, SQL
- **BI y administración:** Metabase, pgAdmin 4
- **Infraestructura y Cloud:** Docker, Docker Compose, Git/GitHub, AWS S3, AWS EC2 (Amazon Linux 2023)