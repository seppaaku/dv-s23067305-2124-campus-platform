"""Variant password policy: minimum length 14, symbol required."""

import pytest
from fastapi.testclient import TestClient

from app.config import ConfigError, load_settings
from app.main import create_app
from app.security import check_password

GOOD_KEY = "y" * 48
STRONG = "Coding#Challenge2026"


def _base_env(monkeypatch, tmp_path):
    monkeypatch.setenv("SECRET_KEY", GOOD_KEY)
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.setenv("STORAGE_BACKEND", "local")
    monkeypatch.setenv("BUCKET", str(tmp_path / "uploads"))
    monkeypatch.delenv("PASSWORD_MIN_LENGTH", raising=False)
    monkeypatch.delenv("PASSWORD_REQUIRE_SYMBOL", raising=False)


def test_defaults_are_variant_policy(tmp_path, monkeypatch):
    _base_env(monkeypatch, tmp_path)
    s = load_settings()
    assert s.password_min_length == 14
    assert s.password_require_symbol is True


@pytest.mark.parametrize("raw,expected", [("false", False), ("0", False), ("TRUE", True), ("yes", True)])
def test_require_symbol_env_parsing(tmp_path, monkeypatch, raw, expected):
    _base_env(monkeypatch, tmp_path)
    monkeypatch.setenv("PASSWORD_REQUIRE_SYMBOL", raw)
    assert load_settings().password_require_symbol is expected


def test_require_symbol_env_invalid(tmp_path, monkeypatch):
    _base_env(monkeypatch, tmp_path)
    monkeypatch.setenv("PASSWORD_REQUIRE_SYMBOL", "maybe")
    with pytest.raises(ConfigError):
        load_settings()


def test_strong_password_accepted():
    result = check_password(STRONG)
    assert result["ok"] is True
    assert result["min_length"] == 14
    assert result["require_symbol"] is True


@pytest.mark.parametrize(
    "password,failed_rule",
    [
        ("Sh0rt#Pass", "min_length"),  # 10 chars
        ("Abcdefghijk1#", "min_length"),  # 13 chars: one below the limit
        ("CodingChallenge2026", "has_symbol"),  # long enough, no symbol
        ("coding#challenge2026", "has_upper"),
        ("CODING#CHALLENGE2026", "has_lower"),
        ("Coding#Challenges!!", "has_digit"),
    ],
)
def test_weak_passwords_rejected(password, failed_rule):
    result = check_password(password)
    assert result["ok"] is False
    assert result["rules"][failed_rule] is False


def test_exactly_14_chars_with_symbol_accepted():
    assert check_password("Abcdefghijk1#x")["ok"] is True


def test_symbol_optional_when_not_required():
    result = check_password("CodingChallenge2026", require_symbol=False)
    assert result["ok"] is True
    assert result["rules"]["has_symbol"] is False


def test_common_password_rejected_even_when_long():
    assert check_password("password", min_length=4)["rules"]["not_common"] is False


def test_api_uses_settings(tmp_path, monkeypatch):
    _base_env(monkeypatch, tmp_path)
    with TestClient(create_app()) as c:
        weak = c.post("/api/admin/check-password", json={"password": "CodingChallenge2026"}).json()
        assert weak["ok"] is False
        assert weak["rules"]["has_symbol"] is False
        strong = c.post("/api/admin/check-password", json={"password": STRONG}).json()
        assert strong["ok"] is True


def test_api_symbol_not_required(tmp_path, monkeypatch):
    _base_env(monkeypatch, tmp_path)
    monkeypatch.setenv("PASSWORD_REQUIRE_SYMBOL", "false")
    with TestClient(create_app()) as c:
        r = c.post("/api/admin/check-password", json={"password": "CodingChallenge2026"}).json()
        assert r["ok"] is True


def test_request_id_is_echoed(tmp_path, monkeypatch):
    _base_env(monkeypatch, tmp_path)
    with TestClient(create_app()) as c:
        r = c.get("/healthz", headers={"x-request-id": "trace-me-123"})
        assert r.headers["x-request-id"] == "trace-me-123"
