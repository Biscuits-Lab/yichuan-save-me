"""Render the original one-shot sounds for the village recruitment folio."""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 32000
TAU = math.tau
OUT = Path(__file__).resolve().parents[1] / "assets/audio/recruit"


def render(name, duration, sample, directory=OUT):
    directory.mkdir(parents=True, exist_ok=True)
    noise = random.Random(491)
    frames = bytearray()
    previous = 0.0
    for index in range(round(duration * RATE)):
        t = index / RATE
        white = noise.uniform(-1, 1)
        grain = (white - previous) * 0.5
        previous = white
        value = sample(t, grain)
        ramp = min(1, t / .003, (duration - t) / .018)
        frames.extend(struct.pack("<h", round(28500 * math.tanh(value) * ramp)))
    with wave.open(str(directory / (name + ".wav")), "wb") as stream:
        stream.setparams((1, 2, RATE, len(frames) // 2, "NONE", "not compressed"))
        stream.writeframes(frames)


def tap(t, grain):
    thud = math.sin(TAU * (94*t + .9*(1-math.exp(-40*t)))) * math.exp(-25*t)
    click = (.47 * grain + .22 * math.sin(TAU*410*t)) * math.exp(-58*t)
    return .82 * thud + click


def rustle(t, grain):
    envelopes = math.exp(-((t-.042)/.022)**2) + .80 * math.exp(-((t-.17)/.054)**2)
    return envelopes * (.70*grain + .15*math.sin(TAU*(680*t-940*t*t)))


def brush(t, grain):
    grain_rate = .28 + .72 * math.sin(TAU*(7*t+5*t*t))**2
    return .59 * grain * grain_rate * math.sin(math.pi*t/.48)**.9


def drum(t, grain):
    pitch = TAU*(52*t+1.4*(1-math.exp(-17*t)))
    return (.86*math.sin(pitch)+.27*math.sin(1.52*pitch))*math.exp(-7.7*t) + .14*grain*math.exp(-40*t)


def sunbreak(t, grain):
    swell = (1 - math.exp(-30*t)) * math.exp(-3.9*t)
    bronze = sum(gain * math.sin(TAU * freq * t) * math.exp(-decay*t)
                 for freq, gain, decay in [(196, .35, 4.0), (293.66, .26, 3.4),
                                           (591, .15, 5.2), (1069, .08, 6.4)])
    strike = .79 * math.sin(TAU*(58*t + 1.5*(1-math.exp(-24*t)))) * math.exp(-10*t)
    return strike + bronze * (1-math.exp(-50*t)) + .52 * grain * swell


def note(t, frequency, bell):
    if t < 0:
        return 0.0
    attack = 1 - math.exp(-t * 140)
    partials = [(1, .66, 3.3), (2.02, .25, 5.2), (3.94, .12, 8.6), (5.40, .065, 11)] if bell else [
        (1, .65, 5), (2, .31, 9), (3, .15, 13), (4, .07, 19)]
    return attack * sum(volume * math.exp(-decay*t) * math.sin(TAU*frequency*ratio*t)
                        for ratio, volume, decay in partials)


def main():
    render("turn", .31, rustle)
    render("press", .25, tap)
    render("quill", .48, brush)
    render("low-bell", .70, drum)
    render("sunbreak", 1.15, sunbreak)
    phrases = {
        "common": [(0, 392)],
        "rare": [(0, 392), (.095, 587.33)],
        "epic": [(0, 329.63), (.095, 392), (.21, 659.25)],
        "legendary": [(0, 293.66), (.11, 440), (.23, 587.33), (.34, 880)],
    }
    for name, phrase in phrases.items():
        def chord(t, _grain):
            return .82 * sum(note(t - at, pitch, name == "legendary") for at, pitch in phrase)
        render(name, phrase[-1][0] + (1.05 if name == "legendary" else .7), chord)


if __name__ == "__main__":
    main()

