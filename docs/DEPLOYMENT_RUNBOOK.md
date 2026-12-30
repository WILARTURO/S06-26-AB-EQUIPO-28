# Runbook de despliegue a producción

Este procedimiento asume Render para la API y Vercel para la interfaz. Ejecuta
primero en un entorno aislado de ensayo con una copia adecuada de datos. Nunca
restaures `api/backup.sql` ni ejecutes el ETL contra una base que contenga datos
de producción no respaldados.

## Orden de despliegue

1. **Provisionar PostgreSQL persistente en Render.** Aplicar el Blueprint
   `render.yaml` y confirmar que `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER` y
   `DB_PASS` se enlazaron al servicio. Render entrega `DATABASE_URL` como URI
   `postgres://`; Spring construye su URL JDBC con los campos individuales.
   Configurar `JWT_SECRET`, `CORS_ALLOWED_ORIGINS` con orígenes HTTPS explícitos
   separados por comas, `OPENROUTER_MODEL` y `OPENROUTER_API_KEY`. No usar `*`
   en CORS.
2. **Respaldar y revisar la base destino.** V8 ejecuta
   `DROP TABLE IF EXISTS inclusion_schema.health_vulnerability_index CASCADE`.
   En una base existente, revisar dependencias y exportar los datos afectados
   antes de migrar; la migración no restaura esa tabla. Un backup solo se
   restaura después de validar procedencia y compatibilidad.
3. **Ejecutar Flyway antes de exponer el servicio.** Desde un runner de
   confianza con Java 21 y acceso de red a PostgreSQL, ejecutar las migraciones
   en orden. `DATABASE_JDBC_URL` debe tener formato
   `jdbc:postgresql://<host>:<port>/<database>`; no reutilizar directamente la
   URI `postgres://` de Render. El POM configura el plugin Flyway con
   `DATABASE_URL`, `DB_USER` y `DB_PASS`, por lo que se reemplaza solo durante
   este comando:

   ```bash
   cd api
   ./mvnw --batch-mode --no-transfer-progress \
     -DDATABASE_URL="${DATABASE_JDBC_URL:?Set DATABASE_JDBC_URL to a JDBC URL}" \
     -DDB_USER="${DB_USER:?Set DB_USER}" \
     -DDB_PASS="${DB_PASS:?Set DB_PASS}" \
     -DskipTests compile flyway:migrate
   ```

   El repositorio ya tiene V11 para empleabilidad; por eso el saneamiento de
   V10 se agrega como **V12**. V1–V11 son inmutables. Verificar el historial:

   ```sql
   SELECT version, description, success
   FROM flyway_schema_history
   ORDER BY installed_rank;
   ```

4. **Cargar los CSV del ETL.** Configurar `PGHOST`, `PGPORT`, `PGDATABASE`,
   `PGUSER` y `PGPASSWORD` para la misma base y ejecutar desde la raíz del
   repositorio:

   ```bash
   bash api/dataset-visent/scripts/load-visent-data.sh
   ```

   El script carga cinco CSV a staging y aplica el ETL en una transacción. Es
   repetible para estas tablas: actualiza perfiles, antenas y pares OD, y
   reemplaza las filas de concentración identificadas por ECGI/fecha/período.
   No sobrescribe ni elimina archivos CSV.
5. **Verificar conteos y datos no publicados.** Ejecutar las consultas de la
   sección siguiente. Los conteos objetivo se derivan de las filas actuales de
   los CSV (sin encabezados) y de sus claves naturales únicas.
6. **Desplegar API y frontend.** Desplegar la API en Render con perfil `prod`.
   Configurar en Vercel el directorio raíz `ui`, instalación
   `pnpm install --frozen-lockfile`, build `pnpm build`, salida `dist` y
   `VITE_API_BASE_URL` con el origen de Render. Confirmar CORS y health check
   `/actuator/health`. El workflow CI debe pasar en Java 21 antes de promover.
7. **Completar y retirar el bootstrap administrativo.** Configurar
   `APP_BOOTSTRAP_ADMIN_USERNAME` y `APP_BOOTSTRAP_ADMIN_PASSWORD` solo para el
   primer arranque; iniciar sesión, cambiar la contraseña inicial y después
   eliminar ambas variables de Render. Verificar que se conserva el acceso de
   administrador y que un reinicio no intenta recrear otra cuenta.

## Consultas de verificación ETL

En una base nueva y vacía, tras cargar el ETL, esta consulta debe devolver
exactamente los valores esperados para una carga completa de los CSV incluidos.
En bases existentes, los registros ajenos al dataset pueden permanecer; compara
con un backup y evalúa las diferencias en vez de borrar datos para forzar estos
conteos:

```sql
SELECT 'citizen_profiles' AS table_name, COUNT(*) AS row_count
FROM demographics_schema.citizen_profiles
UNION ALL
SELECT 'antennas', COUNT(*) FROM telemetry_schema.antennas
UNION ALL
SELECT 'network_concentration', COUNT(*) FROM telemetry_schema.network_concentration
UNION ALL
SELECT 'mobility_od_pairs', COUNT(*) FROM employability_schema.mobility_od_pairs
UNION ALL
SELECT 'travel_times', COUNT(*) FROM employability_schema.travel_times
ORDER BY table_name;
```

| Tabla | Filas esperadas |
| --- | ---: |
| `demographics_schema.citizen_profiles` | 200000 |
| `telemetry_schema.antennas` | 132 |
| `telemetry_schema.network_concentration` | 7920 |
| `employability_schema.mobility_od_pairs` | 506 |
| `employability_schema.travel_times` | 462 |

Contrastar también los conteos de staging con el origen y confirmar que los 26
registros sintéticos de V10 quedaron inactivos y sin contactos publicados:

```sql
SELECT 'staging.assinantes' AS table_name, COUNT(*) AS row_count
FROM staging.assinantes
UNION ALL
SELECT 'staging.antennas', COUNT(*) FROM staging.antennas
UNION ALL
SELECT 'staging.tensor_concentracao', COUNT(*) FROM staging.tensor_concentracao
UNION ALL
SELECT 'staging.tensor_od', COUNT(*) FROM staging.tensor_od
UNION ALL
SELECT 'staging.tensor_tempo_deslocamento', COUNT(*)
FROM staging.tensor_tempo_deslocamento
ORDER BY table_name;

SELECT COUNT(*) AS seeded_programs,
       COUNT(*) FILTER (WHERE is_active) AS active_seeded_programs,
       COUNT(*) FILTER (
           WHERE website_url IS NOT NULL OR contact_email IS NOT NULL
       ) AS seeded_programs_with_unverified_contacts
FROM mentorship_schema.mentorship_programs
WHERE program_id IN (
    'MPR-001', 'MPR-002', 'MPR-003', 'MPR-004', 'MPR-005', 'MPR-006',
    'MPR-007', 'MPR-008', 'MPR-009', 'MPR-010', 'MPR-011', 'MPR-012',
    'MPR-013', 'MPR-014', 'MPR-015', 'MPR-016', 'MPR-017', 'MPR-018',
    'MPR-019', 'MPR-020', 'MPR-021', 'MPR-022', 'MPR-023', 'MPR-024',
    'MPR-025', 'MPR-026'
);
```

Staging debe devolver `200000`, `132`, `7920`, `506` y `462`, respectivamente.
La verificación de programas debe devolver `26`, `0`, `0`. Si una fuente o su
conteo cambia, detener la promoción y revisar el ETL en vez de aceptar conteos
parciales. El `sumario_kanon.csv`, `tensor_fluxo_vias.csv` y
`trajetos_comuns.csv` no forman parte de la carga actual.
