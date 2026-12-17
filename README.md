# User Story Tracker for QA Teams

[![ci](https://github.com/juan-pablo-marin/user-story-tracker/actions/workflows/ci.yml/badge.svg)](https://github.com/juan-pablo-marin/user-story-tracker/actions/workflows/ci.yml)
![React](https://img.shields.io/badge/React-18-61DAFB?logo=react&logoColor=black)
![Node.js](https://img.shields.io/badge/Node.js-Express-339933?logo=nodedotjs&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

A full-stack web app to track the QA progress of user stories, grouped in a tree of modules of any depth, with live charts.

I built it for the QA team I work with, to replace a spreadsheet. The goal was to see at a glance which modules are done, in progress, in review or not started.

> The UI is in Spanish (HU = *historia de usuario*, user story).

## Features

- **Unlimited module tree:** a module can contain sub-levels and user stories at any depth. The tree lives in a single self-referencing table (`nodos.parent_id`).
- **Four statuses:** pending, in progress, in review and done. You can change the status inline from the table.
- **Charts** (Chart.js): a global status pie, stacked bars per module and an overall progress indicator.
- **Linked filters:** clicking a card, a pie slice or a bar segment filters the tree, and all three stay in sync. Active filters show as chips. You can also search by story code or name.
- **Full CRUD** for modules, sub-levels and stories. Deleting a module cascades to everything under it.
- **Dark mode.**
- **One command to run** with Docker Compose. Data persists in a named volume.

## Architecture

```mermaid
flowchart LR
    browser([Browser]) --> nginx[frontend<br/>React + Vite<br/>served by Nginx :8088]
    nginx -->|/api proxy| api[backend<br/>Node.js + Express :4000]
    api --> db[(PostgreSQL 16)]
```

Per-module statistics are computed in SQL with a **recursive CTE**, which finds the root module of every node, so stories at any depth are counted under the right module.

## Getting started

Requirements: Docker with Docker Compose.

```bash
git clone https://github.com/juan-pablo-marin/user-story-tracker.git
cd user-story-tracker
cp .env.example .env          # optional, defaults work out of the box
docker compose up -d --build
```

Open <http://localhost:8088>. The database is created with the schema and sample data from [`db/init.sql`](db/init.sql).

```bash
docker compose logs -f        # follow logs
docker compose down           # stop, keep data
docker compose down -v        # stop and delete data
```

## Testing

[`tests/api-smoke.sh`](tests/api-smoke.sh) is an end-to-end suite that runs against the whole stack (Nginx → Express → PostgreSQL). It covers:

- input validation (empty names, unknown parents, invalid statuses);
- creating modules, sub-levels and stories;
- status changes and `404` handling;
- statistics aggregated to the root module;
- cascade deletes.

```bash
docker compose up -d --build
BASE_URL=http://localhost:8088/api bash tests/api-smoke.sh   # needs curl + jq
```

GitHub Actions runs the frontend build and this suite on every push.

## REST API

Base URL: `http://localhost:4000/api` (or `http://localhost:8088/api` through Nginx)

| Method | Path | Description |
|---|---|---|
| GET | `/health` | Service and database health |
| GET | `/modulos` | Full tree: root modules with sub-levels and stories |
| POST | `/nodos` | Create a node (root module if `parent_id` is null) |
| PUT | `/nodos/:id` | Rename or reorder a node |
| DELETE | `/nodos/:id` | Delete a node and its whole subtree |
| POST | `/hu` | Create a user story under a node (`nodo_id`) |
| PUT | `/hu/:id` | Update a user story |
| PATCH | `/hu/:id/estado` | Change only the status |
| DELETE | `/hu/:id` | Delete a user story |
| GET | `/estadisticas` | Totals per status and per root module |

## Configuration

| Variable | Default | Description |
|---|---|---|
| `DB_USER` | `postgres` | PostgreSQL user |
| `DB_PASSWORD` | `postgres` | PostgreSQL password |
| `DB_NAME` | `hu_tracker` | Database name |

PostgreSQL is published on host port `5539` so it does not clash with a local PostgreSQL install.

## Project structure

```text
├── docker-compose.yml
├── db/
│   ├── init.sql                  # schema + sample data
│   ├── migracion_submodulos.sql  # migration: modules -> modules + sub-modules
│   └── migracion_nodos.sql       # migration: fixed levels -> self-referencing tree
├── backend/                      # Express REST API
│   └── src/{server.js, db.js}
├── frontend/                     # React + Vite, served by Nginx
│   └── src/{App.jsx, api.js, components/}
└── tests/api-smoke.sh            # end-to-end API tests
```

## Local development without Docker

Requires Node 20+ and a local PostgreSQL.

```bash
cd backend && npm install && DB_HOST=localhost npm start
cd frontend && npm install && npm run dev     # http://localhost:5173
```

## Roadmap

- Authentication and multiple projects (`proyectos` table with a foreign key on root nodes)
- Unit tests for the tree builder
