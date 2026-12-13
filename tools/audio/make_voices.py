"""Generate spoken lines with Kokoro TTS. Run by build_sounds.py inside the .tools/tts environment.

Usage: python make_voices.py <tts dir with the model files> <jobs.json: [[text, voice, speed, out.wav], ...]>
"""
import json
import os
import sys

import soundfile as sf
from kokoro_onnx import Kokoro

tts_dir, job_file = sys.argv[1], sys.argv[2]
k = Kokoro(os.path.join(tts_dir, "kokoro-v1.0.int8.onnx"), os.path.join(tts_dir, "voices-v1.0.bin"))
jobs = json.load(open(job_file))
for i, (text, voice, speed, out) in enumerate(jobs):
    lang = "en-gb" if voice.startswith("b") else "en-us"
    samples, rate = k.create(text, voice=voice, speed=float(speed), lang=lang)
    sf.write(out, samples, rate)
    if (i + 1) % 25 == 0:
        print("    %d / %d lines" % (i + 1, len(jobs)), flush=True)
