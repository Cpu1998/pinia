"""Package the iPad app's sources and resources for Swift Playgrounds."""

from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

root = Path(__file__).resolve().parents[1]
ipad = root / "ipad"
output = ipad / "build" / "PianoPad-Playgrounds.zip"
package = "PianoPad.swiftpm"

sources = [
    ipad / "PianoPad" / filename
    for filename in [
        "PianoPadApp.swift",
        "PianoStudioView.swift",
        "StudioServer.swift",
        "PianoMicrophone.swift",
        "PianoPitchDetector.swift",
    ]
]

studio = ipad / "build" / "Studio"
if not (studio / "index.html").is_file():
    raise FileNotFoundError("Run npm ci and npm run build in ipad/auto-fingering first.")
entries = [(ipad / "PlaygroundPackage.swift", f"{package}/Package.swift")]
entries += [(source, f"{package}/Sources/{source.name}") for source in sources]
entries += [
    (asset, f"{package}/Sources/Resources/Studio/{asset.relative_to(studio).as_posix()}")
    for asset in sorted(studio.rglob("*"))
    if asset.is_file()
]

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
