# Sample app

> **Status:** Validated, 30 Dec 2026. Tests pass and the whole app runs locally. The projects that deploy it have their own status.

A small app for the container projects in this repo to run. You start a CPU-heavy job on a web page and watch a background worker pick it up. The API only queues the work, so heavy jobs can't slow the site down.

## Architecture

```mermaid
flowchart LR
    user([Browser]) --> lb[Load balancer<br/>Caddy locally]
    lb -->|everything else| frontend[Frontend<br/>Next.js]
    lb -->|/api/*| backend[Backend<br/>Fastify]
    backend -->|add job| db[(Postgres)]
    worker[Worker] -->|claim job| db
```

| Part | Port | Command | Health check |
|---|---|---|---|
| Frontend | 3000 | the image's default | `/healthz` |
| Backend | 4000 | the image's default | `/healthz` for alive, `/readyz` for ready (checks the database) |
| Worker | none | `node dist/worker.js` | none: it stops when the process does |
| Migration | none | `node dist/migrate.js`, once per release | exit code |

The backend, worker and migration share one image.

## Why it's built this way

- **Postgres is the queue.** Workers claim jobs with `FOR UPDATE SKIP LOCKED`, so no two take the same one ([`queue.ts`](backend/src/queue.ts)). That's one less service to run, but a very busy system would outgrow it.
- **Workers can stop at any time.** On SIGTERM a worker hands its job back. If it dies without warning, its heartbeat stops and another worker takes over ([`worker.ts`](backend/src/worker.ts)).
- **The frontend image contains no backend address.** The browser calls `/api` on the address it's already using, so one image runs in every environment. In return, every environment needs a load balancer with these two routes.
- **Only `/api` reaches the backend.** Its health and metrics routes sit outside that prefix, so they're never public.

## Run it

Needs Docker with Compose.

```bash
docker compose up --build -d --wait
```

Open <http://localhost:8080> and start a few jobs. Then add workers and watch the queue drain faster:

```bash
docker compose up -d --scale worker=3
```

To work on the code, with Node 24 or newer:

```bash
docker compose up -d --wait postgres
cd backend && npm ci && npm test
```

### Settings for the backend, worker and migration

| Variable | |
|---|---|
| `DATABASE_URL` | Required |
| `DATABASE_CA_FILE` | Turns on verified TLS. For Amazon RDS, use `/app/certs/rds-global-bundle.pem`, which is in the image. |
| `PORT` | Backend only. Default 4000. |

## Remove it

```bash
docker compose down
```

This also erases the data, because there is no volume. The images stay until you delete them.

## Known limits

- There's no login, so anyone who can reach the API can start jobs. Restrict who can connect.
- Finished jobs are never deleted.
- The page forgets its jobs when you reload it.
