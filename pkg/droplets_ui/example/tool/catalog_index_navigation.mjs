// The caller supplies only current, actionable AX nodes in the actual index
// viewport. A stale or ambiguous sample must restart the preflight.
export function createStableIndexTarget() {
  let samples = [];
  const edges = ['left', 'top', 'right', 'bottom'];
  return found => {
    if (found.length !== 1) {
      samples = [];
      return null;
    }
    const { node, rect } = found[0];
    const id = node.backendDOMNodeId;
    if (!id || !rect || !edges.every(k => Number.isFinite(rect[k])) ||
        rect.right <= rect.left || rect.bottom <= rect.top) {
      samples = [];
      return null;
    }
    const sample = { backendDOMNodeId: id, rect: { ...rect } };
    // Compare the full bracket, not only adjacent pairs: small cumulative
    // drift can otherwise look settled while the hit target is moving.
    if (!samples.every(s => s.backendDOMNodeId === id &&
        edges.every(k => Math.abs(s.rect[k] - rect[k]) < .25))) {
      samples = [];
    }
    samples.push(sample);
    if (samples.length < 3) return null;
    return { node, rect, samples: [...samples] };
  };
}

// Release web AX exposes the catalog app bar as StaticText/RootWebArea rather
// than role=banner. Keep readiness independent of that role representation.
export function catalogHeaderPresent(nodes) {
  return nodes.some(node =>
    String(node?.name ?? '').replace(/\s+/g, ' ').trim().toLowerCase() ===
      'component catalog' ||
    (node?.role === 'banner' &&
      String(node?.name ?? '').replace(/\s+/g, ' ').trim().toLowerCase()
        .startsWith('component catalog ')));
}
