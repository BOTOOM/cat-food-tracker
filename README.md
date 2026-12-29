# Cat Food Tracker

Private Android app for tracking Jack and Rosie's food consumption, bowl weights, body weight, feeder schedule, and health incidents.

![Home screen](docs/screenshots/home.png)

![Incident calendar](docs/screenshots/incidents-calendar.png)

## Stack

- **Mobile:** Flutter (Android), Spanish UI
- **Backend:** Go REST API
- **Database:** PostgreSQL, in a dedicated database named `cat_food_tracker`
- **Deployment:** Docker / Docker Compose
- **Auth:** one shared Bearer token (`API_TOKEN`)

Redis is intentionally not required in the first version: the computations are small and run directly against PostgreSQL. A Redis cache can be added later for the summary endpoint if the server starts receiving heavier use.

## Repository layout

```text
backend/   Go API, SQL migrations, Dockerfile
mobile/    Flutter Android app
docker-compose.yml
.env.example
```

## Data tracked

- Cat identity: name, sex, breed/pattern, color, microchip, birth date, notes
- Empty-bowl weight for each cat
- Bowl measurements: scale reading of bowl + food at a specific time
- Feeder schedule: dispensing times, portions per time, grams per portion
- Manual/refill portion events outside the programmed schedule
- Wet-food dish types shared by both cats, including each dish's empty weight
- Wet-food servings weighed as dish + food and assigned to the exact day they are served
- Cat body weight over time
- Health records for vaccines, surgeries/sterilization, medications, and deworming
- Incidents/novelties such as vomiting, behavior changes, symptoms, bathroom/secretion irregularities, health, appetite, food notes, or other notes
- Signed portion corrections: missed feeder dispensing, or negative manual/refill/adjustment portions when food was counted by mistake
- Daily/historical consumption calculations and charts

Litter-box events are intentionally out of scope because the cats share litter boxes.

## Initial seeded data

The migrations seed the initial records supplied on 2026-12-02:

- Jack: male, tabby, reported age 4 years, empty bowl 114 g, first bowl measurement 217 g total at 12:03 COT (103 g food)
- Rosie: female, black, empty bowl 113 g, first bowl measurement 201 g total at 12:03 COT (88 g food)

No exact birth date is seeded because it was not provided.

## Backend setup

### 1. Prepare the PostgreSQL database

Use a dedicated database so this app does not mix tables with other applications using the same PostgreSQL server. For the simplest deployment, set optional `DATABASE_ADMIN_URL` and the API will create the configured application user and `cat_food_tracker` automatically. Alternatively create them once manually:

```sql
CREATE USER cat_food_app WITH PASSWORD 'replace-me';
CREATE DATABASE cat_food_tracker OWNER cat_food_app;
```

### 2. Configure secrets

Copy `.env.example` to `.env` and fill it in:

```bash
cp .env.example .env
```

Example:

```env
DATABASE_URL=postgres://USER:PASSWORD@HOST:5432/cat_food_tracker?sslmode=disable
# Optional first bootstrap only:
# DATABASE_ADMIN_URL=postgres://postgres:ADMIN_PASSWORD@HOST:5432/postgres?sslmode=disable
API_TOKEN=replace-with-a-long-random-token
TIMEZONE=America/Bogota
```

Generate a strong token, for example:

```bash
openssl rand -hex 32
```

### 3. Run with Docker Compose

```bash
docker compose up -d --build
```

The API runs on port `8080` by default. Migrations run automatically at startup.

Health check:

```bash
curl http://localhost:8080/health
```

Authenticated request:

```bash
curl -H "Authorization: Bearer $API_TOKEN" http://localhost:8080/api/cats
```

## Android app setup

```bash
cd mobile
flutter pub get
flutter run
```

In the app's settings screen configure:

- **Backend URL:** the HTTPS server URL reachable from the phone, for example `https://gatos-api.your-domain.example`
- **Private token:** the same `API_TOKEN` configured on the backend

The Android app requires HTTPS because the bearer token is sent with every request. For VPS deployment with Coolify TLS, follow [docs/despliegue-coolify.md](docs/despliegue-coolify.md).

Build an APK:

```bash
cd mobile
flutter build apk --debug
```

## How the consumption calculation works

For two consecutive bowl measurements:

```text
food at start     = total scale weight - empty bowl weight
food at end       = total scale weight - empty bowl weight
food dispensed    = programmed portions + manually registered portions
grams actually eaten = food at start + food dispensed - food at end
```

Each measurement defaults to the current time in the app, but the user can change it before saving. This matters because the backend counts scheduled feeder events between the two measurement timestamps.

The summary endpoint also calculates:

- daily chart consumption with stacked dry/wet-food bars, visible separate dry and wet amounts, tappable per-day details, and a dry-food-only comparison line averaging the same weekday across the four prior complete weeks; dry-food measurement intervals up to 48 hours are assigned whole to the local date when they started, while longer gaps are prorated by hours across the local dates they cover and marked as estimated in the app
- configured portions per day
- configured grams per day
- average daily consumption from valid measurement intervals
- a simple next-day food-weight projection:

```text
latest food weight + scheduled grams per day - average consumed grams per day
```

Wet-food servings are not prorated. The app receives the total scale weight of dish + wet food, subtracts the selected dish's empty weight, and assigns the resulting grams to the local date/time when the food was served:

```text
wet food grams = total scale weight - selected empty dish weight
```

The daily average and projection only appear after valid dry-food measurement intervals cover at least 19.2 hours (80% of a day). They remain dry-food estimates used to project the feeder bowl. This avoids treating a short post-feeding gap as representative of a full day. If the projection is negative, the app shows zero remaining food plus the estimated missing grams.

Historical calculations use feeding-schedule versions. Creating, editing, deactivating, or deleting a schedule closes the previous version at that moment and applies the new configuration only from then forward. Manual extra/refill events are stored separately and are included. Non-zero negative portion events are also valid corrections and reduce dispensed food in the calculation.

## Main API endpoints

All endpoints except `/health` require `Authorization: Bearer <API_TOKEN>`.

- `GET/POST /api/cats`
- `GET/PUT/DELETE /api/cats/{id}`
- `GET/POST /api/cats/{id}/bowl-measurements`
- `PUT/DELETE /api/bowl-measurements/{id}`
- `GET/POST /api/cats/{id}/feeding-schedules`
- `GET /api/cats/{id}/feeding-schedule-versions`
- `PUT/DELETE /api/feeding-schedules/{id}`
- `GET/POST /api/cats/{id}/portion-events`
- `PUT/DELETE /api/portion-events/{id}`
- `GET/POST /api/cats/{id}/cat-weights`
- `PUT/DELETE /api/cat-weights/{id}`
- `GET/POST /api/wet-food-dishes` (`GET` accepts `?include_inactive=true` to include archived dishes)
- `PUT/DELETE /api/wet-food-dishes/{id}`
- `GET/POST /api/cats/{id}/wet-food-entries`
- `PUT/DELETE /api/wet-food-entries/{id}`
- `GET/POST /api/cats/{id}/health-records`
- `PUT/DELETE /api/health-records/{id}`
- `GET/POST /api/incidents`
- `PUT/DELETE /api/incidents/{id}`
- `GET /api/cats/{id}/summary?days=30`

Weights are represented in grams in the API. The app enters cat body weight in kilograms and converts it to grams.
