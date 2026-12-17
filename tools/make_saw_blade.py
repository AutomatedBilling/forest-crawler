"""Draw the saw-blade item icon.

Output is a plain 64x64 PNG with a real alpha channel, a few pixels of
padding, and no baked outline. Factorio builds the icon border from that
alpha and generates the zoomed-out mipmaps itself.

    py -3 tools/make_saw_blade.py
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image

SIZE = 64
SS = 8
N = SIZE * SS
OUT = Path(__file__).resolve().parents[1] / "graphics" / "icons" / "saw-blade.png"

TEETH = 32
# Final-pixel sizes, multiplied by SS below. A dense short serration on a
# solid plate reads as a saw. Tall teeth with deep gaps read as a gear.
MARGIN = 3.2
TOOTH = 2.25
HOLE = 5.2
VENTS = 3
VENT_ARC = math.radians(74)
VENT_INNER = 0.46
VENT_OUTER = 0.575


def wrap(angle: float) -> float:
    return (angle + math.pi) % math.tau - math.pi


def smooth(edge0: float, edge1: float, value: float) -> float:
    if edge0 == edge1:
        return 0.0
    t = min(1.0, max(0.0, (value - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def mix(a: tuple[float, float, float], b: tuple[float, float, float], t: float) -> tuple[float, float, float]:
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))  # type: ignore[return-value]


def rim_radius(angle: float, body: float, tooth: float) -> float:
    """Flat-topped carbide tooth, then plate. Gullets stay shallow."""
    pitch = math.tau / TEETH
    # A tooth sits at the top of the icon, then every pitch after that.
    local = (angle + math.pi / 2 + pitch / 2) % pitch
    width = pitch * 0.62
    shoulder = pitch * 0.16
    if local < shoulder:
        return body + tooth * (local / shoulder)
    if local < width - shoulder:
        return body + tooth
    if local < width:
        return body + tooth * ((width - local) / shoulder)
    return body


def in_vent(radius: float, angle: float, body: float) -> bool:
    inner = body * VENT_INNER
    outer = body * VENT_OUTER
    mid = (inner + outer) / 2.0
    thick = (outer - inner) / 2.0
    half = VENT_ARC / 2.0
    for index in range(VENTS):
        center = -math.pi / 2 + 0.55 + index * math.tau / VENTS
        delta = wrap(angle - center)
        delta = min(half, max(-half, delta))
        along = center + delta
        dx = radius * math.cos(angle) - mid * math.cos(along)
        dy = radius * math.sin(angle) - mid * math.sin(along)
        if dx * dx + dy * dy <= thick * thick:
            return True
    return False


def shade(radius: float, angle: float, rim: float, hole: float) -> tuple[int, int, int]:
    # Image +y is down. Light comes from the upper left, same as the gear icon.
    light_x, light_y = -0.55, -0.75
    # Positive on the upper-left of the disc, negative on the lower-right.
    grad = (math.cos(angle) * light_x + math.sin(angle) * light_y) * min(1.0, radius / max(rim * 0.9, 1.0))

    shadow = (48.0, 52.0, 50.0)
    steel = (150.0, 154.0, 146.0)
    lit = (220.0, 222.0, 210.0)
    across = 0.5 + 0.5 * max(-1.0, min(1.0, grad / 0.85))
    color = mix(shadow, steel, smooth(0.0, 0.42, across))
    color = mix(color, lit, smooth(0.38, 1.0, across))

    rim_band = smooth(0.90, 1.0, radius / max(rim, 1.0))
    color = mix(color, lit if grad > 0.02 else shadow, rim_band * 0.9)

    plate_edge = rim - TOOTH * SS
    groove = math.exp(-((radius - plate_edge) ** 2) / (1.15 * SS) ** 2)
    color = mix(color, (36.0, 38.0, 36.0), groove * 0.65)

    # Bore: the wall facing the light sits in shadow, the far lip catches it.
    bore = 1.0 - smooth(hole, hole + 2.6 * SS, radius)
    if bore > 0.0:
        # Inner wall faces the opposite way from the rim, so the lit lip is lower-right.
        color = mix(color, (24.0, 26.0, 24.0), bore * (0.45 + max(0.0, grad)))
        color = mix(color, (206.0, 210.0, 198.0), bore * max(0.0, -grad) * 0.85)

    return tuple(int(min(255, max(0, channel))) for channel in color)  # type: ignore[return-value]


def render() -> Image.Image:
    body = (N / 2) - (MARGIN + TOOTH) * SS
    tooth = TOOTH * SS
    hole = HOLE * SS
    center = (N - 1) / 2.0
    big = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    pixels = big.load()

    for y in range(N):
        dy = y - center
        for x in range(N):
            dx = x - center
            radius = math.hypot(dx, dy)
            angle = math.atan2(dy, dx)
            rim = rim_radius(angle, body, tooth)
            if radius > rim or radius < hole:
                continue
            if in_vent(radius, angle, body):
                continue
            red, green, blue = shade(radius, angle, rim, hole)
            pixels[x, y] = (red, green, blue, 255)

    icon = big.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    # Keep a clear margin so the engine outline is not clipped by the canvas.
    cleared = icon.load()
    for y in range(SIZE):
        for x in range(SIZE):
            if x < 1 or y < 1 or x >= SIZE - 1 or y >= SIZE - 1:
                red, green, blue, _alpha = cleared[x, y]
                cleared[x, y] = (red, green, blue, 0)
    return icon


def check(icon: Image.Image) -> None:
    if icon.size != (SIZE, SIZE):
        raise SystemExit(f"expected {SIZE}x{SIZE}, got {icon.size}")
    if icon.mode != "RGBA":
        raise SystemExit(f"expected RGBA, got {icon.mode}")
    pixels = icon.load()
    opaque = 0
    transparent = 0
    for y in range(SIZE):
        for x in range(SIZE):
            alpha = pixels[x, y][3]
            if x < 1 or y < 1 or x >= SIZE - 1 or y >= SIZE - 1:
                if alpha != 0:
                    raise SystemExit(f"edge pixel {(x, y)} has alpha {alpha}")
            if alpha == 0:
                transparent += 1
            elif alpha == 255:
                opaque += 1
    if transparent < 100 or opaque < 400:
        raise SystemExit(f"alpha looks wrong: {opaque} opaque, {transparent} transparent")


def main() -> None:
    icon = render()
    check(icon)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    icon.save(OUT, "PNG")
    print(f"wrote {OUT} ({icon.size[0]}x{icon.size[1]} {icon.mode})")


if __name__ == "__main__":
    main()
