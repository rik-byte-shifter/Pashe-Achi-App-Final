# Pashe Achi 2.0 — Admin Dashboard

Responsive React + TypeScript + Vite + Tailwind CSS administrative and emergency-management dashboard for Pashe Achi 2.0.

## Security Boundaries
- Authenticates exclusively against FastAPI (`/api/v1/auth/login`, `/api/v1/auth/refresh`, `/api/v1/auth/me`).
- Enforces `admin` and `moderator` role-based access in both FastAPI and the dashboard UI.
- Never stores PostgreSQL credentials, Supabase keys, or private evidence/emergency contact details in React.
- Uses an authenticated WebSocket (`sos:live`) for live SOS updates without excessive subscriptions.

## Local Installation & Running

1. Start the FastAPI backend (`backend/`):
   ```bash
   cd backend
   .\.venv\Scripts\activate
   uvicorn app.main:app --reload --port 8000
   ```
2. Install dashboard dependencies and start Vite:
   ```bash
   cd admin_dashboard
   cp .env.example .env
   npm install
   npm run dev
   ```
3. Open `http://localhost:5173` and sign in with an account holding `moderator` or `admin` role.

## Production Build
```bash
npm run build
```
