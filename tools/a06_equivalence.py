"""Compare frozen and proposed builds in two temporary source trees only.

No production RNG file, release workflow or A06 candidate executable is changed.
Run from a clean candidate checkout with the Rust 1.100.1 target installed.
"""
import hashlib
import io
import json
import os
import pathlib

import subprocess
import sys
import tarfile
import tempfile

Path = pathlib.Path
RNG = 'crates/civ-core/src/rng.rs'
PROBE = 'crates/civ-gameplay-proto/tests/isolation.rs'
PIN = 'b7a0fc6a600af780966ac13380a34887501f2cb3a5caa7912a93240ce5a3538a'
PIN_TEST = '6f4551c81383f123b674361aa7df626654ab677c722b10ebfd0d2328ccd53532'
MANIFEST = 'crates/civ-gameplay-proto/Cargo.toml'
TRACE = r"""
            {
                use std::io::Write;
                let mut log = std::fs::OpenOptions::new().create(true).append(true)
                    .open(std::env::var_os("A06_TRACE").unwrap()).unwrap();
                let bytes = serde_json::to_vec(&(name, q, &mounted, &record.row, &record.ledgers, rng)).unwrap();
                log.write_all(&(bytes.len() as u64).to_le_bytes()).unwrap();
                log.write_all(&bytes).unwrap();
            }
"""
def pin(path, expected):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError(f'Unexpected source: {path}')
    return data.decode('utf-8')

def replace_once(text, old, new):
    if text.count(old) != 1:
        raise ValueError(old)
    return text.replace(old, new)

def prepare(root, proposal):
    original = pin(root / RNG, PIN)
    probe = pin(root / PROBE, PIN_TEST)
    if proposal:
        new = replace_once(original, 'bytes.chunks_exact_mut(8)', 'bytes.as_chunks_mut::<8>().0.iter_mut()')
        new = replace_once(new, '6.410256410256410e-3', '6.410_256_410_256_41e-3')
        (root / RNG).write_bytes(new.encode())
    point = '            streams.push(rng.to_vec());'
    spec = replace_once(probe, point, TRACE + point)
    (root / PROBE).with_name('a06_trace.rs').write_bytes(spec.encode())

def compare(one, two):
    digest = hashlib.sha256()
    cases = {}
    records = 0
    with one.open("rb") as a, two.open("rb") as b:
        while True:
            h = a.read(8)
            if h != b.read(8):
                raise ValueError('trace header mismatch')
            if not h:
                break
            n = int.from_bytes(h, "little")
            if len(h) != 8 or not 0 < n <= 100_000_000:
                raise ValueError('invalid frame')
            frame = a.read(n)
            if len(frame) != n or frame != b.read(n):
                raise ValueError(f'frame mismatch after {cases}')
            case, q, _, _, _, rng = json.loads(frame)
            if q != cases.get(case, 0) + 1:
                raise ValueError('nonconsecutive tick')
            cases[case] = q
            records += len(rng)
            digest.update(h + frame)
    if (len(cases), sum(cases.values()), records) != (10, 8460, 147848):
        raise ValueError((cases, records))
    return dict(cases=cases, quarters=sum(cases.values()), rng=records, bytes=one.stat().st_size,
                sha256=digest.hexdigest())

def main():
    triple = sys.argv[1]
    cmd = ['cargo','test','--locked','--release','--manifest-path',MANIFEST,'--target',triple,
           '--test','a06_trace','--','--nocapture']
    with tempfile.TemporaryDirectory() as temp:
        d = Path(temp)
        # Preserve the full checked-in layout, including files read by include_bytes!.
        data = subprocess.check_output(['git','archive','HEAD'])
        for name in ('original','proposed'):
            root = d / name
            with tarfile.open(fileobj=io.BytesIO(data),mode='r:') as tar:
                tar.extractall(root,filter='data')
            prepare(root, name=='proposed')
            trace = d / (name+'.bin')
            env = dict(os.environ, A06_TRACE=str(trace), CARGO_TARGET_DIR=str(d / (name+'-target')))
            subprocess.run(cmd, cwd=root, env=env, check=True)
        result = compare(d/'original.bin', d/'proposed.bin')
        print('TRACE_MATCH', json.dumps(result,sort_keys=True),flush=True)
        # Only the short-lived proposed tree is formatted/linted. No suppressions.
        (root / PROBE).with_name('a06_trace.rs').unlink()
        subprocess.run(['cargo','fmt','--all','--check'], cwd=root, env=env, check=True)
        subprocess.run(['cargo','clippy','--workspace','--locked','--release','--all-targets',
                        '--target',triple,'--','-D','warnings'],cwd=root,env=env,check=True)
        subprocess.run(['cargo','test','--workspace','--locked','--release','--target',triple],
                       cwd=root,env=env,check=True)
        print('PROPOSAL_ONLY_PASS', triple)
if __name__ == '__main__':
    main()
