// Pure-function-of-t WebGL2 2.5D Live2D stage for a 15-part AI-decomposed character.
// Exposes window.renderAt(t) and window.ready = true for deterministic frame-exact capture.
// Character-specific constants sit at the top of the IIFE: pivots, explode offsets, part labels,
// blinks and camera keys. Edit them for your rig; rig.json (written by register_layers.py /
// cut_patches.py) drives the layer list, sizes, parents and z-order.
(() => {
  const W = 1920, H = 1080, FPS = 30, DUR = 31.6, SIM_HZ = 240;
  const params = new URLSearchParams(location.search);
  const AUTO = params.has('auto');

  // bundle canvas = source px * 2
  const HEAD_PIVOT = { x: 1540, y: 970 };    // neck base
  const NECK_TOP = 800, NECK_BOTTOM = 985;   // neck blends head -> body between these rows
  const HIPS = { x: 1440, y: 3000 };
  const FEET_Y = 4240;
  const FACE_C = { x: 1430, y: 640 };
  const MOUTH_C = { x: 1437, y: 783 };
  const TAIL_PIVOT = { x: 2080, y: 2260 };
  const ARM_R_PIVOT = { x: 2000, y: 1120 };
  const ARM_L_PIVOT = { x: 1200, y: 1160 };

  const clamp = (v, a, b) => v < a ? a : (v > b ? b : v);
  const lerp = (a, b, t) => a + (b - a) * t;
  const smooth = (t, a, b) => { const x = clamp((t - a) / (b - a), 0, 1); return x * x * (3 - 2 * x); };

  // Blinks inside the inter-clause silences of the voice line (ffmpeg silencedetect):
  // intro plays wav 0..2.7 s at video 0.15 s (pause 1.08..1.58), full line at video 21.0 s
  // (pauses 21.93..22.43, 23.41..23.93, 26.73..27.44, 27.74..28.16); the line is voiced to its end,
  // so there is no blink in the last three seconds
  const BLINKS = [1.32, 10.5, 11.8, 16.4, 19.3, 22.15, 23.65, 27.05, 27.95];
  const SPEECH = [[0.15, 2.85, 0.15], [21.0, 31.3, 21.0]];
  const MOUTH_DEMO = [
    { t0: 12.3, t1: 12.95, label: '口型 A', v: [1, 0, 0, 0, 0] },
    { t0: 13.05, t1: 13.65, label: '口型 O', v: [0, 0, 0, 0, 1] },
    { t0: 13.75, t1: 14.30, label: '口型 I', v: [0, 1, 0, 0, 0] },
    { t0: 14.40, t1: 15.00, label: '口型 E', v: [0, 0, 0, 1, 0] },
  ];

  // Camera keyframes: [t, cx, cy, scale, split]
  const CAM_KEYS = [
    [0.0,  1440, 1150, 0.38, 1],
    [4.3,  1440, 1150, 0.38, 1],
    [5.0,  1440, 2200, 0.245, 0],   // exploded Live2D parts, whole figure
    [9.6,  1440, 2200, 0.245, 0],
    [10.3, 1430, 600,  0.95, 0],    // face close-up: blink + mouth patches
    [15.0, 1430, 600,  0.95, 0],
    [15.7, 1440, 2220, 0.225, 0],    // rig + springs, whole figure
    [20.5, 1440, 2220, 0.225, 0],
    [21.2, 1440, 1100, 0.50, 0],    // upper body, full line + vowel meters
    [DUR,  1440, 1100, 0.50, 0],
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
    return { cx: lerp(a[1], b[1], u), cy: lerp(a[2], b[2], u), s: lerp(a[3], b[3], u), split: a[4] === b[4] ? a[4] : (u < 0.5 ? a[4] : b[4]) };
  }
  function blinkAt(t) {
    let b = 0;
    for (const bt of BLINKS) {
      const dt = Math.abs(t - bt);
      if (dt < 0.14) { const u = 1 - dt / 0.14; b = Math.max(b, u * u * (3 - 2 * u)); }
    }
    return b;
  }

  let VIS = null;
  function visemeAt(t) {
    for (const m of MOUTH_DEMO) {
      if (t >= m.t0 && t <= m.t1) {
        const env = Math.min(smooth(t, m.t0, m.t0 + 0.12), 1 - smooth(t, m.t1 - 0.12, m.t1));
        return { open: 0.92 * env, v: m.v, demoLabel: m.label };
      }
    }
    if (!VIS) return { open: 0, v: [0, 0, 0, 0, 0], demoLabel: '' };
    for (const [t0, t1, off] of SPEECH) {
      if (t >= t0 && t <= t1) {
        const idx = clamp(Math.floor((t - off) * VIS.fps), 0, VIS.frames.length - 1);
        const f = VIS.frames[idx];
        return { open: f.open, v: f.v, demoLabel: '' };
      }
    }
    return { open: 0, v: [0, 0, 0, 0, 0], demoLabel: '' };
  }

  function stateAt(t) {
    const ex = smooth(t, 5.0, 5.9) * (1 - smooth(t, 8.9, 9.7));
    const still = 1 - ex;
    const rigVis = smooth(t, 15.6, 16.1) * (1 - smooth(t, 20.2, 20.7));
    const introBoost = 1 + 0.5 * (1 - smooth(t, 3.9, 4.5));
    const tailMention = smooth(t, 27.6, 28.2) * (1 - smooth(t, 31.1, 31.5));

    let yaw   = (0.20 * Math.sin(t * 1.15) + 0.09 * Math.sin(t * 2.1 + 0.7)) * still * introBoost;
    let pitch = (0.10 * Math.sin(t * 0.88 + 0.4) + 0.06 * Math.cos(t * 1.9)) * still;
    let roll  = (0.065 * Math.sin(t * 1.15 - 0.35) + 0.02 * Math.sin(t * 2.3)) * still * introBoost;

    // showcase turn in the rig segment
    const a = smooth(t, 15.9, 17.0), b = smooth(t, 17.3, 18.7), c = smooth(t, 19.1, 20.3);
    const turn = -a * (1 - b) + b * (1 - c);
    yaw += 0.45 * turn;
    roll += 0.10 * turn;
    pitch += 0.16 * Math.sin((t - 15.9) * 1.4) * rigVis;

    // lively bob while she talks about her hair and tail
    roll += 0.05 * Math.sin(t * 4.2) * tailMention;
    pitch += 0.10 * Math.sin(t * 3.1) * tailMention;

    const breath = 0.5 + 0.5 * Math.sin(t * Math.PI * 2 / 3.4);
    const bodySway = (0.016 * Math.sin(t * 1.15 - 0.5) + 0.02 * turn) * still;
    const tailDrive = (0.16 * Math.sin(t * 3.2) + 0.12 * Math.sin(t * 5.8) * tailMention + 0.18 * turn) * still;
    const vis = visemeAt(t);
    return { yaw, pitch, roll, breath, bodySway, tailDrive, blink: blinkAt(t), open: vis.open, v: vis.v, demoLabel: vis.demoLabel, ex, rigVis, turn };
  }

  // damped springs pre-simulated at 240 Hz: back hair, ahoge, ears, tail, skirt hem
  let SIM = null;
  function presim() {
    const N = Math.ceil((DUR + 0.5) * SIM_HZ);
    const dt = 1 / SIM_HZ;
    const mk = () => new Float32Array(N);
    const hair = mk(), aho = mk(), ear = mk(), tail = mk(), skirt = mk();
    let hx = 0, hv = 0, ax = 0, av = 0, ex_ = 0, ev = 0, tx = 0, tv = 0, sx = 0, sv = 0;
    const step = (x, v, target, omega, zeta) => {
      const acc = omega * omega * (target - x) - 2 * zeta * omega * v;
      v += acc * dt; x += v * dt;
      return [x, v];
    };
    for (let i = 0; i < N; i++) {
      const t = i * dt;
      const st = stateAt(t);
      [hx, hv] = step(hx, hv, -st.roll * 1.6 - st.yaw * 0.5 + 0.035 * Math.sin(t * 2.0), 7.2, 0.28);
      [ax, av] = step(ax, av, -st.roll * 2.6 - st.pitch * 0.8, 11.5, 0.22);
      [ex_, ev] = step(ex_, ev, -st.roll * 1.9 + st.breath * 0.1 + 0.03 * Math.sin(t * 3.3), 9.8, 0.30);
      [tx, tv] = step(tx, tv, st.tailDrive, 8.5, 0.26);
      [sx, sv] = step(sx, sv, -st.bodySway * 3 + st.tailDrive * 0.25, 6.0, 0.35);
      hair[i] = hx; aho[i] = ax; ear[i] = ex_; tail[i] = tx; skirt[i] = sx;
    }
    SIM = { hair, aho, ear, tail, skirt };
  }
  function springAt(t) {
    const i = clamp(Math.round(t * SIM_HZ), 0, SIM.hair.length - 1);
    return { hair: SIM.hair[i], aho: SIM.aho[i], ear: SIM.ear[i], tail: SIM.tail[i], skirt: SIM.skirt[i] };
  }

  // WebGL2: premultiplied alpha textures, per-vertex CPU deformation
  const gl = document.getElementById('gl').getContext('webgl2', { alpha: false, antialias: true, preserveDrawingBuffer: true });
  const hud = document.getElementById('hud').getContext('2d');
  const VS = `#version 300 es
    in vec2 a_pos; in vec2 a_uv; uniform vec2 u_res; out vec2 v_uv;
    void main() { vec2 ndc = (a_pos / u_res) * 2.0 - 1.0; gl_Position = vec4(ndc.x, -ndc.y, 0.0, 1.0); v_uv = a_uv; }`;
  const FS = `#version 300 es
    precision mediump float; in vec2 v_uv; uniform sampler2D u_tex; uniform float u_alpha; out vec4 outColor;
    void main() { vec4 c = texture(u_tex, v_uv); outColor = vec4(c.rgb * u_alpha, c.a * u_alpha); }`;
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
  const locUv = gl.getAttribLocation(prog, 'a_uv');
  const uRes = gl.getUniformLocation(prog, 'u_res');
  const uAlpha = gl.getUniformLocation(prog, 'u_alpha');
  gl.uniform2f(uRes, W, H);
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

  const loadImg = url => new Promise((res, rej) => { const im = new Image(); im.onload = () => res(im); im.onerror = rej; im.src = url; });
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

  // exploded-view offsets in screen px at the exploded camera scale (0.245), laid out so that no
  // two parts overlap: left column back_hair / arm_left / skirt, centre head cluster + legs,
  // right column headdress / neck / torso / arm_right / apron / tail
  const EXPLODE_OFF = {
    back_hair: [-250, -100], tail: [560, -250], legs: [0, 0], skirt: [-330, 60], apron: [250, 400],
    neck: [300, 30], torso: [250, 140], arm_right: [380, 290], arm_left: [-560, -60],
    face: [-20, 180], eyes: [60, 430], ear_left: [390, 470], ear_right: [40, 330],
    front_hair: [120, 20], headdress: [330, 60],
    eyes_closed: [60, 430], mouth_closed: [-20, 180], mouth_open: [-20, 180],
  };
  const PART_LABEL = {
    tail: '尾巴', back_hair: '后发', legs: '双腿', skirt: '裙摆', apron: '围裙', neck: '脖子', torso: '身体',
    arm_right: '右手', arm_left: '左手', face: '脸', eyes: '眼睛', ear_left: '左鱼鳍耳', ear_right: '右鱼鳍耳',
    front_hair: '前发', headdress: '头饰 + 呆毛',
  };

  function buildLayer(spec, img) {
    const nx = clamp(Math.round(spec.w / 26), 6, 44);
    const ny = clamp(Math.round(spec.h / 26), 6, 48);
    const nv = (nx + 1) * (ny + 1);
    const base = new Float32Array(nv * 2), uv = new Float32Array(nv * 2), pos = new Float32Array(nv * 2);
    let k = 0;
    for (let j = 0; j <= ny; j++) {
      const v = j / ny, y = spec.y + v * spec.h;
      for (let i = 0; i <= nx; i++) {
        const u = i / nx, x = spec.x + u * spec.w;
        base[k] = x; base[k + 1] = y; uv[k] = u; uv[k + 1] = v; k += 2;
      }
    }
    const idx = [];
    for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
      const a = j * (nx + 1) + i, b = a + 1, c = a + nx + 1, d = c + 1;
      idx.push(a, b, c, b, d, c);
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
    return { spec, nx, ny, nv, base, pos, vao, bPos, count: idx.length, tex: makeTex(img) };
  }

  function project(x, y, cam) {
    return [(cam.split ? 1440 : 960) + (x - cam.cx) * cam.s, 540 + (y - cam.cy) * cam.s];
  }

  // body: breath + sway, pivoting at the feet
  function xformBody(x, y, st) {
    const h = clamp((FEET_Y - y) / 3400, 0, 1);
    const lift = 6 * st.breath * clamp((HIPS.y - y) / 2200, 0, 1);
    return [x + st.bodySway * 420 * h * h, y - lift];
  }
  // skirt hem: extra pendulum about the hips
  function xformSkirt(x, y, st, sp) {
    const [bx, by] = xformBody(x, y, st);
    const w = Math.pow(clamp((y - 1800) / 2500, 0, 1), 1.3);
    const ang = sp.skirt * 0.12 * w;
    const dx = bx - HIPS.x, dy = by - HIPS.y;
    return [HIPS.x + dx * Math.cos(ang) - dy * Math.sin(ang), HIPS.y + dx * Math.sin(ang) + dy * Math.cos(ang)];
  }
  function rotAbout(px, py, cx, cy, ang) {
    const dx = px - cx, dy = py - cy, c = Math.cos(ang), s = Math.sin(ang);
    return [cx + dx * c - dy * s, cy + dx * s + dy * c];
  }
  // head group: local springs (ahoge, ears) + 2.5D feature parallax, then rigid turn about the neck base
  function xformHead(x, y, st, sp, name) {
    let lx = x, ly = y;
    if (y < 330 && x > 1040 && x < 1420) {               // ahoge
      const wa = Math.pow(clamp((330 - y) / 250, 0, 1), 1.45);
      lx += sp.aho * 46 * wa;
    }
    if (name === 'ear_right') { lx += sp.ear * 14; ly += sp.ear * 30; }
    if (name === 'ear_left')  { lx -= sp.ear * 12; ly += sp.ear * 24; }
    if (name === 'headdress') { ly += sp.ear * 3; }
    const feature = (name === 'eyes' || name === 'eyes_closed' || name === 'mouth_closed' || name === 'mouth_open');
    if (feature || name === 'face') {
      const fx = (lx - FACE_C.x) / 260, fy = (ly - FACE_C.y) / 260;
      const w = feature ? 1.0 : Math.exp(-(fx * fx + fy * fy) * 1.6);
      lx += st.yaw * 34 * w;
      ly += st.pitch * 20 * w;
    }
    if (name === 'mouth_open') {
      const [vA, vI, vU, vE, vO] = st.v;
      const sx = 0.9 + 0.16 * (vE + vI) - 0.14 * (vO + vU);
      const sy = 0.72 + 0.4 * st.open * (0.8 + 0.35 * vA + 0.15 * vO);
      lx = MOUTH_C.x + (lx - MOUTH_C.x) * sx;
      ly = MOUTH_C.y + (ly - MOUTH_C.y) * sy;
    }
    const [px, py] = xformBody(HEAD_PIVOT.x, HEAD_PIVOT.y, st);
    const dx = lx - HEAD_PIVOT.x, dy = ly - HEAD_PIVOT.y;
    const cr = Math.cos(st.roll), sr = Math.sin(st.roll);
    const sxH = 1 - 0.045 * Math.abs(st.yaw), syH = 1 - 0.025 * Math.abs(st.pitch);
    const rx = dx * sxH * cr - dy * syH * sr;
    const ry = dx * sxH * sr + dy * syH * cr;
    return [px + rx + st.yaw * 12, py + ry + st.pitch * 14];
  }

  function deformLayer(L, st, sp, cam) {
    const name = L.spec.name, parent = L.spec.parent;
    const [exX, exY] = EXPLODE_OFF[name] || [0, 0];
    const base = L.base, out = L.pos;
    for (let i = 0; i < L.nv; i++) {
      const x = base[i * 2], y = base[i * 2 + 1];
      let wx, wy;
      if (parent === 'ghost') {
        wx = x; wy = y;                                  // reference silhouette, never moves
      } else if (parent === 'head') {
        if (name === 'neck') {
          // neck: follows the head at the top, stays with the body at the collar
          const w = smooth(y, NECK_BOTTOM, NECK_TOP);
          const [bx, by] = xformBody(x, y, st);
          const [hx, hy] = xformHead(x, y, st, sp, name);
          wx = lerp(bx, hx, w); wy = lerp(by, hy, w);
        } else {
          [wx, wy] = xformHead(x, y, st, sp, name);
        }
      } else if (parent === 'back_hair') {
        const [bx, by] = xformBody(x, y, st);
        const w = Math.pow(clamp((y - 698) / 900, 0, 1), 1.4);
        const wTop = 1 - clamp((y - 698) / 500, 0, 1);
        wx = bx + sp.hair * 110 * w + st.yaw * 26 * wTop;
        wy = by + Math.abs(sp.hair) * 16 * w - st.pitch * 10 * wTop;
      } else if (parent === 'tail') {
        const [px, py] = xformBody(TAIL_PIVOT.x, TAIL_PIVOT.y, st);
        const tip = clamp(Math.hypot(x - TAIL_PIVOT.x, y - TAIL_PIVOT.y) / 650, 0, 1.1);
        const ang = sp.tail * (0.8 + 0.6 * tip);
        [wx, wy] = rotAbout(px + (x - TAIL_PIVOT.x), py + (y - TAIL_PIVOT.y), px, py, ang);
      } else if (parent === 'arm_r' || parent === 'arm_l') {
        const P = parent === 'arm_r' ? ARM_R_PIVOT : ARM_L_PIVOT;
        const [px, py] = xformBody(P.x, P.y, st);
        const ang = (parent === 'arm_r' ? 1 : -1) * (0.02 * st.breath + 0.35 * st.bodySway + (parent === 'arm_l' ? sp.skirt * 0.03 : 0));
        [wx, wy] = rotAbout(px + (x - P.x), py + (y - P.y), px, py, ang);
      } else if (name === 'skirt') {
        [wx, wy] = xformSkirt(x, y, st, sp);
      } else {
        [wx, wy] = xformBody(x, y, st);
      }
      // explode offsets are given in screen px: convert to bundle units before projecting
      wx += exX * st.ex / cam.s; wy += exY * st.ex / cam.s;
      const [sx, sy] = project(wx, wy, cam);
      out[i * 2] = sx; out[i * 2 + 1] = sy;
    }
    gl.bindBuffer(gl.ARRAY_BUFFER, L.bPos);
    gl.bufferSubData(gl.ARRAY_BUFFER, 0, out);
  }
  function layerAlpha(L, st) {
    const n = L.spec.name;
    if (n === 'eyes_closed')  return st.blink;
    if (n === 'eyes')         return 1 - st.blink;
    if (n === 'mouth_closed') return 1 - smooth(st.open, 0.10, 0.36);
    if (n === 'mouth_open')   return smooth(st.open, 0.14, 0.46);
    return 1.0;
  }

  let ORIG_IMG = null, BG_LAYER = null, GHOST = null, LAYERS = [];
  function pill(ctx, text, cx, y, fontPx, bg, fg = '#ffffff') {
    ctx.save();
    ctx.font = `600 ${fontPx}px "PingFang SC","Hiragino Sans GB","Microsoft YaHei",sans-serif`;
    const m = ctx.measureText(text);
    const padX = fontPx * 0.72, padY = fontPx * 0.38;
    const rw = m.width + padX * 2, rh = fontPx + padY * 2;
    ctx.fillStyle = bg;
    ctx.beginPath(); ctx.roundRect(cx - rw / 2, y - rh / 2, rw, rh, rh * 0.45); ctx.fill();
    ctx.fillStyle = fg; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText(text, cx, y + 1);
    ctx.restore();
  }

  function drawHud(t, st, sp, cam) {
    hud.clearRect(0, 0, W, H);
    if (cam.split) {
      hud.save();
      hud.beginPath(); hud.rect(0, 0, 960, H); hud.clip();
      hud.fillStyle = '#11141c'; hud.fillRect(0, 0, 960, H);
      if (ORIG_IMG) hud.drawImage(ORIG_IMG, 480 - cam.cx * cam.s, 540 - cam.cy * cam.s, ORIG_IMG.width * 2 * cam.s, ORIG_IMG.height * 2 * cam.s);
      hud.restore();
      hud.fillStyle = 'rgba(255,255,255,0.28)'; hud.fillRect(959, 0, 2, H);
      pill(hud, '静态立绘（原画）', 480, 62, 38, 'rgba(15,18,28,0.82)');
      pill(hud, '拆层 + 自动绑骨 + 对口型', 1440, 62, 38, 'rgba(56,118,218,0.92)');
    } else {
      hud.save();
      hud.font = '500 22px "PingFang SC","Hiragino Sans GB",sans-serif';
      hud.fillStyle = 'rgba(235,242,255,0.68)'; hud.textAlign = 'left';
      hud.fillText('鲸鱼娘 · 15 个 Live2D 部件 · 2.5D 分层，不是真 3D', 36, 44);
      hud.restore();
    }
    if (st.rigVis > 0.02) {
      hud.save();
      hud.globalAlpha = st.rigVis;
      hud.strokeStyle = 'rgba(64,224,255,0.38)'; hud.lineWidth = 1.0;
      for (const L of LAYERS) {
        if (!['face', 'skirt', 'tail', 'back_hair', 'front_hair'].includes(L.spec.name)) continue;
        const nx = L.nx, ny = L.ny, p = L.pos, step = 4;
        hud.beginPath();
        for (let j = 0; j <= ny; j += step) for (let i = 0; i < nx; i++) {
          const a = (j * (nx + 1) + i) * 2, b = a + 2;
          hud.moveTo(p[a], p[a + 1]); hud.lineTo(p[b], p[b + 1]);
        }
        for (let i = 0; i <= nx; i += step) for (let j = 0; j < ny; j++) {
          const a = (j * (nx + 1) + i) * 2, b = ((j + 1) * (nx + 1) + i) * 2;
          hud.moveTo(p[a], p[a + 1]); hud.lineTo(p[b], p[b + 1]);
        }
        hud.stroke();
      }
      const [fx, fy] = project(...xformBody(1440, FEET_Y, st), cam);
      const [hx, hy] = project(...xformBody(HEAD_PIVOT.x, HEAD_PIVOT.y, st), cam);
      const [hcx, hcy] = project(...xformHead(FACE_C.x, FACE_C.y - 100, st, sp, 'head'), cam);
      const [tx0, ty0] = project(...xformBody(TAIL_PIVOT.x, TAIL_PIVOT.y, st), cam);
      const [arx, ary] = project(...xformBody(ARM_R_PIVOT.x, ARM_R_PIVOT.y, st), cam);
      const [alx, aly] = project(...xformBody(ARM_L_PIVOT.x, ARM_L_PIVOT.y, st), cam);
      const [hpx, hpy] = project(...xformBody(HIPS.x, HIPS.y, st), cam);
      hud.strokeStyle = '#ff4b6e'; hud.lineWidth = 4;
      hud.beginPath();
      hud.moveTo(fx, fy); hud.lineTo(hpx, hpy); hud.lineTo(hx, hy); hud.lineTo(hcx, hcy);
      hud.moveTo(hx, hy); hud.lineTo(arx, ary); hud.moveTo(hx, hy); hud.lineTo(alx, aly);
      hud.moveTo(tx0, ty0); hud.lineTo(tx0 + 120 * Math.cos(sp.tail), ty0 + 120 * Math.sin(sp.tail));
      hud.stroke();
      for (const [px, py] of [[hx, hy], [tx0, ty0], [arx, ary], [alx, aly], [hpx, hpy]]) {
        hud.fillStyle = '#ff4b6e'; hud.beginPath(); hud.arc(px, py, 8, 0, Math.PI * 2); hud.fill();
        hud.strokeStyle = '#fff'; hud.lineWidth = 2; hud.stroke();
      }
      hud.strokeStyle = '#ffd54f'; hud.fillStyle = '#ffd54f'; hud.lineWidth = 4;
      const [ax0, ay0] = project(...xformHead(1230, 110, st, sp, 'head'), cam);
      hud.beginPath(); hud.moveTo(ax0, ay0); hud.lineTo(ax0 + sp.aho * 160, ay0); hud.stroke();
      hud.beginPath(); hud.arc(ax0 + sp.aho * 160, ay0, 6, 0, Math.PI * 2); hud.fill();
      hud.font = '500 24px "PingFang SC","Hiragino Sans GB",sans-serif';
      hud.fillStyle = 'rgba(235,242,255,0.92)'; hud.textAlign = 'left';
      hud.fillText('红：骨骼（脊柱 / 肩 / 尾根）    黄：呆毛弹簧    青：变形网格', 36, 96);
      hud.restore();
    }
    if (st.ex > 0.55) {
      // one name label per part, above its on-screen box (below it when the box touches the top)
      const a = smooth(st.ex, 0.55, 0.9);
      hud.save();
      hud.globalAlpha = a;
      for (const L of LAYERS) {
        const label = PART_LABEL[L.spec.name];
        if (!label) continue;
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
        for (let i = 0; i < L.nv; i++) {
          const px = L.pos[i * 2], py = L.pos[i * 2 + 1];
          if (px < x0) x0 = px; if (px > x1) x1 = px; if (py < y0) y0 = py; if (py > y1) y1 = py;
        }
        pill(hud, label, (x0 + x1) / 2, y0 > 44 ? y0 - 22 : y1 + 22, 24, 'rgba(12,15,24,0.84)', '#cfe3ff');
      }
      hud.restore();
    }
    if (st.demoLabel) pill(hud, st.demoLabel, W - 150, 118, 38, 'rgba(245,198,84,0.95)', '#151821');
    if (t >= 20.9) {
      const a = smooth(t, 20.9, 21.3);
      hud.save();
      hud.globalAlpha = a;
      const vowels = ['A', 'I', 'U', 'E', 'O'];
      const x0 = 110, y0 = 670, bw = 54, gap = 22, bh = 165;
      const full = vowels.length * (bw + gap) - gap;
      hud.fillStyle = 'rgba(255,255,255,0.12)';
      hud.beginPath(); hud.roundRect(x0, y0 - 44, full, 14, 7); hud.fill();
      hud.fillStyle = '#5ac8fa';
      hud.beginPath(); hud.roundRect(x0, y0 - 44, full * clamp(st.open, 0, 1), 14, 7); hud.fill();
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
        hud.fillStyle = '#e8eefc'; hud.textAlign = 'center';
        hud.fillText(vowels[i], bx + bw / 2, y0 + bh + 32);
      }
      hud.restore();
    }
    let cap = '';
    // every caption stays left of x≈1450: the branding watermark sits bottom-right from x≈1480
    if (t < 4.6)       cap = '同一张图，右边在实时呼吸、眨眼、说话';
    else if (t < 9.9)  cap = '① 拆层：按清单拆出 15 个 Live2D 部件';
    else if (t < 15.3) cap = '② 表情贴片：闭眼、闭嘴、张嘴，差值蒙版对齐';
    else if (t < 20.8) cap = '③ 绑骨与物理：头、身体、头发、耳朵、尾巴';
    else               cap = '④ 共振峰口型：配音 → A/I/U/E/O → 嘴型';
    pill(hud, cap, W / 2, H - 58, 42, 'rgba(12,15,24,0.86)');
  }

  function renderAt(t) {
    const cam = camAt(t), st = stateAt(t), sp = springAt(t);
    gl.viewport(0, 0, W, H);
    gl.clearColor(0.067, 0.078, 0.114, 1.0);
    gl.clear(gl.COLOR_BUFFER_BIT);
    gl.useProgram(prog);
    if (GHOST && st.ex > 0.01) {
      deformLayer(GHOST, st, sp, cam);
      gl.bindVertexArray(GHOST.vao);
      gl.bindTexture(gl.TEXTURE_2D, GHOST.tex);
      gl.uniform1f(uAlpha, 0.12 * st.ex);
      gl.drawElements(gl.TRIANGLES, GHOST.count, gl.UNSIGNED_SHORT, 0);
    }
    if (cam.split && BG_LAYER) {
      const b = BG_LAYER;
      for (let i = 0; i < b.nv; i++) {
        const [sx, sy] = project(b.base[i * 2] - st.yaw * 12, b.base[i * 2 + 1] - st.pitch * 6, cam);
        b.pos[i * 2] = sx; b.pos[i * 2 + 1] = sy;
      }
      gl.bindBuffer(gl.ARRAY_BUFFER, b.bPos);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, b.pos);
      gl.bindVertexArray(b.vao);
      gl.bindTexture(gl.TEXTURE_2D, b.tex);
      gl.uniform1f(uAlpha, 1.0);
      gl.drawElements(gl.TRIANGLES, b.count, gl.UNSIGNED_SHORT, 0);
    }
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
      fetch('rig.json').then(r => r.json()), fetch('visemes.json').then(r => r.json()),
      loadImg('orig.png'), loadImg('bg.png'),
    ]);
    VIS = vis;
    ORIG_IMG = origImg;
    BG_LAYER = buildLayer({ name: 'bg', x: 0, y: 0, w: rig.canvas.w, h: rig.canvas.h, parent: 'bg' }, bgImg);
    GHOST = buildLayer({ name: 'orig_ghost', x: 0, y: 0, w: rig.canvas.w, h: rig.canvas.h, parent: 'ghost' }, origImg);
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
