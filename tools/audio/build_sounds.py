#!/usr/bin/env python3
"""Build the game's sounds into sounds/ (Module 25).

Effects and music come from CC0 recordings listed in tools/audio/sounds.json: the source repositories are
fetched at pinned commits (only the files needed), then each sound is trimmed, faded, leveled and encoded to
Ogg Vorbis. Spoken lines (tools/audio/voices.json) are generated with the Kokoro TTS model by make_voices.py,
then given a radio filter. Writes sounds/manifest.json (what the game loads) and sounds/CREDITS.md.

Usage: tools/build_sounds.sh [sfx] [music] [voice]   (default: all)
Needs ffmpeg and git. Voices also need Python 3 with venv (the model and packages go into .tools/tts).
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HERE = os.path.join(ROOT, "tools", "audio")
OUT = os.path.join(ROOT, "sounds")
TOOLS = os.environ.get("IRONFRONT_TOOLS", os.path.join(ROOT, ".tools"))
SRC_DIR = os.path.join(TOOLS, "audio_src")
TTS_DIR = os.path.join(TOOLS, "tts")
KOKORO_URL = "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/"
KOKORO_FILES = ["kokoro-v1.0.int8.onnx", "voices-v1.0.bin"]

RADIO = ("highpass=f=320,lowpass=f=3300,acompressor=threshold=-20dB:ratio=5:attack=5:release=60,"
         "volume=3dB,aeval='val(0)*0.85+0.15*tanh(val(0)*4)':c=same")
ANNOUNCER = "highpass=f=120,lowpass=f=7000,acompressor=threshold=-18dB:ratio=3:attack=5:release=80"


def run(cmd, **kw):
    return subprocess.run(cmd, check=True, **kw)


def ffmpeg(args):
    run(["ffmpeg", "-v", "error", "-y"] + args)


def peak_db(path):
    out = subprocess.run(["ffmpeg", "-i", path, "-af", "volumedetect", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    for line in out.splitlines():
        if "max_volume:" in line:
            return float(line.split("max_volume:")[1].split()[0])
    return 0.0


# ------------------------------------------------------------------ sources

def fetch_sources(cfg, wanted):
    """Shallow, sparse fetch of each source repository at its pinned commit (only the files in `wanted`)."""
    for key, src in cfg["sources"].items():
        paths = sorted({p.split(":", 1)[1] for p in wanted if p.startswith(key + ":")})
        if not paths:
            continue
        d = os.path.join(SRC_DIR, key)
        if not os.path.isdir(os.path.join(d, ".git")):
            os.makedirs(d, exist_ok=True)
            run(["git", "-C", d, "init", "-q"])
            run(["git", "-C", d, "remote", "add", "origin", src["repo"]])
        missing = [p for p in paths if not os.path.exists(os.path.join(d, p))]
        if not missing:
            continue
        env = dict(os.environ, GIT_LFS_SKIP_SMUDGE="1")
        run(["git", "-C", d, "fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", src["commit"]], env=env)
        run(["git", "-C", d, "sparse-checkout", "set", "--no-cone"] + ["/" + p for p in paths], env=env)
        run(["git", "-C", d, "checkout", "-q", src["commit"]], env=env)


def src_path(ref):
    key, rel = ref.split(":", 1)
    return os.path.join(SRC_DIR, key, rel)


def author_of(cfg, ref):
    best = ""
    for prefix, who in cfg["authors"].items():
        if ref.startswith(prefix) and len(prefix) > len(best):
            best = prefix
    return cfg["authors"].get(best, "CC0 1.0 (see the source repository's license notes)")


# ------------------------------------------------------------------ effects and music

def build_clip(entry, dest, peak, channels, quality, fade_out=0.06):
    src = src_path(entry["src"])
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "a.wav")
        args = []
        if "start" in entry:
            args += ["-ss", str(entry["start"])]
        args += ["-i", src]
        if "length" in entry:
            args += ["-t", str(entry["length"])]
        filters = ["silenceremove=start_periods=1:start_threshold=-60dB"]
        if "length" in entry:
            filters.append("afade=t=out:st=%f:d=%f" % (max(entry["length"] - fade_out * 3, 0.0), fade_out * 3))
        args += ["-af", ",".join(filters), "-ac", str(channels), "-ar", "44100", wav]
        ffmpeg(args)
        gain = peak - peak_db(wav) + float(entry.get("gain", 0.0))
        ffmpeg(["-i", wav, "-af", "volume=%.2fdB" % gain, "-c:a", "libvorbis", "-q:a", str(quality), dest])


def build_sfx(cfg, manifest, credits):
    os.makedirs(os.path.join(OUT, "sfx"), exist_ok=True)
    manifest["sfx"] = {}
    for name, entries in cfg["sfx"].items():
        files = []
        for i, e in enumerate(entries):
            rel = "sfx/%s_%d.ogg" % (name, i + 1)
            build_clip(e, os.path.join(OUT, rel), cfg.get("peak_db", -1.0), 1, 5)
            files.append("res://sounds/" + rel)
            credits.append((rel, e["src"], author_of(cfg, e["src"])))
        manifest["sfx"][name] = files
        print("  sfx %-16s %d" % (name, len(files)))


def build_music(cfg, manifest, credits):
    os.makedirs(os.path.join(OUT, "music"), exist_ok=True)
    manifest["music"] = {}
    for mood, entries in cfg["music"].items():
        if mood.startswith("_"):
            continue
        files = []
        for i, e in enumerate(entries):
            rel = "music/%s_%d.ogg" % (mood, i + 1)
            # same loudness for every track, so switching mood doesn't jump in volume
            ffmpeg(["-i", src_path(e["src"]), "-af", "loudnorm=I=-18:TP=-1.5:LRA=11", "-ar", "44100", "-ac", "2",
                    "-c:a", "libvorbis", "-q:a", "3", os.path.join(OUT, rel)])
            files.append("res://sounds/" + rel)
            credits.append((rel, e["src"], "fvi for Warfork (Team Forbidden), CC0 1.0"))
        manifest["music"][mood] = files
        print("  music %-6s %d" % (mood, len(files)))


# ------------------------------------------------------------------ voices

def ensure_tts():
    py = os.path.join(TTS_DIR, "bin", "python")
    if not os.path.exists(py):
        run([sys.executable, "-m", "venv", TTS_DIR])
        run([py, "-m", "pip", "-q", "install", "kokoro-onnx==0.6.1", "soundfile"])
    for f in KOKORO_FILES:
        dest = os.path.join(TTS_DIR, f)
        if not os.path.exists(dest):
            run(["curl", "-sSL", "-o", dest, KOKORO_URL + f])
    return py


def build_voices(manifest, credits):
    cfg = json.load(open(os.path.join(HERE, "voices.json")))
    py = ensure_tts()
    vdir = os.path.join(OUT, "voice")
    os.makedirs(vdir, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        jobs = []   # [text, voice, speed, raw wav, out rel, filter]
        manifest["voice"] = {}
        for unit, u in cfg["units"].items():
            manifest["voice"][unit] = {}
            for event in ["select", "move", "attack"]:
                files = []
                for i, text in enumerate(u[event]):
                    rel = "voice/%s_%s_%d.ogg" % (unit, event, i + 1)
                    jobs.append([text, u["voice"], u.get("speed", 1.0), os.path.join(tmp, "%d.wav" % len(jobs)), rel, RADIO])
                    files.append("res://sounds/" + rel)
                manifest["voice"][unit][event] = files
        manifest["announcer"] = {}
        for faction, a in cfg["announcers"].items():
            manifest["announcer"][faction] = {}
            for line, text in cfg["announcer_lines"].items():
                rel = "voice/announcer_%s_%s.ogg" % (faction, line)
                jobs.append([text, a["voice"], a.get("speed", 1.0), os.path.join(tmp, "%d.wav" % len(jobs)), rel, ANNOUNCER])
                manifest["announcer"][faction][line] = "res://sounds/" + rel
        # A line is only made again when its text, voice, speed or filter changed (voices.lock.json), so
        # rebuilding doesn't rewrite every file (the encoder isn't byte-for-byte repeatable).
        lock_path = os.path.join(HERE, "voices.lock.json")
        lock = json.load(open(lock_path)) if os.path.exists(lock_path) else {}
        for text, voice, speed, wav, rel, filt in jobs:
            credits.append((rel, '"%s" (voice %s)' % (text, voice), "Generated for this game with Kokoro TTS (Apache-2.0); CC0 1.0"))
        key = lambda j: "%s|%s|%s|%s" % (j[0], j[1], j[2], hashlib.sha1(j[5].encode()).hexdigest()[:10])
        todo = [j for j in jobs if lock.get(j[4]) != key(j) or not os.path.exists(os.path.join(OUT, j[4]))]
        job_file = os.path.join(tmp, "jobs.json")
        json.dump([j[:4] for j in todo], open(job_file, "w"))
        if todo:
            run([py, "-I", os.path.join(HERE, "make_voices.py"), TTS_DIR, job_file])
        for j in todo:
            text, voice, speed, wav, rel, filt = j
            mid = wav + ".f.wav"
            ffmpeg(["-i", wav, "-af", filt + ",silenceremove=start_periods=1:start_threshold=-50dB", "-ar", "44100", "-ac", "1", mid])
            gain = -1.5 - peak_db(mid)
            ffmpeg(["-i", mid, "-af", "volume=%.2fdB" % gain, "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, rel)])
            lock[rel] = key(j)
        lock = {j[4]: lock[j[4]] for j in jobs if j[4] in lock}
        keep = {os.path.basename(j[4]) for j in jobs}
        for f in os.listdir(vdir):          # lines that were removed
            if f.split(".ogg")[0] + ".ogg" not in keep:
                os.remove(os.path.join(vdir, f))
        json.dump(lock, open(lock_path, "w"), indent=1, sort_keys=True)
    print("  voices %d (%d made)" % (len(jobs), len(todo)))


# ------------------------------------------------------------------ main

def main():
    parts = [a for a in sys.argv[1:] if a in ("sfx", "music", "voice")] or ["sfx", "music", "voice"]
    cfg = json.load(open(os.path.join(HERE, "sounds.json")))
    man_path = os.path.join(OUT, "manifest.json")
    manifest = json.load(open(man_path)) if os.path.exists(man_path) else {}
    cred_path = os.path.join(OUT, "credits.json")
    old_credits = json.load(open(cred_path)) if os.path.exists(cred_path) else []
    credits = []
    wanted = []
    if "sfx" in parts:
        wanted += [e["src"] for v in cfg["sfx"].values() for e in v]
    if "music" in parts:
        wanted += [e["src"] for k, v in cfg["music"].items() if not k.startswith("_") for e in v]
    os.makedirs(OUT, exist_ok=True)
    fetch_sources(cfg, wanted)
    for part in parts:
        if part != "voice":       # voices are kept and only remade when changed (see build_voices)
            shutil.rmtree(os.path.join(OUT, part), ignore_errors=True)
    if "sfx" in parts:
        build_sfx(cfg, manifest, credits)
    if "music" in parts:
        build_music(cfg, manifest, credits)
    if "voice" in parts:
        build_voices(manifest, credits)
    # keep credits of the parts not rebuilt
    rebuilt = tuple(p + "/" for p in parts)
    credits = [list(c) for c in old_credits if not c[0].startswith(rebuilt)] + [list(c) for c in credits]
    credits.sort()
    json.dump(manifest, open(man_path, "w"), indent=1, sort_keys=True)
    json.dump(credits, open(cred_path, "w"), indent=0)
    write_credits_md(cfg, credits)


def write_credits_md(cfg, credits):
    lines = ["# Sound credits", "",
             "Every sound in this folder is CC0 1.0 (public domain) or was made for this game and is released as CC0 1.0.",
             "No attribution is required; the authors are listed because it is kind. Built by `tools/build_sounds.sh` from",
             "`tools/audio/sounds.json` and `tools/audio/voices.json`.", "", "## Sources", ""]
    for key, s in cfg["sources"].items():
        lines.append("- `%s`: %s at commit `%s`. %s" % (key, s["repo"], s["commit"][:12], s["about"]))
    lines += ["- Voices: generated with Kokoro TTS (model hexgrad/Kokoro-82M, Apache-2.0, ONNX files from",
              "  thewh1teagle/kokoro-onnx) and filtered with ffmpeg.", "", "## Files", "",
              "| File | Source | Author and license |", "|---|---|---|"]
    for rel, src, who in credits:
        lines.append("| `%s` | %s | %s |" % (rel, src.replace("|", "/"), who))
    open(os.path.join(OUT, "CREDITS.md"), "w").write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
