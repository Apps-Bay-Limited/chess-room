"""Rebuild board interactions and match impacts with the Python standard library."""
from array import array
from math import exp, pi, sin, tanh
from pathlib import Path
from random import Random
import sys
import wave

RATE = 44100
OUTPUT = Path(__file__).resolve().parents[1] / "assets" / "audio"
# Match the follow-up impacts in ChessGame. Each combination is a single
# sample so a second playback request cannot cut off the initial contact.
CHECK_MS = 85
MATE_MS = 155
CASTLE_MS = 95
PROMOTE_MS = 135
EN_PASSANT_MS = 70


def samples(ms):
    return round(RATE * ms / 1000)


def ring(track, at, frequency, level, decay, attack=0.6, pitch_drop=0):
    """A damped resonance with a short attack and an optional pitch transient."""
    start = samples(at)
    for i in range(min(len(track) - start, samples(decay * 9))):
        t = i * 1000 / RATE
        phase = frequency * t + pitch_drop * 8 * (1 - exp(-t / 8))
        envelope = (1 - exp(-t / attack)) * exp(-t / decay)
        track[start + i] += level * envelope * sin(2 * pi * phase / 1000)


def knock(track, at, pitch, strength):
    # The short high modes give the leading edge definition on small speakers.
    for hz, level, decay in [
        (183, .85, 28), (374, .55, 20), (627, .36, 15),
        (1188, .45, 9), (2038, .29, 6), (3560, .17, 3),
    ]:
        ring(track, at, hz * pitch, level * strength, decay, .24, hz * .08)
    wood_grain(track, at, strength)


def wood_grain(track, at, strength, decay=3):
    rng = Random(73 + at)
    grain = 0
    for i in range(samples(decay * 5)):
        grain = .58 * grain + .42 * rng.uniform(-1, 1)
        track[samples(at) + i] += strength * .54 * grain * exp(-i / samples(decay))


def brush(track, duration):
    # A short sweep of felt against wood. Open the upper cutoff gradually
    # as the pawn slides, keeping the brush clear of the low resonances.
    rng = Random(143)
    fast = slow = 0.
    length = samples(duration)
    for i in range(length):
        t = i / length
        noise = rng.uniform(-1, 1)
        fast += (.18 + .25 * t) * (noise - fast)
        slow += .08 * (noise - slow)
        track[i] += .53 * (fast - slow) * sin(pi * t) ** 2


def chime(track, at, pitch, strength, decay):
    # Soft mallet, a slightly detuned unison and progressively shorter partials.
    for ratio, level, tail in [
        (1, 1, 1), (1.005, .23, .75), (2.002, .24, .54),
        (3.01, .12, .34), (4.14, .07, .20),
    ]:
        ring(track, at, pitch * ratio, strength * level, decay * tail, 2.8)


def render(event, capture=False):
    if event == "lift":
        # Removing pressure raises the pitch briefly as the piece leaves the board.
        track = [0.] * samples(65)
        for hz, level, decay in [(515, .47, 9), (996, .42, 11),
                                 (1704, .25, 6), (3028, .16, 3)]:
            ring(track, 0, hz, level, decay, .45, -hz * .16)
        wood_grain(track, 0, .36, 2)
        return encode(track, peak=.51, fade_ms=9)
    if event == "guide":
        # Just the high, short-lived modes so nearby targets stay distinct.
        track = [0.] * samples(35)
        ring(track, 0, 982, .44, 5, .24)
        ring(track, 0, 1956, .24, 3, .21)
        ring(track, 0, 3370, .11, 1.8, .18)
        wood_grain(track, 0, .28, 1.2)
        return encode(track, peak=.35, fade_ms=6)
    if event == "move":
        # A single rounded contact. The board rings on softly below the piece.
        track = [0.] * samples(135)
        for hz, level, decay in [(212, .59, 24), (407, .43, 17), (668, .32, 14),
                                 (1241, .27, 8), (2208, .16, 5), (3456, .09, 3)]:
            ring(track, 0, hz, level, decay, .48, hz * .05)
        wood_grain(track, 0, .48, 2.5)
        ring(track, 12, 188, .12, 30, 7)
        return encode(track, peak=.70, fade_ms=16)

    if event == "castle":
        # The heavier king lands first, then the rook answers a third higher.
        track = [0.] * samples(240)
        knock(track, 0, .90, .79)
        ring(track, 0, 124, .33, 32, .9, 26)
        knock(track, CASTLE_MS, 1.125, .66)
        ring(track, CASTLE_MS, 362, .19, 20, .7, 12)
        return encode(track, peak=.84)
    if event == "promote":
        # A light pawn contact opens into a rising D-major bell arpeggio.
        track = [0.] * samples(490)
        knock(track, 0, 1.16, .49)
        chime(track, 6, 587.33, .29, 48)
        chime(track, 49, 739.99, .32, 51)
        chime(track, 92, 880, .35, 53)
        chime(track, PROMOTE_MS, 1174.66, .56, 84)
        return encode(track, peak=.83, fade_ms=38)
    if event == "en_passant":
        track = [0.] * samples(220)
        knock(track, 0, 1.32, .44)
        brush(track, EN_PASSANT_MS + 7)
        # As the brush passes, the captured pawn snaps off the adjacent square.
        for hz, level, decay in [(318, .70, 19), (774, .46, 12),
                                 (1268, .36, 7), (2374, .21, 4)]:
            ring(track, EN_PASSANT_MS, hz, level, decay, .23, hz * .19)
        wood_grain(track, EN_PASSANT_MS, .88, 2)
        return encode(track, peak=.82)

    length = {"capture": 175, "check": 355, "checkmate": 680}[event]
    track = [0.] * samples(length)
    if capture:
        knock(track, 0, 1.21, .85)
        knock(track, 22, .84, .92)
    else:
        knock(track, 0, 1.04, .50)

    if event == "check":
        chime(track, 2, 587.33, .46, 44)
        chime(track, CHECK_MS, 880, .55, 55)
    elif event == "checkmate":
        ring(track, 0, 132, .7, 65, 1.5, 44)
        chime(track, 2, 440, .54, 93)
        chime(track, 5, 659.26, .26, 65)
        knock(track, MATE_MS, .77, .36)
        chime(track, MATE_MS, 293.66, .68, 120)
        chime(track, MATE_MS + 4, 440, .25, 98)
        chime(track, MATE_MS + 9, 587.33, .17, 83)
        ring(track, MATE_MS, 146.83, .48, 105, 3)

    return encode(track)


def encode(track, peak=.86, fade_ms=25):
    # Soft saturation keeps the brief double strike and the notes in balance.
    for i, value in enumerate(track):
        fade = min(1, i / 12, (len(track) - 1 - i) / samples(fade_ms))
        track[i] = tanh(value * 1.4) * fade
    scale = peak * 32767 / max(map(abs, track))
    pcm = array("h", (round(value * scale) for value in track))
    if sys.byteorder != "little":
        pcm.byteswap()
    return pcm.tobytes()


if __name__ == "__main__":
    for name, event, capture in [
        ("piece_lift", "lift", False),
        ("piece_guide", "guide", False),
        ("piece_move", "move", False),
        ("piece_castle", "castle", False),
        ("piece_promote", "promote", False),
        ("piece_en_passant", "en_passant", False),
        ("piece_capture", "capture", True),
        ("piece_check", "check", False),
        ("piece_capture_check", "check", True),
        ("checkmate", "checkmate", False),
        ("capture_checkmate", "checkmate", True),
    ]:
        with wave.open(str(OUTPUT / f"{name}.wav"), "wb") as sound:
            sound.setparams((1, 2, RATE, 0, "NONE", ""))
            sound.writeframes(render(event, capture))
