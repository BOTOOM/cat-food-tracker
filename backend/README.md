# Cat Food Tracker API

Go REST API backed by PostgreSQL. SQL migrations run automatically at startup and seed the initial Jack/Rosie records.

## Environment

- `DATABASE_URL` (required): PostgreSQL connection string for the dedicated `cat_food_tracker` database
- `DATABASE_ADMIN_URL` (optional): administrative PostgreSQL connection string used once at startup to create the `DATABASE_URL` user/database when they do not exist; omit it or remove it after bootstrap for least privilege
- `API_TOKEN` (required): bearer token required by every `/api/*` endpoint
- `PORT` (default `8080`)
- `TIMEZONE` (default `America/Bogota`): used to project time-of-day feeder schedules onto measurement intervals

## Run locally

```bash
go run ./cmd/api
```

## Database migrations

Runtime migrations live in `internal/app/migrations/` and are embedded in the Go binary. Add future schema changes as a new sequentially numbered SQL file such as `0003_description.sql`; do not edit migrations already merged and applied. At startup the API applies pending files in order inside transactions and records them in `schema_migrations`.

## Test and build

```bash
go test ./...
docker build -t cat-food-tracker-api .
```
