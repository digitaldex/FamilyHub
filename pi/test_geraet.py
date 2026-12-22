"""Prüft das Schalten im Hilfsdienst mit nachgestellten Befehlen. Braucht weder Pi noch Fernseher.
Aufruf: python3 -I pi/test_geraet.py"""
import importlib.util
import os
import sys
import tempfile
import threading
import time
import types
from pathlib import Path

# Die WebSocket-Bibliothek wird hier nicht gebraucht
for n in ("websockets", "websockets.exceptions", "websockets.sync", "websockets.sync.client"):
    sys.modules[n] = types.ModuleType(n)
sys.modules["websockets.exceptions"].ConnectionClosed = sys.modules["websockets.exceptions"].InvalidStatus = Exception
sys.modules["websockets.sync.client"].connect = None

with tempfile.TemporaryDirectory() as t:
    t = Path(t)
    (t / "bin").mkdir()
    for name, extra in (("wlopm", ""), ("cec-client", 'echo "  $(cat)" >> "$LOG"; sleep 0.3'), ("wlr-randr", "")):
        p = t / "bin" / name
        p.write_text(f'#!/bin/sh\n[ {name} = wlr-randr ] || echo "{name} $*" >> "$LOG"\n{extra}\n')
        p.chmod(0o755)
    os.environ.update(PATH=f"{t}/bin:{os.environ['PATH']}", LOG=str(t / "log"), WAYLAND_DISPLAY="x", FAMILYHUB_ORDNER=str(t))
    spec = importlib.util.spec_from_file_location("geraet", Path(__file__).with_name("familyhub-geraet.py"))
    g = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(g)

    def getan():
        time.sleep(1)
        zeilen = [z.strip() for z in (t / "log").read_text().splitlines()] if (t / "log").exists() else []
        (t / "log").write_text("")
        return zeilen

    lage = g.Lage()
    lage.setzen(verbunden=True, stand={"schirm": True, "cec": True, "dateien": {}})
    threading.Thread(target=g.Bildschirm(lage).laufen, daemon=True).start()
    CEC = "cec-client -s -d 1"
    faelle = [("Start: an", None, ["wlopm --on *", CEC, "on 0"]),
              ("aus", {"schirm": False, "cec": True}, [CEC, "standby 0", "wlopm --off *"]),
              ("an", {"schirm": True, "cec": True}, ["wlopm --on *", CEC, "on 0"]),
              ("unverändert: kein Befehl", {"schirm": True, "cec": True}, []),
              ("aus ohne CEC", {"schirm": False, "cec": False}, ["wlopm --off *"])]
    gut = True
    for name, stand, soll in faelle:
        if stand:
            lage.setzen(stand={**stand, "dateien": {}})
        ist = getan()
        gut &= ist == soll
        print("ok  " if ist == soll else "FAIL", name, "" if ist == soll else ist)

    # Umschalten, während der Fernseher noch schaltet: Der letzte Wunsch gilt, ohne 20 s Wartezeit
    lage.setzen(stand={"schirm": True, "cec": True, "dateien": {}})
    time.sleep(0.15)
    lage.setzen(stand={"schirm": False, "cec": True, "dateien": {}})
    ist = getan()
    ok = ist[-2:] == ["standby 0", "wlopm --off *"]
    print("ok  " if ok else "FAIL", "schnelles Umschalten", "" if ok else ist)

    # Ohne Server geht der Bildschirm nach einigen Minuten an
    lage.setzen(verbunden=False)
    lage.getrennt_seit -= g.OHNE_SERVER_AN + 1
    lage.setzen()
    ist = getan()
    ok2 = ist[:1] == ["wlopm --on *"]
    print("ok  " if ok2 else "FAIL", "ohne Server an", "" if ok2 else ist)
    sys.stdout.flush()
    os._exit(0 if gut and ok and ok2 else 1)
