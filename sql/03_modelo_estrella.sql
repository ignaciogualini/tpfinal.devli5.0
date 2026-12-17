-- Creo esquema analytics para el modelo estrella
DROP SCHEMA IF EXISTS analytics CASCADE;
CREATE SCHEMA analytics;

-- Creo tabla dim_date con CTAS
CREATE TABLE analytics.dim_date AS
SELECT DISTINCT
	report_date AS date_id,
	EXTRACT(YEAR FROM report_date)::int AS anio,
    EXTRACT(QUARTER FROM report_date)::int AS trimestre,
    EXTRACT(MONTH FROM report_date)::int AS mes,
	CASE EXTRACT(MONTH FROM report_date)::int
        WHEN 1  THEN 'Enero'      WHEN 2  THEN 'Febrero'
        WHEN 3  THEN 'Marzo'      WHEN 4  THEN 'Abril'
        WHEN 5  THEN 'Mayo'       WHEN 6  THEN 'Junio'
        WHEN 7  THEN 'Julio'      WHEN 8  THEN 'Agosto'
        WHEN 9  THEN 'Septiembre' WHEN 10 THEN 'Octubre'
        WHEN 11 THEN 'Noviembre'  WHEN 12 THEN 'Diciembre'
    END AS nombre_mes,
	CASE WHEN EXTRACT(MONTH FROM report_date) <= 6
         THEN 1 ELSE 2 END AS semestre
FROM public.monthly_generation_fuel
ORDER BY report_date;

ALTER TABLE analytics.dim_date
    ADD CONSTRAINT pk_dim_date PRIMARY KEY (date_id);

-- Creo tabla dim_energy_source con CTAS
CREATE TABLE analytics.dim_energy_source AS
SELECT
    code AS energy_source_code,
    label,
    description,
    fuel_group_eia,
    fuel_derived_from,
    fuel_phase,
    fuel_units,
    fuel_type_code_pudl,
    min_fuel_mmbtu_per_unit,
    max_fuel_mmbtu_per_unit
FROM public.energy_sources;

ALTER TABLE analytics.dim_energy_source
    ADD CONSTRAINT pk_dim_energy_source PRIMARY KEY (energy_source_code);

-- Creo la tabla dim_prime_mover con CTAS
CREATE TABLE analytics.dim_prime_mover AS
SELECT DISTINCT
    prime_mover_code,
    CASE prime_mover_code
        WHEN 'ST' THEN 'Turbina de vapor'
        WHEN 'GT' THEN 'Turbina de gas'
        WHEN 'CA' THEN 'Ciclo combinado - Vapor'
        WHEN 'CT' THEN 'Ciclo combinado - Gas'
        WHEN 'CS' THEN 'Ciclo combinado - Eje único'
        WHEN 'IC' THEN 'Motor de combustión interna'
        WHEN 'PV' THEN 'Solar fotovoltaica'
        WHEN 'CP' THEN 'Solar térmica concentrada'
        WHEN 'WT' THEN 'Turbina eólica terrestre'
        WHEN 'WS' THEN 'Turbina eólica marina'
        WHEN 'HY' THEN 'Hidráulica convencional'
        WHEN 'PS' THEN 'Hidráulica de bombeo'
        WHEN 'BA' THEN 'Almacenamiento en baterías'
        WHEN 'FC' THEN 'Celda de combustible'
        WHEN 'BT' THEN 'Turbina binaria (geotérmica)'
        ELSE 'Otra tecnología (' || prime_mover_code || ')'
    END AS tecnologia_descripcion
FROM public.monthly_generation_fuel;

ALTER TABLE analytics.dim_prime_mover
    ADD CONSTRAINT pk_dim_prime_mover PRIMARY KEY (prime_mover_code);

-- 

CREATE TABLE analytics.dim_plant AS
WITH latest_plant_year AS (
	SELECT DISTINCT ON(plant_id_eia)
		plant_id_eia,
        report_date,
        utility_id_eia,
        sector_name_eia,
        nerc_region,
        balancing_authority_code_eia,
        balancing_authority_name_eia,
        energy_storage,
        grid_voltage_1_kv,
        ferc_cogen_status
    FROM public.plants_yearly
    ORDER BY plant_id_eia, report_date DESC
)
SELECT
    p.plant_id_eia,
    p.plant_name_eia,
    p.city,
    p.state,
    p.county,
    p.latitude,
    p.longitude,
    p.timezone,
    COALESCE(py.sector_name_eia, 'Sin dato') AS sector_name_eia,
    COALESCE(py.nerc_region, 'Sin dato') AS nerc_region,
    COALESCE(py.balancing_authority_name_eia, 'Sin dato') AS balancing_authority,
    py.energy_storage,
    py.grid_voltage_1_kv,
    py.ferc_cogen_status,
    py.utility_id_eia,
    COALESCE(uy.entity_type, 'Sin dato') AS utility_entity_type,
    COALESCE(uy.state, 'Sin dato') AS utility_state
FROM public.plants p
LEFT JOIN latest_plant_year py ON p.plant_id_eia = py.plant_id_eia
LEFT JOIN public.utilities_yearly uy ON py.utility_id_eia = uy.utility_id_eia AND py.report_date = uy.report_date;

ALTER TABLE analytics.dim_plant
    ADD CONSTRAINT pk_dim_plant PRIMARY KEY (plant_id_eia);

CREATE TABLE analytics.fact_generation_fuel AS
WITH unificado AS (
    SELECT
        report_date AS date_id,
        plant_id_eia,
        energy_source_code,
        prime_mover_code,
        SUM(net_generation_mwh)                  AS net_generation_mwh,
        SUM(fuel_consumed_mmbtu)                 AS fuel_consumed_mmbtu,
        SUM(fuel_consumed_for_electricity_mmbtu) AS fuel_consumed_for_electricity_mmbtu,
        SUM(fuel_consumed_units)                 AS fuel_consumed_units
    FROM (
        SELECT
            report_date, plant_id_eia, energy_source_code, prime_mover_code,
            net_generation_mwh, fuel_consumed_mmbtu,
            fuel_consumed_for_electricity_mmbtu, fuel_consumed_units
        FROM public.monthly_generation_fuel
        UNION ALL
        SELECT
            report_date, plant_id_eia, energy_source_code, prime_mover_code,
            net_generation_mwh, fuel_consumed_mmbtu,
            fuel_consumed_for_electricity_mmbtu, fuel_consumed_units
        FROM public.monthly_generation_fuel_nuclear
    ) t
    GROUP BY report_date, plant_id_eia, energy_source_code, prime_mover_code
)
SELECT
    date_id,
    plant_id_eia,
    energy_source_code,
    prime_mover_code,
    net_generation_mwh,
    fuel_consumed_mmbtu,
    fuel_consumed_for_electricity_mmbtu,
    fuel_consumed_units,
    CASE
        WHEN net_generation_mwh > 0
         AND fuel_consumed_for_electricity_mmbtu > 0
        THEN ROUND((fuel_consumed_for_electricity_mmbtu / net_generation_mwh)::numeric, 4)
        ELSE NULL
    END AS heat_rate_mmbtu_per_mwh,
    CASE
        WHEN net_generation_mwh > 0
         AND fuel_consumed_for_electricity_mmbtu > 0
         AND (3.41214 * net_generation_mwh / fuel_consumed_for_electricity_mmbtu) <= 1.0
        THEN ROUND(((3.41214 * net_generation_mwh / fuel_consumed_for_electricity_mmbtu) * 100)::numeric, 2)
        ELSE NULL
    END AS thermal_efficiency_pct
FROM unificado;

ALTER TABLE analytics.fact_generation_fuel
    ADD CONSTRAINT pk_fact_generation_fuel
        PRIMARY KEY (date_id, plant_id_eia, energy_source_code, prime_mover_code),
    ADD CONSTRAINT fk_fact_date
        FOREIGN KEY (date_id) REFERENCES analytics.dim_date (date_id),
    ADD CONSTRAINT fk_fact_plant
        FOREIGN KEY (plant_id_eia) REFERENCES analytics.dim_plant (plant_id_eia),
    ADD CONSTRAINT fk_fact_energy_source
        FOREIGN KEY (energy_source_code) REFERENCES analytics.dim_energy_source (energy_source_code),
    ADD CONSTRAINT fk_fact_prime_mover
        FOREIGN KEY (prime_mover_code) REFERENCES analytics.dim_prime_mover (prime_mover_code);

-- Índices sobre las claves foráneas para acelerar filtros y agrupaciones en Metabase
CREATE INDEX idx_fact_date          ON analytics.fact_generation_fuel (date_id);
CREATE INDEX idx_fact_plant         ON analytics.fact_generation_fuel (plant_id_eia);
CREATE INDEX idx_fact_energy_source ON analytics.fact_generation_fuel (energy_source_code);
CREATE INDEX idx_fact_prime_mover   ON analytics.fact_generation_fuel (prime_mover_code);

ANALYZE;