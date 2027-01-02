// Strict React capture-readiness evidence for tool/compare_gallery.mjs.
//
// Shared glass surfaces set `data-glass-ready` on the host after the WebGL
// engine draws their first frame. Two components publish their own drawn
// marker instead: GlassSlideToConfirm and GlassLens set `data-glass-moving`
// from their `drawn()` callback. Accept that marker only when:
//   1. it is on a structurally identified host for one of those components, and
//   2. an in-host, visible 2D canvas contains nonzero rendered pixels.
// Missing markers, unknown moving hosts, and missing/blank/unreadable canvases
// fail closed as fallback.
//
// The six control demos (checkbox, switch, range-slider and their colour
// variants) use the separate src/components/liquid-glass/controls/glass
// runtime, which publishes no data-glass-* marker. It draws only through its
// shared WebGL2 context and copies the result into each control's own 2D
// canvas. Attest them through exact source-proven direct-child structure
// (host tag/slot/role/type, slider orientation/ancestors), visible finite
// geometry with the canvas horizontally centered on and covering its host,
// positive nonzero 2D raster pixels, webgl2 capability, and all visible
// canvases attested. Unknown/blank/unreadable canvases fail closed.
//
// WebGL capability is probed once per page and the temporary context is
// released immediately. Readiness polling is DOM-only: creating a temporary
// WebGL2 context on every poll hits Chromium's active-context limit (~16),
// loses the page's oldest engine context, and turns a real glass capture into
// the source fallback before the screenshot.

import { createHash } from 'node:crypto';
import * as fs from 'node:fs';
import { join } from 'node:path';

export const READINESS_MODULE_VERSION = 'gallery-readiness/3.0-carousel-attested';

export const REACT_READINESS_POLICY =
  `${READINESS_MODULE_VERSION}: ` +
  'Visible [data-glass-host] elements are ready when they carry [data-glass-ready], ' +
  'or only for source components whose drawn() callback publishes [data-glass-moving] ' +
  '(GlassSlideToConfirm, GlassLens) when the structural component host carries ' +
  '[data-glass-moving] and has a visible in-host 2D canvas with nonzero rendered pixels. ' +
  'Control-renderer demos with no host marker are ready only when every visible canvas is ' +
  'an exact source-proven direct-child control canvas (checkbox/switch/range-slider family, ' +
  'roles, orientation), has visible finite geometry correctly centered on and covering its ' +
  'host, has positive nonzero 2D raster pixels, and webgl2 is true; source GlassCarousel ' +
  'bent-glass canvases are attested only as direct children of a visible bent carousel frame ' +
  'with exact source structure and live WebGL2 program/viewport; unknown, blank, or unreadable ' +
  'canvases fail closed. WebGL capability is probed once per page; readiness polling is DOM-only.';

export function probeReactWebglInPage() {
  const canvas = document.createElement('canvas');
  const gl = canvas.getContext('webgl2');
  const debug = gl && gl.getExtension('WEBGL_debug_renderer_info');
  const renderer = gl && debug ? String(gl.getParameter(debug.UNMASKED_RENDERER_WEBGL)) : null;
  try {
    gl && gl.getExtension('WEBGL_lose_context')?.loseContext();
  } catch {
    // Releasing the temporary context is best-effort; it must never mask the result.
  }
  return { webgl2: !!gl, renderer };
}

export function collectReactReadinessHostsInPage() {
  const dpr = window.devicePixelRatio;
  const locale = Intl.DateTimeFormat().resolvedOptions().locale;
  const timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone;
  const round3 = value => Number.isFinite(value) ? Math.round(value * 1000) / 1000 : null;
  const styleVisible = style =>
    style.display !== 'none' && style.visibility !== 'hidden' &&
    Number(style.opacity) > 0;

  function renderedCanvasEvidence(canvas) {
    if (!(canvas.width > 0 && canvas.height > 0)) {
      return { readable: false, painted: false, paintedPixels: 0, maxAlpha: 0 };
    }
    let ctx = null;
    try {
      ctx = canvas.getContext('2d');
    } catch {
      ctx = null;
    }
    if (!ctx) return { readable: false, painted: false, paintedPixels: 0, maxAlpha: 0 };
    try {
      const data = ctx.getImageData(0, 0, canvas.width, canvas.height).data;
      let paintedPixels = 0;
      let maxAlpha = 0;
      for (let i = 3; i < data.length; i += 4) {
        if (data[i] !== 0) paintedPixels++;
        if (data[i] > maxAlpha) maxAlpha = data[i];
      }
      return {
        readable: true,
        painted: paintedPixels > 0 && maxAlpha > 0,
        paintedPixels,
        maxAlpha,
      };
    } catch {
      return { readable: false, painted: false, paintedPixels: 0, maxAlpha: 0 };
    }
  }

  function renderedCanvasEvidenceForHost(host) {
    const canvases = [...host.querySelectorAll('canvas')];
    for (const canvas of canvases) {
      const rect = canvas.getBoundingClientRect();
      if (canvas.width < 2 || canvas.height < 2 || rect.width < 2 || rect.height < 2) continue;
      if (!styleVisible(getComputedStyle(canvas))) continue;
      const evidence = renderedCanvasEvidence(canvas);
      if (evidence.painted) return { painted: true, paintedPixels: evidence.paintedPixels };
    }
    return { painted: false, paintedPixels: 0 };
  }

  function controlStructure(canvas) {
    const parent = canvas.parentElement;
    const slider = parent?.parentElement ?? null;
    const field = slider?.parentElement ?? null;
    const classes = typeof canvas.className === 'string'
      ? canvas.className.split(/\s+/).filter(Boolean)
      : [];
    return {
      canvasAriaHidden: canvas.getAttribute('aria-hidden') === 'true',
      canvasPointerEventsNone: classes.includes('pointer-events-none'),
      canvasAbsolute: classes.includes('absolute'),
      parentTag: parent?.tagName ?? null,
      parentSlot: parent?.getAttribute('data-slot') ?? null,
      parentRole: parent?.getAttribute('role') ?? null,
      parentType: parent?.getAttribute('type') ?? null,
      parentAriaChecked: parent?.hasAttribute('aria-checked') ?? false,
      parentOrientation: parent?.getAttribute('data-orientation') ?? null,
      parentHasSliderThumbInput: parent
        ? !!parent.querySelector('[data-slot="slider-thumb"] [role="slider"]')
        : false,
      sliderTag: slider?.tagName ?? null,
      sliderSlot: slider?.getAttribute('data-slot') ?? null,
      sliderRole: slider?.getAttribute('role') ?? null,
      sliderOrientation: slider?.getAttribute('data-orientation') ?? null,
      fieldTag: field?.tagName ?? null,
      fieldSlot: field?.getAttribute('data-slot') ?? null,
    };
  }

  function carouselStructure(canvas) {
    const frame = canvas.parentElement;
    const root = frame?.parentElement ?? null;
    const windowEl = frame?.querySelector(':scope > [data-glass-carousel-window]') ?? null;
    const classes = typeof canvas.className === 'string'
      ? canvas.className.split(/\s+/).filter(Boolean)
      : [];
    return {
      canvasCarouselGlass: canvas.hasAttribute('data-glass-carousel-glass'),
      canvasAriaHidden: canvas.getAttribute('aria-hidden') === 'true',
      canvasPointerEventsNone: classes.includes('pointer-events-none'),
      canvasAbsolute: classes.includes('absolute'),
      frameTag: frame?.tagName ?? null,
      frameHasMarker: frame?.hasAttribute('data-glass-carousel-frame') ?? false,
      frameBent: frame?.hasAttribute('data-glass-carousel-bent') ?? false,
      frameHasWindow: !!windowEl,
      windowTag: windowEl?.tagName ?? null,
      windowSlot: windowEl?.getAttribute('data-slot') ?? null,
      windowOrientation: windowEl?.getAttribute('data-orientation') ?? null,
      rootTag: root?.tagName ?? null,
      rootHasMarker: root?.hasAttribute('data-glass-carousel') ?? false,
      rootSlot: root?.getAttribute('data-slot') ?? null,
      rootRole: root?.getAttribute('role') ?? null,
      rootOrientation: root?.getAttribute('data-orientation') ?? null,
    };
  }

  function controlStructureMatches(structure) {
    if (!structure || structure.canvasAriaHidden !== true ||
        structure.canvasPointerEventsNone !== true || structure.canvasAbsolute !== true) {
      return null;
    }
    if (structure.parentTag === 'BUTTON' && structure.parentType === 'button' &&
        structure.parentAriaChecked === true && structure.parentSlot === 'checkbox' &&
        structure.parentRole === 'checkbox') {
      return 'checkbox';
    }
    if (structure.parentTag === 'BUTTON' && structure.parentType === 'button' &&
        structure.parentAriaChecked === true && structure.parentSlot === 'switch' &&
        structure.parentRole === 'switch') {
      return 'switch';
    }
    if (structure.parentTag === 'DIV' && structure.parentSlot === 'slider-track' &&
        structure.parentOrientation === 'horizontal' &&
        structure.parentHasSliderThumbInput === true &&
        structure.sliderTag === 'DIV' && structure.sliderSlot === 'slider' &&
        structure.sliderRole === 'group' && structure.sliderOrientation === 'horizontal' &&
        structure.fieldTag === 'DIV' && structure.fieldSlot === 'field') {
      return 'range-slider';
    }
    return null;
  }

  function carouselStructureMatches(structure) {
    if (!structure || structure.canvasCarouselGlass !== true ||
        structure.canvasAriaHidden !== true || structure.canvasPointerEventsNone !== true ||
        structure.canvasAbsolute !== true) {
      return false;
    }
    if (structure.frameTag !== 'DIV' || structure.frameHasMarker !== true ||
        structure.frameBent !== true || structure.frameHasWindow !== true) {
      return false;
    }
    if (structure.windowTag !== 'DIV' || structure.windowSlot !== 'carousel-viewport') return false;
    if (structure.rootTag !== 'DIV' || structure.rootHasMarker !== true ||
        structure.rootSlot !== 'carousel' || structure.rootRole !== 'region') return false;
    if (structure.rootOrientation !== 'horizontal' &&
        structure.rootOrientation !== 'vertical') return false;
    return structure.windowOrientation === structure.rootOrientation;
  }

  function carouselWebglEvidence(canvas) {
    if (!canvas.hasAttribute('data-glass-carousel-glass')) {
      return { measured: false, webglPresent: false, webgl2: false, contextLost: null,
        drawingBufferWidth: 0, drawingBufferHeight: 0, currentProgram: false,
        viewport: null, viewportValid: false };
    }
    let gl = null;
    try {
      gl = canvas.getContext('webgl2');
    } catch {
      gl = null;
    }
    if (!gl) {
      return { measured: true, webglPresent: false, webgl2: false, contextLost: null,
        drawingBufferWidth: 0, drawingBufferHeight: 0, currentProgram: false,
        viewport: null, viewportValid: false };
    }
    let contextLost = true;
    let currentProgram = false;
    let viewport = null;
    let viewportValid = false;
    try {
      contextLost = gl.isContextLost();
      if (!contextLost) {
        currentProgram = gl.getParameter(gl.CURRENT_PROGRAM) !== null;
        const vp = gl.getParameter(gl.VIEWPORT);
        if (vp && vp.length === 4) {
          viewport = [vp[0], vp[1], vp[2], vp[3]];
          viewportValid = viewport.every(Number.isFinite) && viewport[2] > 0 && viewport[3] > 0;
        }
      }
    } catch {
      // Leave fail-closed defaults.
    }
    return {
      measured: true,
      webglPresent: true,
      webgl2: true,
      contextLost,
      drawingBufferWidth: gl.drawingBufferWidth,
      drawingBufferHeight: gl.drawingBufferHeight,
      currentProgram,
      viewport,
      viewportValid,
    };
  }

  function standaloneCanvasDescriptor(canvas) {
    const rect = canvas.getBoundingClientRect();
    const parent = canvas.parentElement;
    const hostRect = parent?.getBoundingClientRect() ?? null;
    const hostStyle = parent ? getComputedStyle(parent) : null;
    const finite = [rect.left, rect.top, rect.width, rect.height,
      canvas.width, canvas.height].every(Number.isFinite) &&
      (!hostRect || [hostRect.left, hostRect.top, hostRect.width, hostRect.height].every(Number.isFinite));
    const hostVisible = !!hostRect && !!hostStyle && styleVisible(hostStyle) &&
      hostRect.width > 0 && hostRect.height > 0;
    const geometryFinite = finite && rect.width > 0 && rect.height > 0 &&
      canvas.width > 0 && canvas.height > 0 &&
      !!hostRect && hostRect.width > 0 && hostRect.height > 0;
    // CSS layout rounding tolerance (not a raster-pixel threshold): the source
    // canvas margins preserve the host's horizontal center and cover its box.
    const layoutTolerancePx = 0.5;
    let centered = false;
    let coversHost = false;
    let withinFrame = false;
    if (geometryFinite && hostVisible) {
      const canvasCenterX = rect.left + rect.width / 2;
      const hostCenterX = hostRect.left + hostRect.width / 2;
      centered = Math.abs(canvasCenterX - hostCenterX) <= layoutTolerancePx;
      coversHost = rect.left <= hostRect.left + layoutTolerancePx &&
        rect.right >= hostRect.right - layoutTolerancePx &&
        rect.top <= hostRect.top + layoutTolerancePx &&
        rect.bottom >= hostRect.bottom - layoutTolerancePx;
      withinFrame = rect.left >= hostRect.left - layoutTolerancePx &&
        rect.right <= hostRect.right + layoutTolerancePx &&
        rect.top >= hostRect.top - layoutTolerancePx &&
        rect.bottom <= hostRect.bottom + layoutTolerancePx;
    }
    const control = controlStructure(canvas);
    const carousel = carouselStructure(canvas);
    const controlFamily = controlStructureMatches(control);
    const carouselMatched = carouselStructureMatches(carousel);
    // Look up contexts only on exact source structure: never query WebGL2 on
    // unknown or 2D canvases, and never query 2D pixels on unknown canvases.
    const evidence = controlFamily
      ? renderedCanvasEvidence(canvas)
      : { readable: false, painted: false, paintedPixels: 0, maxAlpha: 0 };
    const webgl = carouselMatched && canvas.width > 0 && canvas.height > 0
      ? carouselWebglEvidence(canvas)
      : { measured: false, webglPresent: false, webgl2: false, contextLost: null,
          drawingBufferWidth: 0, drawingBufferHeight: 0, currentProgram: false,
          viewport: null, viewportValid: false };
    return {
      visible: true,
      structure: control,
      carousel,
      webgl,
      geometryFinite,
      hostVisible,
      centered,
      coversHost,
      withinFrame,
      readable: evidence.readable,
      painted: evidence.painted,
      paintedPixels: evidence.paintedPixels,
      maxAlpha: evidence.maxAlpha,
      backingWidth: canvas.width,
      backingHeight: canvas.height,
      cssWidth: round3(rect.width),
      cssHeight: round3(rect.height),
    };
  }

  const hosts = [...document.querySelectorAll('[data-glass-host]')].filter(el => {
    const r = el.getBoundingClientRect();
    return r.width >= 2 && r.height >= 2;
  }).map(el => {
    const genericReady = el.hasAttribute('data-glass-ready');
    const moving = el.hasAttribute('data-glass-moving');
    let component = null;
    if (moving && !genericReady) {
      if (el.querySelector('[data-glass-slide="thumb"]') &&
          el.querySelector('[data-glass-slide="track"]')) {
        component = 'glass-slide-to-confirm';
      } else if (el.querySelector('[data-glass-highlight]') &&
                 el.querySelector('[role="radio"], [role="tab"]')) {
        component = 'glass-lens';
      }
    }
    const evidence = moving && !genericReady && component
      ? renderedCanvasEvidenceForHost(el)
      : { painted: null, paintedPixels: 0 };
    return {
      genericReady,
      moving,
      component,
      canvasPainted: evidence.painted,
      paintedPixels: evidence.paintedPixels,
    };
  });

  let visibleCanvasCount = 0;
  const standaloneCanvases = [];
  for (const canvas of document.querySelectorAll('canvas')) {
    const rect = canvas.getBoundingClientRect();
    const style = getComputedStyle(canvas);
    const finite = [rect.left, rect.top, rect.width, rect.height].every(Number.isFinite);
    if (!finite || !styleVisible(style) || rect.width <= 0 || rect.height <= 0) continue;
    visibleCanvasCount++;
    const glassHost = canvas.closest('[data-glass-host]');
    let insideVisibleHost = false;
    if (glassHost) {
      const hostRect = glassHost.getBoundingClientRect();
      insideVisibleHost = hostRect.width >= 2 && hostRect.height >= 2;
    }
    if (insideVisibleHost) continue;
    standaloneCanvases.push(standaloneCanvasDescriptor(canvas));
  }

  return {
    dpr,
    locale,
    timeZone,
    hosts,
    standaloneCanvases,
    visibleCanvasCount,
    fallbackCount: document.querySelectorAll('[data-glass-fallback]').length,
    canvasCount: document.querySelectorAll('canvas').length,
  };
}

export function componentDrawnMarkerAccepted(host) {
  if (!host || host.genericReady === true || host.moving !== true) return false;
  const knownComponent =
    host.component === 'glass-slide-to-confirm' || host.component === 'glass-lens';
  return knownComponent && host.canvasPainted === true;
}

export function summarizeReactHosts(hosts = []) {
  let genericReadyCount = 0;
  let componentDrawnReadyCount = 0;
  let movingCount = 0;
  let rejectedMovingCount = 0;
  let renderedCanvasEvidenceCount = 0;
  for (const host of hosts) {
    if (host?.moving === true) movingCount++;
    if (host?.genericReady === true) {
      genericReadyCount++;
      continue;
    }
    if (componentDrawnMarkerAccepted(host)) {
      componentDrawnReadyCount++;
      renderedCanvasEvidenceCount++;
      continue;
    }
    if (host?.moving === true) rejectedMovingCount++;
  }
  const readyCount = genericReadyCount + componentDrawnReadyCount;
  let readyMarker = null;
  if (readyCount > 0) {
    if (componentDrawnReadyCount === 0) readyMarker = 'data-glass-ready';
    else if (genericReadyCount === 0) readyMarker = 'data-glass-moving+rendered-canvas';
    else readyMarker = 'mixed-data-glass-ready+data-glass-moving+rendered-canvas';
  }
  return {
    hostCount: hosts.length,
    readyCount,
    unreadyCount: hosts.length - readyCount,
    genericReadyCount,
    componentDrawnReadyCount,
    movingCount,
    rejectedMovingCount,
    renderedCanvasEvidenceCount,
    readyMarker,
  };
}

export function controlCanvasFamilyFromStructure(structure) {
  if (!structure || structure.canvasAriaHidden !== true ||
      structure.canvasPointerEventsNone !== true || structure.canvasAbsolute !== true) {
    return null;
  }
  if (structure.parentTag === 'BUTTON' && structure.parentType === 'button' &&
      structure.parentAriaChecked === true && structure.parentSlot === 'checkbox' &&
      structure.parentRole === 'checkbox') {
    return 'checkbox';
  }
  if (structure.parentTag === 'BUTTON' && structure.parentType === 'button' &&
      structure.parentAriaChecked === true && structure.parentSlot === 'switch' &&
      structure.parentRole === 'switch') {
    return 'switch';
  }
  if (structure.parentTag === 'DIV' && structure.parentSlot === 'slider-track' &&
      structure.parentOrientation === 'horizontal' &&
      structure.parentHasSliderThumbInput === true &&
      structure.sliderTag === 'DIV' && structure.sliderSlot === 'slider' &&
      structure.sliderRole === 'group' && structure.sliderOrientation === 'horizontal' &&
      structure.fieldTag === 'DIV' && structure.fieldSlot === 'field') {
    return 'range-slider';
  }
  return null;
}

export function controlCanvasEvidenceAccepted(canvas) {
  if (!canvas || canvas.visible !== true) return false;
  if (!controlCanvasFamilyFromStructure(canvas.structure)) return false;
  if (canvas.geometryFinite !== true || canvas.hostVisible !== true) return false;
  if (canvas.centered !== true || canvas.coversHost !== true) return false;
  if (!(canvas.backingWidth > 0 && canvas.backingHeight > 0)) return false;
  if (canvas.readable !== true || canvas.painted !== true) return false;
  return canvas.paintedPixels > 0 && canvas.maxAlpha > 0;
}

export function carouselGlassStructureValid(structure) {
  if (!structure ||
      structure.canvasCarouselGlass !== true ||
      structure.canvasAriaHidden !== true ||
      structure.canvasPointerEventsNone !== true ||
      structure.canvasAbsolute !== true) {
    return false;
  }
  if (structure.frameTag !== 'DIV' || structure.frameHasMarker !== true ||
      structure.frameBent !== true || structure.frameHasWindow !== true) {
    return false;
  }
  if (structure.windowTag !== 'DIV' || structure.windowSlot !== 'carousel-viewport') return false;
  if (structure.rootTag !== 'DIV' || structure.rootHasMarker !== true ||
      structure.rootSlot !== 'carousel' || structure.rootRole !== 'region') return false;
  if (structure.rootOrientation !== 'horizontal' &&
      structure.rootOrientation !== 'vertical') return false;
  return structure.windowOrientation === structure.rootOrientation;
}

export function carouselCanvasEvidenceAccepted(canvas) {
  if (!canvas || canvas.visible !== true) return false;
  if (!carouselGlassStructureValid(canvas.carousel)) return false;
  if (canvas.geometryFinite !== true || canvas.hostVisible !== true ||
      canvas.withinFrame !== true) return false;
  if (!(canvas.backingWidth > 0 && canvas.backingHeight > 0)) return false;
  const webgl = canvas.webgl;
  if (!webgl || webgl.measured !== true || webgl.webglPresent !== true ||
      webgl.webgl2 !== true || webgl.contextLost !== false) return false;
  if (!(webgl.drawingBufferWidth > 0 && webgl.drawingBufferHeight > 0)) return false;
  if (webgl.drawingBufferWidth !== canvas.backingWidth ||
      webgl.drawingBufferHeight !== canvas.backingHeight) return false;
  if (webgl.currentProgram !== true || webgl.viewportValid !== true) return false;
  if (!Array.isArray(webgl.viewport) || webgl.viewport.length !== 4) return false;
  return webgl.viewport[0] === 0 && webgl.viewport[1] === 0 &&
    webgl.viewport[2] === webgl.drawingBufferWidth &&
    webgl.viewport[3] === webgl.drawingBufferHeight;
}

export function summarizeCarouselCanvases(canvases = []) {
  const visible = canvases.filter(canvas => canvas?.visible !== false);
  const rejectCounts = { structureInvalid: 0, geometryInvalid: 0, webglMissing: 0, contextLost: 0, programInvalid: 0 };
  let attestedCount = 0;
  let unattestedCount = 0;
  for (const canvas of visible) {
    if (carouselCanvasEvidenceAccepted(canvas)) {
      attestedCount++;
      continue;
    }
    unattestedCount++;
    if (!carouselGlassStructureValid(canvas?.carousel)) rejectCounts.structureInvalid++;
    else if (canvas?.geometryFinite !== true || canvas?.hostVisible !== true ||
             canvas?.withinFrame !== true || !(canvas?.backingWidth > 0) ||
             !(canvas?.backingHeight > 0)) {
      rejectCounts.geometryInvalid++;
    } else if (!canvas?.webgl || canvas.webgl.measured !== true ||
               canvas.webgl.webglPresent !== true || canvas.webgl.webgl2 !== true) {
      rejectCounts.webglMissing++;
    } else if (canvas.webgl.contextLost !== false) rejectCounts.contextLost++;
    else rejectCounts.programInvalid++;
  }
  return {
    total: visible.length,
    attestedCount,
    unattestedCount,
    allAttested: visible.length > 0 && unattestedCount === 0,
    rejectCounts,
  };
}

export function summarizeControlCanvases(canvases = []) {
  const visible = canvases.filter(canvas => canvas?.visible !== false);
  const familyCounts = { checkbox: 0, switch: 0, 'range-slider': 0 };
  const rejectCounts = { unknownFamily: 0, geometryInvalid: 0, blank: 0, unreadable: 0 };
  let attestedCount = 0;
  let unattestedCount = 0;
  for (const canvas of visible) {
    const family = controlCanvasFamilyFromStructure(canvas?.structure);
    if (family) familyCounts[family]++;
    if (controlCanvasEvidenceAccepted(canvas)) {
      attestedCount++;
      continue;
    }
    unattestedCount++;
    if (!family) rejectCounts.unknownFamily++;
    else if (canvas?.readable !== true) rejectCounts.unreadable++;
    else if (canvas?.painted !== true || !(canvas.paintedPixels > 0) || !(canvas.maxAlpha > 0)) {
      rejectCounts.blank++;
    } else rejectCounts.geometryInvalid++;
  }
  const knownFamilyCount = familyCounts.checkbox + familyCounts.switch + familyCounts['range-slider'];
  return {
    total: visible.length,
    attestedCount,
    unattestedCount,
    knownFamilyCount,
    familyCounts,
    rejectCounts,
    allAttested: visible.length > 0 && unattestedCount === 0,
  };
}

function splitStandaloneCanvases(canvases = []) {
  const visible = canvases.filter(canvas => canvas?.visible !== false);
  const carouselCandidates = visible.filter(canvas =>
    carouselGlassStructureValid(canvas?.carousel));
  const otherStandalone = visible.filter(canvas =>
    !carouselGlassStructureValid(canvas?.carousel));
  return { visible, carouselCandidates, otherStandalone };
}

export function makeReactReadinessRecord(capabilities, pageState, summary = summarizeReactHosts(pageState?.hosts ?? [])) {
  const hostCount = summary.hostCount;
  const readyCount = summary.readyCount;
  const unreadyCount = hostCount - readyCount;
  const { visible: standaloneVisible, carouselCandidates, otherStandalone } =
    splitStandaloneCanvases(pageState?.standaloneCanvases ?? []);
  const control = summarizeControlCanvases(otherStandalone);
  const carousel = summarizeCarouselCanvases(carouselCandidates);
  const standaloneCount = standaloneVisible.length;
  const standaloneUnattestedCount = control.unattestedCount + carousel.unattestedCount;
  const allStandaloneAttested = standaloneCount > 0 && standaloneUnattestedCount === 0;
  const webgl2 = capabilities?.webgl2 === true;
  let status;
  if (hostCount > 0) {
    if (unreadyCount > 0 ||
        (standaloneCount > 0 && (!allStandaloneAttested || !webgl2))) {
      status = 'fallback';
    } else {
      status = 'ready';
    }
  } else if (standaloneCount > 0) {
    if (allStandaloneAttested) status = webgl2 ? 'ready' : 'fallback';
    else status = (control.knownFamilyCount > 0 || carousel.total > 0)
      ? 'fallback' : 'canvas-without-host-marker';
  } else {
    status = (pageState?.canvasCount ?? 0) > 0 ? 'canvas-without-host-marker' : 'no-glass-host';
  }
  const controlReady = control.total > 0 && control.unattestedCount === 0;
  const carouselReady = carousel.total > 0 && carousel.allAttested;
  let readyMarker = summary.readyMarker;
  if (status === 'ready' && (controlReady || carouselReady)) {
    const extras = [];
    if (controlReady) extras.push('control-canvas+rendered-canvas');
    if (carouselReady) extras.push('carousel-glass-webgl');
    if (hostCount === 0) readyMarker = extras.join('+');
    else if (summary.readyMarker === 'data-glass-ready') {
      readyMarker = 'mixed-data-glass-ready+' + extras.join('+');
    } else if (summary.readyMarker === 'data-glass-moving+rendered-canvas') {
      readyMarker = 'mixed-data-glass-moving+' + extras.join('+');
    } else {
      readyMarker = 'mixed-data-glass-ready+data-glass-moving+' + extras.join('+');
    }
  }
  if (status !== 'ready') readyMarker = null;
  const shaderReadiness = status === 'ready' ? readyMarker : status;
  let controlCanvasStatus = 'none';
  if (control.total > 0) {
    if (control.allAttested) controlCanvasStatus = webgl2 ? 'attested' : 'webgl2-unavailable';
    else if (control.rejectCounts.unknownFamily > 0) controlCanvasStatus = 'unattested';
    else if (control.rejectCounts.unreadable > 0) controlCanvasStatus = 'unreadable';
    else if (control.rejectCounts.blank > 0) controlCanvasStatus = 'blank';
    else controlCanvasStatus = 'geometry-invalid';
  }
  let carouselGlassStatus = 'none';
  if (carousel.total > 0) {
    if (carousel.allAttested) carouselGlassStatus = 'attested';
    else if (carousel.rejectCounts.structureInvalid > 0) carouselGlassStatus = 'structure-invalid';
    else if (carousel.rejectCounts.geometryInvalid > 0) carouselGlassStatus = 'geometry-invalid';
    else if (carousel.rejectCounts.webglMissing > 0) carouselGlassStatus = 'webgl-missing';
    else if (carousel.rejectCounts.contextLost > 0) carouselGlassStatus = 'context-lost';
    else carouselGlassStatus = 'program-invalid';
  }
  const controlEvidence = otherStandalone.map(canvas => {
    const family = controlCanvasFamilyFromStructure(canvas?.structure);
    return {
      family,
      attested: controlCanvasEvidenceAccepted(canvas),
      backingWidth: canvas?.backingWidth ?? 0,
      backingHeight: canvas?.backingHeight ?? 0,
      cssWidth: canvas?.cssWidth ?? null,
      cssHeight: canvas?.cssHeight ?? null,
      paintedPixels: canvas?.paintedPixels ?? 0,
      maxAlpha: canvas?.maxAlpha ?? 0,
      readable: canvas?.readable === true,
      painted: canvas?.painted === true,
      geometryFinite: canvas?.geometryFinite === true,
      hostVisible: canvas?.hostVisible === true,
      centered: canvas?.centered === true,
      coversHost: canvas?.coversHost === true,
    };
  });
  const carouselEvidence = carouselCandidates.map(canvas => ({
    attested: carouselCanvasEvidenceAccepted(canvas),
    backingWidth: canvas?.backingWidth ?? 0,
    backingHeight: canvas?.backingHeight ?? 0,
    cssWidth: canvas?.cssWidth ?? null,
    cssHeight: canvas?.cssHeight ?? null,
    geometryFinite: canvas?.geometryFinite === true,
    hostVisible: canvas?.hostVisible === true,
    withinFrame: canvas?.withinFrame === true,
    frameBent: canvas?.carousel?.frameBent === true,
    rootOrientation: canvas?.carousel?.rootOrientation ?? null,
    webglPresent: canvas?.webgl?.webglPresent === true,
    webgl2: canvas?.webgl?.webgl2 === true,
    contextLost: canvas?.webgl?.contextLost ?? null,
    drawingBufferWidth: canvas?.webgl?.drawingBufferWidth ?? 0,
    drawingBufferHeight: canvas?.webgl?.drawingBufferHeight ?? 0,
    currentProgram: canvas?.webgl?.currentProgram === true,
    viewport: canvas?.webgl?.viewport ?? null,
    viewportValid: canvas?.webgl?.viewportValid === true,
  }));
  const renderer = capabilities?.renderer ?? null;
  return {
    rendererKind: 'react',
    readinessModuleVersion: READINESS_MODULE_VERSION,
    status,
    fallback: status === 'fallback',
    shaderReadiness,
    webgl2,
    renderer,
    isSwiftShader: renderer ? /swiftshader/i.test(renderer) : null,
    dpr: pageState?.dpr ?? null,
    locale: pageState?.locale ?? null,
    timeZone: pageState?.timeZone ?? null,
    hostCount,
    readyCount,
    unreadyCount,
    fallbackCount: pageState?.fallbackCount ?? 0,
    canvasCount: pageState?.canvasCount ?? 0,
    visibleCanvasCount: pageState?.visibleCanvasCount ?? control.total,
    genericReadyCount: summary.genericReadyCount,
    componentDrawnReadyCount: summary.componentDrawnReadyCount,
    movingMarkerCount: summary.movingCount,
    rejectedMovingMarkerCount: summary.rejectedMovingCount,
    renderedCanvasEvidenceCount: summary.renderedCanvasEvidenceCount,
    readyMarker,
    controlCanvasCount: control.total,
    controlCanvasAttestedCount: control.attestedCount,
    controlCanvasUnattestedCount: control.unattestedCount,
    controlCanvasKnownFamilyCount: control.knownFamilyCount,
    controlCanvasFamilies: control.familyCounts,
    controlCanvasRejected: control.rejectCounts,
    controlCanvasStatus,
    controlCanvasEvidence: controlEvidence,
    standaloneCanvasCount: standaloneCount,
    standaloneCanvasAttestedCount: control.attestedCount + carousel.attestedCount,
    standaloneCanvasUnattestedCount: standaloneUnattestedCount,
    carouselGlassCanvasCount: carousel.total,
    carouselGlassAttestedCount: carousel.attestedCount,
    carouselGlassUnattestedCount: carousel.unattestedCount,
    carouselGlassStatus,
    carouselGlassRejected: carousel.rejectCounts,
    carouselGlassEvidence: carouselEvidence,
  };
}

export async function waitForReactReadiness(page, timeoutMs, options = {}) {
  const now = options.now ?? (() => Date.now());
  const sleep = options.sleep ?? (ms => page.waitForTimeout(ms));
  const capabilities = options.capabilities ??
    await page.evaluate(probeReactWebglInPage);
  let pageState = await page.evaluate(collectReactReadinessHostsInPage);
  let summary = summarizeReactHosts(pageState.hosts);
  let partitions = splitStandaloneCanvases(pageState.standaloneCanvases ?? []);
  let control = summarizeControlCanvases(partitions.otherStandalone);
  let carousel = summarizeCarouselCanvases(partitions.carouselCandidates);
  const deadline = now() + timeoutMs;
  const pending = () =>
    (summary.hostCount > 0 && summary.unreadyCount > 0) ||
    (capabilities?.webgl2 === true &&
      ((control.knownFamilyCount > 0 && control.unattestedCount > 0) ||
       carousel.unattestedCount > 0));
  while (pending() && now() < deadline) {
    await sleep(100);
    pageState = await page.evaluate(collectReactReadinessHostsInPage);
    summary = summarizeReactHosts(pageState.hosts);
    partitions = splitStandaloneCanvases(pageState.standaloneCanvases ?? []);
    control = summarizeControlCanvases(partitions.otherStandalone);
    carousel = summarizeCarouselCanvases(partitions.carouselCandidates);
  }
  return makeReactReadinessRecord(capabilities, pageState, summary);
}

function sha256Hex(bytes) {
  return createHash('sha256').update(bytes).digest('hex');
}

// Canonical JSON (sorted keys, no whitespace) so a Python validator can
// recompute the same digest with json.dumps(obj, sort_keys=True, separators=(',', ':')).
function canonicalJson(value) {
  if (Array.isArray(value)) return '[' + value.map(canonicalJson).join(',') + ']';
  if (value && typeof value === 'object') {
    return '{' + Object.keys(value).sort().map(key =>
      JSON.stringify(key) + ':' + canonicalJson(value[key])).join(',') + '}';
  }
  return JSON.stringify(value);
}

export function buildReadinessCaptureBinding({ captured, imagesDir, meta }) {
  const artifacts = {};
  for (const id of [...captured].sort()) {
    for (const side of ['r', 'f']) {
      const name = `${id}-${side}.png`;
      const file = join(imagesDir, name);
      if (!fs.existsSync(file)) {
        throw Error(`Missing captured PNG for readiness binding: ${name}`);
      }
      artifacts[name] = sha256Hex(fs.readFileSync(file));
    }
  }
  const artifactsSha256 = sha256Hex(canonicalJson(artifacts));
  const binding = {
    schema: 'gallery-readiness-capture-binding/1',
    pin: meta.pin,
    theme: meta.theme,
    viewport: meta.viewport,
    dpr: meta.dpr,
    hover: meta.hover,
    warmupMs: meta.warmupMs,
    extraWarmupMs: meta.extraWarmupMs,
    clockStepMs: meta.clockStepMs,
    traceIntervalMs: meta.traceIntervalMs,
    strictReadiness: meta.strictReadiness,
    readyTimeoutMs: meta.readyTimeoutMs,
    sourceIndexSha256: meta.sourceIndexSha256,
    flutterMainSha256: meta.flutterMainSha256,
    driverSha256: meta.driverSha256,
    readinessDriverSha256: meta.readinessDriverSha256,
    motionDriverSha256: meta.motionDriverSha256,
    readinessPolicy: meta.readinessPolicy,
    artifacts,
    artifactsSha256,
  };
  binding.bindingSha256 = sha256Hex(canonicalJson(binding));
  return binding;
}
