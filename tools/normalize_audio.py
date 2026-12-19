#!/usr/bin/env python3
"""Make sound files equally loud (EBU R128 loudness, two-pass ffmpeg loudnorm).

    tools/normalize_audio.py [--lufs -16] [--peak -1.5] [--out FILE] FILE...

Each FILE is rewritten in place in its own format (.mp3, .ogg or .wav), unless
--out names a new file (then only one FILE; any input ffmpeg reads works, e.g.
.opus, and the output format follows --out's extension).

Clips too short to measure loudness (under ~0.5 s, e.g. a hit click) get
their peak set to --peak instead.

Suggested targets: music -16 LUFS, voices and effects -14 LUFS.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile

CODECS = {
    ".mp3": ["-c:a", "libmp3lame", "-b:a", "192k"],
    ".ogg": ["-c:a", "libvorbis", "-q:a", "6"],
    ".wav": ["-c:a", "pcm_s16le"],
}


def probe(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0",
                          "-show_entries", "stream=sample_rate,channels:format=duration",
                          "-of", "json", path], capture_output=True, text=True, check=True).stdout
    data = json.loads(out)
    stream = data["streams"][0]
    return float(data["format"]["duration"]), int(stream["sample_rate"]), int(stream["channels"])


def measure(path, lufs, peak):
    err = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af",
                          f"loudnorm=I={lufs}:TP={peak}:LRA=11:print_format=json", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    return json.loads(re.findall(r"\{[^{}]*\}", err)[-1])


def max_volume(path):
    err = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", "volumedetect",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    return float(re.search(r"max_volume: (-?[\d.]+) dB", err).group(1))


def normalize(src, dest, lufs, peak):
    duration, rate, channels = probe(src)
    ext = os.path.splitext(dest)[1].lower()
    if ext not in CODECS:
        sys.exit(f"{dest}: output must be .mp3, .ogg or .wav")
    m = measure(src, lufs, peak) if duration >= 0.5 else None
    if m is None or float(m["input_i"]) < -70:
        gain = peak - max_volume(src)
        audio_filter, how = f"volume={gain:.2f}dB", f"peak {gain:+.1f} dB"
    else:
        audio_filter = (f"loudnorm=I={lufs}:TP={peak}:LRA=11:linear=true"
                        f":measured_I={m['input_i']}:measured_TP={m['input_tp']}"
                        f":measured_LRA={m['input_lra']}:measured_thresh={m['input_thresh']}"
                        f":offset={m['target_offset']}")
        how = f"{float(m['input_i']):6.1f} -> {lufs} LUFS"
    fd, tmp = tempfile.mkstemp(suffix=ext, dir=os.path.dirname(os.path.abspath(dest)))
    os.close(fd)
    try:
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", src, "-vn",
                        "-map_metadata", "-1", "-af", audio_filter, "-ar", str(min(rate, 48000)),
                        "-ac", str(min(channels, 2)), *CODECS[ext], tmp], check=True)
        os.replace(tmp, dest)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    print(f"{os.path.basename(dest):40} {how}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--lufs", type=float, default=-16.0)
    parser.add_argument("--peak", type=float, default=-1.5)
    parser.add_argument("--out")
    parser.add_argument("files", nargs="+")
    args = parser.parse_args()
    if args.out and len(args.files) != 1:
        parser.error("--out takes exactly one input file")
    for path in args.files:
        normalize(path, args.out or path, args.lufs, args.peak)


if __name__ == "__main__":
    main()
