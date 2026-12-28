"""Builds the game's sound effects from audio_src/recipes/*.json.

    python audio_src/build.py [sound ...]     every candidate to audio_src/out
    python audio_src/build.py --install       the picked ones (picked.json) to audio/sfx

Raw recordings live in audio_src/raw (not in git; SOURCES.md says where each
came from). A recipe holds candidates (a, b, c); each is a list of layers and
is rendered `count` times with small changes. What each file really used is
written to audio_src/renders/<sound>.json. Needs ffmpeg, numpy and scipy.
"""
import json
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

HERE = Path(__file__).parent
RATE = 48000


def db(x):
    return 10.0 ** (x / 20.0)


def decode(path):
    """A file as mono floats."""
    out = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(out, np.float32).astype(np.float64)


def passes(x, layer):
    if "highpass" in layer:
        x = sosfilt(butter(4, layer["highpass"], "highpass", fs=RATE, output="sos"), x)
    if "lowpass" in layer:
        x = sosfilt(butter(2, layer["lowpass"], "lowpass", fs=RATE, output="sos"), x)
    return x


def keyed(n, notes):
    """The opening and closing of a telegraph key over n samples; `notes` are [start ms, seconds]."""
    t, gate = np.arange(n) / RATE, np.zeros(n)
    for start, sec in notes:
        u = t - start / 1000
        gate = np.maximum(gate, np.clip(np.minimum(u, sec - u) / 0.004, 0.0, 1.0))
    return gate


def fade_out(x, sec):
    n = min(len(x), int(sec * RATE))
    if n > 0:
        x[-n:] *= np.cos(np.linspace(0, np.pi / 2, n)) ** 2
    return x


def recorded(layer, index):
    """`len` seconds of a recording from the attack found at or after `at`.
    A list of times gives each version a strike of its own."""
    x = decode(HERE / "raw" / layer["file"])
    at = layer.get("at", 0.0)
    if isinstance(at, list):
        at = at[index % len(at)]
    x = x[int(at * RATE):]
    look = np.abs(x[:int(layer.get("look", 0.12) * RATE)])
    start = max(0, int(np.argmax(look > 0.25 * look.max())) - RATE // 1000)
    x = x[start:start + int(layer["len"] * RATE)].copy()
    x[:24] *= np.linspace(0, 1, 24)
    return x


def made(layer, rng):
    """Sounds computed here; no recording behind them."""
    n = int(layer["len"] * RATE)
    t = np.arange(n) / RATE
    kind = layer["synth"]
    if kind == "sine_drop":  # low thump gliding from `from` to `to` Hz
        fall = layer.get("fall", 18.0)
        lo, hi = layer["to"], layer["from"]
        return np.sin(2 * np.pi * (lo * t + (hi - lo) / fall * (1 - np.exp(-fall * t)))) * np.exp(-layer["decay"] * t)
    if kind == "noise":  # pink-like tail
        w = np.fft.rfft(rng.standard_normal(n))
        w /= np.sqrt(np.maximum(np.arange(len(w)), 1))
        return np.fft.irfft(w, n) * np.exp(-layer["decay"] * t)
    if kind == "crack":  # the N-shaped snap of a faster-than-sound bullet
        width = layer.get("width_ms", 0.35) / 1000
        snap = np.where(t < width, 1 - 2 * t / width, 0.0)
        return snap + 0.25 * rng.standard_normal(n) * np.exp(-t * 350)
    if kind == "whizz":  # noise and a falling whistle passing the ear at `mid`
        mid = layer.get("mid", 0.12)
        env = 1 / (1 + ((t - mid) / layer.get("width", 0.03)) ** 2)
        hz = layer["to"] + (layer["from"] - layer["to"]) / (1 + np.exp((t - mid) * 45))
        noise = sosfilt(butter(2, [900, 6500], "bandpass", fs=RATE, output="sos"), rng.standard_normal(n))
        return env * (noise * 0.6 + 0.35 * np.sin(2 * np.pi * np.cumsum(hz) / RATE))
    if kind == "ring":  # struck steel plate: modes that are not in tune
        out = np.zeros(n)
        for k, ratio in enumerate([1.0, 1.52, 2.31, 2.89, 3.77, 5.12]):
            out += np.sin(2 * np.pi * layer["hz"] * ratio * t + rng.uniform(0, 6.28)) * np.exp(-layer["decay"] * (1 + 0.7 * k) * t) / (1 + 0.5 * k)
        return out
    if kind == "morse":  # a keyed tone; `notes` are [start ms, seconds]
        out = np.sin(2 * np.pi * layer["hz"] * t) + layer.get("reed", 0.0) * np.sin(6 * np.pi * layer["hz"] * t)
        return out * keyed(n, layer["notes"])
    if kind == "brass":  # horns; `notes` are [start ms, Hz, seconds]
        out = np.zeros(n)
        for start, hz, sec in layer["notes"]:
            m = min(int(sec * RATE), n - int(start / 1000 * RATE))
            u = np.arange(m) / RATE
            swell = np.minimum(u / 0.06, 1.0) * np.minimum((sec - u) / min(0.45, sec / 2), 1.0)
            for part in range(1, 16):  # the higher ones come only as it swells
                bright = np.exp(-part * layer.get("dark", 0.25) / np.maximum(swell, 0.05))
                for off in (-0.0025, 0.0, 0.003):
                    bend = hz * part * (1 + off) * u + 0.004 * hz * part * np.sin(2 * np.pi * 5.2 * u) / 32
                    out[int(start / 1000 * RATE):][:m] += np.sin(2 * np.pi * bend + rng.uniform(0, 6.28)) * bright * swell
        return out
    raise ValueError(kind)


def looped(recipe, cand, index):
    """`len` seconds that run on into themselves: every layer is evened out,
    and what comes after the end is faded over the beginning."""
    rng = np.random.default_rng(recipe["seed"] * 100 + ord(cand["id"]) * 10 + index)
    n, over = int(recipe["len"] * RATE), int(recipe.get("over", 1.0) * RATE)
    mix = np.zeros(n + over)
    for layer in cand["layers"]:
        need = int((n + over) * layer.get("pitch", 1.0)) + 2
        if "file" in layer:
            x = decode(HERE / "raw" / layer["file"])
            at = layer["at"][index % len(layer["at"])]
            x = x[int(at * RATE):int(at * RATE) + need]
            assert len(x) == need, (layer["file"], at, len(x) / RATE, need / RATE)
        else:
            x = made(dict(layer, len=need / RATE + 0.01, decay=0), rng)[:need]
        x = pitched(passes(x, layer), layer.get("pitch", 1.0))[:n + over]
        x = np.pad(x, (0, n + over - len(x)))
        x = x / np.maximum(slow_level(x), 1e-6)
        mix += x * db(layer.get("gain_db", 0.0))
    fade = np.linspace(0, np.pi / 2, over)
    out = mix[:n].copy()
    out[:over] = mix[:over] * np.sin(fade) + mix[n:] * np.cos(fade)
    out *= db(recipe["level_db"]) / np.sqrt((out ** 2).mean())
    return limit(out, db(recipe.get("limit_db", -3.0))), {"loop": recipe["len"]}


def slow_level(x):
    """Loudness over 0.6 s around each moment."""
    from scipy.ndimage import uniform_filter1d
    return np.sqrt(np.maximum(uniform_filter1d(x ** 2, int(0.6 * RATE), mode="reflect"), 0))


def pitched(x, factor):
    if factor == 1.0:
        return x
    at = np.arange(0, len(x) - 1, factor)
    return np.interp(at, np.arange(len(x)), x)


def loudest(x):
    """Level (dB) of the loudest 100 ms."""
    n = RATE // 10
    if len(x) < n:
        x = np.pad(x, (0, n - len(x)))
    power = np.cumsum(np.concatenate([[0.0], x ** 2]))
    return 10 * np.log10((power[n:] - power[:-n]).max() / n + 1e-12)


def limit(x, ceiling):
    """Turns peaks down over 2 ms on each side instead of cutting them."""
    from scipy.ndimage import minimum_filter1d, uniform_filter1d
    n = RATE // 500
    gain = minimum_filter1d(np.minimum(1.0, ceiling / np.maximum(np.abs(x), 1e-9)), 2 * n + 1)
    return np.clip(x * uniform_filter1d(gain, n), -ceiling, ceiling)


def render(recipe, cand, index):
    rng = np.random.default_rng(recipe["seed"] * 100 + ord(cand["id"]) * 10 + index)
    vary = recipe.get("vary", {})
    body = 1.0 if index == 0 else float(rng.uniform(*vary.get("pitch", [0.96, 1.04])))
    used = {"pitch": round(body, 4), "layers": []}
    parts = []
    for layer in cand["layers"]:
        x = recorded(layer, index) if "file" in layer else made(layer, rng)
        x = passes(x, layer)
        late = layer["role"] in ("tail", "debris")
        x = pitched(x, layer.get("pitch", 1.0) * (1.0 if late else body))
        x = x / max(np.abs(x).max(), 1e-9)
        if "drive_db" in layer:
            x = np.tanh(x * db(layer["drive_db"]))
        gain = layer.get("gain_db", 0.0)
        delay = layer.get("delay_ms", 0.0)
        if late and index > 0:
            gain += float(rng.uniform(-1.5, 1.5))
            delay += float(rng.uniform(0, 5))
        x = fade_out(x, layer.get("fade", 0.05)) * db(gain)
        if "key" in layer:
            x = x * keyed(len(x), layer["key"])
        for again, tune in layer.get("strikes", []):  # the same stroke at other pitches
            parts.append((int(again / 1000 * RATE), pitched(x, tune)))
        for again in [] if "strikes" in layer else layer.get("repeat_ms", [0]):
            wobble = 1.0 if again == 0 else float(rng.uniform(0.985, 1.015))
            parts.append((int((delay + again) / 1000 * RATE), pitched(x, wobble)))
        used["layers"].append({"role": layer["role"], "gain_db": round(gain, 2), "delay_ms": round(delay, 2)})
    mix = np.zeros(max(at + len(x) for at, x in parts))
    for at, x in parts:
        mix[at:at + len(x)] += x
    mix *= db(recipe["level_db"] - loudest(mix))
    mix = fade_out(limit(mix, db(recipe.get("limit_db", -3.0))), 0.03)
    return mix, used


def encode(x, path):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f64le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", str(path)], input=x.tobytes(), check=True)


def main(args):
    out = HERE / "out"
    if "--install" in args:
        for sound, wanted in json.loads((HERE / "picked.json").read_text()).items():
            for old in (HERE.parent / "audio/sfx").glob(f"{sound}_*.ogg"):
                old.unlink()
            for part in wanted:  # "a": every version of a; "c_1": that one only
                for f in sorted(out.glob(f"{sound}_{part}*.ogg")):
                    shutil.copy(f, HERE.parent / "audio/sfx" / f.name)
        return
    out.mkdir(exist_ok=True)
    (HERE / "work").mkdir(exist_ok=True)
    version = subprocess.run(["ffmpeg", "-version"], capture_output=True, text=True).stdout.split()[2]
    for path in sorted((HERE / "recipes").glob("*.json")):
        recipe = json.loads(path.read_text(encoding="utf-8"))
        name = recipe["name"]
        if args and name not in args:
            continue
        renders = []
        for cand in recipe["candidates"]:
            for i in range(recipe["count"]):
                x, used = (looped if "len" in recipe else render)(recipe, cand, i)
                x.astype(np.float32).tofile(HERE / "work" / f"{name}_{cand['id']}_{i + 1}.f32")
                encode(x, out / f"{name}_{cand['id']}_{i + 1}.ogg")
                renders.append({"output": f"{name}_{cand['id']}_{i + 1}.ogg", **used})
                print(f"{name}_{cand['id']}_{i + 1}  {len(x) / RATE:.2f}s  peak {20 * np.log10(np.abs(x).max()):.1f}  loud {loudest(x):.1f}")
        (HERE / "renders" / f"{name}.json").write_text(json.dumps({"ffmpeg": version, "files": renders}, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main(sys.argv[1:])
