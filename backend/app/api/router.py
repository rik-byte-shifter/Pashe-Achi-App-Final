from fastapi import APIRouter

from app.api.v1 import (
    admin,
    alerts,
    assistant,
    auth,
    chat,
    connections,
    contacts,
    hazards,
    notifications,
    reports,
    safety,
    sos,
    users,
)

api_router = APIRouter()
api_router.include_router(auth.router)
api_router.include_router(users.router)
api_router.include_router(connections.router)
api_router.include_router(admin.router)
api_router.include_router(sos.router)
api_router.include_router(alerts.router)
api_router.include_router(chat.router)
api_router.include_router(contacts.router)
api_router.include_router(safety.router)
api_router.include_router(hazards.router)
api_router.include_router(notifications.router)
api_router.include_router(reports.router)
api_router.include_router(assistant.router)
