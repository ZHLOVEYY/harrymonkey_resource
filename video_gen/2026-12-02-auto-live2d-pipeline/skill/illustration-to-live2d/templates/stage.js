// Pure-function-of-t WebGL2 2.5D Live2D stage for the DeepSeek whale-girl illustration.
// Exposes window.renderAt(t) and window.ready = true for deterministic frame-exact capture.
(() => {
  const W = 1920, H = 1080, FPS = 30, DUR = 31.6, SIM_HZ = 240;
  const params = new URLSearchParams(location.search);
  const AUTO = params.has('auto');

  const SRC_W = 1080, SRC_H = 1568;
  const HEAD_PIVOT = { x: 558, y: 830 };
  const FEET_PIVOT = { x: 560, y: 1495 };
  const TAIL_PIVOT = { x: 408, y: 1355 };
  const MOUTH_C    = { x: 594, y: 756 };
  const FACE_C     = { x: 560, y: 655 };

  const clamp = (v, a, b) => v < a ? a : (v > b ? b : v);
  const lerp  = (a, b, t) => a + (b - a) * t;
  const smooth = (t, a, b) => { const x = clamp((t - a) / (b - a), 0, 1); return x * x * (3 - 2 * x); };

  // Blink timings strictly inside silence pauses:
  // - intro: 1.32s (pause between "你好呀！" and "我是小鲸鱼")
  // - expr demo: 10.6s, 11.7s
  // - rig demo: 16.5s, 19.2s
  // - final TTS (starts at 21.0s): 22.15s, 23.65s, 27.05s, 31.15s
  const BLINKS = [1.32, 10.6, 11.7, 16.5, 19.2, 22.15, 23.65, 27.05, 31.15];

  // Audio playback windows: [video_t0, video_t1, audio_offset_s]
  // Intro plays clauses 1-2 ("你好呀！我是小鲸鱼，", wav 0.0..2.7s shifted by +0.15s -> video 0.15..2.85s)
  // Final plays full 10.18s line starting at video 21.0s -> 21.0..31.18s
  const SPEECH = [
    [0.15, 2.85, 0.15],
    [21.0, 31.25, 21.0],
  ];

  // Scripted expression demo (12.2 .. 14.9 s): A, O, I, E
  const MOUTH_DEMO = [
    { t0: 12.2, t1: 12.85, label: '口型 A', v: [1, 0, 0, 0, 0] },
    { t0: 12.95, t1: 13.55, label: '口型 O', v: [0, 0, 0, 0, 1] },
    { t0: 13.65, t1: 14.20, label: '口型 I', v: [0, 1, 0, 0, 0] },
    { t0: 14.30, t1: 14.90, label: '口型 E', v: [0, 0, 0, 1, 0] },
  ];

  // Camera keyframes: [t, cx, cy, scale, split]
  const CAM_KEYS = [
    [0.0,  540, 815, 0.59, 1],
    [4.2,  540, 815, 0.59, 1],
    [4.9,  545, 815, 0.52, 0],   // exploded layers (full figure + accessories cleanly in frame)
    [9.4,  545, 815, 0.52, 0],
    [10.1, 565, 660, 1.24, 0],   // face close-up for blink + mouth patches
    [14.9, 565, 660, 1.24, 0],
    [15.6, 540, 855, 0.56, 0],   // rig wireframe + springs (shoes cleanly above legend)
    [20.4, 540, 855, 0.56, 0],
    [21.1, 555, 825, 0.59, 0],   // full TTS + formant vowel meter (face + tail + shoes cleanly above caption)
    [DUR,  555, 825, 0.59, 0],
  ];

  function camAt(t) {
    let i = 0;
    while (i + 1 < CAM_KEYS.length && CAM_KEYS[i + 1][0] <= t) i++;
    if (i + 1 >= CAM_KEYS.length) {
      const k = CAM_KEYS[CAM_KEYS.length - 1];
      return { cx: k[1], cy: k[2], s: k[3], split: k[4] };
    }
    const a = CAM_KEYS[i], b = CAM_KEYS[i + 1];
    const u = smooth(t, a[0], b[0]);
    return {
      cx: lerp(a[1], b[1], u),
      cy: lerp(a[2], b[2], u),
      s:  lerp(a[3], b[3], u),
      split: a[4] === b[4] ? a[4] : (u < 0.5 ? a[4] : b[4]),
    };
  }

  function blinkAt(t) {
    let b = 0;
    for (const bt of BLINKS) {
      const dt = Math.abs(t - bt);
      if (dt < 0.13) {
        const u = 1 - dt / 0.13;
        b = Math.max(b, u * u * (3 - 2 * u));
      }
    }
    return b;
  }

  let VIS = null;
  function visemeAt(t) {
    // Check scripted mouth demo first
    for (const m of MOUTH_DEMO) {
      if (t >= m.t0 && t <= m.t1) {
        const env = Math.min(smooth(t, m.t0, m.t0 + 0.12), 1 - smooth(t, m.t1 - 0.12, m.t1));
        return { open: 0.92 * env, v: m.v, demoLabel: m.label };
      }
    }
    if (!VIS) return { open: 0, v: [0, 0, 0, 0, 0], demoLabel: '' };
    for (const [t0, t1, off] of SPEECH) {
      if (t >= t0 && t <= t1) {
        const wt = t - off;
        const idx = clamp(Math.floor(wt * VIS.fps), 0, VIS.frames.length - 1);
        const f = VIS.frames[idx];
        return { open: f.open, v: f.v, demoLabel: '' };
      }
    }
    return { open: 0, v: [0, 0, 0, 0, 0], demoLabel: '' };
  }

  function stateAt(t) {
    // Explode amount (Stage 1: 4.9..9.4s)
    const ex = smooth(t, 4.9, 5.8) * (1 - smooth(t, 8.7, 9.5));
    const still = 1 - ex;
    // Wireframe rig overlay (Stage 3: 15.6..20.4s)
    const rigVis = smooth(t, 15.5, 16.0) * (1 - smooth(t, 20.1, 20.6));
    // Intro lively boost + tail mention boost (27.8..31.2s)
    const introBoost = 1 + 0.65 * (1 - smooth(t, 3.8, 4.4));
    const tailMention = smooth(t, 27.6, 28.2) * (1 - smooth(t, 31.1, 31.5));

    // Gentle chibi idle motion
    let yaw   = (0.28 * Math.sin(t * 1.15) + 0.12 * Math.sin(t * 2.1 + 0.7)) * still * introBoost;
    let pitch = (0.14 * Math.sin(t * 0.88 + 0.4) + 0.08 * Math.cos(t * 1.9)) * still;
    let roll  = (0.075 * Math.sin(t * 1.15 - 0.35) + 0.025 * Math.sin(t * 2.3)) * still * introBoost;

    // Big showcase turn in Stage 3 (15.8..20.2s)
    const a = smooth(t, 15.8, 16.9), b = smooth(t, 17.2, 18.6), c = smooth(t, 19.0, 20.2);
    const turn = -a * (1 - b) + b * (1 - c);
    yaw  += 0.85 * turn;
    roll += 0.11 * turn;
    pitch += 0.18 * Math.sin((t - 15.8) * 1.4) * rigVis;

    // Extra cute head bob when she mentions her hair and tail
    roll += 0.06 * Math.sin(t * 4.2) * tailMention;
    pitch += 0.12 * Math.sin(t * 3.1) * tailMention;

    const breath = 0.5 + 0.5 * Math.sin(t * Math.PI * 2 / 3.4);
    const bodySway = (0.018 * Math.sin(t * 1.15 - 0.5) + 0.025 * turn) * still;
    const tailDrive = (0.17 * Math.sin(t * 3.2) + 0.14 * Math.sin(t * 5.8) * tailMention + 0.22 * turn) * still;

    const vis = visemeAt(t);
    return {
      yaw, pitch, roll, breath, bodySway, tailDrive,
      blink: blinkAt(t),
      open: vis.open,
      v: vis.v,
      demoLabel: vis.demoLabel,
      ex, rigVis,
    };
  }

  // Pre-simulate 4 damped springs at 240 Hz (pure deterministic function of t):
  // hairSpring (back hair), ahogeSpring (top curl), earSpring (whale-fin ears), tailSpring (whale tail)
  let SIM = null;
  function presim() {
    const N = Math.ceil((DUR + 0.5) * SIM_HZ);
    const dt = 1 / SIM_HZ;
    const mk = () => new Float32Array(N);
    const hair = mk(), aho = mk(), ear = mk(), tail = mk();
    let hx = 0, hv = 0, ax = 0, av = 0, ex_ = 0, ev = 0, tx = 0, tv = 0;
    const step = (x, v, target, omega, zeta) => {
      const acc = omega * omega * (target - x) - 2 * zeta * omega * v;
      v += acc * dt;
      x += v * dt;
      return [x, v];
    };
    for (let i = 0; i < N; i++) {
      const t = i * dt;
      const st = stateAt(t);
      [hx, hv] = step(hx, hv, -st.roll * 1.6 - st.yaw * 0.45 + 0.04 * Math.sin(t * 2.0), 7.2, 0.28);
      [ax, av] = step(ax, av, -st.roll * 2.4 - st.pitch * 0.7, 11.5, 0.22);
      [ex_, ev] = step(ex_, ev, -st.roll * 1.8 + st.breath * 0.12, 9.8, 0.30);
      [tx, tv] = step(tx, tv, st.tailDrive, 8.5, 0.26);
      hair[i] = hx; aho[i] = ax; ear[i] = ex_; tail[i] = tx;
    }
    SIM = { hair, aho, ear, tail };
  }
  function springAt(t) {
    const i = clamp(Math.round(t * SIM_HZ), 0, SIM.hair.length - 1);
    return { hair: SIM.hair[i], aho: SIM.aho[i], ear: SIM.ear[i], tail: SIM.tail[i] };
  }

  // WebGL2 setup (premultiplied alpha textures, per-vertex CPU deformation)
  const glCanv = document.getElementById('gl');
  const gl = glCanv.getContext('webgl2', { alpha: false, antialias: true, preserveDrawingBuffer: true });
  const hud = document.getElementById('hud').getContext('2d');

  const VS = `#version 300 es
    in vec2 a_pos;
    in vec2 a_uv;
    uniform vec2 u_res;
    out vec2 v_uv;
    void main() {
      vec2 ndc = (a_pos / u_res) * 2.0 - 1.0;
      gl_Position = vec4(ndc.x, -ndc.y, 0.0, 1.0);
      v_uv = a_uv;
    }`;
  const FS = `#version 300 es
    precision mediump float;
    in vec2 v_uv;
    uniform sampler2D u_tex;
    uniform float u_alpha;
    out vec4 outColor;
    void main() {
      vec4 c = texture(u_tex, v_uv);
      outColor = vec4(c.rgb * u_alpha, c.a * u_alpha);
    }`;
  function compile(type, src) {
    const s = gl.createShader(type);
    gl.shaderSource(s, src); gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    return s;
  }
  const prog = gl.createProgram();
  gl.attachShader(prog, compile(gl.VERTEX_SHADER, VS));
  gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, FS));
  gl.linkProgram(prog);
  gl.useProgram(prog);
  const locPos = gl.getAttribLocation(prog, 'a_pos');
  const locUv  = gl.getAttribLocation(prog, 'a_uv');
  const uRes   = gl.getUniformLocation(prog, 'u_res');
  const uAlpha = gl.getUniformLocation(prog, 'u_alpha');
  gl.uniform2f(uRes, W, H);
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

  function loadImg(url) {
    return new Promise((res, rej) => {
      const im = new Image();
      im.onload = () => res(im);
      im.onerror = rej;
      im.src = url;
    });
  }
  function makeTex(img) {
    const t = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, img);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    return t;
  }

  // Exploded offsets per layer (cleanly fans all layers without clipping out of 1920x1080)
  const EXPLODE_OFF = {
    whale_tail:  [-280,  110],
    back_hair:   [-200,  -30],
    body:        [   0,   80],
    whale_badge: [ 270,  110],
    skirt_bow_l: [ -85,  220],
    skirt_bow_r: [ 290,  195],
    collar_gem:  [ 220,   20],
    head:        [  45, -125],
    bow_left:    [-230, -145],
    bow_right:   [ 265, -200],
    eyes_closed: [  45, -125],
    mouth_closed:[  45, -125],
    mouth_open:  [  45, -125],
  };

  function buildLayer(spec, img) {
    const nx = clamp(Math.round(spec.w / 26), 6, 42);
    const ny = clamp(Math.round(spec.h / 26), 6, 48);
    const nv = (nx + 1) * (ny + 1);
    const base = new Float32Array(nv * 2);
    const uv   = new Float32Array(nv * 2);
    const pos  = new Float32Array(nv * 2);
    let k = 0;
    for (let j = 0; j <= ny; j++) {
      const v = j / ny;
      const y = spec.y + v * spec.h;
      for (let i = 0; i <= nx; i++) {
        const u = i / nx;
        const x = spec.x + u * spec.w;
        base[k] = x; base[k + 1] = y;
        uv[k] = u; uv[k + 1] = v;
        k += 2;
      }
    }
    const idx = [];
    for (let j = 0; j < ny; j++) {
      for (let i = 0; i < nx; i++) {
        const a = j * (nx + 1) + i, b = a + 1, c = a + nx + 1, d = c + 1;
        idx.push(a, b, c, b, d, c);
      }
    }
    const vao = gl.createVertexArray();
    gl.bindVertexArray(vao);
    const bPos = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, bPos);
    gl.bufferData(gl.ARRAY_BUFFER, pos.byteLength, gl.DYNAMIC_DRAW);
    gl.enableVertexAttribArray(locPos);
    gl.vertexAttribPointer(locPos, 2, gl.FLOAT, false, 0, 0);
    const bUv = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, bUv);
    gl.bufferData(gl.ARRAY_BUFFER, uv, gl.STATIC_DRAW);
    gl.enableVertexAttribArray(locUv);
    gl.vertexAttribPointer(locUv, 2, gl.FLOAT, false, 0, 0);
    const bIdx = gl.createBuffer();
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, bIdx);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(idx), gl.STATIC_DRAW);
    gl.bindVertexArray(null);
    return {
      spec, nx, ny, nv, base, pos, vao, bPos, count: idx.length,
      tex: makeTex(img),
    };
  }

  function project(x, y, cam) {
    const ox = cam.split ? 1440 : 960;
    const oy = 540;
    return [ox + (x - cam.cx) * cam.s, oy + (y - cam.cy) * cam.s];
  }

  // Transform a point belonging to the body group
  function xformBody(x, y, st) {
    const dy = FEET_PIVOT.y - y;
    const w = clamp(dy / 700, 0, 1.15);
    const breathScale = 1 + 0.015 * st.breath * clamp((1250 - y) / 450, 0, 1);
    const bx = FEET_PIVOT.x + (x - FEET_PIVOT.x) * (1 + 0.008 * st.breath * w) + st.bodySway * 160 * w;
    const by = FEET_PIVOT.y - dy * breathScale - 4.5 * st.breath * w;
    return [bx, by];
  }

  // Transform a point belonging to the head group (rigid pivot + 2.5D face parallax + ahoge/ear springs)
  function xformHead(x, y, st, sp, layerName) {
    // 1. Local elastic deformations inside head BEFORE rigid head rotation
    let lx = x, ly = y;
    // Ahoge spring (top curl y < 235)
    if (y < 235 && x > 160 && x < 440) {
      const wa = Math.pow(clamp((235 - y) / 185, 0, 1), 1.45);
      lx += sp.aho * 52 * wa;
      ly += Math.abs(sp.aho) * 14 * wa;
    }
    // Left fin-ear + left bow spring
    if (layerName === 'bow_left' || (x < 245 && y > 580 && y < 890)) {
      const wl = layerName === 'bow_left' ? 0.85 : Math.pow(clamp((245 - x) / 210, 0, 1), 1.3);
      ly += sp.ear * 34 * wl;
      lx += sp.ear * 10 * wl;
    }
    // Right fin-ear + right bow spring
    if (layerName === 'bow_right' || (x > 785 && y > 350 && y < 635)) {
      const wr = layerName === 'bow_right' ? 0.85 : Math.pow(clamp((x - 785) / 225, 0, 1), 1.3);
      ly -= sp.ear * 34 * wr;
      lx += sp.ear * 10 * wr;
    }
    // 2.5D head-turn parallax on facial features (center of face moves more than outer rim)
    const fx = (lx - FACE_C.x) / 360;
    const fy = (ly - FACE_C.y) / 290;
    const r2 = fx * fx + fy * fy;
    const faceW = (layerName === 'eyes_closed' || layerName === 'mouth_closed' || layerName === 'mouth_open')
      ? 1.0
      : Math.exp(-r2 * 1.35);
    lx += st.yaw * 26 * faceW;
    ly += st.pitch * 18 * faceW;

    // Vowel-specific subtle mouth warp on mouth_open patch
    if (layerName === 'mouth_open') {
      const [vA, vI, vU, vE, vO] = st.v;
      const sx = 0.88 + 0.18 * (vE + vI) - 0.16 * (vO + vU);
      const sy = 0.70 + 0.45 * st.open * (0.78 + 0.38 * vA + 0.18 * vO);
      lx = MOUTH_C.x + (lx - MOUTH_C.x) * sx;
      ly = MOUTH_C.y + (ly - MOUTH_C.y) * sy;
    }

    // 2. Attach head pivot to the moving top of body (keeps zero neck gap!)
    const [px, py] = xformBody(HEAD_PIVOT.x, HEAD_PIVOT.y, st);
    const dx = lx - HEAD_PIVOT.x;
    const dy = ly - HEAD_PIVOT.y;
    const cr = Math.cos(st.roll), sr = Math.sin(st.roll);
    const sxHead = 1 - 0.035 * Math.abs(st.yaw);
    const syHead = 1 - 0.025 * Math.abs(st.pitch);
    const rx = (dx * sxHead) * cr - (dy * syHead) * sr;
    const ry = (dx * sxHead) * sr + (dy * syHead) * cr;
    return [px + rx + st.yaw * 10, py + ry + st.pitch * 12];
  }

  function deformLayer(L, st, sp, cam) {
    const name = L.spec.name;
    const parent = L.spec.parent;
    const [exX, exY] = EXPLODE_OFF[name] || [0, 0];
    const base = L.base, out = L.pos;
    for (let i = 0; i < L.nv; i++) {
      const x = base[i * 2], y = base[i * 2 + 1];
      let wx = x, wy = y;
      if (parent === 'head') {
        [wx, wy] = xformHead(x, y, st, sp, name);
      } else if (parent === 'body') {
        [wx, wy] = xformBody(x, y, st);
        // Subtle 2.5D parallax on AI-split floating accessories
        if (name !== 'body') {
          wx += st.yaw * 7;
          wy += st.pitch * 5;
        }
      } else if (parent === 'back_hair') {
        const [bx, by] = xformBody(x, y, st);
        const wh = Math.pow(clamp((y - 560) / 650, 0, 1), 1.4);
        wx = bx + sp.hair * 92 * wh - st.yaw * 16;
        wy = by + Math.abs(sp.hair) * 18 * wh - st.pitch * 8;
      } else if (parent === 'tail') {
        const [px, py] = xformBody(TAIL_PIVOT.x, TAIL_PIVOT.y, st);
        const dx = x - TAIL_PIVOT.x, dy = y - TAIL_PIVOT.y;
        const tipW = clamp(Math.hypot(dx, dy) / 360, 0, 1.1);
        const ang = sp.tail * (0.85 + 0.55 * tipW);
        const ca = Math.cos(ang), sa = Math.sin(ang);
        wx = px + dx * ca - dy * sa;
        wy = py + dx * sa + dy * ca;
      }
      // Exploded showcase offset
      wx += exX * st.ex;
      wy += exY * st.ex;
      const [sx, sy] = project(wx, wy, cam);
      out[i * 2] = sx; out[i * 2 + 1] = sy;
    }
    gl.bindBuffer(gl.ARRAY_BUFFER, L.bPos);
    gl.bufferSubData(gl.ARRAY_BUFFER, 0, out);
  }

  function layerAlpha(L, st) {
    const n = L.spec.name;
    if (n === 'eyes_closed')  return st.blink;
    if (n === 'mouth_closed') return 1 - smooth(st.open, 0.08, 0.34);
    if (n === 'mouth_open')   return smooth(st.open, 0.14, 0.50);
    return 1.0;
  }

  // Draw HUD captions, split original, rig wireframe & vowel meters
  let ORIG_IMG = null, BG_IMG = null, LAYERS = [];

  function pill(ctx, text, cx, y, fontPx, bg, fg = '#ffffff') {
    ctx.save();
    ctx.font = `600 ${fontPx}px "PingFang SC","Hiragino Sans GB","Microsoft YaHei",sans-serif`;
    const m = ctx.measureText(text);
    const padX = fontPx * 0.72, padY = fontPx * 0.38;
    const rw = m.width + padX * 2, rh = fontPx + padY * 2;
    const x = cx - rw / 2, top = y - rh / 2;
    ctx.fillStyle = bg;
    ctx.beginPath();
    ctx.roundRect(x, top, rw, rh, rh * 0.45);
    ctx.fill();
    ctx.fillStyle = fg;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(text, cx, y + 1);
    ctx.restore();
  }

  function drawHud(t, st, sp, cam) {
    hud.clearRect(0, 0, W, H);

    // Split left panel: static original image at the exact same camera
    if (cam.split) {
      hud.save();
      hud.beginPath();
      hud.rect(0, 0, 960, H);
      hud.clip();
      hud.fillStyle = '#11141c';
      hud.fillRect(0, 0, 960, H);
      if (ORIG_IMG) {
        hud.drawImage(ORIG_IMG, 480 - cam.cx * cam.s, 540 - cam.cy * cam.s, SRC_W * cam.s, SRC_H * cam.s);
      }
      hud.restore();
      // Center divider
      hud.fillStyle = 'rgba(255,255,255,0.28)';
      hud.fillRect(959, 0, 2, H);
      pill(hud, '静态立绘（原画）', 480, 62, 38, 'rgba(15,18,28,0.82)');
      pill(hud, '拆层 + 自动绑骨 + 对口型', 1440, 62, 38, 'rgba(56,118,218,0.92)');
    } else {
      // Top-right subtle honest badge
      hud.save();
      hud.font = '500 22px "PingFang SC","Hiragino Sans GB",sans-serif';
      hud.fillStyle = 'rgba(235,242,255,0.68)';
      hud.textAlign = 'right';
      hud.fillText('DeepSeek 鲸鱼娘 · 2.5D 分层，不是真 3D', W - 36, 44);
      hud.restore();
    }

    // Rig wireframe + spring vectors in Stage 3
    if (st.rigVis > 0.02) {
      hud.save();
      hud.globalAlpha = st.rigVis;
      // Draw head + tail mesh wireframes
      hud.strokeStyle = 'rgba(64, 224, 255, 0.36)';
      hud.lineWidth = 1.2;
      for (const L of LAYERS) {
        if (L.spec.name !== 'head' && L.spec.name !== 'whale_tail' && L.spec.name !== 'back_hair') continue;
        const nx = L.nx, ny = L.ny, p = L.pos;
        const step = L.spec.name === 'head' ? 4 : 3;
        hud.beginPath();
        for (let j = 0; j <= ny; j += step) {
          for (let i = 0; i < nx; i++) {
            const a = (j * (nx + 1) + i) * 2, b = a + 2;
            hud.moveTo(p[a], p[a + 1]); hud.lineTo(p[b], p[b + 1]);
          }
        }
        for (let i = 0; i <= nx; i += step) {
          for (let j = 0; j < ny; j++) {
            const a = (j * (nx + 1) + i) * 2, b = ((j + 1) * (nx + 1) + i) * 2;
            hud.moveTo(p[a], p[a + 1]); hud.lineTo(p[b], p[b + 1]);
          }
        }
        hud.stroke();
      }
      // Red skeleton axes: feet -> head pivot -> head center, plus tail pivot -> tail tip
      const [fx, fy] = project(...xformBody(FEET_PIVOT.x, FEET_PIVOT.y, st), cam);
      const [hx, hy] = project(...xformBody(HEAD_PIVOT.x, HEAD_PIVOT.y, st), cam);
      const [hcx, hcy] = project(...xformHead(FACE_C.x, FACE_C.y - 120, st, sp, 'head'), cam);
      const [tx0, ty0] = project(...xformBody(TAIL_PIVOT.x, TAIL_PIVOT.y, st), cam);
      const [tx1, ty1] = project(...[
        xformBody(TAIL_PIVOT.x, TAIL_PIVOT.y, st)[0] - 260 * Math.cos(sp.tail),
        xformBody(TAIL_PIVOT.x, TAIL_PIVOT.y, st)[1] - 260 * Math.sin(sp.tail) - 40
      ], cam);
      hud.strokeStyle = '#ff4b6e';
      hud.lineWidth = 4;
      hud.beginPath();
      hud.moveTo(fx, fy); hud.lineTo(hx, hy); hud.lineTo(hcx, hcy);
      hud.moveTo(tx0, ty0); hud.lineTo(tx1, ty1);
      hud.stroke();
      for (const [px, py] of [[hx, hy], [tx0, ty0]]) {
        hud.fillStyle = '#ff4b6e';
        hud.beginPath(); hud.arc(px, py, 9, 0, Math.PI * 2); hud.fill();
        hud.strokeStyle = '#fff'; hud.lineWidth = 2.5; hud.stroke();
      }
      // Yellow spring displacement arrows (ahoge + tail + hair)
      hud.strokeStyle = '#ffd54f'; hud.fillStyle = '#ffd54f'; hud.lineWidth = 4;
      const [ax0, ay0] = project(...xformHead(300, 95, st, sp, 'head'), cam);
      hud.beginPath(); hud.moveTo(ax0, ay0); hud.lineTo(ax0 + sp.aho * 140, ay0); hud.stroke();
      hud.beginPath(); hud.arc(ax0 + sp.aho * 140, ay0, 6, 0, Math.PI * 2); hud.fill();
      hud.beginPath(); hud.moveTo(tx1, ty1); hud.lineTo(tx1, ty1 - sp.tail * 170); hud.stroke();
      hud.beginPath(); hud.arc(tx1, ty1 - sp.tail * 170, 6, 0, Math.PI * 2); hud.fill();

      hud.font = '500 24px "PingFang SC","Hiragino Sans GB",sans-serif';
      hud.fillStyle = 'rgba(235,242,255,0.92)';
      hud.textAlign = 'center';
      hud.fillText('红：头/尾转轴   黄：呆毛/尾巴弹簧偏移   青：变形网格', W / 2, H - 122);
      hud.restore();
    }

    // Expression demo badge
    if (st.demoLabel) {
      pill(hud, st.demoLabel, W - 150, 118, 38, 'rgba(245,198,84,0.95)', '#151821');
    }

    // Vowel meters in final TTS shot (t >= 20.9)
    if (t >= 20.9) {
      const a = smooth(t, 20.9, 21.3);
      hud.save();
      hud.globalAlpha = a;
      const vowels = ['A', 'I', 'U', 'E', 'O'];
      const x0 = 110, y0 = 670, bw = 54, gap = 22, bh = 165;
      // Openness bar on top
      hud.fillStyle = 'rgba(255,255,255,0.12)';
      hud.beginPath(); hud.roundRect(x0, y0 - 44, vowels.length * (bw + gap) - gap, 14, 7); hud.fill();
      hud.fillStyle = '#5ac8fa';
      hud.beginPath(); hud.roundRect(x0, y0 - 44, (vowels.length * (bw + gap) - gap) * clamp(st.open, 0, 1), 14, 7); hud.fill();
      const dom = st.v.indexOf(Math.max(...st.v));
      for (let i = 0; i < 5; i++) {
        const bx = x0 + i * (bw + gap);
        const val = clamp(st.v[i] * (0.25 + 0.75 * st.open), 0, 1);
        hud.fillStyle = 'rgba(255,255,255,0.12)';
        hud.beginPath(); hud.roundRect(bx, y0, bw, bh, 10); hud.fill();
        const fh = Math.max(8, bh * val);
        hud.fillStyle = (i === dom && st.open > 0.15) ? '#59e38a' : '#7b8cde';
        hud.beginPath(); hud.roundRect(bx, y0 + bh - fh, bw, fh, 10); hud.fill();
        hud.font = '700 24px "SF Mono",Menlo,monospace';
        hud.fillStyle = '#e8eefc';
        hud.textAlign = 'center';
        hud.fillText(vowels[i], bx + bw / 2, y0 + bh + 32);
      }
      hud.restore();
    }

    // Bottom stage caption (44 px, high contrast, readable on phone)
    let cap = '';
    if (t < 4.4)       cap = '同一张图，右边在实时呼吸、眨眼、摇尾巴、说话';
    else if (t < 9.7)  cap = '① 分层：AI 拆出背景和 6 个饰品 + 轮廓切出头身发尾';
    else if (t < 15.2) cap = '② 补画：原图原地生成「闭眼 + 闭嘴」，差值抠出贴片';
    else if (t < 20.7) cap = '③ 绑骨与物理：网格变形 + 呆毛 / 后发 / 尾巴弹簧';
    else               cap = '④ 共振峰口型：配音 → A / I / U / E / O → 实时嘴型';
    pill(hud, cap, W / 2, H - 58, 42, 'rgba(12,15,24,0.86)');
  }

  let BG_LAYER = null;

  function renderAt(t) {
    const cam = camAt(t);
    const st  = stateAt(t);
    const sp  = springAt(t);

    gl.viewport(0, 0, W, H);
    gl.clearColor(0.067, 0.078, 0.114, 1.0);
    gl.clear(gl.COLOR_BUFFER_BIT);
    gl.useProgram(prog);

    // In split mode, draw the inpainted cozy room background behind the living right-side character
    if (cam.split && BG_LAYER) {
      const b = BG_LAYER;
      const parX = -st.yaw * 10, parY = -st.pitch * 6;
      for (let i = 0; i < b.nv; i++) {
        const [sx, sy] = project(b.base[i * 2] + parX, b.base[i * 2 + 1] + parY, cam);
        b.pos[i * 2] = sx; b.pos[i * 2 + 1] = sy;
      }
      gl.bindBuffer(gl.ARRAY_BUFFER, b.bPos);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, b.pos);
      gl.bindVertexArray(b.vao);
      gl.bindTexture(gl.TEXTURE_2D, b.tex);
      gl.uniform1f(uAlpha, 1.0);
      gl.drawElements(gl.TRIANGLES, b.count, gl.UNSIGNED_SHORT, 0);
    }

    // Draw all character layers back-to-front
    for (const L of LAYERS) {
      const a = layerAlpha(L, st);
      if (a <= 0.004) continue;
      deformLayer(L, st, sp, cam);
      gl.bindVertexArray(L.vao);
      gl.bindTexture(gl.TEXTURE_2D, L.tex);
      gl.uniform1f(uAlpha, a);
      gl.drawElements(gl.TRIANGLES, L.count, gl.UNSIGNED_SHORT, 0);
    }
    gl.bindVertexArray(null);
    drawHud(t, st, sp, cam);
  }

  async function boot() {
    const [rig, vis, origImg, bgImg] = await Promise.all([
      fetch('rig.json').then(r => r.json()),
      fetch('visemes.json').then(r => r.json()),
      loadImg('orig.png'),
      loadImg('bg.png'),
    ]);
    VIS = vis;
    ORIG_IMG = origImg;
    BG_IMG = bgImg;
    BG_LAYER = buildLayer({ name: 'bg', x: 0, y: 0, w: SRC_W, h: SRC_H, parent: 'bg' }, bgImg);
    const imgs = await Promise.all(rig.layers.map(l => loadImg(l.file)));
    LAYERS = rig.layers.map((spec, i) => buildLayer(spec, imgs[i]));
    presim();
    renderAt(0);
    window.renderAt = renderAt;
    window.ready = true;
    if (AUTO) {
      const t0 = performance.now();
      const loop = () => { renderAt(((performance.now() - t0) / 1000) % DUR); requestAnimationFrame(loop); };
      requestAnimationFrame(loop);
    }
  }
  boot();
})();
