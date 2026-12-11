"""Narzędzie wiersza poleceń `python -m programista_bridge` (krok 3)."""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

import pytest

from programista_bridge.__main__ import UsageError, main, parse_call_arguments
from tests_ios.fakes import REPO_ROOT


@pytest.fixture
def home(tmp_path, clean_bridge) -> Path:
    return tmp_path / "cli-home"


def run(capsys, *argv: str) -> tuple[int, dict | str, str]:
    code = main(list(argv))
    captured = capsys.readouterr()
    try:
        return code, json.loads(captured.out), captured.err
    except json.JSONDecodeError:
        return code, captured.out, captured.err


def test_parse_call_arguments_json_and_pairs():
    assert parse_call_arguments([]) == {}
    assert parse_call_arguments(['{"kind": "radio", "force_refresh": true}']) == {
        "kind": "radio",
        "force_refresh": True,
    }
    assert parse_call_arguments(["kind=radio", "force_refresh=true", "day=2026-12-08", 'source={"id": "x"}']) == {
        "kind": "radio",
        "force_refresh": True,
        "day": "2026-12-08",
        "source": {"id": "x"},
    }
    with pytest.raises(UsageError):
        parse_call_arguments(["bez-znaku-rownosci"])
    with pytest.raises(UsageError):
        parse_call_arguments(["{zly json"])


def test_ping_without_init(capsys, home):
    code, out, _err = run(capsys, "call", "ping", "--home", str(home))
    assert code == 0
    assert out["ok"] is True
    assert out["result"]["initialized"] is False  # ping nie woła init
    assert not home.exists()


def test_call_initializes_home_automatically(capsys, home):
    code, out, _err = run(capsys, "call", "list_sources", "kind=radio", "--home", str(home))
    assert code == 0
    assert [s["name"] for s in out["result"]["sources"]][:2] == ["Jedynka", "Dwójka"]
    assert (home / "data" / "providers").is_dir()
    assert list((home / "logs").glob("programista-*.log"))


def test_state_persists_between_runs(capsys, home):
    source = json.dumps({"provider_id": "polskieradio", "id": "Trójka", "name": "Trójka"}, ensure_ascii=False)
    assert run(capsys, "call", "favorite_add", "kind=radio", f"source={source}", "--home", str(home))[0] == 0
    from programista_bridge import bridge

    bridge._reset_for_tests()  # jak nowy proces
    code, out, _err = run(capsys, "call", "favorites_list", "--home", str(home))
    assert code == 0
    assert out["result"]["favorites"][0]["name"] == "Trójka"


def test_errors_and_usage(capsys, home):
    code, out, _err = run(capsys, "call", "list_days", "--no-init", '{"kind": "radio"}')
    assert (code, out["error"]["code"]) == (1, "not_initialized")
    code, out, _err = run(capsys, "call", "nie_ma_takiej", "--home", str(home))
    assert (code, out["error"]["code"]) == (1, "unknown_method")
    code, _out, err = run(capsys, "call", "list_days", "zle")
    assert code == 2
    assert "klucz=wartość" in err
    assert main(["nieznane-polecenie"]) == 2
    capsys.readouterr()


def test_output_file_compact_and_timing(capsys, home, tmp_path):
    target = tmp_path / "odpowiedzi" / "list_days_radio.json"
    code, out, err = run(
        capsys, "call", "list_days", '{"kind": "radio"}', "--home", str(home), "--output", str(target), "--timing"
    )
    assert code == 0 and out == ""
    assert "list_days:" in err and " ms" in err
    saved = target.read_text(encoding="utf-8")
    assert json.loads(saved)["result"]["kind"] == "radio"
    assert saved.startswith('{\n  "ok": true,')
    code, out_raw, _err = run(capsys, "call", "ping", "--compact")
    assert code == 0


def test_methods_listing(capsys):
    assert main(["methods"]) == 0
    out = capsys.readouterr().out
    assert "get_schedule [sieć] — Ramówka stacji na dzień." in out
    assert "ping [bez init] —" in out


def test_module_runs_as_script(tmp_path):
    env = {**os.environ, "PYTHONPATH": str(REPO_ROOT / "src"), "PYTHONIOENCODING": "utf-8"}
    completed = subprocess.run(
        [sys.executable, "-m", "programista_bridge", "call", "list_days", "kind=radio", "--home", str(tmp_path / "h")],
        capture_output=True,
        text=True,
        encoding="utf-8",
        env=env,
        timeout=120,
        check=False,
    )
    assert completed.returncode == 0, completed.stderr
    result = json.loads(completed.stdout)["result"]
    assert result["kind"] == "radio" and result["days"][0] == result["today"]
