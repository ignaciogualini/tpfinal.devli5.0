-- 1. Actualiza las estadísticas de todas tus tablas
ANALYZE;

-- 2. Lista todas las columnas con nulos en el schema public
SELECT
    s.tablename AS tabla,
    s.attname AS columna,
    ROUND((s.null_frac * 100)::numeric, 2) AS pct_nulos,
    ROUND((s.null_frac * c.reltuples)::numeric) AS nulos_aprox,
    c.reltuples::bigint AS total_filas_aprox
FROM pg_stats s
JOIN pg_class c ON c.relname = s.tablename
JOIN pg_namespace n ON n.oid = c.relnamespace AND n.nspname = s.schemaname
WHERE s.schemaname = 'public'
  AND s.null_frac > 0
ORDER BY s.tablename, s.null_frac DESC;


SELECT 'plants' AS tabla, COUNT(*) AS filas FROM public.plants
UNION ALL SELECT 'plants_yearly', COUNT(*) FROM public.plants_yearly
UNION ALL SELECT 'utilities_yearly', COUNT(*) FROM public.utilities_yearly
UNION ALL SELECT 'energy_sources', COUNT(*) FROM public.energy_sources
UNION ALL SELECT 'monthly_generation_fuel', COUNT(*) FROM public.monthly_generation_fuel;


SELECT table_name, column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'public'
ORDER BY table_name, ordinal_position;


SELECT
    tc.table_name AS tabla,
    tc.constraint_type AS tipo,
    tc.constraint_name AS nombre_constraint,
    kcu.column_name AS columna,
    ccu.table_name AS tabla_referenciada,
    ccu.column_name AS columna_referenciada
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
   AND tc.table_schema = kcu.table_schema
LEFT JOIN information_schema.constraint_column_usage ccu
    ON tc.constraint_name = ccu.constraint_name
   AND tc.table_schema = ccu.table_schema
   AND tc.constraint_type = 'FOREIGN KEY'
WHERE tc.table_schema = 'public'
  AND tc.constraint_type IN ('PRIMARY KEY', 'FOREIGN KEY')
ORDER BY tc.table_name, tc.constraint_type, kcu.ordinal_position;


SELECT COUNT(*) AS huerfanos
FROM public.plants_yearly py
LEFT JOIN public.utilities_yearly uy
    ON py.utility_id_eia = uy.utility_id_eia
   AND py.report_date = uy.report_date
WHERE py.utility_id_eia IS NOT NULL
  AND uy.utility_id_eia IS NULL;