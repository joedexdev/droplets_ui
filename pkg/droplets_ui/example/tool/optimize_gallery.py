"""Prepare a fresh dual-backend Gallery release before browser verification.

Run from example after flutter build web --wasm --no-web-resources-cdn.
Only the generated web directory changes. Native fonts stay intact.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import shutil

from check_font_coverage import SOURCE_ROOTS, check

# Full Geist faces retain ligature shaping and text input coverage. Only
# heading and symbol fallback faces have a finite, catalog-owned repertoire.
SUBSETS = {'CalSans.ttf', 'NotoSansSymbols.ttf', 'NotoSansSymbols2.ttf'}
BOOT = '<script src="flutter_bootstrap.js" async></script>'
LANDING_SHADERS = (
    'page_gather', 'page_sweep', 'page_sweep_prepare', 'surface_edge_frost',
    'button_shadow', 'surface_edge_clear_press', 'surface_edge_clear',
    'prefilter_gamma', 'surface_edge_frost_prefiltered',
)
FONT_HEADER_TIMEOUT_MS = 6000
FONT_STALL_TIMEOUT_MS = 4000
FONT_RETRY_DELAYS_MS = (150, 300)
FONT_SAFETY_RESTORE_MS = 60000


def font_retry_script(
    assets,
    font_urls,
    *,
    header_timeout_ms=FONT_HEADER_TIMEOUT_MS,
    stall_timeout_ms=FONT_STALL_TIMEOUT_MS,
    retry_delays_ms=FONT_RETRY_DELAYS_MS,
    safety_restore_ms=FONT_SAFETY_RESTORE_MS,
):
    """Run before Flutter caches fetch. Guard just the first GET of each startup font."""
    config = json.dumps({
        'base': assets, 'fonts': list(font_urls), 'headers': header_timeout_ms,
        'stall': stall_timeout_ms, 'delays': retry_delays_ms, 'restore': safety_restore_ms,
    }).replace('<', r'\u003c')
    return """<script>
  (() => {
    const config = """ + config + """;
    const orig = window.fetch;
    if (!orig || !window.AbortController || !window.ReadableStream) return;
    const remaining = new Set(config.fonts.map(u => new URL(config.base + u, document.baseURI).href));

    function restore() {
      remaining.clear();
      if (window.fetch === wrapped) window.fetch = orig;
      removeEventListener('flutter-first-frame', restore);
      clearTimeout(safetyTimer);
    }

    // A reused preload can outlive the AbortController of the consuming
    // fetch. Bound the wait as well as asking the browser to cancel it.
    function waitFor(promise, signal) {
      return new Promise((resolve, reject) => {
        const abort = () => reject(signal.reason || new DOMException('Aborted', 'AbortError'));
        signal.addEventListener('abort', abort, { once: true });
        promise.then(resolve, reject).finally(() => signal.removeEventListener('abort', abort));
        if (signal.aborted) abort();
      });
    }

    async function load(ctx, input, init, caller) {
      for (let attempt = 0; ; attempt++) {
        const controller = new AbortController();
        const { signal } = controller;
        const cancel = () => controller.abort(caller.reason);
        const timeout = () => controller.abort(new DOMException('Font stalled', 'TimeoutError'));
        let timer, reader;
        try {
          if (caller?.aborted) cancel();
          caller?.addEventListener('abort', cancel, { once: true });
          if (attempt) {
            await waitFor(new Promise(r => setTimeout(r, config.delays[attempt - 1])), signal);
          }
          // Leave normal preload and cache reuse intact on the first try.
          const options = { ...init, signal, ...(attempt ? { cache: 'reload' } : {}) };
          // A link that is slow on every request needs a longer idle window on retry.
          const scale = 2 ** attempt;
          timer = setTimeout(timeout, config.headers * scale);
          const res = await waitFor(orig.call(ctx, input, options), signal);
          if (!res.ok || !res.body) return res;
          reader = res.body.getReader();
          const chunks = [];
          const progress = () => {
            clearTimeout(timer);
            timer = setTimeout(timeout, config.stall * scale);
          };
          progress();
          for (;;) {
            const { done, value } = await waitFor(reader.read(), signal);
            if (done) break;
            if (value.byteLength) {
              chunks.push(value);
              progress();
            }
          }
          // Flutter consumes the entire font. Only hand it a complete body.
          const headers = new Headers(res.headers);
          headers.delete('content-encoding');
          headers.delete('content-length');
          return new Response(new Blob(chunks), { status: res.status, statusText: res.statusText, headers });
        } catch (error) {
          reader?.cancel().catch(() => {});
          if (caller?.aborted || attempt >= config.delays.length) throw error;
        } finally {
          clearTimeout(timer);
          caller?.removeEventListener('abort', cancel);
        }
      }
    }

    function wrapped(input, init) {
      const request = input instanceof Request ? input : null;
      const method = init?.method ?? request?.method ?? 'GET';
      if (remaining.size && typeof method === 'string' && method.toUpperCase() === 'GET' &&
          (request || typeof input === 'string' || input instanceof URL)) {
        let href;
        try { href = new URL(request?.url ?? input, document.baseURI).href; }
        catch { return orig.call(this, input, init); }
        if (remaining.has(href)) {
          remaining.delete(href);
          if (!remaining.size) restore();
          return load(this, input, init, init?.signal ?? request?.signal);
        }
      }
      return orig.call(this, input, init);
    }

    const safetyTimer = setTimeout(restore, config.restore);
    addEventListener('flutter-first-frame', restore, { once: true });
    window.fetch = wrapped;
  })();
</script>"""


def repertoire(roots):
    points = set(range(32, 0x180)) | set(range(0x2000, 0x2070))
    for root in roots:
        if not root.is_dir():
            raise ValueError(f'Missing source directory {root}')
        for f in root.rglob('*.dart'):
            text = f.read_text(encoding='utf-8')
            points.update(map(ord, text))
            # Include escaped characters as well as their source spelling.
            for short, long in re.findall(r'\\u(?:([a-fA-F0-9]{4})|\{([a-fA-F0-9]{1,6})\})', text):
                points.add(int(short or long, 16))
    return points


def subset_bytes(path, points):
    from fontTools import subset
    from fontTools.ttLib import TTFont

    font = TTFont(path, recalcTimestamp=False)
    expected = set(font.getBestCmap()) & points
    options = subset.Options()
    options.name_IDs = ['*']
    options.name_languages = ['*']
    options.layout_features = ['*']
    sub = subset.Subsetter(options=options)
    sub.populate(unicodes=expected)
    sub.subset(font)
    data = io.BytesIO()
    font.save(data)
    data.seek(0)
    if not expected <= set(TTFont(data).getBestCmap()):
        raise ValueError(f'Dropped required glyphs from {path.name}')
    return data.getvalue()


def version_tree(web, name):
    # Hash paths as well as file contents. A shader update must invalidate
    # assets without also expiring an unchanged Flutter engine.
    root = web / name
    digest = hashlib.sha256()
    for path in sorted(root.rglob('*')):
        if path.is_symlink():
            raise ValueError(f'Unexpected symlink {path}')
        if path.is_file():
            digest.update(path.relative_to(web).as_posix().encode() + bytes(1))
            digest.update(hashlib.sha256(path.read_bytes()).digest())
    base = 'v/' + digest.hexdigest()[:24] + '/'
    # Keep a portable directory for static servers and the smoke runner.
    # The release packager deduplicates the two paths using archive links.
    shutil.copytree(root, web / base / name)
    return base


def prepare(web, roots=SOURCE_ROOTS):
    index = web / 'index.html'
    page = index.read_text()
    if page.count(BOOT) != 1:
        raise ValueError('Expected one bootstrap tag in a fresh Gallery release')
    loader = (web / 'flutter_bootstrap.js').read_text()
    if '</script' in loader.lower() or 'dart2wasm' not in loader or 'dart2js' not in loader:
        raise ValueError('Expected inline-safe Flutter bootstrap with Wasm and JS builds')
    for name in ('main.dart.wasm', 'main.dart.mjs', 'main.dart.js', 'canvaskit/skwasm.wasm'):
        if not (web / name).is_file():
            raise ValueError(f'Missing release input {name}')
    manifest = web / 'assets/FontManifest.json'
    fonts = json.loads(manifest.read_text())
    points = repertoire(roots)
    required = set(SUBSETS)
    hints = ['assets/FontManifest.json']
    font_urls = []
    check(roots=roots)
    pending = {}
    for family in fonts:
        for face in family['fonts']:
            rel = face['asset']
            if not re.fullmatch(r'[\w./-]+', rel) or rel.startswith('/') or '..' in rel.split('/'):
                raise ValueError(f'Invalid font path {rel}')
            path = web / 'assets' / rel
            if not path.is_file():
                raise ValueError(f'Missing release font {rel}')
            if path.name in SUBSETS:
                required.remove(path.name)
                data = subset_bytes(path, points)
                digest = hashlib.sha256(data).hexdigest()[:16]
                dest = path.with_name(f'{path.stem}-{digest}.ttf')
                pending[dest] = data
                face['asset'] = dest.relative_to(web / 'assets').as_posix()
            font_url = 'assets/' + face['asset']
            hints.append(font_url)
            if font_url not in font_urls:
                font_urls.append(font_url)
    if required:
        raise ValueError(f'Missing catalog faces {sorted(required)}')
    # Keep the original files available to direct asset consumers. Flutter
    # eagerly registers only the files referenced by FontManifest.
    shaders = list((web / 'assets/packages').glob('*/shaders/page_gather.frag'))
    if len(shaders) != 1:
        raise ValueError('Expected one Gallery shader directory')
    for name in LANDING_SHADERS:
        shader = shaders[0].with_name(name + '.frag')
        if not shader.is_file():
            raise ValueError(f'Missing landing shader {name}')
        hints.append(shader.relative_to(web).as_posix())
    # Inline Flutter's own generated selection code. Version the entry URLs
    # so repeat visits can use the HTTP cache across navigations. Leave
    # renderer selection entirely to Flutter, including the JS fallback.
    for name in ('main.dart.wasm', 'main.dart.mjs', 'main.dart.js'):
        version = hashlib.sha256((web / name).read_bytes()).hexdigest()[:24]
        field = {'main.dart.js': 'mainJsPath', 'main.dart.wasm': 'mainWasmPath',
                 'main.dart.mjs': 'jsSupportRuntimePath'}[name]
        key = f'"{field}":"{name}"'
        if loader.count(key) != 1:
            raise ValueError(f'Unexpected Flutter build config for {name}')
        loader = loader.replace(key, f'"{field}":"{name}?v={version}"')
    marker = '_flutter.loader.load({'
    if loader.count(marker) != 1 or (web / 'v').exists():
        raise ValueError('Expected a fresh Gallery with the default Flutter loader')
    for dest, data in pending.items():
        dest.write_bytes(data)
    manifest.write_text(json.dumps(fonts, separators=(',', ':')))
    assets = version_tree(web, 'assets')
    engine = version_tree(web, 'canvaskit')
    config = {'assetBase': assets, 'canvasKitBaseUrl': engine + 'canvaskit/'}
    loader = loader.replace(marker, marker + 'config: ' + json.dumps(config) + ',')
    startup = font_retry_script(assets, font_urls) + '\n<script>' + loader + '</script>\n' + """<script>
  // Queue these after the loader starts the main downloads. Anonymous
  // fetches match Flutter's request mode so the response is reused.
  setTimeout(() => {
    for (const url of """ + json.dumps(hints) + """) {
      const hint = document.createElement('link');
      hint.rel = 'preload';
      hint.fetchPriority = 'low';
      hint.as = 'fetch';
      hint.crossOrigin = 'anonymous';
      hint.href = """ + json.dumps(assets) + """ + url;
      document.head.append(hint);
    }
  }, 24);
</script>"""
    index.write_text(page.replace(BOOT, startup))
    return sum(map(len, pending.values())), len(hints)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('web', type=Path)
    size, hints = prepare(parser.parse_args().web)
    print(f'{size} bytes of catalog font subsets, {hints} preload hints')
