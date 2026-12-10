-- ============================================================================
-- Ticketera Conejo Patito — Bloqueo de acceso público vía PostgREST
-- Ejecutar completo en: Supabase Dashboard > SQL Editor
--
-- Contexto de la auditoría:
--   * Django se conecta a PostgreSQL directamente (DATABASE_URL / psycopg2).
--   * El frontend NO usa supabase-js ni la anon key.
--   * Supabase solo se usa desde el servidor para Storage (subida de fotos).
--
-- Por qué esto NO rompe la app:
--   Django se conecta con el rol "postgres", que en Supabase tiene BYPASSRLS.
--   RLS bloquea a los roles de PostgREST (anon / authenticated) sin afectar
--   al ORM de Django ni a las migraciones.
--
-- IMPORTANTE:
--   1. Haz un backup / snapshot antes de ejecutar en producción.
--   2. La app debe usar SUPABASE_SERVICE_ROLE_KEY (solo en el servidor) para
--      subir fotos. No uses la anon key en el servidor.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 0. Comprobación de seguridad: el rol actual debe poder saltar RLS.
--    En Supabase, el rol postgres cumple esta condición.
-- ----------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_roles
        WHERE rolname = current_user
          AND rolbypassrls = true
    ) THEN
        RAISE EXCEPTION
            'El rol % no tiene BYPASSRLS. Django dejaría de ver datos. Ejecuta este script como postgres.',
            current_user;
    END IF;
END
$$;

-- ----------------------------------------------------------------------------
-- 1. Tablas de Django y de la app en el esquema public
--    (django_*, auth_* de Django y cupones_*)
--    Habilita RLS y revoca todos los privilegios de PostgREST.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    tabla record;
BEGIN
    FOR tabla IN
        SELECT schemaname, tablename
        FROM pg_tables
        WHERE schemaname = 'public'
          AND (
                tablename LIKE 'django_%'
             OR tablename LIKE 'auth_%'
             OR tablename LIKE 'cupones_%'
          )
        ORDER BY tablename
    LOOP
        EXECUTE format(
            'ALTER TABLE %I.%I ENABLE ROW LEVEL SECURITY',
            tabla.schemaname, tabla.tablename
        );
        EXECUTE format(
            'REVOKE ALL PRIVILEGES ON TABLE %I.%I FROM anon, authenticated',
            tabla.schemaname, tabla.tablename
        );
        RAISE NOTICE 'RLS activado y permisos revocados: %.%',
            tabla.schemaname, tabla.tablename;
    END LOOP;
END
$$;

-- ----------------------------------------------------------------------------
-- 2. Secuencias asociadas (evita que anon pueda manipular IDs)
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    secuencia record;
BEGIN
    FOR secuencia IN
        SELECT schemaname, sequencename
        FROM pg_sequences
        WHERE schemaname = 'public'
          AND (
                sequencename LIKE 'django_%'
             OR sequencename LIKE 'auth_%'
             OR sequencename LIKE 'cupones_%'
          )
        ORDER BY sequencename
    LOOP
        EXECUTE format(
            'REVOKE ALL PRIVILEGES ON SEQUENCE %I.%I FROM anon, authenticated',
            secuencia.schemaname, secuencia.sequencename
        );
        RAISE NOTICE 'Permisos revocados en secuencia: %.%',
            secuencia.schemaname, secuencia.sequencename;
    END LOOP;
END
$$;

-- ----------------------------------------------------------------------------
-- 3. Esquema auth de Supabase
--    Supabase ya protege auth.users; solo aseguramos RLS en sus tablas.
--    No revocamos permisos ni creamos políticas para no romper GoTrue/Auth.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    tabla record;
BEGIN
    FOR tabla IN
        SELECT tablename
        FROM pg_tables
        WHERE schemaname = 'auth'
        ORDER BY tablename
    LOOP
        BEGIN
            EXECUTE format(
                'ALTER TABLE auth.%I ENABLE ROW LEVEL SECURITY',
                tabla.tablename
            );
            RAISE NOTICE 'RLS asegurado en auth.%', tabla.tablename;
        EXCEPTION
            WHEN insufficient_privilege THEN
                RAISE NOTICE 'Sin permiso para modificar auth.% (se omite)', tabla.tablename;
        END;
    END LOOP;
END
$$;

-- ----------------------------------------------------------------------------
-- 4. Objetos futuros creados por el rol actual en public
--    (defensa en profundidad para nuevas tablas/secuencias)
-- ----------------------------------------------------------------------------
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    REVOKE ALL ON TABLES FROM anon, authenticated;

ALTER DEFAULT PRIVILEGES IN SCHEMA public
    REVOKE ALL ON SEQUENCES FROM anon, authenticated;

-- ----------------------------------------------------------------------------
-- 5. Recarga la caché de PostgREST
-- ----------------------------------------------------------------------------
NOTIFY pgrst, 'reload schema';

COMMIT;

-- ============================================================================
-- 6. VERIFICACIÓN (debe mostrar rowsecurity = true)
-- ============================================================================
SELECT schemaname, tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
  AND (
        tablename LIKE 'django_%'
     OR tablename LIKE 'auth_%'
     OR tablename LIKE 'cupones_%'
  )
ORDER BY tablename;

-- Debe devolver 0 filas: anon/authenticated ya no tienen privilegios de tabla.
SELECT grantee, table_schema, table_name, privilege_type
FROM information_schema.role_table_grants
WHERE grantee IN ('anon', 'authenticated')
  AND table_schema = 'public'
  AND (
        table_name LIKE 'django_%'
     OR table_name LIKE 'auth_%'
     OR table_name LIKE 'cupones_%'
  )
ORDER BY table_name, grantee, privilege_type;

-- El bucket de fotos debe ser público para que las URLs públicas funcionen.
-- La subida la hace Django con service_role (BYPASSRLS), por lo que NO se
-- necesitan políticas de INSERT para anon.
SELECT id, public
FROM storage.buckets
WHERE id = 'fotos';

-- ============================================================================
-- NOTAS
-- ============================================================================
-- * No se crean políticas RLS para anon/authenticated porque la app no consulta
--   Supabase desde el navegador. RLS sin políticas = acceso denegado.
-- * Si en el futuro agregas un frontend con supabase-js, crea políticas
--   explícitas y mínimas para ese caso; no reutilices la service role key.
-- * Si usas la anon key en el servidor para Storage, cámbiala por la service
--   role key. La anon key está pensada para clientes y no debe subir archivos.
-- ============================================================================
