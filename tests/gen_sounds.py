"""Writes src/attack_sounds.bank: the attack and danger sounds, as short synthesized tones.
It reuses the seven events of tracking_beacon.bank (HadesIIAccess, MIT), which carry from 300 to 10000 units. Most of the
game's own sounds fade out by 1000, and the game listens from 500 above the camera, so those get lost in a fight.
Run: uv run --no-project --with numpy python tests/gen_sounds.py"""
import struct
import uuid
from pathlib import Path

import numpy as np

SRC = Path(__file__).parent.parent / "src"
RATE = 48000
GAME_BUS = uuid.UUID("9b320436-fb96-4de1-8229-63da4b1d52af").bytes_le
UI_BUS = uuid.UUID("30b6f7ba-1ed3-4994-9f31-fe8554991a2e").bytes_le # the other one filters out what is above 2000 Hz

def tone(start, end, seconds, bright=0.35):
    """A sliding note with overtones. bright is how strong they are."""
    t = np.arange(int(RATE * seconds)) / RATE
    phase = 2 * np.pi * (start * t + (end - start) * t * t / (2 * seconds))
    wave = np.sin(phase) + bright * np.sin(2 * phase) + bright * np.sin(3 * phase)
    return wave * np.minimum(1, t / 0.004) * np.minimum(1, (seconds - t) / 0.03)

def steady(freq, seconds):
    """A smooth sustained tone with gentle fade-in and fade-out for seamless overlap."""
    t = np.arange(int(RATE * seconds)) / RATE
    phase = 2 * np.pi * freq * t
    wave = np.sin(phase) + 0.25 * np.sin(1.5 * phase) + 0.15 * np.sin(2 * phase)
    fade = 0.15
    return wave * np.minimum(1, t / fade) * np.minimum(1, (seconds - t) / fade)

gap = lambda seconds: np.zeros(int(RATE * seconds))
SOUNDS = {
    "Swing": [tone(3400, 1700, 0.11)],
    "Shot": [tone(1500, 4200, 0.16)],
    "Slam": [tone(2100, 2100, 0.08, 0.6), gap(0.03), tone(1300, 1300, 0.14, 0.6)],
    "MoveAway": [tone(2700, 2700, 0.045, 0.6), tone(2000, 2000, 0.045, 0.6)],
    "GetClose": [tone(1500, 1500, 0.05, 0.1), tone(2250, 2250, 0.08, 0.1)],
    "Dash": [tone(3000, 3000, 0.1, 0.6), gap(0.02), tone(3000, 3000, 0.16, 0.6)],
    "Opening": [tone(1568, 1568, 0.09, 0.1), tone(2093, 2093, 0.09, 0.1), tone(2637, 2637, 0.22, 0.1)],
}
CURE_SOUNDS = {
    "PoisonCure": [steady(880, 1.5)],
    "_1": [gap(0.01)], "_2": [gap(0.01)], "_3": [gap(0.01)], "_4": [gap(0.01)], "_5": [gap(0.01)], "_6": [gap(0.01)],
}

def new(guid, mask=0x5A):
    # FMOD searches lists sorted by id, so only the end of an id changes.
    return guid[:12] + bytes(b ^ mask for b in guid[12:])

def chunks(data):
    at, out = 0, []
    while at + 8 <= len(data):
        kind, size = data[at:at + 4], struct.unpack_from("<I", data, at + 4)[0]
        out.append((kind, data[at + 8:at + 8 + size]))
        at += 8 + size + size % 2
    return out

def pack(kind, body): return kind + struct.pack("<I", len(body)) + body + b"\0" * (len(body) % 2)

def samples(sound_map, peak=0.45):
    heads = data = b""
    for parts in sound_map.values():
        wave = np.concatenate(parts)
        top = np.abs(wave).max()
        raw = ((wave / top * peak * 32767) if top > 0 else wave).astype("<i2").tobytes()
        heads += struct.pack("<Q", 9 << 1 | len(data) // 32 << 7 | len(raw) // 2 << 34) # 48 kHz, mono
        data += raw + b"\0" * (-len(raw) % 32)
    return b"FSB5" + struct.pack("<6I", 1, len(sound_map), len(heads), 0, len(data), 2) + b"\0" * 32 + heads + data

def generate(sound_map=SOUNDS, mask=0x5A, peak=0.45):
    """The bank, and the event of each sound."""
    original = (SRC / "tracking_beacon.bank").read_bytes()
    ids, links = set(), {}
    own = {b"BNKI": [0], b"IBSB": [0], b"MBSB": [0], b"BEFB": [0], b"EVTB": [0, 32, 48, 64], b"TLNB": [0], b"MUIB": [0], b"WAIB": [0]}
    def collect(body):
        for kind, inner in chunks(body):
            if kind in (b"LIST", b"RIFF"): collect(inner[4:])
            for at in own.get(kind, []): ids.add(inner[at:at + 16])
            if kind == b"EVTB": links[inner[:16]] = inner[-24:-8] # its instrument
            if kind == b"MUIB": collect.instrument = inner[:16]
            if kind == b"PLST": links[collect.instrument] = inner[12:28] # the instrument's sound
    collect(original)
    events = sorted(k for k in links if links[k] in links)
    sound = {links[links[e]]: i for i, e in enumerate(events)}
    wave = lambda i: bytes([i + 1]) + b"Nightsight sound"[:15]

    def rebuild(body):
        out = b""
        for kind, inner in chunks(body):
            if kind == b"LIST" and inner[:4] == b"WAVS":
                inner = b"WAVS" + pack(b"LCNT", struct.pack("<I", len(sound_map))) + b"".join(
                    pack(b"WAV ", wave(i) + struct.pack("<HIIHH", 12, 0, i, 0, 0)) for i in range(len(sound_map)))
            elif kind == b"LIST": inner = inner[:4] + rebuild(inner[4:])
            elif kind == b"WAIB": inner = inner[:16] + wave(sound[inner[:16]])
            elif kind == b"EVTB": inner = inner[:-8] + struct.pack("<ff", 300, 10000)
            elif kind == b"HASH": inner = b"" # only for telling two copies of one bank apart
            out += pack(kind, inner)
        return out

    fmt, project, _ = chunks(original[12:])
    body = b"FEV " + pack(*fmt) + pack(project[0], project[1][:4] + rebuild(project[1][4:]))
    fsb = samples(sound_map, peak)
    padding = -(8 + len(body) + 8) % 32
    start = 8 + len(body) + 8 + padding
    body += pack(b"SND ", b"\0" * padding + fsb)
    at = body.index(b"SNDH") + 8
    body = body[:at + 4] + struct.pack("<II", start, len(fsb)) + body[at + 12:]
    bank = pack(b"RIFF", body)
    for guid in ids: bank = bank.replace(guid, new(guid, mask))
    bank = bank.replace(GAME_BUS, UI_BUS)
    return bank, {key: f"{{{uuid.UUID(bytes_le=new(event, mask))}}}" for key, event in zip(sound_map, events) if not key.startswith("_")}

if __name__ == "__main__":
    bank, events = generate(SOUNDS, 0x5A, 0.45)
    (SRC / "attack_sounds.bank").write_bytes(bank)
    cure_bank, cure_events = generate(CURE_SOUNDS, 0xA5, 0.32)
    (SRC / "cure_tone.bank").write_bytes(cure_bank)
    for key, event in {**events, **cure_events}.items(): print(f'{key} = "{event}";')
