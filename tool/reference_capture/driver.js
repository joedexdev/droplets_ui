// Executed in a disposable Chromium document by capture.mjs.
(() => {
  const output = document.querySelector('#result');
  const emit = value => {
    const bytes = new TextEncoder().encode(JSON.stringify(value));
    let binary = '';
    for (let i = 0; i < bytes.length; i += 8192) binary += String.fromCharCode(...bytes.subarray(i, i + 8192));
    output.textContent = btoa(binary);
  };
  try {
    const canvas = (w, h) => Object.assign(document.createElement('canvas'), { width: w, height: h });
    const target = canvas(320, 224);
    const gl = target.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, preserveDrawingBuffer: true });
    if (!gl) throw Error('WebGL2 unavailable');
    const compile = (type, code) => {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, code);
      gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader));
      return shader;
    };
    const program = gl.createProgram();
    gl.attachShader(program, compile(gl.VERTEX_SHADER, input.vertex));
    gl.attachShader(program, compile(gl.FRAGMENT_SHADER, input.fragment));
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program));
    gl.useProgram(program);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    const a = gl.getAttribLocation(program, 'a');
    gl.enableVertexAttribArray(a);
    gl.vertexAttribPointer(a, 2, gl.FLOAT, false, 0, 0);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    const uniforms = [];
    for (let i = 0; i < gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS); i++) {
      const info = gl.getActiveUniform(program, i);
      uniforms.push({ info, location: gl.getUniformLocation(program, info.name) });
    }
    const textures = Array.from({ length: 4 }, () => gl.createTexture());
    const bindTexture = (slot, picture, mip) => {
      gl.activeTexture(gl.TEXTURE0 + slot);
      gl.bindTexture(gl.TEXTURE_2D, textures[slot]);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, mip ? gl.LINEAR_MIPMAP_LINEAR : gl.LINEAR);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, picture);
      if (mip) gl.generateMipmap(gl.TEXTURE_2D);
    };
    const upload = values => {
      const widths = { [gl.FLOAT]: 1, [gl.FLOAT_VEC2]: 2, [gl.FLOAT_VEC3]: 3, [gl.FLOAT_VEC4]: 4 };
      for (const { info, location } of uniforms) {
        const key = info.name.replace(/\[0\]$/, '');
        if (info.type === gl.SAMPLER_2D) {
          if (!(key in values)) throw Error('Unknown sampler ' + key);
          gl.uniform1i(location, values[key]);
        } else {
          const width = widths[info.type];
          if (!width) throw Error('Unknown uniform type ' + info.type);
          // Explicitly reset inactive feature arrays each draw, instead of retaining prior values.
          const data = values[key] ?? Array(info.size * width).fill(0);
          const array = Array.isArray(data) ? data : [data];
          if (array.length !== info.size * width) throw Error('Wrong uniform arity: ' + key);
          gl[`uniform${width}fv`](location, array);
        }
      }
    };
    // Integer-valued sRGB texture with broad gradients, alternating sharp color boundaries,
    // thin bars and a checker pattern. All physical pixels are generated, no fonts/assets.
    function backdrop(w, h, dpr, phase) {
      const picture = canvas(w, h);
      const ctx = picture.getContext('2d');
      const image = ctx.createImageData(w, h);
      for (let py = 0; py < h; py++) for (let px = 0; px < w; px++) {
        const x = (Math.floor(px / dpr) + phase) % 320;
        const y = Math.floor(py / dpr);
        const i = 4 * (py * w + px);
        const tile = (Math.floor(x / 40) + Math.floor(y / 32)) % 2;
        let r = 30 + Math.floor(x * 170 / 319) + 35 * tile;
        let g = 35 + Math.floor(y * 155 / 223) + 25 * (1 - tile);
        let b = 210 - Math.floor(x * 125 / 319) + 25 * tile;
        if (x % 32 < 2 || y % 28 < 2) [r, g, b] = [244, 240, 224];
        if (x >= 112 && x < 136) [r, g, b] = [220, 40, 75];
        if (x >= 192 && x < 216) [r, g, b] = [35, 185, 140];
        if (y >= 146 && y < 164) [r, g, b] = [35, 45, 95];
        image.data.set([r, g, b, 255], i);
      }
      ctx.putImageData(image, 0, 0);
      return picture;
    }
    const lerp = (a, b, t) => a + (b - a) * t;
    function valuesFor(layer, dpr, w, h) {
      const unit = layer.half[1] * 2 / 120;
      const press = layer.press ?? 0;
      const toDesign = x => x / unit;
      const limit = (Math.min(...layer.half) - 0.5) / unit;
      const corners = (Array.isArray(layer.radius) ? layer.radius : Array(4).fill(layer.radius)).map(r => Math.min(toDesign(r), limit));
      const bevel = lerp(50.4, 62, press);
      const pill = corners.every(r => Math.abs(r - limit) < 1e-6);
      const band = layer.uniforms?.uBand ?? (pill ? 0 : bevel * 0.35);
      const field = corners.map(r => Math.min(Math.max(r, band), limit));
      return {
        uSize:[w,h], uUnit:unit*dpr, uDevicePx:1/(unit*dpr), uCssPx:1/unit,
        uCenter:layer.center.map(toDesign), uHalf:layer.half.map(toDesign), uRadius:corners[0],
        uCorners:corners, uFieldCorners:field, uFieldRadius:field[0], uBand:band,
        uBevel:Math.max(2,pill ? bevel : Math.min(bevel, Math.min(...corners)*1.2)),
        uBodyX:0,uDrop:[0,0,0],uDropCount:0,uBlob:[0,0,0,0],uBlobShape:[0,0],uBlobNeck:[0,0],uBlobFade:[0,0.5],
        uBlobMat:[0,0,1.6,0.35],uBlobLine:[0,0,0,1],uBlobLook:[1,1,1,1],
        uTextured:1,uRefract:lerp(44,37,press),uMag:0,uDisp:0.12,uBlurCenter:0.35,uBlurEdge:2.2,
        uBlurShift:Math.log2(unit*dpr/2.27),uFrost:0.6,uFrostBlur:0,uFrostMix:1,uFrostEdge:1,uSaturation:1,
        uBendCurve:1.6,uEdgeBand:0.35,uRadial:[0,0],uBezel:[0,0,1,0],uBezelShine:0,uBackSkip:0,uFrostPass:[0,0,0,0],
        uRim:0.55,uCaustic:0.08,uInner:0.1,uTopRefl:0.3,uTopBase:0.02,uRimWidth:1,uFresnel:0.02,
        uShadow:0.12*lerp(0.55,1,press),uShadowSoft:34*lerp(0.6,1,press),uShadowOffset:22*lerp(0.5,1,press),uShadowFlush:0,
        uSurface:[1,1,1],uColor:[1,1,1],uEdgeClear:0,uBorder:[1,1,1],uBorderWidth:0,uBorderAlpha:1,uOutline:[1,1,1,0],uOutlineWidth:0,
        uLightDir:[1,0],uLightMix:0,uGlow:[0,0,0,0],uGlowHalo:[0,0],uGlowBlob:1,uLight:[0,0,1,0],
        uAroundBox:layer.around?[0,0,w/dpr/unit,h/dpr/unit]:[0,0,1,1],uAroundScale:layer.around?unit*dpr:1,
        uReach:0,uSoft:0,uMirror:[0,0,0.58*Math.min(...layer.half)/unit,0.65],uSeen:[0.25,0.35,0.4,1.8],
        uBounce:[0.6,1],uFall:1,uUnder:[0.08,0.24],uNearCount:0,uNearFade:1,
        uBack:0,uFront:1,uFrostPic:2,uAround:3,
        ...layer.uniforms,
      };
    }
    const captures = [];
    for (const fixture of input.fixtures) {
      const w = 320 * fixture.dpr, h = 224 * fixture.dpr;
      target.width = w; target.height = h;
      gl.viewport(0, 0, w, h);
      const source = backdrop(w, h, fixture.dpr, fixture.phase);
      const composite = canvas(w, h);
      const ctx = composite.getContext('2d');
      ctx.drawImage(source, 0, 0);
      const blank = canvas(1, 1);
      const layers = [];
      for (const layer of fixture.layers) {
        const values = valuesFor(layer, fixture.dpr, w, h);
        bindTexture(0, composite, true);
        bindTexture(1, blank, false);
        bindTexture(2, blank, false);
        bindTexture(3, layer.around ? source : blank, true);
        upload(values);
        gl.clearColor(0, 0, 0, 0);
        gl.clear(gl.COLOR_BUFFER_BIT);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        if (gl.getError() !== gl.NO_ERROR) throw Error('WebGL error in ' + fixture.id);
        ctx.drawImage(target, 0, 0);
        layers.push({ ...layer, values });
      }
      captures.push({ id:fixture.id,width:w,height:h,dpr:fixture.dpr,phase:fixture.phase,layers,
        source:source.toDataURL('image/png'),composite:composite.toDataURL('image/png'),layer:target.toDataURL('image/png') });
    }
    const debug = gl.getExtension('WEBGL_debug_renderer_info');
    emit({environment:{userAgent:navigator.userAgent,version:gl.getParameter(gl.VERSION),
      renderer:debug?gl.getParameter(debug.UNMASKED_RENDERER_WEBGL):gl.getParameter(gl.RENDERER),
      vendor:debug?gl.getParameter(debug.UNMASKED_VENDOR_WEBGL):gl.getParameter(gl.VENDOR)},captures});
  } catch (error) {
    emit({error:String(error.stack ?? error)});
  }
})();
