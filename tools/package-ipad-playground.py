"""Package the iPad app's sources and resources for Swift Playgrounds."""

from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

root = Path(__file__).resolve().parents[1]
ipad = root / "ipad"
android_resources = root / "app" / "src" / "main" / "res"
output = ipad / "build" / "PianoPad-Playgrounds.zip"
package = "PianoPad.swiftpm"

sources = sorted((ipad / "PianoPad").glob("*.swift"))
if not sources:
    raise FileNotFoundError("No Swift sources found in ipad/PianoPad.")

media = [android_resources / "raw" / f"piano_{midi}.wav" for midi in range(60, 84)]
media += [
    android_resources / "drawable-nodpi" / f"hand_finger_{finger}.png"
    for finger in range(1, 6)
]
entries = [(ipad / "PlaygroundPackage.swift", f"{package}/Package.swift")]
entries += [(source, f"{package}/Sources/{source.name}") for source in sources]
entries += [(asset, f"{package}/Sources/Resources/{asset.name}") for asset in media]

for source, _ in entries:
    if not source.is_file():
        raise FileNotFoundError(source)

output.parent.mkdir(parents=True, exist_ok=True)
with ZipFile(output, "w", compression=ZIP_DEFLATED) as archive:
    for source, destination in entries:
        archive.write(source, destination)

with ZipFile(output) as archive:
    if archive.testzip() is not None:
        raise ValueError(f"Invalid ZIP: {output}")

print(output)
