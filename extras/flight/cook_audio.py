"""Cook only the CloudAerobatics effects and radio calls. Requires numpy and soundfile."""

import argparse
import json
from pathlib import Path
import sys

import numpy as np
import soundfile as sf


# Group recordings of identical sample rate and channel layout. A bank needs
# one HTTP request and one decode, and every loop keeps its original length.
BANKS = {
    "cockpit": (
        "PropEngine WindRush Oxygen Airframe Runway CanopyRain RepairRatchet "
        "Unload Touchdown TurfContact HardContact HullKlaxon ThunderCrack ThunderRoll "
        "Browning BrowningB BrowningC BrowningTail MissileAway MissileImpact"
    ),
    "combat": "CockpitHit RaiderBlast RaiderFlyby RaiderGun RaiderHit RaiderHitB RaiderHitC",
    "radio": (
        "RadioDeparture RadioContact RadioPair RadioReturn RadioFormation RadioSignal "
        "RadioFuel RadioTurn WingTwo WingThree WingFour WingFive WingSix"
    ),
}


def cook(engine: Path) -> None:
    sys.path.insert(0, str(engine / "Source/Editor"))
    from audio_assets import decode

    content = engine / "Samples/Foundry/Content"
    bp = json.loads((content / "Blueprints/BP_FlyBaby.json").read_text(encoding="utf-8"))
    field = next(node["defaults"] for node in bp["nodes"] if node["op"] == "AirframeField")
    config = {key: field[key] for key in ("StartX", "EndX", "HalfWidth")}
    for key in ("RadioIntervalSec", "PilotRadioIntervalSec", "WingRadioVolume", "FireInterval"):
        config[key] = bp["variables"][key]["default"]
    output = Path(__file__).resolve().parent / "web/audio"
    output.mkdir(parents=True, exist_ok=True)
    banks = {}
    for name, keys in BANKS.items():
        clips, blocks, cursor = {}, [], 0
        for key in keys.split():
            sound = decode((content / f"Audio/SND_{key}.awave").read_bytes())
            if not blocks:
                rate, channels = sound.rate, sound.samples.shape[1]
                # Leave 100 ms of silence between clips for the Vorbis window.
                padding = np.zeros((rate // 10, channels), dtype=np.int16)
            if sound.rate != rate or sound.samples.shape[1] != channels:
                raise ValueError(f"Mixed audio formats in {name}: {key}")
            blocks.extend((padding, sound.samples))
            cursor += len(padding)
            clips[key] = [cursor / rate, sound.duration]
            cursor += len(sound.samples)
        file = output / f"{name}.ogg"
        # libsndfile's Vorbis encoder uses stack space proportional to a write.
        with sf.SoundFile(file, "w", rate, channels, format="OGG", subtype="VORBIS") as bank:
            for block in [*blocks, padding]:
                for offset in range(0, len(block), 8192):
                    bank.write(block[offset:offset + 8192])
        info = sf.info(file)
        if (info.channels, info.samplerate, info.frames) != (channels, rate, cursor + len(padding)):
            raise ValueError(f"Audio bank failed validation: {name}")
        banks[name] = clips
        print(f"{name}: {len(clips)} clips, {file.stat().st_size:,} bytes")
    (output / "index.json").write_text(
        json.dumps({"config": config, "banks": banks}, indent=2) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path, help="Aurelis source directory")
    cook(parser.parse_args().engine.resolve())
