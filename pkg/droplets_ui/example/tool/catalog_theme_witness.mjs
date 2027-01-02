// Bounded theme-render witness for the real catalog theme-cycle action.
// The action is issued once by the caller; this helper only observes the
// actual AX theme state and a bounded sequence of freshly captured frames.
// It never clicks again, changes clocks, or accepts a stale frame.

export const THEME_WITNESS_VERSION = 'catalog-theme-witness/1';
export const THEME_LABEL = 'Cycle light, dark and system theme';
export const THEME_LUMINANCE_DELTA = 64;
export const THEME_LIGHT_LUMINANCE_FLOOR = 128;
export const THEME_WITNESS_TIMEOUT_MS = 8000;
export const THEME_WITNESS_INTERVAL_MS = 100;

export function luminance(rgb) {
  if (!Array.isArray(rgb) || rgb.length < 3 || !rgb.slice(0, 3).every(Number.isFinite)) {
    return null;
  }
  return 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2];
}

export function themeStateFromAxNodes(nodes) {
  const buttons = (nodes ?? []).filter(node =>
    node?.role === 'button' &&
    typeof node.name === 'string' &&
    node.name.toLowerCase().includes(THEME_LABEL.toLowerCase()));
  if (buttons.length !== 1) return null;
  const match = buttons[0].name.match(/current\s+(light|dark)\b/i);
  return match ? match[1].toLowerCase() : null;
}

export function decideThemeWitness({
  expectedTheme,
  axTheme,
  frame,
  baselineLuminance = null,
  threshold = THEME_LUMINANCE_DELTA,
  clicked = false,
} = {}) {
  if (!clicked) return { accepted: false, reason: 'before-click' };
  if (!['light', 'dark'].includes(expectedTheme)) {
    return { accepted: false, reason: 'invalid-expected-theme' };
  }
  if (!axTheme) return { accepted: false, reason: 'missing-ax-theme' };
  if (axTheme !== expectedTheme) {
    return { accepted: false, reason: 'wrong-ax-theme', axTheme };
  }
  if (!frame || !Array.isArray(frame.cornerRgb) ||
      frame.cornerRgb.length < 3 || !frame.cornerRgb.slice(0, 3).every(Number.isFinite)) {
    return { accepted: false, reason: 'missing-frame' };
  }
  const frameLuminance = luminance(frame.cornerRgb);
  const delta = Number.isFinite(baselineLuminance)
    ? baselineLuminance - frameLuminance : null;
  if (expectedTheme === 'dark') {
    if (!Number.isFinite(baselineLuminance)) {
      return { accepted: false, reason: 'missing-light-baseline', luminance: frameLuminance };
    }
    if (delta < threshold) {
      return {
        accepted: false,
        reason: 'stale-dark-frame',
        luminance: frameLuminance,
        delta,
      };
    }
  } else if (frameLuminance < THEME_LIGHT_LUMINANCE_FLOOR) {
    return {
      accepted: false,
      reason: 'stale-light-frame',
      luminance: frameLuminance,
      delta,
    };
  }
  return {
    accepted: true,
    reason: 'fresh',
    luminance: frameLuminance,
    delta,
  };
}

export async function waitForThemeWitness({
  expectedTheme,
  baselineLuminance = null,
  threshold = THEME_LUMINANCE_DELTA,
  clicked = false,
  observeAx,
  captureFrame,
  timeoutMs = THEME_WITNESS_TIMEOUT_MS,
  intervalMs = THEME_WITNESS_INTERVAL_MS,
  now = () => Date.now(),
  sleep = ms => new Promise(resolve => setTimeout(resolve, ms)),
  onAttempt = null,
} = {}) {
  if (!clicked) throw Error('Theme witness requires an actual click before observation');
  if (typeof observeAx !== 'function' || typeof captureFrame !== 'function') {
    throw Error('Theme witness requires observeAx and captureFrame callbacks');
  }
  if (!Number.isFinite(timeoutMs) || timeoutMs < 0) throw Error('Invalid theme witness timeout');
  if (!Number.isFinite(intervalMs) || intervalMs < 0) throw Error('Invalid theme witness interval');
  const start = now();
  const deadline = start + timeoutMs;
  const axThemes = [];
  const frames = [];
  let attempts = 0;
  let lastDecision = null;
  while (true) {
    attempts++;
    const attemptHostStart = now();
    let axTheme = null;
    let axError = null;
    try {
      axTheme = themeStateFromAxNodes(await observeAx());
    } catch (error) {
      axError = String(error);
    }
    axThemes.push(axTheme);
    let frame = null;
    let captureError = null;
    if (axTheme === expectedTheme) {
      try {
        frame = await captureFrame({ attempt: attempts, expectedTheme });
      } catch (error) {
        captureError = String(error);
      }
    }
    const decision = decideThemeWitness({
      expectedTheme, axTheme, frame, baselineLuminance, threshold, clicked: true,
    });
    lastDecision = decision;
    const frameRecord = frame ? {
      attempt: attempts,
      axTheme,
      sha256: frame.sha256 ?? null,
      sampledRgbSha256: frame.sampledRgbSha256 ?? null,
      cornerRgb: frame.cornerRgb ?? null,
      luminance: Number.isFinite(decision.luminance) ? decision.luminance : null,
      delta: Number.isFinite(decision.delta) ? decision.delta : null,
      before: frame.before ?? null,
      after: frame.after ?? null,
      hostMs: now() - attemptHostStart,
    } : null;
    if (frameRecord) frames.push(frameRecord);
    const observation = {
      attempts,
      expectedTheme,
      axTheme,
      frame: frameRecord,
      decision,
      captureError,
      axError,
      elapsedMs: now() - start,
    };
    if (typeof onAttempt === 'function') await onAttempt(observation);
    if (decision.accepted) {
      return {
        expectedTheme,
        attempts,
        axThemes,
        frames,
        decision,
        lastDecision,
        elapsedMs: now() - start,
        clickedAtMs: start,
      };
    }
    const remaining = deadline - now();
    if (remaining <= 0) {
      throw Error(`Theme witness timeout after ${attempts} attempt(s) for ${expectedTheme}: ` +
        JSON.stringify({ expectedTheme, attempts, axThemes, lastDecision, lastFrame: frames.at(-1) ?? null }));
    }
    await sleep(Math.min(intervalMs, remaining));
  }
}
