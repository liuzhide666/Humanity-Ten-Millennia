#!/usr/bin/env python3
"""《河湾》. Original score and sound models, no samples. Render with Python + NumPy + SciPy + FFmpeg."""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
TAU = 2 * np.pi
BEAT = 60 / 64
BAR = 4 * BEAT
ROOT = Path(__file__).resolve().parent
# 16 bars in D minor pentatonic. Notes as (beat in bar, MIDI, held beats).
# Spaces at the ends of phrases leave room for the reed's breath and answering wood.
PHRASES = [
    [(.5, 69, .84), (1.5, 72, .38), (2, 74, 1.47)],
    [(.25, 77, .54), (1, 74, 1.67)],
    [(0, 72, 1.26), (1.5, 69, .42), (2, 67, 1.34)],
    [(0, 65, .85), (1, 62, 1.76)],
    [(.5, 69, .63), (1.5, 72, .42), (2, 74, 1.03), (3.25, 77, .41)],
    [(0, 79, 1.56), (2, 77, .48), (2.62, 74, .87)],
    [(.25, 72, .8), (1.5, 67, .38), (2, 69, 1.64)],
    [],
    [(0, 62, .5), (.74, 65, .54), (1.5, 67, 1.74)],
    [(.25, 69, 1.03), (1.5, 72, .37), (2, 69, 1.04)],
    [(0, 67, .71), (1, 69, .44), (1.5, 72, .4), (2.25, 74, 1.35)],
    [(.5, 77, 1.22), (2, 72, .88)],
    [(.5, 69, .82), (1.5, 72, .41), (2, 74, 1.53)],
    [(0, 77, .57), (.78, 74, 1.23), (2.5, 72, .84)],
    [(0, 69, .93), (1.5, 67, .36), (2, 65, .8), (3, 67, .41)],
    [(0, 62, 2.13)],
]
ROOTS = [50,53,48,50,50,55,45,45,46,53,48,55,50,53,48,50]


def times(length):
    return np.arange(round(SR * length)) / SR


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def envelope(t, attack, release):
    return np.sin(np.minimum(1, t / attack) * np.pi / 2)**2 * np.sin(
        np.minimum(1, (t[-1] - t) / release) * np.pi / 2)**2


def noise(rng, t, lo, hi):
    sos = signal.butter(3, [lo, hi], btype="bandpass", fs=SR, output="sos")
    return signal.sosfilt(sos, rng.standard_normal(len(t)))


def flute(rng, pitch, length):
    t = times(length)
    # A short rising scoop, delayed finger vibrato, shaped breath and air noise.
    freq = hz(pitch) * (1 - .023 * np.exp(-34*t) +
                        .0036 * np.sin(TAU * rng.uniform(4.7, 5.25)*t) * (1 - np.exp(-2.8*t)))
    phase = TAU * np.cumsum(freq) / SR + .012 * noise(rng,t,50,290)
    breath = envelope(t, .056, min(.23, length*.35)) * (.84 + .16*np.sin(np.pi*t/length))
    body = np.sin(phase) + .17*breath*np.sin(2*phase+.7) + .072*np.sin(3*phase) + .019*np.sin(4*phase)
    air = noise(rng,t,1000,4800) * (.095 + .42*np.exp(-19*t))
    return breath * (body + air) * (1 + .029*np.sin(TAU*4.9*t))


def impact(rng, f, length, modes, decay, click):
    t = times(length)
    sound = sum(gain * np.sin(TAU*f*factor*t) * np.exp(-decay*(factor**.61)*t)
                for factor, gain in modes)
    return envelope(t,.0015,.03) * (sound + click * noise(rng,t,600,6900)*np.exp(-105*t))


STRING = [(1,1),(2.001,.36),(3.006,.19),(4.015,.11),(6.031,.06)]
WOOD = [(1,1),(2.68,.37),(5.28,.15)]
CLAY = [(1,1),(1.51,.39),(2.34,.25),(3.19,.11)]


def add(dst, x, start, gain, pan):
    first = round(start * SR)
    angle = np.pi * (pan+1) / 4
    values = x[:,None] * gain * np.array([np.cos(angle), np.sin(angle)])
    cut = min(len(values), len(dst)-first)
    dst[first:first+cut] += values[:cut]
    if cut < len(values):
        dst[:len(values)-cut] += values[cut:]


def river(dense):
    rng = np.random.default_rng(7810 + dense)
    layers = {key: np.zeros((round(SR*BAR*16),2)) for key in ["reed","strings","wood","drone"]}
    for bar, (root, melody) in enumerate(zip(ROOTS,PHRASES)):
        start = bar * BAR
        if dense or bar not in [2,5,8,10,13]:
            for beat, note, duration in melody:
                add(layers["reed"],flute(rng,note,duration*BEAT),start + beat*BEAT + rng.uniform(.012,.035),
                    rng.uniform(.38,.47), -.18 + .06*np.sin(bar))
        t = times(BAR+1.3)
        p = TAU * hz(root-12)*t
        drone = (np.sin(p)+.41*np.sin(2*p)+.17*np.sin(3*p)+.15*np.sin(2*p+1.4*t)) * envelope(t,1.3,1.3)
        add(layers["drone"],drone,start,.34,0)
        for beat,offset in ([(0,0),(1.53,7),(2.03,12),(3.54,19)] if dense else [(0,0),(2.54,7)]):
            add(layers["strings"],impact(rng,hz(root+offset),3.5,STRING,1.92,.10),
                start+beat*BEAT,.50 if beat==0 else .26,rng.uniform(.12,.52))
        beats = [(0,185),(.76,340),(1.5,251),(2.53,185),(3,340)] if dense else [(1.5,251),(3,185)]
        if not dense and bar % 2 == 1:
            beats = [(2.53,185)]
        for beat, f in beats:
            add(layers["wood"],impact(rng,f,.31,WOOD,30,.63),
                start+beat*BEAT+rng.uniform(.01,.026),rng.uniform(.14,.26),rng.uniform(-.51,.16))
    # Stereo room reflections wrap across bar 16. Dry sources stay separately editable.
    dry = sum(layers.values())
    layers["room"] = sum(g*np.roll(dry[:,::-1],round(s*SR),axis=0)
                         for s,g in [(.069,.11),(.129,.08),(.283,.09),(.421,.062),(.627,.034)])
    return layers


def grass():
    rng = np.random.default_rng(617)
    t = times(24)
    gust = .54 + .21*np.sin(TAU*t/8) + .12*np.cos(TAU*t/3) + .09*np.sin(TAU*t/4.8)
    bed = np.column_stack([noise(rng,t,700,2700)*gust for _ in range(2)])
    leaves = np.zeros_like(bed)
    for _ in range(530):
        where = rng.uniform(0,len(t)/SR)
        u = times(rng.uniform(.045,.34))
        leaf = noise(rng,u,rng.uniform(800,2500),rng.uniform(3350,6300)) * envelope(u,.022,.078)
        add(leaves,leaf,where,1.2*gust[int(where*SR)],rng.uniform(-.92,.92))
    return {"grass_bed":bed,"leaf_tips":leaves}


def cue(events):
    rng = np.random.default_rng(17)
    y = np.zeros((round(.66*SR),2))
    for i,(start, freq, modes, decay, gain) in enumerate(events):
        add(y,impact(rng,freq,.65-start,modes,decay,.23),start,gain,-.10 if i==0 else .10)
    return {"strike":y}


def render(name, parts, peak, out, masters):
    signal_mix = sum(parts.values())
    edge = round(.009 * SR)
    if not name.startswith("sfx_"):
        taper = np.sin(np.linspace(0,np.pi/2,edge))**2
        signal_mix[:edge] *= taper[:,None]
        signal_mix[-edge:] *= taper[::-1,None]
    gain = peak / np.max(np.abs(signal_mix))
    pcm = np.rint(signal_mix*gain*32767).astype("<i2")
    if masters:
        masters.mkdir(exist_ok=True,parents=True)
        wavfile.write(masters/(name+".wav"),SR,pcm)
        for stem, x in parts.items():
            wavfile.write(masters/(name+"_"+stem+".wav"),SR,(x*gain).astype("<f4"))
    dest = out/(name+".ogg")
    subprocess.run(["ffmpeg","-v","error","-y","-f","s16le","-ar",str(SR),"-ac","2","-i","pipe:0",
                    "-c:a","libvorbis","-q:a","5","-fflags","+bitexact",str(dest)],
                   input=pcm.tobytes(),check=True)
    return dict(file=dest.name, seconds=len(pcm)/SR, stems=list(parts), pcm_s16le_sha256=hashlib.sha256(pcm.tobytes()).hexdigest(),
                sha256=hashlib.sha256(dest.read_bytes()).hexdigest())


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--out",type=Path,default=ROOT/"audio")
    p.add_argument("--masters",type=Path,help="Optional destination for WAV and editable float stems, outside Godot.")
    args = p.parse_args()
    args.out.mkdir(exist_ok=True,parents=True)
    def write(name,parts,peak):
        return render(name,parts,peak,args.out,args.masters)
    tracks = [write("music_river_reeds",river(False),.69),write("music_river_paddles",river(True),.73),
              write("amb_highland_grass",grass(),.22),
              write("sfx_queue",cue([(0,232,WOOD,24,1)]),.48),
              write("sfx_applied",cue([(0,440,STRING,9,.74),(.105,659.25,STRING,7,1)]),.46),
              write("sfx_refused",cue([(0,221,WOOD,16,.8),(.13,147,WOOD,13,1)]),.52),
              write("sfx_pottery",cue([(0,1137,CLAY,11,1),(.071,1663,CLAY,16,.4)]),.38)]
    (args.out/"manifest.json").write_text(json.dumps(dict(source="../compose_river.py",rate=SR,
        attribution="../CREDITS.md",tracks=tracks),indent=2)+"\n",encoding="utf-8")


if __name__=="__main__":
    main()
