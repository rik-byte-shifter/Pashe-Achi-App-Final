import time
from collections import defaultdict, deque
from threading import Lock

from fastapi import HTTPException, Request, status


class InMemoryRateLimiter:
    """Simple sliding-window rate limiter keyed by client IP + route bucket."""

    def __init__(self, max_requests: int, window_seconds: int) -> None:
        self.max_requests = max_requests
        self.window_seconds = window_seconds
        self._hits: dict[str, deque[float]] = defaultdict(deque)
        self._lock = Lock()

    def check(self, key: str) -> None:
        now = time.monotonic()
        cutoff = now - self.window_seconds
        with self._lock:
            bucket = self._hits[key]
            while bucket and bucket[0] <= cutoff:
                bucket.popleft()
            if len(bucket) >= self.max_requests:
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Too many requests. Please wait and try again.",
                )
            bucket.append(now)

    def reset(self) -> None:
        with self._lock:
            self._hits.clear()


login_rate_limiter = InMemoryRateLimiter(max_requests=10, window_seconds=60)
auth_write_rate_limiter = InMemoryRateLimiter(max_requests=15, window_seconds=60)


def client_ip(request: Request) -> str:
    """Real client IP; behind cloudflared every request arrives from 127.0.0.1."""
    cf_ip = request.headers.get("cf-connecting-ip")
    if cf_ip:
        return cf_ip.strip()
    forwarded = request.headers.get("x-forwarded-for")
    if forwarded:
        return forwarded.split(",")[0].strip()
    return request.client.host if request.client else "unknown"


def rate_limit_login(request: Request) -> None:
    login_rate_limiter.check(f"login:{client_ip(request)}")


def rate_limit_auth_write(request: Request) -> None:
    auth_write_rate_limiter.check(f"auth_write:{client_ip(request)}")
