"""bwcheck's logic, checked offline. No Bitwarden server, Docker or network needed."""

import datetime as dt
import json
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

import pytest

import bwcheck

# Made-up values, built from parts so secret scanners don't mistake them for real ones.
FAKE_KEY = "not-a-" + "real-" + "installation-key"
FAKE_PASSWORD = "not-a-" + "real-" + "smtp-password"
FAKE_ACCOUNT = "casebook" + "test"


def azure_string(account: str) -> str:
    return f"DefaultEndpointsProtocol=https;AccountName={account};AccountKey=placeholder;EndpointSuffix=core.windows.net"


def test_parse_csp_and_connect_src():
    policy = bwcheck.parse_csp("default-src 'self'; connect-src 'self' https://api.example.com; img-src *")
    assert policy["connect-src"] == ["'self'", "https://api.example.com"]
    assert bwcheck.csp_allows(policy, "connect-src", "https://api.example.com")
    assert not bwcheck.csp_allows(policy, "connect-src", "https://other.example.com")
    assert bwcheck.csp_allows(policy, "img-src", "https://anything.example.com")  # * allows all


def test_csp_wildcards_and_default_src_fallback():
    policy = bwcheck.parse_csp("default-src 'self' https://*.blob.core.windows.net")
    assert bwcheck.csp_allows(policy, "connect-src", f"https://{FAKE_ACCOUNT}.blob.core.windows.net")
    assert not bwcheck.csp_allows(policy, "connect-src", "https://blob.core.windows.net.evil.example")


def test_azure_blob_origin_from_connection_strings():
    assert bwcheck.azure_blob_origin(azure_string(FAKE_ACCOUNT)) == f"https://{FAKE_ACCOUNT}.blob.core.windows.net"
    custom = "BlobEndpoint=https://files.example.com/container;AccountKey=placeholder"
    assert bwcheck.azure_blob_origin(custom) == "https://files.example.com"
    assert bwcheck.azure_blob_origin("UseDevelopmentStorage=true") is None


def test_days_left():
    now = dt.datetime(2026, 11, 26, tzinfo=dt.timezone.utc)
    assert bwcheck.days_left("Dec 26 05:49:06 2026 GMT", now) == 30
    assert bwcheck.days_left("Nov 20 00:00:00 2026 GMT", now) < 0


def test_name_matches_exact_and_wildcard():
    assert bwcheck.name_matches("vault.example.com", ["vault.example.com"])
    assert bwcheck.name_matches("vault.example.com", ["*.example.com"])
    assert not bwcheck.name_matches("a.b.example.com", ["*.example.com"])
    assert not bwcheck.name_matches("vault.example.com", ["other.example.com"])


def test_version_tuple():
    assert bwcheck.version_tuple("nginx/1.31.9") == (1, 31, 9)
    assert bwcheck.version_tuple("1.31.9") > bwcheck.version_tuple("1.31.8")


def make_bwdata(tmp_path, host="vault.casebook.test", extra=""):
    (tmp_path / "env").mkdir()
    (tmp_path / "config.yml").write_text(
        f"url: https://{host}\nhttp_port: 80\nhttps_port: 443\nssl: true\n", encoding="utf-8"
    )
    (tmp_path / "env" / "global.override.env").write_text(
        "globalSettings__installation__id=00000000-0000-0000-0000-000000000000\n"
        f"globalSettings__installation__key={FAKE_KEY}\n"
        "globalSettings__mail__smtp__host=mailpit\n"
        "globalSettings__mail__smtp__port=1025\n"
        f"globalSettings__mail__smtp__password={FAKE_PASSWORD}\n"
        "adminSettings__admins=admin@casebook.test\n" + extra,
        encoding="utf-8",
    )
    return str(tmp_path)


def test_server_checks_never_print_secret_values(tmp_path, monkeypatch):
    monkeypatch.setattr(bwcheck.shutil, "which", lambda name: None)  # no docker here
    report = bwcheck.Report("https://vault.casebook.test")
    bwcheck.check_server(report, make_bwdata(tmp_path), "vault.casebook.test")
    text = report.render()
    assert "The installation ID and key are set" in text
    assert "SMTP is set to mailpit:1025" in text
    assert FAKE_KEY not in text and FAKE_PASSWORD not in text
    assert not report.failed


def test_server_checks_find_azure_storage_once(tmp_path, monkeypatch):
    monkeypatch.setattr(bwcheck.shutil, "which", lambda name: None)
    extra = (
        f"globalSettings__attachment__connectionString={azure_string(FAKE_ACCOUNT)}\n"
        f"globalSettings__send__connectionString={azure_string(FAKE_ACCOUNT)}\n"
    )
    report = bwcheck.Report("https://vault.casebook.test")
    origins = bwcheck.check_server(report, make_bwdata(tmp_path, extra=extra), "vault.casebook.test")
    assert origins == [f"https://{FAKE_ACCOUNT}.blob.core.windows.net"]  # the same account, listed once
    text = report.render()
    assert f"Attachments: Azure Blob storage at https://{FAKE_ACCOUNT}.blob.core.windows.net" in text
    assert f"Send files: Azure Blob storage at https://{FAKE_ACCOUNT}.blob.core.windows.net" in text
    assert "placeholder" not in text


def test_server_checks_flag_a_url_mismatch(tmp_path, monkeypatch):
    monkeypatch.setattr(bwcheck.shutil, "which", lambda name: None)
    report = bwcheck.Report("https://vault.casebook.test")
    bwcheck.check_server(report, make_bwdata(tmp_path, host="old.casebook.test"), "vault.casebook.test")
    assert report.failed


# ------------------------------------------------- a fake server over plain HTTP


def fake_server(csp: str, down: tuple[str, ...] = (), api_url: str | None = None):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path in down:
                self.send_response(502)
                self.end_headers()
                return
            body = b"ok"
            if self.path == "/api/config":
                host = self.headers["Host"]
                environment = {
                    "vault": f"http://{host}",
                    "api": api_url or f"http://{host}/api",
                    "fillAssistRules": "https://fillassist.bitwarden.com",  # legitimately elsewhere
                }
                body = json.dumps({"version": "2026.11.0", "environment": environment}).encode()
            self.send_response(200)
            self.send_header("Content-Security-Policy", csp)
            for name in ("X-Frame-Options", "X-Content-Type-Options", "Referrer-Policy"):
                self.send_header(name, "same-origin")
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *args):
            pass

    server = HTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


@pytest.fixture
def run(capsys):
    def _run(*args):
        code = bwcheck.main(list(args))
        return code, capsys.readouterr().out
    return _run


def test_healthy_server(run):
    server = fake_server("default-src 'self'; connect-src 'self'")
    try:
        code, out = run(f"http://localhost:{server.server_port}", "--resolve", "127.0.0.1")
    finally:
        server.shutdown()
    assert code == 0
    assert "All 5 services answer" in out
    assert "Server version 2026.11.0" in out
    assert "The URLs the server advertises match" in out  # fillAssistRules isn't a mismatch


def test_an_advertised_url_on_the_wrong_port_is_flagged(run):
    server = fake_server("default-src 'self'", api_url="http://localhost:1/api")
    try:
        code, out = run(f"http://localhost:{server.server_port}", "--resolve", "127.0.0.1")
    finally:
        server.shutdown()
    assert "advertises URLs on a different host" in out
    assert "api=http://localhost:1/api" in out


def test_csp_that_blocks_the_storage_origin_fails(run):
    server = fake_server("default-src 'self'; connect-src 'self'")
    origin = f"https://{FAKE_ACCOUNT}.blob.core.windows.net"
    try:
        code, out = run(f"http://localhost:{server.server_port}", "--resolve", "127.0.0.1", "--storage-origin", origin)
    finally:
        server.shutdown()
    assert code == 1
    assert f"The content security policy blocks {origin}." in out


def test_a_service_that_is_down_fails(run):
    server = fake_server("default-src 'self'", down=("/notifications/alive",))
    try:
        code, out = run(f"http://localhost:{server.server_port}", "--resolve", "127.0.0.1")
    finally:
        server.shutdown()
    assert code == 1
    assert "Notifications (/notifications/alive: 502)" in out
