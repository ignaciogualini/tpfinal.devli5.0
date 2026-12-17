-- Eliminar columnas administrativas con > 90% de valores faltantes

ALTER TABLE public.plants_yearly
	DROP COLUMN IF EXISTS ferc_qualifying_facility_docket_no,
	DROP COLUMN IF EXISTS datum,
	DROP COLUMN IF EXISTS iso_rto_code,
	DROP COLUMN IF EXISTS has_net_metering,
	DROP COLUMN IF EXISTS service_area,
	DROP COLUMN IF EXISTS natural_gas_pipeline_name_3,
	DROP COLUMN IF EXISTS grid_voltage_3_kv,
	DROP COLUMN IF EXISTS natural_gas_pipeline_name_2,
	DROP COLUMN IF EXISTS pipeline_notes,
	DROP COLUMN IF EXISTS ash_impoundment_status,
	DROP COLUMN IF EXISTS grid_voltage_2_kv,
	DROP COLUMN IF EXISTS ferc_cogen_docket_no,
	DROP COLUMN IF EXISTS reporting_frequency_code_plant,
	DROP COLUMN IF EXISTS natural_gas_pipeline_name_1,
	DROP COLUMN IF EXISTS ferc_exempt_wholesale_generator_docket_no,
	DROP COLUMN IF EXISTS natural_gas_local_distribution_company;

ALTER TABLE public.utilities_yearly
	DROP COLUMN IF EXISTS contact_title_2,
	DROP COLUMN IF EXISTS phone_number_2,
	DROP COLUMN IF EXISTS phone_extension_2,
	DROP COLUMN IF EXISTS contact_lastname,
	DROP COLUMN IF EXISTS contact_title,
	DROP COLUMN IF EXISTS phone_number,
	DROP COLUMN IF EXISTS phone_extension,
	DROP COLUMN IF EXISTS contact_firstname_2,
	DROP COLUMN IF EXISTS contact_lastname_2,
	DROP COLUMN IF EXISTS attention_line,
	DROP COLUMN IF EXISTS address_2,
	DROP COLUMN IF EXISTS zip_code_4,
	DROP COLUMN IF EXISTS contact_firstname,
	DROP COLUMN IF EXISTS plants_reported_other_relationship;
	

-- En energy sources se imputa el valor N/A en fuentes de energía sin una combustión convencional:
-- geothermal, electricity_storage, nuclear, other, purchased_steam, solar, water, waste_heat, wind.

UPDATE public.energy_sources
SET fuel_phase = COALESCE(fuel_phase, 'N/A'),
	fuel_units = COALESCE(fuel_units, 'N/A');


-- En plants, plants_yearly y utilities_yearly aplicamos la misma metodología:
-- imputamos los NULL de columnas de texto/categóricas con bajo o moderado porcentaje
-- de faltantes como 'Sin dato'. No se eliminan filas para no perder plantas, operadoras
-- ni generación real, y así se evitan etiquetas vacías en filtros y gráficos de Metabase.
-- Las columnas numéricas, booleanas y coordenadas (latitude/longitude) se dejan en NULL,
-- ya que rellenarlas con 0 introduciría valores reales falsos que distorsionan mapas y cálculos.

UPDATE public.plants
SET plant_name_eia = COALESCE(plant_name_eia, 'Sin dato'),
	city = COALESCE(city, 'Sin dato'),
	state = COALESCE(state, 'Sin dato'),
	county = COALESCE(county, 'Sin dato'),
	street_address = COALESCE(street_address, 'Sin dato'),
	zip_code = COALESCE(zip_code, 'Sin dato'),
	timezone = COALESCE(timezone, 'Sin dato');

UPDATE public.plants_yearly
SET sector_name_eia = COALESCE(sector_name_eia, 'Sin dato'),
	nerc_region = COALESCE(nerc_region, 'Sin dato'),
	balancing_authority_code_eia = COALESCE(balancing_authority_code_eia, 'Sin dato'),
	balancing_authority_name_eia = COALESCE(balancing_authority_name_eia, 'Sin dato');

UPDATE public.utilities_yearly
SET entity_type = COALESCE(entity_type, 'Sin dato'),
    city = COALESCE(city, 'Sin dato'),
    state = COALESCE(state, 'Sin dato'),
    street_address = COALESCE(street_address, 'Sin dato'),
    zip_code = COALESCE(zip_code, 'Sin dato');


-- Convertir report_date a formato fecha (sin hora)

ALTER TABLE public.plants_yearly
	ALTER COLUMN report_date TYPE date using report_date::date;

ALTER TABLE public.utilities_yearly
	ALTER COLUMN report_date TYPE date using report_date::date;

ALTER TABLE public.monthly_generation_fuel
	ALTER COLUMN report_date TYPE date using report_date::date;


-- Agrego las PK y FK de cada tabla 

-- La columna code funciona como PK en la tabla energy sources
ALTER TABLE public.energy_sources
	ADD CONSTRAINT pk_energy_sources PRIMARY KEY (code);

-- La columna plant_id_eia funciona como PK en la tabla plants
ALTER TABLE public.plants
	ADD CONSTRAINT pk_plants PRIMARY KEY (plant_id_eia);

-- Las columnas utility_id_eia y report_date funcionan como clave primaria compuesta para la tabla utilities_yearly
ALTER TABLE public.utilities_yearly
	ADD CONSTRAINT pk_utilities_yearly PRIMARY KEY (utility_id_eia, report_date);

-- Las columnas plant_id_eia y report_date funcionan como clave primaria compuesta (CPC) para la tabla plants_yearly
-- También se añade una FK para referenciar a la tabla plants desde plants_yearly usando la columna plant_id_eia
-- Se añade una segunda FK para referenciar a la tabla utilities_yearly desde plants_yearly usando las columnas utility_id_eia y report_date

ALTER TABLE public.plants_yearly
	ADD CONSTRAINT pk_plants_yearly PRIMARY KEY (plant_id_eia, report_date),
	ADD CONSTRAINT fk_plants_yearly_plant
		FOREIGN KEY (plant_id_eia) REFERENCES public.plants (plant_id_eia),
	ADD CONSTRAINT fk_plants_yearly_utilities_yearly
        FOREIGN KEY (utility_id_eia, report_date) REFERENCES public.utilities_yearly (utility_id_eia, report_date);

-- Las columnas report_date, plant_id_eia, energy_source_code y prime_mover_code funcionan como CPC para la tabla monthly_generation_fuel
-- Se añade una FK para referenciar a la tabla plants desde monthly_gen_fuel usando la columna plant_id_eia
-- Se añade una FK para referenciar a la tabla energy_source desde monthly_gen_fuel usando la columna energy_sources_code
ALTER TABLE public.monthly_generation_fuel
	ADD CONSTRAINT pk_monthly_generation_fuel PRIMARY KEY (report_date, plant_id_eia, energy_source_code, prime_mover_code),
	ADD CONSTRAINT fk_mgf_plant
        FOREIGN KEY (plant_id_eia) REFERENCES public.plants (plant_id_eia),
    ADD CONSTRAINT fk_mgf_energy_source
        FOREIGN KEY (energy_source_code) REFERENCES public.energy_sources (code);


ALTER TABLE public.monthly_generation_fuel_nuclear
	ALTER COLUMN report_date TYPE date USING report_date::date;

ALTER TABLE public.monthly_generation_fuel_nuclear
	ADD CONSTRAINT pk_monthly_generation_fuel_nuclear
		PRIMARY KEY (report_date, plant_id_eia, nuclear_unit_id, energy_source_code, prime_mover_code),
	ADD CONSTRAINT fk_mgfn_plant
		FOREIGN KEY (plant_id_eia) REFERENCES public.plants (plant_id_eia),
	ADD CONSTRAINT fk_mgfn_energy_source
		FOREIGN KEY (energy_source_code) REFERENCES public.energy_sources (code);

		
ANALYZE;