import asyncio
import logging
import smtplib
from email.message import EmailMessage
from typing import Protocol

from app.config import get_settings

logger = logging.getLogger("pashe_achi.email")


class EmailProvider(Protocol):
    async def send_email(self, *, to_email: str, subject: str, body: str) -> None: ...


class ConsoleEmailProvider:
    """Development email provider that logs delivery metadata without leaking raw tokens."""

    def __init__(self) -> None:
        self.sent_messages: list[tuple[str, str, str]] = []

    async def send_email(self, *, to_email: str, subject: str, body: str) -> None:
        self.sent_messages.append((to_email, subject, body))
        logger.info("Email queued via console provider to=%s subject=%s", to_email, subject)


class SmtpEmailProvider:
    """Configurable SMTP provider for password recovery and email verification."""

    async def send_email(self, *, to_email: str, subject: str, body: str) -> None:
        settings = get_settings()
        msg = EmailMessage()
        msg["From"] = settings.email_from
        msg["To"] = to_email
        msg["Subject"] = subject
        msg.set_content(body)

        def _send() -> None:
            with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=15) as server:
                server.starttls()
                if settings.smtp_username and settings.smtp_password:
                    server.login(settings.smtp_username, settings.smtp_password)
                server.send_message(msg)

        await asyncio.to_thread(_send)


_default_console_provider = ConsoleEmailProvider()


def get_email_provider() -> EmailProvider:
    settings = get_settings()
    if settings.email_provider.lower() == "smtp" and settings.smtp_host:
        return SmtpEmailProvider()
    return _default_console_provider
