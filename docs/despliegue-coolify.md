# Despliegue rápido de la API en Coolify con Dockerfile

Esta guía usa directamente `backend/Dockerfile`, como prefieres. No necesitas crear ni mantener un YAML para este despliegue; el `docker-compose.yml` del repo queda solo como alternativa local/manual.

El resultado esperado es:

```text
App Android → https://gatos-api.tudominio.com → Coolify Proxy → contenedor API → contenedor PostgreSQL
```

Redis existe en tu servidor, pero esta versión no lo usa: los cálculos son livianos y se ejecutan directo en PostgreSQL. No necesitas configurar `REDIS_URL` ni complicar el despliegue.

## 0. Lo único que necesitas antes de empezar

- PostgreSQL ya corriendo en un contenedor administrado por Coolify.
- El subdominio apuntando al VPS. Como dices, de esa parte te encargas tú.
- El repositorio accesible desde Coolify, preferiblemente mediante la integración de GitHub para que el despliegue automático sea más fácil.

## 1. Copia la URL interna de PostgreSQL

1. En Coolify abre el recurso de **PostgreSQL** que ya existe.
2. En **General** busca **Postgres URL (internal)**.
3. Copia esa URL. Tendrá una forma parecida a:

```text
postgres://postgres:CLAVE_REAL_POSTGRES@NOMBRE_CONTENEDOR_POSTGRES:5432/postgres
```

Puede terminar con parámetros como `?sslmode=disable`; si aparecen, consérvalos.

De esa URL lo importante es:

- usuario administrador: normalmente `postgres`
- clave administradora: la que ya generó Coolify
- host interno: `NOMBRE_CONTENEDOR_POSTGRES`
- puerto interno: `5432`

No uses `localhost`: dentro del contenedor de la API, `localhost` sería el propio contenedor de la API.

## 2. Genera dos secretos nuevos

En cualquier terminal ejecuta dos veces:

```bash
openssl rand -hex 32
```

Usa los resultados así:

- primero: `API_TOKEN`, el token que también irá en el celular
- segundo: clave del usuario de base de datos `cat_food_app`

Como son hexadecimales, no necesitan codificación especial dentro de la URL.

## 3. Crea la aplicación del backend en Coolify

1. Abre el proyecto y ambiente de Coolify donde está PostgreSQL.
2. Selecciona **+ New** / **Add resource**.
3. Escoge **Application** desde el repositorio Git.
4. Selecciona `BOTOOM/cat-food-tracker`.
5. Selecciona la rama:
   - mientras el PR no esté mergeado: `devin/1796231818-initial-cat-food-tracker`
   - para producción después del merge: `main`
6. En **Build pack** selecciona **Dockerfile**.
7. Configura el build:
   - **Base Directory:** `/backend`
   - **Dockerfile Location:** `/Dockerfile`
   - **Ports Exposes:** `8080`
8. Selecciona el mismo **server** y la misma **destination/network** donde está PostgreSQL. Normalmente la destination es `coolify`.
9. Crea la aplicación, todavía sin desplegar si Coolify te da la opción.

No necesitas archivo YAML: Coolify construirá la imagen con `/backend/Dockerfile` en cada despliegue.

### Nota para Coolify v4.7.x

En la pantalla nueva pueden aparecer **Base directory** y **Dockerfile location** juntos. Para este repo deben quedar así:

- **Base directory:** `/backend`
- **Dockerfile location:** `/Dockerfile`

Aunque `/` + `/backend/Dockerfile` resuelva visualmente al mismo archivo, esa combinación usa un contexto de build incorrecto: el Dockerfile espera que `go.mod` esté en la raíz del contexto. Puede producir fallos de build o un contenedor `Exited`.

## 4. Configura variables de entorno

Abre **Environment Variables** de la nueva aplicación y crea estas variables como variables de runtime/disponibles en el contenedor:

```env
DATABASE_URL=postgres://cat_food_app:CLAVE_NUEVA_APP@NOMBRE_CONTENEDOR_POSTGRES:5432/cat_food_tracker?sslmode=disable
DATABASE_ADMIN_URL=postgres://postgres:CLAVE_REAL_POSTGRES@NOMBRE_CONTENEDOR_POSTGRES:5432/postgres?sslmode=disable
API_TOKEN=TOKEN_LARGO_GENERADO
TIMEZONE=America/Bogota
```

Reemplaza:

- `CLAVE_NUEVA_APP`: una de las claves hexadecimales generadas
- `TOKEN_LARGO_GENERADO`: la otra clave hexadecimal generada
- `CLAVE_REAL_POSTGRES`: la clave real de PostgreSQL que aparece en la URL interna de Coolify
- `NOMBRE_CONTENEDOR_POSTGRES`: el host interno copiado de esa URL

`DATABASE_ADMIN_URL` es opcional, pero es la pieza que permite que el backend cree automáticamente:

1. el usuario `cat_food_app`, si no existe
2. la base `cat_food_tracker`, si no existe
3. los permisos de esa base para ese usuario
4. las tablas y datos iniciales mediante las migraciones normales

Por seguridad, cuando el primer despliegue funcione puedes borrar `DATABASE_ADMIN_URL` de Coolify y redeployar. La base y el usuario ya quedarán creados. Si prefieres no poner credenciales administrativas en Coolify, usa la opción manual de la sección 8.


No configures `API_BIND_IP` ni `API_PORT` en el recurso Dockerfile de Coolify. Esas variables solo ajustan el puerto publicado cuando usas `docker compose` localmente. En Coolify el proxy usa el **Exposed port** `8080`, y el backend ya escucha en `8080` por defecto. Si Coolify las autodetectó desde `.env.example`, bórralas. Tampoco necesitas `PORT`, salvo que deliberadamente cambies el puerto interno y actualices también la configuración del dominio.

## 5. Revisión rápida antes del primer deploy

- **Authentication:** puede quedar en `None`; la API ya exige `API_TOKEN` en `/api/*`.
- **Internal access / Docker network:** debe ser la misma red donde está PostgreSQL, normalmente `coolify`.
- **Exposed ports:** `8080`.
- **Pre-deployment/Post-deployment commands:** vacíos; las migraciones ya corren dentro del arranque de la API.
- **Custom Docker options:** vacíos.
- **Healthcheck:** el Dockerfile ya define `/health`; si Coolify ofrece una ruta manual, usa `/health`.

## 6. Configura el dominio HTTPS

1. En la aplicación de Coolify abre **Domains**.
2. Agrega:
   - **Protocol:** `https`
   - **Domain:** tu subdominio, por ejemplo `gatos-api.tudominio.com`
   - **Port:** `8080`
3. Activa **Redirect HTTP to HTTPS** si Coolify muestra la opción.
4. Guarda.

Como ya te encargas del DNS, lo importante es que el subdominio resuelva a la IP pública del VPS antes de emitir el certificado.

## 7. Despliega por primera vez

1. Selecciona **Deploy**.
2. Abre los logs del despliegue.
3. Espera a que termine el build de Docker.
4. En los logs de la API deberías ver algo como:

```text
database bootstrap complete: user_created=true database_created=true
cat food tracker API listening on :8080
```

Si el usuario o la base ya existían, la primera línea puede no aparecer y está bien.

## 7. Verifica que quedó funcionando

Reemplaza el dominio y el token:

```bash
curl https://gatos-api.tudominio.com/health
```

Debe responder algo equivalente a OK.

Sin token debe rechazar:

```bash
curl -i https://gatos-api.tudominio.com/api/cats
```

Esperado: `401 Unauthorized`.

Con token debe responder:

```bash
curl -H "Authorization: Bearer TOKEN_LARGO_GENERADO" \
  https://gatos-api.tudominio.com/api/cats
```

Esperado: JSON con Jack y Rosie.

Cuando esto funcione, configura en el celular:

- **URL del backend:** `https://gatos-api.tudominio.com`
- **Token privado:** `TOKEN_LARGO_GENERADO`

## 8. Alternativa manual sin guardar credenciales administrativas

Si no quieres usar `DATABASE_ADMIN_URL`, crea usuario y base una sola vez dentro del contenedor PostgreSQL.

Primero obtén el nombre real del contenedor desde la URL interna de Coolify o con:

```bash
docker ps --format '{{.Names}}' | grep -i postgres
```

Luego entra a `psql`:

```bash
docker exec -it NOMBRE_CONTENEDOR_POSTGRES psql -U postgres -d postgres
```

Ejecuta, cambiando la clave:

```sql
CREATE USER cat_food_app WITH PASSWORD 'CLAVE_NUEVA_APP';
CREATE DATABASE cat_food_tracker OWNER cat_food_app;
```

Sal con `\q`. Después configura solo:

```env
DATABASE_URL=postgres://cat_food_app:CLAVE_NUEVA_APP@NOMBRE_CONTENEDOR_POSTGRES:5432/cat_food_tracker?sslmode=disable
API_TOKEN=TOKEN_LARGO_GENERADO
TIMEZONE=America/Bogota
```

No configures `DATABASE_ADMIN_URL` en esta opción.

## 10. Activar despliegue automático al hacer push

Si conectaste el repo con la integración de GitHub de Coolify:

1. Abre la aplicación en Coolify.
2. Ve a **Advanced → Deployment**.
3. Activa **Deploy on push (webhooks)** en **Auto deploy**.
4. Cada push a la rama configurada desplegará una nueva imagen usando `backend/Dockerfile`.

Si conectaste el repo por URL pública o deploy key, Coolify puede no configurar el evento automáticamente:

1. Abre **Webhooks** en la aplicación de Coolify.
2. Copia la URL de **Manual Git webhook** para GitHub.
3. Define un secreto largo en Coolify.
4. En GitHub abre **Settings → Webhooks → Add webhook**.
5. Pega la URL de Coolify, usa el mismo secreto, formato JSON y evento `push`.

## 11. Flujo después del merge a `main`

Cuando mergees el PR:

1. Si creaste la aplicación de Coolify apuntando a la rama del PR, entra a **General** y cambia la rama configurada a `main`.
2. Deja activo **Deploy on push (webhooks)** como se explica en la sección 9.
3. El merge a `main` produce un push; Coolify descarga ese commit, construye `backend/Dockerfile` y crea un contenedor nuevo.
4. Antes de abrir el puerto HTTP, el binario ejecuta `RunMigrations`.
5. Las migraciones pendientes se aplican dentro de transacciones y se registran en la tabla `schema_migrations`.
6. Si una migración falla, la API no levanta el servidor; revisa el error en los logs del despliegue antes de intentar usar la app.
7. Cuando el contenedor quede arriba, verifica:

```bash
curl https://gatos-api.tudominio.com/health
curl -H "Authorization: Bearer TOKEN_LARGO_GENERADO"   https://gatos-api.tudominio.com/api/cats
```

No necesitas ejecutar migraciones manualmente ni entrar al contenedor.

## 12. Cómo se agregan migraciones futuras

Para cualquier cambio futuro de base de datos:

1. Crea un archivo nuevo en `backend/internal/app/migrations/`.
2. Usa el siguiente número secuencial, por ejemplo `0003_mi_cambio.sql`.
3. No edites archivos de migraciones ya mergeados y aplicados.
4. Haz commit y merge normalmente.
5. Coolify desplegará el nuevo commit y la API aplicará solo ese archivo pendiente durante el arranque.

Las migraciones ya aplicadas no se vuelven a ejecutar ni sobrescriben datos editados.

## Problemas frecuentes

### `no such host` o `dial tcp: lookup ...`

La API no está en la misma red Docker/destination que PostgreSQL. En Coolify cambia la aplicación a la misma destination del recurso PostgreSQL y redeploya.

### `password authentication failed`

La clave de `DATABASE_URL` no coincide con la del usuario PostgreSQL. Si acabas de crear el usuario manualmente, revisa que sea exactamente la misma clave. Si usaste bootstrap, revisa que `DATABASE_ADMIN_URL` sea correcta y que el host sea el mismo.

### `database "cat_food_tracker" does not exist`

No se ejecutó bootstrap. Configura `DATABASE_ADMIN_URL` y redeploya, o crea la base manualmente como en la sección 8.

### El certificado HTTPS no se emite

Normalmente el DNS aún no apunta al VPS o los puertos 80/443 no están abiertos hacia el proxy de Coolify.

### ¿Falta Redis?

No. Redis está disponible en el servidor, pero este MVP no lo necesita. Agregarlo ahora no mejoraría de forma perceptible una app privada de dos gatos y sí añadiría otra variable, dependencia y posible punto de fallo.
