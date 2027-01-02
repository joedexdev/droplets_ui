"""Bounded float32 arithmetic screen for the current edge-frost kernel.

Run from the repository root. Uses the existing pinned sources and Pillow.
No native rendering, timing, shader generation or writes by default.
--emit-glsl emits an opt-in insertion prototype to stdout, never a shader file.
"""
import argparse
import json
import math
import re
import struct
from dataclasses import dataclass
from pathlib import Path

from evaluate import F, GOLD, geometry, load, metrics

FLOAT = struct.Struct("=f")
SOURCE = Path("shaders/optics.glsl")
MODES = ((12, 24, .37), (24, 24, 0.), (32, 32, 0.))
VARIANTS = ("factors", "packed_offsets", "normalized_weights")


def f32(x):
    return FLOAT.unpack(FLOAT.pack(x))[0]


def add(a, b):
    return f32(a + b)


def mul(a, b):
    return f32(a * b)


def div(a, b):
    return f32(a / b)


def literal(x):
    """Nine significant decimal digits round-trip a finite binary32 value."""
    s = format(x, ".9g")
    if "." not in s and "e" not in s:
        s += ".0"
    assert f32(float(s)) == x
    return s


def roundtrip(x):
    return f32(float(literal(x)))


@dataclass(frozen=True)
class Tap:
    r: float
    c: float
    s: float
    w: float


def expression_tap(i, count, phase):
    # Match GLSL source association; round after each primitive, no FMA.
    f = add(f32(i), .5)
    r = mul(f32(math.sqrt(div(f, f32(count)))), 2.5)
    a = add(mul(f, f32(GOLD)), f32(phase))
    w = f32(math.exp(mul(mul(-.5, r), r)))
    return Tap(r, f32(math.cos(a)), f32(math.sin(a)), w)


def ordered_total(taps):
    total = 0.
    for t in taps:
        total = add(total, t.w)
    return total


def constants(count, phase):
    # Model decimal source emission and compiler literal parsing, separately
    # from the runtime-expression path.
    return [Tap(*(roundtrip(x) for x in vars(expression_tap(i, count, phase)).values()))
            for i in range(count)]


def lod_and_wide(sigma, device):
    lod = max(add(f32(math.log2(div(mul(sigma, f32(.8)), device))), -.5), 0.)
    wide = mul(mul(add(f32(2. ** lod), -1.), device), .5)
    return lod, wide


def tap_reads(p, sigma, device, mode, tap, variant, hoisted):
    # Radius and direction remain separate for the conservative candidate.
    if variant == "packed_offsets":
        x = mul(sigma, roundtrip(mul(tap.r, tap.c)))
        y = mul(sigma, roundtrip(mul(tap.r, tap.s)))
    else:
        radius = mul(sigma, tap.r)
        x, y = mul(radius, tap.c), mul(radius, tap.s)
    at = add(p[0], x), add(p[1], y)
    lod, wide = hoisted if hoisted is not None else lod_and_wide(sigma, device)
    if mode >= 32 and lod > f32(.01):
        # Same four reads, ordered as lensSample.
        return [(add(at[0], dx), add(at[1], dy))
                for dx, dy in ((-wide, -wide), (wide, -wide),
                               (-wide, wide), (wide, wide))]
    if 24 <= mode < 32 and lod > f32(.01):
        dx, dy = mul(wide, -tap.s), mul(wide, tap.c)
        return [(add(at[0], dx), add(at[1], dy)),
                (add(at[0], -dx), add(at[1], -dy))]
    return [at]


class Source:
    """Actual source RGB; clamp and bilinear proxy, no engine sampler claim."""
    def __init__(self, fixture):
        image = load(fixture)
        self.image = image
        self.pixels = image.load()
        self.dpr = F[fixture]["dpr"]

    def sample(self, p):
        # Logical -> physical. Real adapters differ (explicit/live/GPU).
        x, y = (max(0., min(limit - 1., mul(z, self.dpr) - .5))
                for z, limit in zip(p, self.image.size))
        ix, iy = int(x), int(y)
        fx, fy = x - ix, y - iy
        jx, jy = min(ix + 1, self.image.width - 1), min(iy + 1, self.image.height - 1)
        a, b = self.pixels[ix, iy], self.pixels[jx, iy]
        c, d = self.pixels[ix, jy], self.pixels[jx, jy]
        return tuple(f32(((a[k]*(1-fx) + b[k]*fx)*(1-fy) +
                          (c[k]*(1-fx) + d[k]*fx)*fy)/255.)
                     for k in range(3))


def kernel(source, p, sigma, mode, count, phase, variant):
    device = f32(1. / source.dpr)
    sigma = f32(sigma)
    p = tuple(map(f32, p))
    taps = ([expression_tap(i, count, phase) for i in range(count)]
            if variant == "expression" else constants(count, phase))
    total = ordered_total(taps)
    if variant != "expression":
        total = roundtrip(total)
    hoisted = None if variant == "expression" else lod_and_wide(sigma, device)
    result = [0., 0., 0.]
    trace = []
    for tap in taps:
        reads = tap_reads(p, sigma, device, mode, tap, variant, hoisted)
        trace.extend(reads)
        colors = [source.sample(q) for q in reads]
        color = colors[0]
        # Preserve left-to-right color sum; no reassociation.
        for next_color in colors[1:]:
            color = tuple(add(a, b) for a, b in zip(color, next_color))
        if len(colors) > 1:
            color = tuple(mul(c, 1. / len(colors)) for c in color)
        weight = (roundtrip(div(tap.w, total))
                  if variant == "normalized_weights" else tap.w)
        result = [add(a, mul(b, weight)) for a, b in zip(result, color)]
    if variant != "normalized_weights":
        result = [div(c, max(total, f32(.0001))) for c in result]
    return result, trace


def check_source():
    # Fail closed if current source expressions or accepted rotation change.
    src = SOURCE.read_text(encoding="utf-8")
    normalize = lambda text: " ".join(text.split())
    required = ("float count = taps >= 32.0 ? 32.0 : 24.0;",
                "float r = sqrt(f / count) * 2.5;",
                "float a = f * 2.39996323 + phase;",
                "float w = exp(-0.5 * r * r);",
                "float ca = cos(a);",
                "float sa = sin(a);",
                "vec2 at = p + sigma * r * vec2(ca, sa);",
                "float lod = max(log2(sigma * 0.8 / devicePx) - 0.5, 0.0);",
                "float wide = (taps >= 24.0 && taps < 32.0 && lod > 0.01) "
                "? (exp2(lod) - 1.0) * devicePx * 0.5 : 0.0;",
                "vec2 offset = wide * vec2(-sa, ca);",
                "color = (sampleAt(at + offset) + sampleAt(at - offset)) * 0.5;",
                "result += color * w;", "total += w;",
                "return result / max(total, 0.0001);")
    frost = normalize(
        src.split("#ifdef LIQUID_EDGE_FROST_ROTATION", 1)[1].split("vec4 lensSplit", 1)[0]
    )
    assert all(normalize(s) in frost for s in required), "Frost expressions changed"
    assert "taps < 24.0 ? 0.37 : 0.0" in src, "Accepted phase selection changed"


def run_screen():
    cases = []
    for fixture in ("frost-isolated-1x", "moving-press-b", "edge-isolated-2x"):
        source = Source(fixture)
        width, height = (n / source.dpr for n in source.image.size)
        # Disjoint sparse interior positions plus clamped-border reads.
        centers = [(x+.5, y+.5) for y in range(17, int(height)-10, 53)
                   for x in range(19, int(width)-10, 67)]
        centers += [(0.1, 0.1), (width-.1, height-.1)]
        if fixture == "frost-isolated-1x":
            values = F[fixture]["layers"][0]["values"]
            for y in range(65, 159, 31):
                for x in range(65, 259, 43):
                    d, at, _ = geometry(x+.5, y+.5, values)
                    if d < -2:
                        centers.append(at)
        # Both sides of the mip threshold, plus accepted and held-out sigmas.
        threshold = 2.**.51 / (.8 * source.dpr)
        for sigma in (.5, threshold*.999, threshold*1.001, 3., 7., 12.):
            for mode, count, phase in MODES:
                errors = {v: [] for v in VARIANTS}
                positions = {v: 0. for v in VARIANTS}
                unequal = {v: 0 for v in VARIANTS}
                reads_per_center = set()
                for p in centers:
                    base, trace = kernel(source, p, sigma, mode, count, phase, "expression")
                    reads_per_center.add(len(trace))
                    for v in VARIANTS:
                        candidate, candidate_trace = kernel(source, p, sigma, mode, count, phase, v)
                        assert len(trace) == len(candidate_trace)
                        for a, b in zip(trace, candidate_trace):
                            unequal[v] += int(a != b)
                            positions[v] = max(positions[v], *(abs(x-y) for x,y in zip(a,b)))
                        errors[v].extend(abs(a-b)*255. for a,b in zip(base, candidate))
                assert len(reads_per_center) == 1
                cases.append({"fixture": fixture, "dpr": source.dpr,
                              "sigmaLogical": sigma, "quality": mode,
                              "centers": len(centers), "readsPerCenter": reads_per_center.pop(),
                              "variants": {v: {**metrics(errors[v]), "maxRGB255": max(errors[v]),
                                               "maxCoordinateDeltaLogical": positions[v],
                                               "unequalReadPositions": unequal[v]}
                                           for v in VARIANTS}})
    summary = {v: {"maxCaseMAE": max(c["variants"][v]["mae"] for c in cases),
                   "maxCaseP95": max(c["variants"][v]["p95"] for c in cases),
                   "maxRGB255": max(c["variants"][v]["maxRGB255"] for c in cases),
                   "maxCoordinateDeltaLogical": max(c["variants"][v]["maxCoordinateDeltaLogical"] for c in cases),
                   "unequalReadPositions": sum(c["variants"][v]["unequalReadPositions"] for c in cases)}
               for v in VARIANTS}
    assert summary["factors"]["maxRGB255"] == 0.
    assert summary["factors"]["unequalReadPositions"] == 0
    return {"model": "binary32 after each operation, host libm rounded, no FMA; RGB clamp/bilinear proxy",
            "modes": [{"quality": m, "count": n, "phase": p,
                       "orderedTotal": ordered_total(constants(n,p))} for m,n,p in MODES],
            "summary": summary, "cases": cases}


def emit_glsl(all_modes):
    """Unrolled insertion at top of existing lensFrost; retain old fallback."""
    output = ["  // Experimental generated factors; retain original fallback."]
    for mode, count, phase in MODES if all_modes else MODES[:1]:
        ts = constants(count, phase)
        output += [f"  if (taps == {mode}.0 && phase == {literal(f32(phase))}) {{",
                   "    vec4 result = vec4(0.0);"]
        if mode >= 24:
            output += ["    float lod = max(log2(sigma * 0.8 / devicePx) - 0.5, 0.0);",
                       "    float wide = (exp2(lod) - 1.0) * devicePx * 0.5;"]
        for t in ts:
            r,c,s,w = map(literal, (t.r,t.c,t.s,t.w))
            output += ["    {", f"      vec2 at = p + (sigma * {r}) * vec2({c}, {s});"]
            if mode == 12:
                output += ["      vec4 color = sampleAt(at);"]
            else:
                output += ["      vec4 color;", "      if (lod > 0.01) {"]
                if mode == 24:
                    output += [f"        vec2 offset = wide * vec2({literal(-t.s)}, {c});",
                               "        color = (sampleAt(at + offset) + sampleAt(at - offset)) * 0.5;"]
                else:
                    output += ["        color = (sampleAt(at + vec2(-wide,-wide))",
                               "                + sampleAt(at + vec2(wide,-wide))",
                               "                + sampleAt(at + vec2(-wide,wide))",
                               "                + sampleAt(at + vec2(wide,wide))) * 0.25;"]
                output += ["      } else {", "        color = sampleAt(at);", "      }"]
            output += [f"      result += color * {w};", "    }"]
        output += [f"    return result / {literal(ordered_total(ts))};", "  }"]
    return "\n".join(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--emit-glsl", choices=("efficient", "all"))
    mode.add_argument("--check-dart-table", action="store_true",
                      help="check pinned Dart generator factors against this float32 model")
    parser.add_argument("--summary", action="store_true", help="omit per-case JSON")
    args = parser.parse_args()
    check_source()
    if args.check_dart_table:
        source = Path(__file__).with_name("efficient_arithmetic.dart").read_text(encoding="utf-8")
        table = source.split("const _factors =", 1)[1].split("];", 1)[0]
        rows = re.findall(r"\('([^']+)',\s*'([^']+)',\s*'([^']+)',\s*'([^']+)'\)", table)
        actual = [tuple(f32(float(v)) for v in row) for row in rows]
        expected = [tuple(vars(t).values()) for t in constants(24, .37)]
        if actual != expected:
            raise ValueError("Pinned Dart factor table differs from float32 reference")
        total = re.search(r"const _orderedTotal = '([^']+)';", source)
        if total is None or f32(float(total.group(1))) != ordered_total(constants(24, .37)):
            raise ValueError("Pinned Dart normalization differs from float32 reference")
        print("24 pinned Dart factors and ordered total match float32 reference.")
        return
    if args.emit_glsl:
        print(emit_glsl(args.emit_glsl == "all"))
        return
    report = run_screen()
    if args.summary:
        report["caseCount"] = len(report.pop("cases"))
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()

