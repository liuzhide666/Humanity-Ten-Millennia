"""Use the actual Godot runtime and the current runner's verified native bridge.
Headless tests on a hosted Windows MSVC runner do not sign physical GPU/audio or human QA.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from urllib.request import urlopen
import zipfile

BASE = "https://github.com/godotengine/godot/releases/download/4.7.2-stable/"
LINUX = "Godot_v4.7.2-stable_linux.x86_64"
WIN = "Godot_v4.7.2-stable_win64"
EDITOR_HASHES = {
    LINUX + ".zip": "9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65",
    WIN + ".exe.zip": "83decd58fdf67b9d657958a1ae6bf1929c20785315a81effe245874cdc57acb709bf868e00778a96984338c1b29dafdb453c6847747694621c6ecf5da2259993",
    "Godot_v4.7.2-stable_export_templates.tpz": "ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079",
}
TEMPLATE_HASHES = {
    "linux_release.x86_64": "d9f79ab89b5ae369aeed11c6052d402e8218cd503bf85b4a235f9c30c46a7c63",
    "windows_release_x86_64.exe": "d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562",
    "windows_release_x86_64_console.exe": "52bdcae9068e8d23b840e5c63b0c1798ffe2cb66144e5c4bc7af11fb8c8600df",
}
PROBES = {
    "live_map": ("PASS command confirmed and clock resumed", "PASS engine frames advance the clock"),
    "map_orders": ("PASS gift reaches third polity", "PASS return without restarting"),
    "map_layout": ("MAP_LAYOUT 64 nodes / 540 previews / 10 lenses / errors=0",),
    "epochs": ("PASS S6 Q306","PASS verified replay","PASS isolated"),
    "epoch_paths": ("MISSING []", "ORDERS 32", "PATH "),
    "wire_probe": ("PASS",),
    "council_full": ("PASS full 200 quarters",),
    "docket_probe": ("PASS",),
    "chapter_probe": ("CIVIC_REPLAY ",),
    "landscape_probe": ("PASS",),
    "audio_probe": ("PASS interrupt",),
    "chapter_archive": ("PASS damaged input does not replace current session",),
    "live_takeover": ("PASS manual takeover unlocks the same quarter",),
    "council_context": ("PASS advance preserves focused polity",),
    "granary_case": ("GRANARY_REPLAY ", "PASS same frozen final state"),
    "granary_desk": ("PASS both shadow choices preserve the same frozen final science", "PASS main science view is unchanged"),
    "council_landmark": ("PASS moving between visual landmarks never touches either simulation",),
    "council_sections": ("PASS building desk dispatches the real blueprint and receipt",),
    "reserve_experiment": ("RESERVE_EXPERIMENT ", "PASS both native legs leave the primary world"),
    "v015_vault_guard": ("PASS editor without a portable marker cannot access native saves",),
    "v2_desk_probe": ("PASS V2 desk opened 64-node world", "PASS zero pop and grain conservation error", "PASS V2 desk closed cleanly"),
    "v3_stage1_probe": ("PASS V3.0 Stage-1 (540 actions, 12 models, 0 conservation error)",),
}
ANSI_RE = re.compile(
    r"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)"
    r"|\x1b\[[\x30-\x3f]*[\x20-\x2f]*[\x40-\x7e]"
)


def strip_ansi(text: str) -> str:
    return re.sub(r"\r+", "\n", ANSI_RE.sub("", text))


BAD = re.compile(
    r"^\s*(?:FAIL |SCRIPT ERROR:|(?:USER )?ERROR:|(?:USER )?WARNING:)"
    r"|ObjectDB instances were leaked"
    r"|resources still in use at exit\."
    r"|OBJ: Ambient light",
    re.M | re.I,
)
IMPORT_BAD = BAD


def sha(path: Path, algorithm: str = "sha256") -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, algorithm).hexdigest()


def grab(name: str, folder: Path, provided: Path | None = None) -> Path:
    path = provided if provided else folder / name
    if provided is None:
        with urlopen(BASE + name, timeout=60) as stream, path.open("xb") as dest:
            shutil.copyfileobj(stream, dest, length=1024 * 1024)
    if sha(path, "sha512") != EDITOR_HASHES[name]:
        raise ValueError("official Godot archive digest mismatch: " + name)
    return path


def extract_member(archive: zipfile.ZipFile, member: str, path: Path) -> None:
    # The subset and output paths are explicit. Do not extract arbitrary archive paths.
    with archive.open(member) as source, path.open("xb") as output:
        shutil.copyfileobj(source, output)
    path.chmod(0o755)


def run_checked(
    args: list[str | Path],
    log: Path,
    env: dict[str, str],
    *,
    timeout: int = 120,
    bad_pattern: re.Pattern[str] = BAD,
) -> str:
    command = [str(a) for a in args]
    try:
        r = subprocess.run(command, env=env, timeout=timeout,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
    except subprocess.TimeoutExpired as e:
        log.write_bytes(e.output or b"")
        raise
    log.write_bytes(r.stdout)
    output = r.stdout.decode("utf8", errors="replace")
    if r.returncode != 0 or bad_pattern.search(strip_ansi(output)):
        raise RuntimeError(f"{log.name}: exit {r.returncode}\n{output[-3800:]}")
    return output


def replay(binary: Path, evidence: Path, env: dict[str, str]) -> None:
    cases = {
        "agriculture": ("chapter_probe", "CIVIC_REPLAY "),
        "autonomy": ("chapter_probe", "CIVIC_REPLAY "),
        "granary_2": ("granary_case", "GRANARY_REPLAY "),
        "granary_3": ("granary_case", "GRANARY_REPLAY "),
    }
    rows = {}
    for name, (probe, prefix) in cases.items():
        entries = [json.loads(l[len(prefix):]) for l in (evidence/(probe+".log")).read_text("utf8").splitlines() if l.startswith(prefix)]
        if name.startswith("granary"):
            choice = int(name[-1])
            match = [e for e in entries if e["input"]["commands"][0]["value"] == choice]
        else:
            match = [e for e in entries if e["input"]["scenario"] == name]
        record, = match
        form = evidence / (name + "-input.json")
        form.write_text(json.dumps(record["input"], ensure_ascii=False, indent=2)+"\n", encoding="utf8")
        one = subprocess.check_output([str(binary), "--replay", str(form)], env=env, timeout=120)
        two = subprocess.check_output([str(binary), "--replay", str(form)], env=env, timeout=120)
        if one != two:
            raise ValueError("two fresh process replays differ: " + name)
        output = json.loads(one)
        marker = b'"hash":"' + output["hash"].encode("ascii") + b'",'
        if one.count(marker) != 1 or hashlib.sha256(one.strip().replace(marker, b"", 1)).hexdigest() != record["sha"]:
            raise ValueError("replay body hash or submitted Godot hash differed: " + name)
        n = record["input"]["turns"]
        if not (output["input"] == record["input"] and output["hash"] == record["sha"] and
                output["science_hash"] == record["science"] and output["outcome"] == record["outcome"] and
                output["quarter"] == len(output["history"]) == len(output["trace"]) == n and
                all(h["ledger"]["reconciled"] for h in output["history"])):
            raise ValueError("Godot/Rust history or event mismatch: " + name)
        rows[name] = {"quarter":n,"result":record["sha"],"science":record["science"],"outcome":record["outcome"],
                      "stdout_sha256":hashlib.sha256(one).hexdigest(),"two_independent_processes":True}
    if rows["granary_2"]["science"] != rows["granary_3"]["science"]:
        raise ValueError("same science scenario differs after a shadow response")
    (evidence/"replay-summary.json").write_text(json.dumps(rows, ensure_ascii=False, indent=2)+"\n", encoding="utf8")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("project", type=Path)
    p.add_argument("binaries", type=Path)
    p.add_argument("evidence", type=Path)
    p.add_argument("--editor-archive", type=Path)
    p.add_argument("--template-archive", type=Path)
    p.add_argument("--export-run", action="store_true",
                   help="export and boot the native executable too; uses official 4.7.2 templates")
    p.add_argument("--package-out", type=Path,
                   help="optional directory to copy the verified native export into")
    p.add_argument("--extra-assets", type=Path,
                   help="optional generated asset packs root to merge into assets/packs before import/export")
    a = p.parse_args()
    win = os.name == "nt"
    with tempfile.TemporaryDirectory(prefix="htm-godot-ci-") as area:
        temp = Path(area).resolve()
        evidence = a.evidence.resolve()
        evidence.mkdir(parents=True)
        project = temp/"project"
        # Package candidate's tracked project, not editor imports, test profiles, or arbitrary local binaries.
        source = subprocess.check_output(
            ["git","archive","--format=tar","HEAD",a.project.resolve().name],
            cwd=a.project.resolve().parent,timeout=45)
        import io,tarfile
        with tarfile.open(fileobj=io.BytesIO(source)) as tar:
            tar.extractall(temp, filter="data")
        (temp/a.project.resolve().name).rename(project)
        if a.extra_assets is not None and a.extra_assets.is_dir():
            dest_packs = project / "assets" / "packs"
            dest_packs.mkdir(parents=True, exist_ok=True)
            shutil.copytree(a.extra_assets.resolve(), dest_packs, dirs_exist_ok=True)
            print(f"Merged extra assets from {a.extra_assets} into {dest_packs}")
        product = a.binaries.resolve()
        dll = "civ_gdext.dll" if win else "libciv_gdext.so"
        runner = "civ-proto-sim.exe" if win else "civ-proto-sim"
        (project/"bin").mkdir(exist_ok=True)
        (project/".godot").mkdir(exist_ok=True)
        (project/".godot/extension_list.cfg").write_text("res://science.gdextension\n",encoding="utf8")
        shutil.copy2(product/dll, project/"bin"/dll)
        shutil.copy2(product/runner, project/runner)
        build_file = WIN+".exe.zip" if win else LINUX+".zip"
        with zipfile.ZipFile(grab(build_file,temp,a.editor_archive)) as z:
            if win:
                for name in (WIN+".exe",WIN+"_console.exe"):
                    extract_member(z,name,temp/name)
                editor=temp/(WIN+"_console.exe")
            else:
                editor=temp/LINUX
                extract_member(z,LINUX,editor)
        env=dict(os.environ, XDG_DATA_HOME=str(temp/"data"), XDG_CONFIG_HOME=str(temp/"config"),
                 XDG_CACHE_HOME=str(temp/"cache"), APPDATA=str(temp/"data"), LOCALAPPDATA=str(temp/"local"),
                 HTM_ISOLATED_QA="1")
        for key in ("XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME","LOCALAPPDATA"):
            Path(env[key]).mkdir(exist_ok=True)
        version = run_checked([editor,"--version"],evidence/"editor-version.log",env)
        if "4.7.2.stable.official.ed1daf0bf" not in version:
            raise ValueError("unexpected Godot runtime " + version)
        root=[editor,"--headless","--audio-driver","Dummy","--path",project]
        import_log = run_checked([*root,"--import"],evidence/"import.log",env,timeout=900,bad_pattern=IMPORT_BAD)
        if IMPORT_BAD.search(strip_ansi(import_log)):
            raise RuntimeError("import.log contains unexpected WARNING/ERROR lines")
        front = run_checked([*root, "--script", "res://qa/front_check.gd", "--", "--native"],
                            evidence/"front-native.log", env, timeout=120)
        if "PASS 3D ford loaded" not in front or "PASS expansion changes architecture" not in front or "PASS R3 relay and production replay" not in front or "failures=0" not in front or "PASS native costs" not in front or "TEST DOUBLE" in front:
            raise ValueError("Missing V4.1519 native command evidence")
        aid = run_checked([*root, "--script", "res://qa/front_aid.gd"],
                          evidence/"front-aid.log", dict(env, HTM_TEST_SIZE="1440x900",
                                                        XDG_DATA_HOME=str(temp/"aid-profile")), timeout=120)
        if "aid failures=0" not in aid or "PASS Yanmen deficit 45082g to zero" not in aid:
            raise ValueError("Incomplete relief evidence")
        soak = run_checked([*root, "--script", "res://qa/front_soak.gd"],
                           evidence/"front-soak.log", env, timeout=180)
        if not all(item in soak for item in ("accepted orders=576", "quarters=24000", "R3 quarters=24000", "failures=0")):
            raise ValueError("Incomplete V4 campaign soak")
        harvest = run_checked([*root, "--script", "res://qa/front_harvest.gd"],
                              evidence/"front-harvest.log", env, timeout=120)
        if "independent ledger checks=69120 failures=0" not in harvest:
            raise ValueError("Incomplete old/new harvest reconciliation")
        if not win and env.get("HTM_RENDER_PROBE") == "1":
            frames = evidence/"front-frames"
            frames.mkdir(exist_ok=True)
            view = dict(env, LIBGL_ALWAYS_SOFTWARE="1", HTM_FRONT_CAPTURE=str(frames),
                        XDG_DATA_HOME=str(temp/"render-profile"))
            render = run_checked(
                ["xvfb-run", "-a", "-s", "-screen 0 1920x1080x24", editor,
                 "--display-driver", "x11", "--rendering-method", "gl_compatibility",
                 "--resolution", "1366x768", "--audio-driver", "Dummy", "--path", project,
                 "--script", "res://qa/front_render.gd"],
                evidence/"front-render.log", view, timeout=180,
                bad_pattern=re.compile(r"^\s*(?:FAIL |SCRIPT ERROR:|SHADER ERROR:|(?:USER )?ERROR:)"
                                       r"|ObjectDB instances were leaked", re.M | re.I))
            if "frames=19" not in render or len(list(frames.glob("*.png"))) != 19:
                raise ValueError("Incomplete front-end capture")
            from check_shanhe_frames import check
            check(frames)
        for script, expected in PROBES.items():
            output=run_checked([*root,"--script",f"res://qa/{script}.gd"],evidence/(script+".log"),env,timeout=120)
            if not all(needle in output for needle in expected):
                raise ValueError("missing UI proof: "+script)
        second = run_checked([*root,"--script","res://qa/epoch_paths.gd"],evidence/"epoch_paths_second.log",env,timeout=180)
        def traces(raw: str) -> list[list]:
            return [json.loads(line[5:]) for line in raw.splitlines() if line.startswith("PATH ")]
        paths = traces(second)
        if len(paths) != 4 or paths != traces((evidence/"epoch_paths.log").read_text("utf8")):
            raise ValueError("Independent campaign histories differ")
        (evidence/"epoch_routes.json").write_text(json.dumps(paths, ensure_ascii=False), encoding="utf8")
        replay(project/runner,evidence,env)
        if not a.export_run:
            return
        templates=(temp/"data"/("Godot" if win else "godot")/"export_templates/4.7.2.stable")
        templates.mkdir(parents=True,exist_ok=True)
        needed = ["windows_release_x86_64.exe","windows_release_x86_64_console.exe"] if win else ["linux_release.x86_64"]
        with zipfile.ZipFile(grab("Godot_v4.7.2-stable_export_templates.tpz",temp,a.template_archive)) as z:
            for name in [*needed,"version.txt"]:
                extract_member(z,"templates/"+name,templates/name)
        for name in needed:
            if sha(templates/name)!=TEMPLATE_HASHES[name]:raise ValueError("unexpected export template " + name)
        out=temp/"play"
        out.mkdir()
        exe=out/("Humanity.exe" if win else "Humanity")
        run_checked([*root,"--export-release","Windows Desktop" if win else "Linux Desktop",exe],evidence/"package-export.log",env,timeout=900)
        shutil.copy2(product/runner,out/runner)
        if sha(out/dll)!=sha(product/dll):
            raise ValueError("packaged GDExtension does not match the native build")
        import time as _time
        bare_t0 = _time.monotonic()
        bare_res = subprocess.run(
            [str(exe), "--headless", "--audio-driver", "Dummy", "--script", "res://qa/v3_stage1_probe.gd"],
            env=env, timeout=10, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False,
        )
        bare_elapsed = _time.monotonic() - bare_t0
        (evidence / "package-bare-script.log").write_bytes(bare_res.stdout)
        bare_text = strip_ansi(bare_res.stdout.decode("utf8", errors="replace"))
        if bare_res.returncode != 2:
            raise RuntimeError(f"bare --script guard returned {bare_res.returncode} (expected 2) in {bare_elapsed:.2f}s")
        if "Exported release binary does not execute bare --script probes" not in bare_text:
            raise RuntimeError(f"bare --script guard missing diagnostic message:\n{bare_text[-2000:]}")
        smoke_log = evidence / "package-smoke-fast.log"
        smoke_t0 = _time.monotonic()
        run_checked(
            [exe, "--headless", "--audio-driver", "Dummy", "--log-file", smoke_log, "--", "--htm-smoke-fast"],
            evidence / "package-smoke-fast-stdio.log", env, timeout=15,
        )
        smoke_elapsed = _time.monotonic() - smoke_t0
        smoke_text = smoke_log.read_text("utf8", errors="replace")
        if BAD.search(strip_ansi(smoke_text)):
            raise ValueError("smoke-fast log error/warning:\n" + smoke_text[-3800:])
        smoke_rows = [json.loads(l) for l in smoke_text.splitlines() if l.startswith("{") and '"smoke-fast"' in l]
        if len(smoke_rows) != 1 or not smoke_rows[0].get("pass"):
            raise ValueError(f"smoke-fast did not emit pass:true JSON: {smoke_text[-2000:]}")
        smoke_rows[0]["elapsed_sec"] = round(smoke_elapsed, 3)
        smoke_rows[0]["bare_script_exit"] = bare_res.returncode
        smoke_rows[0]["bare_script_elapsed_sec"] = round(bare_elapsed, 3)
        (evidence / "smoke-fast-proof.json").write_text(json.dumps(smoke_rows[0], indent=2) + "\n", encoding="utf8")
        print(f"Smoke-fast PASS in {smoke_elapsed:.2f}s (bare --script exit={bare_res.returncode} in {bare_elapsed:.2f}s)")
        console_log=evidence/"package-runtime.log"
        run_checked([exe,"--headless","--audio-driver","Dummy","--log-file",console_log,"--","--htm-qa-export"],
                    evidence/"package-stdio.log",env,timeout=130)
        log=console_log.read_text("utf8",errors="replace")
        if BAD.search(strip_ansi(log)):raise ValueError(log[-3800:])
        row, = [json.loads(l) for l in log.splitlines() if l.startswith('{"audit"') and '"native_loaded"' in l]
        if not (row["platform"]==("Windows" if win else "Linux") and row["pass"] and row["native_loaded"]
                and row["display"]=="headless" and not row["is_editor"] and row["received"]==2000
                and len(row["isolated_regional"]) == 64 and row["granary"]["case"]["first_resolved_q"] == 320
                and row["granary"]["case"]["climax_q"] is None):
            raise ValueError("wrong native packaged run: "+repr(row))
        row["exe"]=exe.name
        row["files"]={file.name:sha(file) for file in sorted(out.iterdir()) if file.is_file()}
        (evidence/"package-proof.json").write_text(json.dumps(row, indent=2)+"\n",encoding="utf8")
        if a.package_out is not None:
            dest = a.package_out.resolve()
            dest.mkdir(parents=True, exist_ok=True)
            for item in out.iterdir():
                if item.is_file():
                    shutil.copy2(item, dest / item.name)
        print("Real native headless game ran 2,000 science quarters on", row["platform"])

if __name__=="__main__":
    main()
