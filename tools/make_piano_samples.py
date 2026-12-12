"""Generate the bundled offline piano samples using the Python standard library."""
from array import array
from math import exp, pi, sin, sqrt
from pathlib import Path
import sys
import wave

RATE = 22050
ROOT = Path(__file__).resolve().parents[1] / "app/src/main/res/raw"
PARTIALS = (1.0, .35, .20, .085, .055, .026, .015, .009)


def render(midi):
    fundamental = 440 * 2 ** ((midi - 69) / 12)
    partials = [
        (gain, 2 * pi * fundamental * harmonic * sqrt(1 + .00017 * harmonic ** 2),
         1.1 + .64 * (harmonic - 1), .61 * harmonic)
        for harmonic, gain in enumerate(PARTIALS, 1)
        if fundamental * harmonic < RATE * .48
    ]
    pcm = array("h")
    for frame in range(2 * RATE):
        time = frame / RATE
        attack = min(1, time / .005)
        fade = min(1, (2 - time) / .15)
        tone = sum(gain * sin(omega * time + phase) * exp(-decay * time)
                   for gain, omega, decay, phase in partials)
        pcm.append(int(18000 * attack * fade * tone))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(ROOT / f"piano_{midi}.wav"), "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(pcm.tobytes())


if __name__ == "__main__":
    ROOT.mkdir(parents=True, exist_ok=True)
    for note in range(60, 84):
        render(note)

