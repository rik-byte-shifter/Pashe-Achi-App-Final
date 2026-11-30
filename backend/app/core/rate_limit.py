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


def rate_limit_login(request: Request) -> None:
    ip = request.client.host if request.client else "unknown"
    login_rate_limiter.check(f"login:{ip}")


def rate_limit_auth_write(request: Request) -> None:
    ip = request.client.host if request.client else "unknown"
    auth_write_rate_limiter.check(f"auth_write:{ip}")
