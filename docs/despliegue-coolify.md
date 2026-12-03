# Despliegue de la API en un VPS con Coolify

Esta guía deja la API disponible como `https://<subdominio>` usando el proxy HTTPS de Coolify. La app Android debe usar esa URL HTTPS; no uses HTTP para el token en producción.

## 1. Preparar DNS

1. Entra al panel DNS del dominio.
2. Crea un registro `A` para el subdominio, por ejemplo `gatos-api.tudominio.com`, apuntando a la IP pública del VPS.
3. Si el VPS tiene IPv6 y quieres usarla, crea también el registro `AAAA`.
4. Espera a que resuelva:

```bash
dig +short gatos-api.tudominio.com
```

Debe devolver la IP del VPS antes de activar el dominio en Coolify.

## 2. Crear la base de datos dedicada

En el PostgreSQL existente crea una base separada. Lo recomendado es también crear un usuario dedicado:

```sql
CREATE USER cat_food_app WITH PASSWORD 'CAMBIA_ESTA_CLAVE';
CREATE DATABASE cat_food_tracker OWNER cat_food_app;
```

No uses la base de datos de otra aplicación.

Si la contraseña contiene caracteres especiales como `@`, `#`, `/` o `:` deben ir codificados en la URL de conexión. Por ejemplo `@` se escribe `%40`.

## 3. Generar el token privado

En el VPS o en cualquier máquina con OpenSSL:

```bash
openssl rand -hex 32
```

Guarda el resultado; será `API_TOKEN` en Coolify y también el token que se escribe en la app Android.

## 4. Crear la aplicación en Coolify

1. Abre Coolify y entra al proyecto/ambiente donde quieres desplegar.
2. Selecciona **+ New** o **Add resource**.
3. Escoge **Application** desde el repositorio Git.
4. Selecciona `BOTOOM/cat-food-tracker`.
5. Para probar antes del merge puedes seleccionar la rama del PR. Para producción estable, usa `main` después de mergear.
6. En **Build pack** o **Build strategy** escoge **Docker Compose**.
7. Usa:
   - **Base Directory:** `/`
   - **Docker Compose Location:** `/docker-compose.yml`
   - **Service:** `api`
   - **Puerto interno:** `8080`

Alternativa: si la interfaz de Coolify te resulta más clara con Dockerfile, escoge **Dockerfile**, con **Base Directory** `/backend`, **Dockerfile Location** `/Dockerfile` y puerto interno `8080`. El resultado es equivalente porque el compose solo construye ese Dockerfile.

## 5. Configurar variables en Coolify

En la aplicación desplegada abre **Environment Variables** y crea estas variables de runtime:

```env
DATABASE_URL=postgres://cat_food_app:CLAVE@HOST_POSTGRES:5432/cat_food_tracker?sslmode=disable
API_TOKEN=TOKEN_GENERADO_CON_OPENSSL
TIMEZONE=America/Bogota
```

Detalles importantes:

- `HOST_POSTGRES` no debe ser `localhost` cuando PostgreSQL está fuera del contenedor de la API: dentro del contenedor, `localhost` es el propio contenedor.
- Si PostgreSQL corre directamente en el VPS, usa la IP privada del VPS o la IP/host que ya usan tus otras aplicaciones contenedorizadas.
- Si PostgreSQL es otro contenedor de Coolify/Docker, usa el nombre o host interno que usan las otras apps y asegúrate de que la red de Docker permita la conexión.
- Si tu PostgreSQL sí tiene TLS configurado con un certificado válido para ese host, cambia `sslmode=disable` por `sslmode=verify-full`. No uses `sslmode=require` porque cifra sin verificar la identidad del servidor. Si es una conexión interna sin TLS de PostgreSQL dentro de una red privada de Docker/VPS, `disable` es habitual; el token de la app sigue protegido porque entra a la API por HTTPS.

## 6. Configurar dominio HTTPS

1. En la aplicación de Coolify abre **Domains**.
2. Agrega el dominio:
   - **Protocol:** `https`
   - **Domain:** `gatos-api.tudominio.com`
   - **Port:** `8080`
   - **Service:** `api` si Coolify lo solicita
3. Activa **Redirect HTTP to HTTPS** si aparece la opción.
4. Despliega y espera a que Coolify emita el certificado TLS.

## 7. Verificar el despliegue

Sin token debe rechazar:

```bash
curl -i https://gatos-api.tudominio.com/api/cats
```

Esperado: `401 Unauthorized`.

Con token debe responder:

```bash
curl -H "Authorization: Bearer TOKEN_GENERADO" https://gatos-api.tudominio.com/api/cats
```

Esperado: una lista JSON con Jack y Rosie después de las migraciones iniciales.

También puedes revisar:

```bash
curl https://gatos-api.tudominio.com/health
```

## 8. Conectar la app Android

En el celular, abre la app y entra a **Configuración**:

- **URL del backend:** `https://gatos-api.tudominio.com`
- **Token privado:** el mismo `API_TOKEN` configurado en Coolify

La app valida que la URL use HTTPS. No hace falta escribir `/api` al final; solo el dominio base.

## 9. Actualizaciones posteriores

1. Sube el cambio a la rama configurada en Coolify.
2. En Coolify selecciona **Deploy** o deja que el webhook de Git lo despliegue automáticamente.
3. Las migraciones SQL se aplican solas al arrancar y no sobrescriben datos ya editados.
4. Verifica `/health` y `/api/cats` después del despliegue.

## Problemas frecuentes

### La API arranca pero aparece error de conexión a PostgreSQL

Casi siempre `HOST_POSTGRES` es `localhost` o el contenedor de la API no está en la red correcta. Usa la IP/host real de PostgreSQL y verifica usuario, contraseña, base y puerto.

### El dominio no emite certificado

Verifica primero que `dig +short gatos-api.tudominio.com` devuelva la IP pública del VPS y que los puertos 80/443 estén abiertos hacia Coolify.

### `/health` funciona pero `/api/cats` da 401

Es lo esperado sin header. Revisa que el token del celular sea exactamente igual al `API_TOKEN` de Coolify, sin espacios al inicio o final.

### La app no acepta la URL

Debe comenzar con `https://` y tener un host válido, por ejemplo `https://gatos-api.tudominio.com`.
