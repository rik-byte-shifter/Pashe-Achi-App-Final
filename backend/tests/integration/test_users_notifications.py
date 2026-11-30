from app.api.router import api_router


def test_users_notifications_and_hazards_routes_registered() -> None:
    paths = {route.path for route in api_router.routes}
    expected = {
        "/users/me",
        "/users/me/presence",
        "/users/nearby",
        "/users/contacts",
        "/users/{user_id}/public-profile",
        "/users/{user_id}",
        "/notifications",
        "/notifications/{notification_id}/read",
        "/notifications/subscriptions",
        "/hazards/risk-cells",
        "/chats/{chat_id}/read",
        "/checkins/{checkin_id}/duress",
    }
    missing = expected - paths
    assert not missing, f"Missing expected routes: {missing}"
