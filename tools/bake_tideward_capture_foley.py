"""Bake the mechanical and glass one-shots for the battle capture ball."""
from math import exp, pi, sin
from pathlib import Path

from bake_tideward_recruit_score import TAU, note, render, tap

OUT = Path(__file__).resolve().parents[1] / "assets/audio/capture"


def throw(t, grain):
    sweep = sin(pi * t / .32) ** 1.5
    air = .65 * grain + .30 * sin(TAU * (430 * t - 410 * t * t))
    return sweep * air + .6 * tap(t, grain) * exp(-45 * t)


def intake(t, grain):
    sweep = sin(pi * t / .44)
    rim = .65 * note(t, 740, True) * exp(-16 * t)
    spiral = sin(TAU * (285 * t + 1350 * t * t))
    return rim + sweep * (.46 * spiral + .26 * grain) + .7 * tap(t, grain)


def shut(t, grain):
    click = .72 * grain * exp(-92 * t)
    brass = sin(TAU * 930 * t) * exp(-47 * t)
    return click + .54 * brass + .65 * tap(t, grain)


def land(t, grain):
    sound = 1.15 * tap(t, grain)
    if t > .17:
        sound += .37 * tap(t - .17, grain)
    return sound


def rock(t, grain):
    sound = .58 * shut(t, grain)
    if t > .065:
        sound += .44 * tap(t - .065, grain)
    return sound


def lock(t, grain):
    return (shut(t, grain) + .71 * note(t - .025, 659.25, True)
            + .63 * note(t - .115, 987.77, True) + .44 * note(t - .18, 1318.51, True))


def escape(t, grain):
    spring = sin(TAU * (330 * t + 2100 * t * t)) * exp(-11 * t)
    return .78 * shut(t, grain) + .68 * spring + .49 * grain * exp(-((t - .10) / .055) ** 2)


if __name__ == "__main__":
    for name, duration, sample in [
        ("throw", .32, throw), ("pull", .44, intake), ("shut", .14, shut),
        ("land", .31, land), ("rock", .18, rock), ("seal", .86, lock), ("escape", .36, escape),
    ]:
        render(name, duration, sample, OUT)
