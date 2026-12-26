"""Run in a new isolated directory. No player data or external fixtures."""
import argparse, ctypes, hashlib, json, os, pathlib, sqlite3, subprocess, tempfile, time
from pathlib import Path

def peak(process):
    if os.name == "nt":
        # First two DWORDs followed by eight SIZE_Ts on Win64.
        buf = (ctypes.c_uint64*9)()
        if not ctypes.windll.psapi.GetProcessMemoryInfo(ctypes.c_void_p(int(process._handle)), ctypes.byref(buf), ctypes.sizeof(buf)):
            raise ctypes.WinError()
        return buf[1]
    try:
        for line in Path(f"/proc/{process.pid}/status").read_text().splitlines():
            if line.startswith("VmHWM:"):
                return int(line.split()[1])*1024
    except OSError:
        pass
    return 0

def bench(target, out, samples):
    cmd = ["cargo","test","-p","civ-storage","--locked","--release","--test","restart","--no-run","--message-format=json"]
    if target:
        cmd.extend(["--target",target])
    exe, = [r["executable"] for r in map(json.loads,subprocess.check_output(cmd,text=True).splitlines()) if r.get("executable") and r["target"]["name"]=="restart"]
    with (out/"timings.jsonl").open("x") as log:
        for tick in (0,400,1000,1999,2000):
            for i in range(samples):
                with tempfile.TemporaryDirectory() as tmp:
                    env = dict(os.environ, HTM_STORE_CASE=tmp,HTM_TICK=str(tick))
                    p = subprocess.Popen([exe,"--exact","measure_store"],env=env,stdout=subprocess.DEVNULL)
                    high=0
                    while p.poll() is None:
                        high=max(high,peak(p))
                        time.sleep(.01)
                    if os.name=="nt":
                        high=max(high,peak(p))
                    assert p.returncode==0
                    row=json.loads((Path(tmp)/"result.json").read_text())
                    row.update(sample=i,peak_bytes=high or None)
                    print(json.dumps(row),file=log,flush=True)

def probe(vault,out):
    for k,commands in enumerate((["run 1 1 1","save 1","run 1 4 1"],["run 1 4 1","advance 1 1","advance 1 1","run 1 1 1"])):
        root=out/str(k)
        with (out/f"commands-{k}.jsonl").open("x") as log:
            for c in ["new 1 2026120601",*commands,"inspect 1"]:
                r=subprocess.run([vault,root,*c.split()],capture_output=True,text=True)
                print(json.dumps([c,r.returncode,r.stdout,r.stderr]),file=log)
                r.check_returncode()
        with sqlite3.connect(root/"vault.sqlite") as db:
            assert not db.execute("pragma foreign_key_check").fetchall()
            rows=db.execute("""SELECT tick,g,h_file,kind FROM generations x WHERE NOT EXISTS
               (SELECT 1 FROM retired WHERE id=x.id AND g=x.g) ORDER BY tick""").fetchall()
            assert [x[0] for x in rows]==([0,1,2,3,4,5] if k==0 else [0,2,3,4,5,6,7])
            if k==0:
                assert db.execute("SELECT label FROM pinned_refs WHERE id='1' AND g=2").fetchall()==[("manual",)]
            for _,g,h,_ in rows:
                assert hashlib.sha256((root/"world-1"/f"{g:020d}.ctmsnap").read_bytes()).hexdigest()==h
            (out/f"live-{k}.json").write_text(json.dumps(rows))

if __name__=="__main__":
    a=argparse.ArgumentParser()
    a.add_argument("vault",type=Path)
    a.add_argument("out",type=Path)
    a.add_argument("--target")
    a.add_argument("--samples",type=int,default=3)
    args=a.parse_args()
    args.out=args.out.resolve()
    args.out.mkdir(parents=True)
    probe(args.vault,args.out)
    bench(args.target,args.out,args.samples)
