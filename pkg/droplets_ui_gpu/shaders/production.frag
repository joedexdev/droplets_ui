// Mechanically adapted from the production generated surface shader.
#version 450
layout(location = 0) in vec2 vUv;
// First vec2 + first sampler reserved for engine-bound ImageFilter.
uniform Params {
  vec4 p0;
  vec4 p1;
  vec4 p2;
  vec4 p3;
  vec4 p4;
  vec4 p5;
  vec4 p6;
  vec4 p7;
  vec4 p8;
  vec4 p9;
  vec4 p10;
  vec4 pClamp;
  vec4 pViewport;
} params;
#define uInputSize vec2(params.p0.x, params.p0.y)
#define uLogicalSize vec2(params.p0.z, params.p0.w)
#define uSource vec4(params.p1.x, params.p1.y, params.p1.z, params.p1.w)
#define uCorners vec4(params.p2.x, params.p2.y, params.p2.z, params.p2.w)
#define uOptics vec4(params.p3.x, params.p3.y, params.p3.z, params.p3.w)
#define uLook vec4(params.p4.x, params.p4.y, params.p4.z, params.p4.w)
#define uTint vec4(params.p5.x, params.p5.y, params.p5.z, params.p5.w)
#define uTuning vec4(params.p6.x, params.p6.y, params.p6.z, params.p6.w)
#define uOptions vec2(params.p7.x, params.p7.y)
#define uProfile vec4(params.p7.z, params.p7.w, params.p8.x, params.p8.y)
#define uDetail vec4(params.p8.z, params.p8.w, params.p9.x, params.p9.y)
#define uEnvironment vec4(params.p9.z, params.p9.w, params.p10.x, params.p10.y)








// Append-only optical profile ABI; existing 30 floats keep their offsets.



uniform sampler2D uInput;
layout(location = 0) out vec4 fragColor;

vec2 lensSize() {
  return uLogicalSize.x > 0.0 ? uLogicalSize : uInputSize / max(uLook.w, 0.001);
}
vec2 gUvOrigin;
vec2 gUvScale;
vec4 sampleAt(vec2 p) {
  vec2 uv = gUvOrigin + p * gUvScale;
  return textureLod(uInput, clamp(uv, params.pClamp.xy, params.pClamp.zw), 0.0);
}
// Shared optical profiles, derived from bilalgursen/liquid-glass
// engine.ts:971–1019,1089–1095,1322–1431,1443–1597 at 54339a38 (MIT).
// Adapter supplies sampleAt in logical/output coordinates. Input is premultiplied.
// Runtime effects lack explicit mip LOD; approximate its footprint with taps.
// Explicit surroundings may reuse the source image; separate capture,
// exterior shadows, and cohesion remain separate gates.

float lensDistance(vec2 p, vec2 halfSize, vec4 corners) {
  float radius = p.x < 0.0 ? (p.y < 0.0 ? corners.x : corners.w)
                            : (p.y < 0.0 ? corners.y : corners.z);
  radius = clamp(radius, 0.0, min(halfSize.x, halfSize.y));
  vec2 q = abs(p) - halfSize + radius;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

float lensHeight(float d, float bevel) {
  if (-d >= bevel) return 1.0;
  if (d >= 0.0) return 0.0;
  float t = pow(-d / bevel, 1.0 / 1.4);
  return sqrt(max(0.0, t * (2.0 - t)));
}

vec3 lensDim(vec3 k) {
  vec3 c = clamp(k, 0.0, 1.0);
  float rg = pow(c.r, 1.0 / 2.2);
  float g = c.g == c.r ? rg : pow(c.g, 1.0 / 2.2);
  return vec3(rg, g, pow(c.b, 1.0 / 2.2));
}

vec4 lensSampleRadius(vec2 p, float r) {
  if (r <= 0.0) return sampleAt(p);
  return (sampleAt(p + vec2(-r,-r)) + sampleAt(p + vec2(r,-r))
        + sampleAt(p + vec2(-r,r)) + sampleAt(p + vec2(r,r))) * 0.25;
}

vec4 lensSample(vec2 p, float lod, float devicePx) {
  if (lod <= 0.01) return sampleAt(p);
  return lensSampleRadius(p, (exp2(lod) - 1.0) * devicePx * 0.5);
}

vec4 lensFrost(vec2 p, float sigma, float taps, float devicePx, float phase) {
  vec4 result = vec4(0.0);
  float total = 0.0;
  float lod = max(log2(sigma * 0.8 / devicePx) - 0.5, 0.0);
  // Keep the historical quality values: 12=efficient,24=balanced,32=reference.
  // Efficient: 24 direct samples. Balanced: 24 paired rotated samples (48 reads).
  // Reference: 32 four-sample mip-footprint approximations (up to 128 reads).
  float count = taps >= 32.0 ? 32.0 : 24.0;
  float wide = (taps >= 24.0 && taps < 32.0 && lod > 0.01)
      ? (exp2(lod) - 1.0) * devicePx * 0.5
      : 0.0;
  for (int i = 0; i < 32; i++) {
    if (float(i) < count) {
      float f = float(i) + 0.5;
      float r = sqrt(f / count) * 2.5;
      float a = f * 2.39996323 + phase;
      float w = exp(-0.5 * r * r);
      float ca = cos(a);
      float sa = sin(a);
      vec2 at = p + sigma * r * vec2(ca, sa);
      vec4 color;
      if (taps >= 32.0) {
        color = lensSample(at, lod, devicePx);
      } else if (wide > 0.0) {
        vec2 offset = wide * vec2(-sa, ca);
        color = (sampleAt(at + offset) + sampleAt(at - offset)) * 0.5;
      } else {
        color = sampleAt(at);
      }
      result += color * w;
      total += w;
    }
  }
  return result / max(total, 0.0001);
}

vec4 lensSplit(vec2 at, vec2 bend, float split, float lod, float devicePx) {
  float r = lod <= 0.01 ? 0.0 : (exp2(lod) - 1.0) * devicePx * 0.5;
  vec4 color = lensSampleRadius(at + bend, r);
  if (split > 0.0 && dot(bend, bend) * split * split >= 0.0064 * devicePx * devicePx) {
    color.r = lensSampleRadius(at + bend * (1.0 + split), r).r;
    color.b = lensSampleRadius(at + bend * (1.0 - split), r).b;
    color.rgb = min(color.rgb, vec3(color.a));
  }
  return color;
}

float lensRadialRatio(float d, vec2 halfSize, float depth) {
  return clamp(1.0 - abs(d) / max(min(halfSize.x, halfSize.y) * depth, 0.001), 0.0, 1.0);
}

vec2 lensRadialBend(vec2 p, float d, vec2 halfSize, vec2 amplitude, float curve, float depth) {
  float ratio = lensRadialRatio(d, halfSize, depth);
  float k = pow(ratio, curve) * (1.0 - smoothstep(-0.5, 1.5, d));
  return -p / max(length(p), 0.0001) * k * amplitude;
}

vec4 lensRadialFrost(vec2 p, float centerD, vec2 center, vec2 halfSize, vec4 corners,
                    vec2 amplitude, float curve, float depth, float sigma,
                    float taps, float devicePx) {
  float count = taps >= 32.0 ? 32.0 : 24.0;
  float lod = max(log2(sigma * 0.8 / devicePx) - 0.5, 0.0);
  float wide = (taps >= 24.0 && taps < 32.0 && lod > 0.01)
      ? (exp2(lod) - 1.0) * devicePx * 0.5
      : 0.0;
  float maxR = 2.5 * sigma;
  bool allInside = -centerD > maxR;
  bool zeroBend = allInside && (-centerD > maxR + min(halfSize.x, halfSize.y) * depth);
  vec4 result = vec4(0.0);
  float total = 0.0;
  for (int i = 0; i < 32; i++) {
    if (float(i) < count) {
      float f = float(i) + 0.5;
      float r = sqrt(f / count) * 2.5;
      float a = f * 2.39996323;
      float ca = cos(a);
      float sa = sin(a);
      vec2 local = p + sigma * r * vec2(ca, sa);
      float d = allInside ? -1.0 : lensDistance(local, halfSize, corners);
      if (allInside || d <= 0.0) {
        float w = exp(-0.5 * r * r);
        vec2 at = center + local;
        if (!zeroBend) {
          float bd = allInside ? lensDistance(local, halfSize, corners) : d;
          at += lensRadialBend(local, bd, halfSize, amplitude, curve, depth);
        }
        vec4 color;
        if (taps >= 32.0) {
          color = lensSample(at, lod, devicePx);
        } else if (wide > 0.0) {
          vec2 offset = wide * vec2(-sa, ca);
          color = (sampleAt(at + offset) + sampleAt(at - offset)) * 0.5;
        } else {
          color = sampleAt(at);
        }
        result += color * w;
        total += w;
      }
    }
  }
  return total > 0.0001 ? result / total : sampleAt(center + p +
      lensRadialBend(p, centerD, halfSize, amplitude, curve, depth));
}

vec4 lensBezel(vec2 base, vec2 spread, float devicePx) {
  if (dot(spread, spread) < 0.04 * devicePx * devicePx) return sampleAt(base);
  float lod = max(log2(max(length(spread) / (devicePx * 3.0), 1.0)), 0.0);
  float r = lod <= 0.01 ? 0.0 : (exp2(lod) - 1.0) * devicePx * 0.5;
  vec4 a = lensSampleRadius(base + spread, r);
  vec4 b = lensSampleRadius(base + spread * 0.6667, r);
  vec4 c = lensSampleRadius(base + spread * 0.3333, r);
  vec4 d = lensSampleRadius(base, r);
  vec4 f = lensSampleRadius(base - spread * 0.3333, r);
  vec4 g = lensSampleRadius(base - spread * 0.6667, r);
  vec4 k = lensSampleRadius(base - spread, r);
  return vec4(min(vec3((a.r + b.r * 0.6667 + c.r * 0.3333) * 0.5,
      (b.g * 0.3333 + c.g * 0.6667 + d.g + f.g * 0.6667 + g.g * 0.3333) / 3.0,
      (f.b * 0.3333 + g.b * 0.6667 + k.b) * 0.5), vec3(d.a)), d.a);
}

vec3 lensAround(vec2 p, float r) {
  vec4 c = lensSampleRadius(p, r);
  return c.rgb + (1.0 - c.a);
}

vec4 shadeLensProfile(vec2 p, vec2 center, vec2 halfSize, vec4 corners,
               float bevel, float refract, float dispersion, float magnify,
               float sigma, float saturation, vec4 tint, float light,
               float unit, float devicePx, float curve, float bandScale,
               float frostMix, float taps, vec4 profile, vec4 detail, vec4 environment) {
  vec2 local = p - center;
  float d = lensDistance(local, halfSize, corners);
  float aa = max(devicePx, 0.001);
  vec4 base = d >= -aa ? sampleAt(p) : vec4(0.0);
  vec4 result = base;
  if (d < aa) {
    float e = max(1.25 * unit, 0.001);
    float band = max(50.4 * unit * 0.35 * bandScale, aa);
    if (profile.x > 1.5) band = max(profile.y, aa);
    float rimW = max(devicePx * 1.1, unit);
    float edgeReach = max(max(bevel, band), 3.6 * rimW) + e;
    bool inInterior = (-d > edgeReach) && (profile.x <= 1.5) && (detail.w <= 0.0);
    vec2 dir = vec2(0.0, 1.0);
    float h = 1.0;
    float normalZ = 1.0;
    float field = d;
    vec2 fieldDir = dir;
    if (!inInterior) {
      float dx = lensDistance(local + vec2(e, 0.0), halfSize, corners);
      float dy = lensDistance(local + vec2(0.0, e), halfSize, corners);
      dir = normalize(vec2(dx - d, dy - d) + vec2(0.000001));
      h = (light > 0.0 || (magnify != 0.0 && profile.x <= 0.5)) ? lensHeight(d, bevel) : 1.0;
      if (light > 0.0) {
        vec2 grad = vec2(lensHeight(dx, bevel) - h, lensHeight(dy, bevel) - h) / e;
        vec2 gv = grad * (42.0 * unit);
        normalZ = inversesqrt(dot(gv, gv) + 1.0);
      }
      fieldDir = dir;
      vec4 fieldCorners = max(corners, vec4(band));
      if (any(lessThan(corners, vec4(band)))) {
        field = lensDistance(local, halfSize, fieldCorners);
        fieldDir = normalize(vec2(
            lensDistance(local + vec2(e, 0.0), halfSize, fieldCorners) - field,
            lensDistance(local + vec2(0.0, e), halfSize, fieldCorners) - field) + vec2(0.000001));
      }
    }
    float edge = inInterior ? 0.0 : (1.0 - smoothstep(0.0, band, -field));
    vec2 bend = edge > 0.0 ? (-fieldDir * refract * pow(edge, curve)) : vec2(0.0);
    vec2 at = center + local / (1.0 + magnify * h);
    bool pureFrost = sigma > 0.01 && frostMix >= 0.9999;
    float lodShift = 0.0;
    float lod = 0.0;
    if (!pureFrost && profile.x <= 1.5) {
      if (profile.x > 0.5) {
        lodShift = log2(max(unit / devicePx / 2.27, 0.001));
      } else if (detail.x != 0.0 || detail.y != 0.0) {
        lodShift = log2(max(unit / devicePx / 2.27, 0.001));
        lod = max(mix(detail.x, detail.y, (edge > 0.0 && detail.x != detail.y) ? pow(edge, 1.3) : 0.0) + lodShift, 0.0);
      }
    }
    vec4 glass;
    if (profile.x > 1.5) {
      float x = clamp(-d / max(profile.y, 0.001), 0.0, 1.0);
      float pull = profile.y * refract / max(88.0 * unit, 0.001) * (1.0 - sqrt((2.0 - x) * x));
      vec2 baseAt = center + local / profile.z - fieldDir * pull;
      vec2 spread = fieldDir * pull * dispersion * 0.2;
      if (sigma > 0.01) {
        if (dot(spread, spread) >= 0.04 * devicePx * devicePx) {
          vec4 middle = lensFrost(baseAt, sigma, taps, devicePx, 0.0);
          middle.r = lensFrost(baseAt + spread * 0.7778, sigma, taps, devicePx, 0.0).r;
          middle.b = lensFrost(baseAt - spread * 0.7778, sigma, taps, devicePx, 0.0).b;
          glass = vec4(min(middle.rgb, vec3(middle.a)), middle.a);
        } else {
          glass = lensFrost(baseAt, sigma, taps, devicePx, 0.0);
        }
      } else {
        glass = lensBezel(baseAt, spread, devicePx);
      }
    } else if (profile.x > 0.5) {
      vec2 radial = environment.xy;
      vec2 radialBend = lensRadialBend(local, d, halfSize, radial, curve, bandScale);
      vec4 sharp = pureFrost
          ? vec4(0.0)
          : lensSplit(center + local, radialBend, dispersion * 0.35, max(lodShift, 0.0), devicePx);
      glass = sharp;
      if (sigma > 0.01 && frostMix > 0.0) {
        float ratio = lensRadialRatio(d, halfSize, bandScale);
        float scaledSigma = sigma * mix(1.0, detail.z, ratio > 0.0 ? pow(ratio, 1.3) : 0.0);
        vec4 frosted = lensRadialFrost(local, d, center, halfSize, corners, radial,
            curve, bandScale, scaledSigma, taps, devicePx);
        glass = frostMix >= 0.9999 ? frosted : mix(sharp, frosted, frostMix);
      }
    } else {
      vec4 sharp = pureFrost
          ? vec4(0.0)
          : lensSplit(at, bend, dispersion * 0.35, lod, devicePx);
      glass = sharp;
      if (sigma > 0.01 && frostMix > 0.0) {
        float scaledSigma = sigma * mix(1.0, detail.z, edge > 0.0 ? pow(edge, 1.3) : 0.0);
        // Fixed 24-read candidate from tool/frost_optimization (CPU screening).
        vec4 frosted = lensFrost(at + bend, scaledSigma, taps, devicePx, taps < 24.0 ? 0.37 : 0.0);
        glass = frostMix >= 0.9999 ? frosted : mix(sharp, frosted, frostMix);
      }
    }
    // Preserve premultiplied alpha rather than pretending transparent inputs
    // are opaque; the original composites them against a known page colour.
    if (abs(saturation - 1.0) > 0.0001) {
      float luminance = dot(glass.rgb, vec3(0.2126, 0.7152, 0.0722));
      glass.rgb = clamp(mix(vec3(luminance), glass.rgb, saturation), 0.0, glass.a);
    }
    if (light > 0.0) {
      float ny = local.y / max(halfSize.y, aa);
      float nx = local.x / max(halfSize.x, aa);
      float top = ((1.0 - smoothstep(-0.05, 0.75, ny)) * (1.0 - nx * 0.12) * 0.3 * 0.6 + 0.02) * light;
      float dimRG = pow(clamp(1.0 - top, 0.0, 1.0), 1.0 / 2.2);
      float dimB = pow(clamp(1.0 - 0.72 * top, 0.0, 1.0), 1.0 / 2.2);
      glass.rgb *= vec3(dimRG, dimRG, dimB);
    }
    glass = vec4(glass.rgb * (1.0 - tint.a) + tint.rgb * tint.a,
                 glass.a * (1.0 - tint.a) + tint.a);
    float up = 0.0;
    float right = 0.0;
    float left = 0.0;
    float down = 0.0;
    float rimLine = 0.0;
    if (!inInterior) {
      if (light > 0.0) {
        up = clamp(-dir.y, 0.0, 1.0);
        right = clamp(dir.x, 0.0, 1.0);
        left = clamp(-dir.x, 0.0, 1.0);
        down = clamp(dir.y, 0.0, 1.0);
        float inner = 0.1 * light;
        float innerBand = smoothstep(bevel * -0.19, bevel * -0.024, d);
        float k1 = clamp(1.0 - innerBand * (up + left * 0.6 + right * 0.3 + down * 0.15) * (inner * 2.2), 0.0, 1.0);
        float deepBand = smoothstep(bevel * -0.73, bevel * -0.13, d);
        float k2 = clamp(1.0 - deepBand * left * (inner * 2.0), 0.0, 1.0);
        float hx = (d + bevel * 0.45) / max(bevel * 0.26, 0.001);
        float k3 = clamp(1.0 - exp(-hx * hx) * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3) * (inner * 1.5), 0.0, 1.0);
        glass.rgb *= pow(k1 * k2 * k3, 1.0 / 2.2);
      }
      if (light > 0.0 || detail.w > 0.0) {
        rimLine = 1.0 - smoothstep(0.0, rimW * 1.6, abs(d + rimW * 1.8));
      }
    }
    vec3 bounce = vec3(1.0);
    vec3 seen = vec3(1.0);
    vec3 under = vec3(1.0);
    float into = 1.0;
    if (detail.w > 0.0) {
      float reach = environment.z > 0.0 ? environment.z : clamp(halfSize.y * 1.1, 24.0, 96.0);
      float inside = min(halfSize.x, halfSize.y);
      float mirrorDepth = max(0.58 * min(inside, reach), 0.001);
      into = clamp(-d / mirrorDepth, 0.0, 1.0);
      if (into < 1.0 || (light > 0.0 && -d < max(bevel, 3.6 * rimW))) {
        float look = reach * (1.0 - into);
        float aroundR = reach > devicePx * 1.00695555 ? (reach - devicePx) * 0.5 : 0.0;
        vec2 rimAt = p - dir * d;
        vec2 across = vec2(-dir.y, dir.x) * reach * 0.7;
        seen = vec3(0.0);
        under = vec3(0.0);
        for (int i = 0; i < 3; i++) {
          float weight = i == 0 ? 0.25 : (i == 1 ? 0.35 : 0.4);
          float ahead = look * (0.4 + 0.3 * float(i));
          vec2 outAt = rimAt + dir * ahead;
          vec2 inAt = rimAt - dir * min(ahead, inside);
          seen += (lensAround(outAt, aroundR) * 0.4 + lensAround(outAt + across, aroundR) * 0.3 + lensAround(outAt - across, aroundR) * 0.3) * weight;
          under += (lensAround(inAt, aroundR) * 0.4 + lensAround(inAt + across, aroundR) * 0.3 + lensAround(inAt - across, aroundR) * 0.3) * weight;
        }
        vec3 lies = abs(under - 1.0);
        under = mix(vec3(1.0), under, smoothstep(0.08, 0.24, max(max(lies.r, lies.g), lies.b)));
        float seenMax = max(max(seen.r, seen.g), seen.b);
        bounce = mix(vec3(1.0), seen / max(seenMax, 0.001), smoothstep(0.08, 0.5, seenMax));
      }
    }
    if (light > 0.0 && !inInterior) {
      float f1 = clamp(1.0 - normalZ, 0.0, 1.0);
      float f2 = f1 * f1;
      float fresnel = f2 * f2 * f2;
      float ly = local.y / max(30.0 * unit, 0.001);
      float studio = right * right * exp(-ly * ly) * 0.9 + down * down * 0.2 + left * left * 0.55;
      vec3 rimColor = mix(vec3(1.0), bounce, down * 0.6);
      rimColor = mix(rimColor, bounce * 0.6, left * 0.85);
      glass.rgb += glass.a * rimColor * (rimLine * studio * 0.55 + fresnel * right * 0.02) * light;
    }
    if (detail.w > 0.0 && into < 1.0) {
      vec3 differs = (seen - under) * 1.8;
      float much = max(max(abs(differs.r), abs(differs.g)), abs(differs.b));
      vec3 hue = differs / max(much, 0.0001);
      float mirrorBand = (1.0 - into) * 0.7 * smoothstep(0.0, rimW * 1.8, -d);
      float mirror = min(max(rimLine, mirrorBand) * detail.w, 1.0) * min(much, 1.0);
      glass.rgb *= 1.0 - max(-hue, 0.0) * mirror * 0.65;
      glass.rgb += max(clamp(under + hue, 0.0, 1.0) * glass.a - glass.rgb, 0.0) * mirror;
    }
    if (light > 0.0 && !inInterior) {
      glass.rgb += glass.a * vec3(1.0, 0.92, 0.86) * smoothstep(0.72, 0.98, 1.0 - h) * down * 0.08 * light;
    }
    if (profile.x > 1.5 && profile.w > 0.0) {
      float toLight = abs(dir.x + dir.y);
      float along = max(-d, 0.0) / (1.22 * sqrt(max(1.0, toLight)));
      if (along < 1.0) {
        float clampedLight = min(1.0, toLight);
        glass.rgb = mix(glass.rgb, vec3(glass.a), profile.w *
            (clampedLight * sqrt(clampedLight)) * (1.0 - along * sqrt(along)));
      }
    }
    glass.rgb = clamp(glass.rgb, 0.0, glass.a);
    result = d < -aa ? glass : mix(base, glass, 1.0 - smoothstep(-aa, aa, d));
  }
  return result;
}

// The historical experiment retains its six-float ABI and fixed edge profile.
vec4 shadeLens(vec2 p, vec2 center, vec2 halfSize, vec4 corners,
               float bevel, float refract, float dispersion, float magnify,
               float sigma, float saturation, vec4 tint, float light,
               float unit, float devicePx, float curve, float bandScale,
               float frostMix, float taps) {
  return shadeLensProfile(p, center, halfSize, corners, bevel, refract, dispersion,
      magnify, sigma, saturation, tint, light, unit, devicePx, curve, bandScale,
      frostMix, taps, vec4(0.0,0.0,1.0,0.0), vec4(0.0,0.0,1.0,0.0), vec4(0.0));
}


void main() {
  vec2 size = lensSize();
  gUvOrigin = uSource.xy;
  gUvScale = uSource.zw / size;
  // The pinned engine's runtime-effect input follows the same orientation
  // for explicit images and backdrop filters, including Windows OpenGLES.
  // A backend-specific inversion needs an asymmetric pixel regression first.
  if (uOptions.y > 0.5) {
    gUvOrigin.y = 1.0 - gUvOrigin.y;
    gUvScale.y = -gUvScale.y;
  }
  vec2 p = vUv * size;
  if (uLogicalSize.x <= 0.0) p *= size / uInputSize;
  vec2 halfSize = size * 0.5;
  float unit = max(size.y / 120.0, 0.001);
  vec4 corners = min(uCorners, vec4(min(halfSize.x, halfSize.y)));
  float radius = min(min(corners.x, corners.y), min(corners.z, corners.w));
  float bevel = uOptics.w > 0.0 ? uOptics.w : max(2.0 * unit, min(50.4 * unit, radius * 1.2));
  vec4 profile = uProfile;
  if (profile.x > 1.5) {
    profile.y = profile.y > 0.0 ? min(profile.y, min(halfSize.x, halfSize.y))
        : min(0.3 * min(size.x, size.y), 36.0);
  }
  // The explicit image viewport can be downscaled: infer logical extent
  // from its normalized mapped region rather than assuming image DPR.
  // Live filters see only their supplied input region, not a wider viewport.
  vec2 viewport = size / max(uSource.zw * params.pViewport.zw, vec2(0.0001));
  vec4 environment = vec4(0.065 * uOptics.x * viewport, uEnvironment.zw);
  fragColor = shadeLensProfile(p, halfSize, halfSize, corners, bevel,
      44.0 * unit * uOptics.x, uOptics.y, uOptics.z, uLook.x,
      uLook.y, uTint, uLook.z, unit, 1.0 / max(uLook.w, 0.001),
      uTuning.x, uTuning.y, uTuning.z, uOptions.x, profile, uDetail, environment);
}
