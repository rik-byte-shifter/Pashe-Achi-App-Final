# Pashe Achi 2.0 Backend

FastAPI + SQLAlchemy 2.x (`asyncpg`) + PostgreSQL/PostGIS + Alembic backend for Pashe Achi.

## Local Setup

1. Start PostgreSQL + PostGIS (via Docker or local PostgreSQL 16 with `postgis` extension):
   ```bash
   docker compose up -d postgres
   ```
2. Create a virtual environment and install dependencies:
   ```bash
   python -m venv .venv
   .venv\Scripts\activate
   pip install -r requirements.txt
   ```
3. Copy `.env.example` to `.env` and set `DATABASE_URL` and secrets.
4. Run Alembic migrations:
   ```bash
   alembic upgrade head
   ```
5. Seed development data:
   ```bash
   python -m scripts.seed
   ```
6. Run tests:
   ```bash
   pytest -v
   ```
7. Start the API server:
   ```bash
   uvicorn app.main:app --reload
   ```
   Health check: `GET http://localhost:8000/health/db`
