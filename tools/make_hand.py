"""Render five poses of a procedural, articulated right-hand model."""
from pathlib import Path

import numpy as np
from PIL import Image

OUTPUT = Path(__file__).resolve().parents[1] / "app/src/main/res/drawable-nodpi"
FINGERS = (
    ((-.64, -.06, .02), (-.98, .25, .08), (-1.32, .70, -.03), .18),
    ((-.69, .53, .05), (-.82, 1.14, .26), (-.88, 1.65, -.03), .16),
    ((-.26, .67, .05), (-.29, 1.38, .28), (-.32, 1.91, -.03), .17),
    ((.18, .63, .05), (.23, 1.28, .26), (.29, 1.75, -.03), .15),
    ((.54, .42, .02), (.67, .92, .19), (.78, 1.35, -.03), .13),
)


def capsule(a, b, radius_a, radius_b):
    a, b = np.array(a), np.array(b)
    axis = b - a
    length = np.dot(axis, axis)

    def distance(points):
        ray = points - a
        ratio = np.clip(np.sum(ray * axis, axis=-1) / length, 0, 1)
        return (np.linalg.norm(ray - ratio[:, None] * axis, axis=-1)
                - (radius_a + ratio * (radius_b - radius_a)))

    return distance


def ellipsoid(center, radii):
    radii = np.asarray(radii)

    def distance(points):
        ray = points - center
        length = np.linalg.norm(ray / radii, axis=-1)
        scale = np.linalg.norm(ray / (radii ** 2), axis=-1)
        return length * (length - 1) / np.maximum(scale, .00001)

    return distance


def smooth_min(a, b, width=.12):
    weight = np.clip(.5 + .5 * (b - a) / width, 0, 1)
    return b * (1 - weight) + a * weight - width * weight * (1 - weight)


def render(active):
    palm = ellipsoid((-.04, -.14, -.01), (.78, .89, .285))
    wrist = capsule((-.08, -.62, -.06), (.02, -1.5, -.15), .45, .36)
    nails = []
    joints = []
    for index, (base, middle, tip, radius) in enumerate(FINGERS):
        middle = np.array(middle)
        tip = np.array(tip)
        if index == active:
            middle += (0, -.08, .07)
            tip += (0, -.18, -.17)
        distal = middle * .46 + tip * .54
        distal[2] += .045
        joints.append(capsule(base, middle, radius * 1.1, radius))
        joints.append(capsule(middle, distal, radius, radius * .89))
        joints.append(capsule(distal, tip, radius * .89, radius * .72))
        nail_center = tip * .71 + distal * .29
        nail_center[2] += radius * .74
        nails.append(ellipsoid(nail_center, (radius * .69, radius * .94, .041)))

    def field(points, nail_distance=False):
        result = smooth_min(palm(points), wrist(points), .22)
        for joint in joints:
            result = smooth_min(result, joint(points), .13)
        nails_at_points = np.minimum.reduce([nail(points) for nail in nails])
        return nails_at_points if nail_distance else np.minimum(result, nails_at_points)

    width, height = 320, 370
    x, y = np.meshgrid(np.linspace(-1.72, 1.23, width), np.linspace(2.24, -1.46, height))
    pixels = np.stack((x.ravel(), y.ravel(), np.full(x.size, 1.4)), axis=-1)
    remaining = np.arange(x.size)
    visible = np.zeros(x.size, dtype=bool)
    for _ in range(45):
        current = pixels[remaining]
        distance = field(current)
        hits = distance < .001
        visible[remaining[hits]] = True
        remaining = remaining[~hits & (current[:, 2] > -.62)]
        pixels[remaining, 2] -= distance[~hits & (current[:, 2] > -.62)] * .82
        if not len(remaining):
            break
    points = pixels[visible]
    delta = np.eye(3) * .002
    normals = np.stack([field(points + axis) - field(points - axis) for axis in delta], axis=-1)
    normals /= np.maximum(np.linalg.norm(normals, axis=-1)[:, None], .001)
    light = np.array([-.43, .33, .84])
    shade = np.clip(normals @ light, 0, 1)
    shine = np.clip(normals @ np.array([-.24, .18, .95]), 0, 1) ** 18
    nails_visible = field(points, nail_distance=True) < .002
    base = np.tile([207, 133, 99], (len(points), 1))
    base[nails_visible] = [230, 163, 145]
    colors = base * (.53 + .57 * shade[:, None]) + 21 * shine[:, None]
    render_pixels = np.zeros((x.size, 4), dtype=np.uint8)
    render_pixels[visible, :3] = np.clip(colors, 0, 255).astype(np.uint8)
    render_pixels[visible, 3] = 255
    result = Image.fromarray(render_pixels.reshape((height, width, 4)))
    result.resize((256, 296), Image.Resampling.LANCZOS).save(
        OUTPUT / f"hand_finger_{active + 1}.png")


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for finger in range(5):
        render(finger)

