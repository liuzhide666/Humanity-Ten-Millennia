"""Boot the delivered ZIP on its own platform, using a separate profile."""
import os
from pathlib import Path
import tempfile
import json
import subprocess
import zipfile
from assemble import assemble

windows=os.name=="nt"
platform="Windows" if windows else "Linux"
archive=assemble(platform)
with tempfile.TemporaryDirectory() as d:
    root=Path(d)
    game=root/"game"
    with zipfile.ZipFile(archive) as z:
        z.extractall(game)
    exe=game/("Humanity.exe" if windows else "Humanity")
    if not windows:
        exe.chmod(0o755)
        (game/"civ-proto-sim").chmod(0o755)
    env=dict(os.environ)
    for k in ["XDG_DATA_HOME","XDG_CACHE_HOME","XDG_CONFIG_HOME","APPDATA","LOCALAPPDATA","HOME","USERPROFILE"]:
        p=root/k
        p.mkdir()
        env[k]=str(p)
    path=root/"qa.log"
    subprocess.run([exe,"--headless","--audio-driver","Dummy","--log-file",path,"--","--htm-qa-export"],
                   cwd=game,env=env,timeout=180,check=True)
    log=path.read_text("utf8")
    if "PASS A06 explicit commitments and frozen baseline" not in log or "ERROR:" in log:
        raise RuntimeError("missing or failed campaign checks")
    report, = [json.loads(line) for line in log.splitlines() if line.startswith('{"audit"')]
    if report["platform"]!=platform or not report["pass"] or report["received"]!=2000 or not report["native_loaded"] or report["is_editor"]:
        raise RuntimeError("incorrect export")
    report.pop("exe",None)
    print("VERIFIED_CLIENT",json.dumps(report,sort_keys=True))
