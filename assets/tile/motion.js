// walk1: right-facing stand, left-facing body and registered leg in a sibling WebP.
// Share one offscreen renderer; keep the scene's existing lighting, depth and reflection maps.
window.YoranMotion = (() => {
  let renderer;
  // Rasterize the finished pose, never the source rig or the scene. A fixed
  // body resolution keeps the pixel size stable across gait and camera changes.
  function finePixels(map, source, padding = 1) {
    const canvas = map.userData.pixelFrame ??= document.createElement('canvas');
    const style = map.userData.characterStyle;
    const limit = style === 'clear' ? 640 : style === 'pixel' ? 72 :
      style === 'fine' ? 168 : map.userData.painted ? 288 : 168;
    const scale = Math.min(1, limit * padding / Math.max(source.width, source.height));
    const w = Math.max(1, Math.round(source.width * scale));
    const h = Math.max(1, Math.round(source.height * scale));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }
    const ctx = canvas.getContext('2d');
    ctx.imageSmoothingQuality = 'high';
    ctx.globalCompositeOperation = 'copy';
    ctx.drawImage(source, 0, 0, w, h);
    map.image = canvas;
    map.generateMipmaps = false;
    map.minFilter = map.magFilter = (style ? style === 'clear' : map.userData.painted) ? THREE.LinearFilter : THREE.NearestFilter;
    map.needsUpdate = true;
  }

  function bind(map, url) {
    if (!map) return;
    const still = map.userData.sourcePose = map.image;
    finePixels(map, still);
    if (!/-walk[12]-stand\.webp(?=[?#]|$)/.test(url)) return;
    const four = url.includes('-walk2-stand.'),
      image = new Image();
    let rig,
      disposed = false;
    image.crossOrigin = 'anonymous';
    image.onload = () => {
      if (
        disposed ||
        image.width !== still.width * 2 ||
        image.height !== still.height * (four ? 2 : 1)
      )
        return;
      try {
        renderer ??= new THREE.WebGLRenderer({ alpha: true, antialias: true });
        rig = four ? createFour(image) : create(image);
        map.userData.walk = rig;
      } catch (err) {
        console.warn('Motion unavailable', err);
      }
    };
    function release() {
      disposed = true;
      image.onload = null;
      rig?.dispose();
      delete map.userData.walk;
      delete map.userData.startWalk;
    }
    map.userData.releaseRig = release;
    map.addEventListener('dispose', release);
    // Resize immutable WebGL texture storage once when animation first starts.
    map.userData.startWalk = () => {
      map.removeEventListener('dispose', release);
      map.dispose();
      map.addEventListener('dispose', release);
      delete map.userData.startWalk;
    };
    image.src = url.replace(
      /-walk[12]-stand\.webp(?=[?#]|$)/,
      four ? '-walk2-motion.webp' : '-walk1-motion.webp',
    );
  }
  function tick(map, dt, distance, height, paused, depth = 0, pitch = Math.PI / 6, facing = 1, lookDepth = null) {
    const rig = map?.userData.walk;
    if (!rig || paused || dt <= 0) return false;
    const frame = rig.advance(Math.min(0.06, dt), distance / height, depth, pitch, facing, lookDepth);
    if (!frame) return false;
    map.userData.startWalk?.();
    map.userData.walkPadding = rig.padding ?? 1.24;
    map.userData.sourcePose = frame;
    finePixels(map, frame, map.userData.walkPadding);
    return true;
  }
  function create(hero) {
    const T = THREE,
      w = hero.width / 2,
      h = hero.height;
    const bodyPart = crop(0, 0, w, h),
      legPart = crop(w, 0, w, h);
    legPart.x = 0;
    let top = 0,
      end = h,
      head = 0;
    while (top < h && !profile(legPart, top)) top++;
    while (end > top && !profile(legPart, end - 1)) end--;
    while (head < top && !profile(bodyPart, head)) head++;
    const L = end - top;
    if (L < h * 0.3 || head >= top) throw Error('Invalid profile');
    const [a, b] = profile(legPart, top + 0.14 * L);
    const D = { top, end, w, h, head, sole: end, center: (a + b) / 2 };
    const PIXEL_SCALE = 2 / h,
      LEG_SCALE = PIXEL_SCALE,
      LEG_TOP = top,
      LEG_BOTTOM = end,
      PIXEL_HIP = 0.86 * L * LEG_SCALE,
      BODY_SOLE = end,
      BODY_HIP_X = D.center,
      ankle = top + 0.87 * L;
    // The swing foot can extend beyond the standing portrait on either side.
    const aspect = w / h + 0.36;
    const scene = new T.Scene(),
      camera = new T.OrthographicCamera(-aspect, aspect, 1.24, -1.24, 0.1, 30);
    camera.position.set((w / 2 - D.center) * PIXEL_SCALE, (end - h / 2) * PIXEL_SCALE, 8);
    let rigs = [],
      body,
      legNear,
      legFar,
      phase = 0,
      time = 0,
      motion = 0,
      runMix = 0;

    const actor = new THREE.Group();
    scene.add(actor);
    scene.add(new THREE.HemisphereLight(0xf3f3ff, 0x554563, 1.9));
    let sun = new THREE.DirectionalLight(0xffedce, 1.2);
    sun.position.set(-3, 5, 6);
    scene.add(sun);
    function crop(x, y, w, h, source = hero) {
      let c = document.createElement('canvas');
      c.width = w;
      c.height = h;
      c.getContext('2d').drawImage(source, x, y, w, h, 0, 0, w, h);
      let tex = new T.CanvasTexture(c);
      tex.colorSpace = T.SRGBColorSpace;
      tex.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
      return {
        canvas: c,
        texture: tex,
        data: c.getContext('2d').getImageData(0, 0, w, h).data,
        x,
        y,
        w,
        h,
      };
    }
    function profile(part, y) {
      let row = Math.max(0, Math.min(part.h - 1, Math.round(y - part.y))),
        l = part.w,
        r = 0;
      for (let x = 0; x < part.w; x++) {
        if (part.data[(row * part.w + x) * 4 + 3] > 180) {
          l = Math.min(l, x);
          r = Math.max(r, x);
        }
      }
      return l < r ? [l + part.x, r + part.x] : null;
    }
    function makeRig(
      part,
      {
        top,
        bottom,
        center,
        joints,
        scale,
        depth,
        root,
        shade,
        kind,
        origin = top,
        widthScale = 1,
      },
    ) {
      let positions = [],
        uvs = [],
        idx = [],
        weights = [],
        skin = [],
        N = 80,
        S = 16,
        previous = [center - 20, center + 20];
      const sourceCenters = [origin, ...joints].map((y) => {
        let r = profile(part, y);
        return [y, r ? (r[0] + r[1]) / 2 : center];
      });
      function axis(y) {
        if (kind !== 'arm') return center;
        if (y <= origin) return sourceCenters[0][1];
        for (let i = 1; i < sourceCenters.length; i++) {
          let a = sourceCenters[i - 1],
            b = sourceCenters[i];
          if (y <= b[0]) return a[1] + ((b[1] - a[1]) * (y - a[0])) / (b[0] - a[0]);
        }
        return sourceCenters.at(-1)[1];
      }
      for (let i = 0; i <= N; i++) {
        let y = top + ((bottom - top) * i) / N,
          p = profile(part, y);
        if (!p) p = previous;
        else previous = p;
        let mid = (p[0] + p[1]) / 2,
          rx = Math.max(1, (p[1] - p[0]) / 2),
          Y = -(y - origin) * scale;
        let mix = (y - joints[0] + 34) / 68,
          k = 0,
          t = 0;
        if (y < joints[0] - 34) {
          k = 0;
          t = 0;
        } else if (y < joints[0] + 34) {
          k = 0;
          t = Math.max(0, Math.min(1, mix));
        } else if (y < joints[1] - 24) {
          k = 1;
          t = 0;
        } else {
          k = 1;
          t = Math.max(0, Math.min(1, (y - joints[1] + 24) / 48));
        }
        t = t * t * (3 - 2 * t);
        for (let j = 0; j <= S; j++) {
          const a = (j / S) * Math.PI * 2,
            X = mid + rx * Math.cos(a),
            Z = Math.sin(a) * Math.min(rx * scale * 0.68, depth);
          positions.push((X - axis(y)) * scale * widthScale, Y, Z);
          uvs.push((X - part.x) / part.w, 1 - (y - part.y) / part.h);
          skin.push(k, k + 1, 0, 0);
          weights.push(1 - t, t, 0, 0);
          if (i < N && j < S) {
            let q = i * (S + 1) + j;
            idx.push(q, q + 1, q + S + 1, q + 1, q + S + 2, q + S + 1);
          }
        }
      }
      const geom = new T.BufferGeometry();
      geom.setAttribute('position', new T.Float32BufferAttribute(positions, 3));
      geom.setAttribute('uv', new T.Float32BufferAttribute(uvs, 2));
      geom.setAttribute('skinIndex', new T.Uint16BufferAttribute(skin, 4));
      geom.setAttribute('skinWeight', new T.Float32BufferAttribute(weights, 4));
      geom.setIndex(idx);
      geom.computeVertexNormals();
      const mat = new T.MeshPhongMaterial({
        map: part.texture,
        alphaTest: 0.38,
        side: T.DoubleSide,
        color: shade,
        shininess: 2,
        emissive: 0xffffff,
        emissiveMap: part.texture,
        emissiveIntensity: 0.65,
      });
      const mesh = new T.SkinnedMesh(geom, mat),
        a = new T.Bone(),
        b = new T.Bone(),
        c = new T.Bone();
      b.position.y = -(joints[0] - origin) * scale;
      c.position.y = -(joints[1] - joints[0]) * scale;
      a.add(b);
      b.add(c);
      mesh.add(a);
      mesh.bind(new T.Skeleton([a, b, c]));
      mesh.position.copy(root);
      mesh.frustumCulled = false;
      actor.add(mesh);
      const r = {
        mesh,
        bones: [a, b, c],
        root: root.clone(),
        lengths: [(joints[0] - origin) * scale, (joints[1] - joints[0]) * scale],
        kind,
      };
      rigs.push(r);
      return r;
    }
    function solveLeg(r, p, bob, range, stance) {
      const F = ((p % 1) + 1) % 1,
        l1 = r.lengths[0],
        l2 = r.lengths[1];
      let x,
        lift = 0,
        tip = 0;
      if (F < stance) {
        x = -range + (2 * range * F) / stance;
        tip = -0.065 * Math.cos((Math.PI * F) / stance);
      } else {
        let t = (F - stance) / (1 - stance),
          e = t * t * (3 - 2 * t);
        x = range - 2 * range * e;
        // Heel rises early, knee leads, foot eases into the next contact.
        const arc = Math.sin(Math.PI * t);
        lift =
          PIXEL_HIP * (0.072 + 0.095 * runMix) * arc * arc * (1 + 0.32 * Math.cos(Math.PI * t));
        tip = 0.065 * Math.cos(Math.PI * t) + (0.18 + 0.24 * runMix) * arc * (1 - t);
      }
      x *= motion;
      // Project forward travel onto the floor. The planted foot moves
      // against screen travel; preserve the hip attachment at the mesh root.
      const vertical = x * projection;
      r.mesh.scale.y = 1 - vertical / r.root.y;
      x *= lateral;
      x += (r === legNear ? 1 : -1) * 0.035 * Math.abs(depthMix) * motion;
      tip *= lateral;
      lift *= motion;
      tip *= motion;
      let targetY = (LEG_BOTTOM - ankle) * LEG_SCALE + lift - (r.root.y + bob),
        targetX = x;
      let d = Math.min(l1 + l2 - 0.001, Math.hypot(targetX, targetY)),
        knee =
          Math.PI -
          Math.acos(Math.max(-1, Math.min(1, (l1 * l1 + l2 * l2 - d * d) / (2 * l1 * l2))));
      let direction = Math.atan2(targetX, -targetY),
        offset = Math.acos(Math.max(-1, Math.min(1, (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d))));
      let angle = direction - offset;
      r.mesh.position.y = r.root.y + bob;
      r.bones[0].rotation.z = angle * smooth(0, 0.2, motion);
      r.bones[1].rotation.z = knee * smooth(0, 0.2, motion);
      r.bones[2].rotation.z = (tip - angle - knee) * smooth(0, 0.2, motion);
      return { x, lift };
    }
    let detailMix = 1;
    function smooth(a, b, x) {
      const u = Math.max(0, Math.min(1, (x - a) / (b - a)));
      return u * u * (3 - 2 * u);
    }
    // Relative height field. Rear accessories move with the torso.
    function secondaryPose() {
      const step = phase * 2 * Math.PI,
        cycle = time * 1.72 + 0.12 * Math.sin(0.68 * time);
      const air = Math.sin(cycle) - 0.1 * Math.cos(2 * cycle);
      const lean =
        motion * (-0.012 - 0.055 * runMix + 0.005 * Math.sin(step)) +
        0.004 * Math.sin(time) * (1 - motion);
      const rise = 0.004 * air + 0.002 * motion * Math.cos(2 * step - 0.6);
      return (p, i, X, Y) => {
        const u = (D.h / 2 - Y / PIXEL_SCALE - D.head) / (D.sole - D.head);
        const weight = 1 - smooth(0.22, 0.47, u);
        const shoulder = smooth(0.12, 0.25, u) * (1 - smooth(0.3, 0.46, u));
        const pelvis = smooth(0.32, 0.45, u) * (1 - smooth(0.46, 0.59, u));
        const head = 1 - smooth(0.16, 0.26, u);
        const swing = motion * (0.016 + 0.01 * runMix);
        const dx =
          lean * Math.max(0, 0.46 - u) * 2 * (0.45 + 0.55 * lateral) +
          swing *
            (shoulder * Math.cos(step - 0.42) -
              0.45 * pelvis * Math.cos(step) +
              0.24 * head * Math.cos(step - 0.85));
        // Let the neck absorb part of the vertical impact. No detached arms.
        p.array[3 * i + 1] +=
          head * (-0.38 * bobNow + 0.003 * motion * Math.sin(2 * step - 0.7)) +
          shoulder * motion * 0.007 * Math.sin(step - 0.46);
        p.array[3 * i] += detailMix * dx;
        p.array[3 * i + 1] += detailMix * weight * rise;
      };
    }
    // Screen-facing elastic garment mesh driven by the projected 3D leg capsules.
    // It approximates contact in the fixed side view; it is not a volumetric cloth solver.
    let clothState = null;
    function setupCloth(part) {
      const pos = body.geometry.attributes.position,
        uv = body.geometry.attributes.uv,
        n = pos.count;
      clothState = {
        base: Float32Array.from(pos.array),
        dx: new Float32Array(n),
        dy: new Float32Array(n),
        vx: new Float32Array(n),
        vy: new Float32Array(n),
        weight: new Float32Array(n),
      };
      // Only triangles bordering opaque pixels can affect the silhouette.
      const grid = body.geometry.parameters;
      const cols = grid.widthSegments,
        rows = grid.heightSegments;
      const used = new Uint8Array(n);
      for (let y = 0; y < part.h; y++)
        for (let x = 0; x < part.w; x++) {
          if (!part.data[4 * (y * part.w + x) + 3]) continue;
          const j = Math.floor((y * rows) / part.h) * (cols + 1) + Math.floor((x * cols) / part.w);
          used[j] = used[j + 1] = used[j + cols + 1] = used[j + cols + 2] = 1;
        }
      clothState.active = [];
      for (let i = 0; i < n; i++) {
        if (!used[i]) continue;
        clothState.active.push(i);
        const y = (1 - uv.getY(i)) * part.h;
        clothState.weight[i] = smooth(0.52, 0.94, (y - D.head) / (D.sole - D.head));
      }
    }
    function updateCloth(dt) {
      if (!clothState) return;
      actor.updateMatrixWorld(true);
      let segs = [];
      {
        for (let r of rigs) {
          let pts = r.bones.map((b) => {
            let p = new T.Vector3();
            b.getWorldPosition(p);
            return actor.worldToLocal(p);
          });
          segs.push([pts[0], pts[1], 0.064], [pts[1], pts[2], 0.05]);
        }
      }
      const p = body.geometry.attributes.position,
        s = clothState;
      let sub = Math.max(1, Math.ceil(dt / 0.012)),
        h = dt / sub;
      const pose = secondaryPose();

      for (const i of s.active) {
        let weight = s.weight[i],
          x = s.base[i * 3] + body.position.x,
          y = s.base[i * 3 + 1] + body.position.y,
          tx = 0,
          ty = 0;
        if (!weight) {
          p.setXYZ(i, s.base[3 * i], s.base[3 * i + 1], s.base[3 * i + 2]);
          pose(p, i, s.base[3 * i], s.base[3 * i + 1]);
          continue;
        }
        {
          for (let [a, b, radius] of segs) {
            let bx = b.x - a.x,
              by = b.y - a.y,
              l = bx * bx + by * by,
              t = Math.max(0, Math.min(1, ((x - a.x) * bx + (y - a.y) * by) / (l || 1)));
            let nx = a.x + bx * t,
              ny = a.y + by * t,
              dx = x - nx,
              dy = y - ny,
              d = Math.hypot(dx, dy);
            if (d < radius) {
              let direction = Math.abs(dx) > 0.002 ? Math.sign(dx) : x < 0 ? -1 : 1;
              tx += direction * (radius - d) * 0.7;
              ty += (radius - d) * 0.09;
            }
          }
          tx += 0.0035 * Math.sin(phase * Math.PI * 2 - weight * 2.2) * motion;
          ty += 0.0015 * Math.cos(phase * Math.PI * 4 - weight) * motion;
          tx = Math.max(-0.035, Math.min(0.035, tx)) * weight;
          ty = Math.max(-0.012, Math.min(0.012, ty)) * weight;
        }
        for (let k = 0; k < sub; k++) {
          s.vx[i] += ((tx - s.dx[i]) * 105 - s.vx[i] * 18) * h;
          s.vy[i] += ((ty - s.dy[i]) * 105 - s.vy[i] * 18) * h;
          s.dx[i] += s.vx[i] * h;
          s.dy[i] += s.vy[i] * h;
        }

        p.setXYZ(i, s.base[i * 3] + s.dx[i], s.base[i * 3 + 1] + s.dy[i], s.base[i * 3 + 2]);
        pose(p, i, s.base[i * 3], s.base[i * 3 + 1]);
      }
      p.needsUpdate = true;
    }
    const hip = PIXEL_HIP,
      bs = PIXEL_SCALE;
    body = new T.Mesh(
      new T.PlaneGeometry(bodyPart.w * bs, bodyPart.h * bs, 28, 48),
      new T.MeshBasicMaterial({
        map: bodyPart.texture,
        transparent: true,
        alphaTest: 0.27,
        depthTest: false,
        depthWrite: false,
      }),
    );
    body.position.set((D.w / 2 - BODY_HIP_X) * bs, (BODY_SOLE - D.h / 2) * bs, 0.2);
    body.renderOrder = 20;
    actor.add(body);
    setupCloth(bodyPart);
    let legParams = {
      origin: LEG_TOP + 0.14 * L,
      top: LEG_TOP + 0.065 * L,
      bottom: LEG_BOTTOM,
      center: D.center,
      joints: [D.top + 0.49 * L, ankle],
      scale: LEG_SCALE,
      widthScale: 1,
      depth: 0.047,
      root: new T.Vector3(0, hip, 0.025),
      shade: 0xffffff,
      kind: 'leg',
    };
    legFar = makeRig(legPart, {
      ...legParams,
      root: new T.Vector3(-0.008, hip, -0.065),
      shade: 0xb2acbf,
    });
    legNear = makeRig(legPart, legParams);
    const frame = document.createElement('canvas');
    frame.height = Math.min(512, h);
    frame.width = Math.round(frame.height * aspect);
    frame.height = Math.round(frame.height * 1.24);
    const ctx = frame.getContext('2d');
    ctx.translate(frame.width, 0);
    ctx.scale(-1, 1);
    let speed = 0;
    let depthMix = 0,
      projection = 0,
      lateral = 1,
      bobNow = 0;
    function advance(dt, travel, depth, pitch) {
      const active = travel > 0.00005 && travel < 0.25;
      if (!active && motion < 0.002) return null;
      time += dt;
      if (active) {
        depthMix +=
          (Math.max(-1, Math.min(1, depth)) - depthMix) *
          (motion < 0.01 ? 1 : 1 - Math.exp(-18 * dt));
      }
      projection = depthMix * Math.min(0.68, Math.tan(pitch));
      lateral = Math.sqrt(Math.max(0, 1 - depthMix * depthMix));
      speed += ((active ? travel / dt : 0) - speed) * (1 - Math.exp(-10 * dt));
      runMix += (smooth(0.62, 1.08, speed) - runMix) * (1 - Math.exp(-6 * dt));
      motion += ((active ? 1 : 0) - motion) * (1 - Math.exp(-12 * dt));
      // Normalized speed is in portrait heights/sec. One cycle advances
      // twice the ankle excursion divided by the planted fraction.
      const stance = 0.61 - 0.18 * runMix;
      const range = PIXEL_HIP * (0.15 + 0.145 * smooth(0.06, 0.6, speed) + 0.055 * runMix);
      const cadence = Math.min(1.15 + 0.42 * runMix, (speed * stance) / range);
      phase = (phase + cadence * dt) % 1;
      const reach = legNear.lengths[0] + legNear.lengths[1];
      const drop =
        reach - Math.sqrt(Math.max(0, reach * reach - range * range * lateral * lateral));
      const rise = 0.5 - 0.5 * Math.cos(4 * Math.PI * (phase - 0.045));
      const bob = motion * (-drop - 0.005 + rise * (0.75 * drop + 0.021 * runMix));
      bobNow = bob;
      solveLeg(legNear, phase, bob, range, stance);
      solveLeg(legFar, phase + 0.5, bob, range, stance);
      body.position.y = (end - h / 2) * PIXEL_SCALE + bob;
      updateCloth(dt);
      const c = renderer.domElement;
      // Grow only. Switching between different sprite widths must not
      // reallocate the drawing buffer every time another actor moves.
      if (c.width < frame.width || c.height < frame.height)
        renderer.setSize(Math.max(c.width, frame.width), Math.max(c.height, frame.height), false);
      renderer.setViewport(0, 0, frame.width, frame.height);
      renderer.render(scene, camera);
      ctx.clearRect(0, 0, frame.width, frame.height);
      ctx.drawImage(
        c,
        0,
        c.height - frame.height,
        frame.width,
        frame.height,
        0,
        0,
        frame.width,
        frame.height,
      );
      return frame;
    }
    function dispose() {
      actor.traverse((o) => {
        o.geometry?.dispose();
        o.material?.dispose();
        o.skeleton?.dispose();
      });
      bodyPart.texture.dispose();
      legPart.texture.dispose();
    }
    return { advance, dispose };
  }
  // walk2 uses a square front/profile/back/leg sheet. Fit once per texture.
  function createFour(im) {
    const T = THREE,
      scene = new T.Scene(),
      cam = new T.OrthographicCamera(-313.5, 313.5, 313.5, -313.5, 1, 2000);
    cam.position.z = 1000;
    const frame = document.createElement('canvas'),
      idle = [];
    // Source masks and motion coordinates stay at full resolution.
    const pixels = window.matchMedia?.('(pointer: coarse)').matches ? 448 : 627;
    frame.width = frame.height = pixels;
    const ctx = frame.getContext('2d');
    ctx.scale(pixels / 627, pixels / 627);
    let active = false,
      pace = 0,
      stance = 0.6,
      range = 78,
      track = 24,
      dir = 0,
      phase = 0,
      v = 0,
      X = 0,
      Y = 0,
      legs = [],
      tops = [],
      tex = [],
      profiles = [],
      clock = 0;
    let parts = [],
      fit,
      hip,
      angle = 0;
    function measure(i) {
      const src = document.createElement('canvas'),
        n = (src.width = src.height = im.width / 2),
        g = src.getContext('2d');
      g.drawImage(im, -(i % 2) * n, -Math.floor(i / 2) * n);
      const data = g.getImageData(0, 0, n, n).data,
        rows = [];
      for (let y = 0; y < n; y++) {
        let l = n,
          r = 0;
        for (let x = 0; x < n; x++) {
          let k = 4 * (y * n + x);
          if (data[k + 3] > 127) {
            l = Math.min(x, l);
            r = x;
          }
        }
        if (r - l > n * 0.012) rows[y] = [l, r];
      }
      return { src, rows, data, n, sole: rows.length - 1, top: rows.findIndex(Boolean) };
    }
    const mid = (r) => (r[0] + r[1]) / 2;
    function match() {
      const [, a, , b] = parts;
      // A duplicated side view has the same head and torso profile. A
      // correctly isolated leg may also fill the cell, so height alone fails.
      const height = a.sole - a.top,
        bh = b.sole - b.top;
      let hits = 0;
      if (Math.abs(bh - height) < height * 0.16) {
        for (let j = 3; j <= 40; j++) {
          const ya = a.top + Math.round((height * j) / 100),
            yb = b.top + Math.round((bh * j) / 100);
          const ar = a.rows[ya],
            br = b.rows[yb];
          if (!ar || !br || Math.abs((ar[1] - ar[0]) / height - (br[1] - br[0]) / bh) > 0.045)
            continue;
          const ai = 4 * (ya * a.n + Math.round(mid(ar))),
            bi = 4 * (yb * b.n + Math.round(mid(br)));
          if (
            [0, 1, 2].reduce((sum, ch) => sum + Math.abs(a.data[ai + ch] - b.data[bi + ch]), 0) <
            125
          )
            hits++;
        }
      }
      if (hits >= 23) {
        const fraction = 0.41;
        parts[3] = { ...a, top: Math.round(a.sole - height * fraction) };
        fit = { k: 1, H: height * fraction, dx: 0, fraction, duplicate: true };
        return;
      }
      let best = Infinity;
      for (let j = 300; j <= 1400; j += 2) {
        const k = j / 1000,
          H = (b.sole - b.top) * k;
        if (H < 0.36 * (a.sole - a.top) || H > 0.67 * (a.sole - a.top)) continue;
        let offsets = [],
          pairs = [];
        for (let y = 3; y < 0.86 * H; y += 2) {
          const A = a.rows[a.sole - y],
            B = b.rows[b.sole - Math.round(y / k)];
          if (!A || !B) continue;
          for (let e of [0, 1]) {
            let diff = A[e] - B[e] * k;
            offsets.push(diff);
            pairs.push([diff, y < 0.22 * H ? 2 : 1]);
          }
        }
        offsets.sort((x, y) => x - y);
        const dx = offsets[offsets.length >> 1],
          cost =
            pairs.reduce((t, [q, w]) => t + w * Math.min(30, Math.abs(q - dx)), 0) / pairs.length;
        if (cost < best) {
          fit = { k, dx, H, cost };
          best = cost;
        }
      }
      // Find a horizontal garment transition near the inferred trouser top.
      const pred = a.sole - fit.H,
        c = mid(a.rows[Math.round(pred + 0.13 * fit.H)]);
      let waist = pred,
        max = -1;
      for (let y = Math.round(pred - 0.035 * fit.H); y < pred + 0.18 * fit.H; y++) {
        let q = 0;
        for (let x = Math.round(c - 0.09 * fit.H); x < c + 0.09 * fit.H; x++)
          for (let ch = 0; ch < 3; ch++) {
            let i = 4 * (y * a.n + x) + ch;
            q += Math.abs(a.data[i - 8 * a.n] - a.data[i + 8 * a.n]);
          }
        if (q > max * 0.32) {
          max = Math.max(max, q);
          waist = y;
        }
      }
      fit.fraction = Math.min(0.56, Math.max(0.46, (a.sole - waist) / (a.sole - a.top)));
    }
    function cell(i) {
      const { src, rows: rr, top, sole, n: size } = parts[i],
        isolated = i === 3;
      const waist =
        sole -
        (isolated
          ? (fit.fraction * (parts[1].sole - parts[1].top)) / fit.k
          : fit.fraction * (sole - top));
      const center =
        i === 1
          ? mid(parts[3].rows[Math.round(parts[3].sole - (0.86 * (sole - waist)) / fit.k)]) *
              fit.k +
            fit.dx
          : mid(rr[Math.round(waist + 0.14 * (sole - waist))]);
      const n = 627,
        c = document.createElement('canvas');
      c.width = c.height = n;
      const g = c.getContext('2d'),
        sx = 317 / (sole - waist);

      if (!isolated)
        g.drawImage(src, 0, top, size, waist - top, 313 - center * sx, 16, size * sx, 268);
      g.drawImage(
        src,
        0,
        waist,
        size,
        sole - waist + 1,
        (isolated ? 298 : 313) - center * sx,
        283,
        size * sx,
        317,
      );
      if (isolated) g.drawImage(c, 0, 285, n, 1, 0, 269, n, 16);
      let pic = g.getImageData(0, 0, n, n),
        a = pic.data,
        rows = [];
      for (let y = 0; y < n; y++) {
        let l = n,
          h = 0;
        for (let x = 0; x < n; x++) {
          let j = (y * n + x) * 4;
          if (a[j + 3] < 64) a[j + 3] = 0;
          else if (i === 3 || x < n / 2) {
            l = Math.min(l, x);
            h = x;
          }
        }
        rows.push(h > l ? [l, h] : rows.at(-1));
      }
      profiles.push(rows);
      g.putImageData(pic, 0, 0);
      function texture() {
        let m = new T.CanvasTexture(c);
        m.colorSpace = T.SRGBColorSpace;
        return m;
      }
      tex.push(texture());
      if (i === 3) return;
      // Uniform scale only. Keep the original footwear silhouette at rest.
      const still = document.createElement('canvas');
      still.width = still.height = n;
      const ctx = still.getContext('2d'),
        scale = 584 / (sole - top);
      ctx.translate(313, 16);
      ctx.scale(i === 1 ? -scale : scale, scale);
      ctx.drawImage(src, -center, -top);
      still.ratio = scale / sx;
      still.upper = ((waist - top) * scale) / 268;
      idle.push(still);
      let u = document.createElement('canvas');
      u.width = u.height = n;
      u.getContext('2d').drawImage(c, 0, 0);
      let map = new T.CanvasTexture(u);
      map.colorSpace = T.SRGBColorSpace;
      // Keep the original vertical scale below the joint as well.
      const plane = new T.PlaneGeometry(n, n, 24, 32);
      const pos = plane.attributes.position;
      for (let k = 0; k < pos.count; k++) {
        const y = 313.5 - pos.getY(k);
        if (y > 284) {
          const joint = y;
          plane.attributes.uv.setY(k, 1 - joint / n);
          pos.setY(k, 29.5 - ((joint - 284) * still.ratio) / still.upper);
        }
      }
      plane.userData.rest = pos.array.slice();
      plane.setAttribute(
        'color',
        new T.BufferAttribute(new Float32Array(pos.count * 3).fill(1), 3),
      );
      let mesh = new T.Mesh(
        plane,
        new T.MeshBasicMaterial({
          map,
          vertexColors: true,
          transparent: true,
          depthTest: false,
          depthWrite: false,
        }),
      );
      mesh.renderOrder = 5;
      scene.add(mesh);
      tops.push(mesh);
    }
    // All four cells now share sole y=599. Walk up the connected leg
    // from the shoe. No match means the original layer stays intact.
    function separateLegs() {
      const n = 627,
        idx = (x, y) => 4 * (y * n + x);
      const ref = tex[3].image.getContext('2d').getImageData(0, 0, n, n).data;
      for (const view of [0, 1, 2]) {
        const side = view === 1,
          ctx = tops[view].material.map.image.getContext('2d');
        const image = ctx.getImageData(0, 0, n, n),
          pixels = image.data;
        for (const sign of side ? [0] : [-1, 1]) {
          let prev = null,
            miss = 0;
          for (let y = 600; y >= 284; y--) {
            const [lo, hi] = profiles[3][y],
              width = hi - lo + 1;
            const span = side ? width : Math.min(63, width * (y > 557 ? 0.55 : 1.05));
            const target = side
              ? Math.round((lo + hi) / 2 + 15)
              : 313 + sign * (313 - mid(profiles[view][Math.min(538, Math.max(505, y))]));
            const center = side ? target : Math.round(prev ? prev * 0.85 + target * 0.15 : target);
            let l = center,
              r = center;
            const visible = (x) => pixels[idx(x, y) + 3] > 48;
            let seed = center;
            for (let d = 1; !visible(seed) && d < span * 0.65; d++)
              seed = visible(center - d) ? center - d : center + d;
            if (!visible(seed)) {
              if (++miss > 4) break;
              continue;
            }
            l = r = seed;
            while (l > 0 && visible(l - 1) && (sign !== 1 || l > 314)) l--;
            while (r < n - 1 && visible(r + 1) && (sign !== -1 || r < 312)) r++;
            if (side) {
              l = Math.max(l, lo + 15 - 7);
              r = Math.min(r, hi + 15 + 7);
            } else if (y < 554 && r - l > span * 1.12) {
              if (sign < 0) l = Math.max(l, Math.round(r - span));
              else r = Math.min(r, Math.round(l + span));
            }
            if (r <= l) {
              if (++miss > 4) break;
              continue;
            }
            const matches = [];
            for (let x = l; x <= r; x++) {
              const k = idx(x, y);
              let best = Infinity;
              const rx = side ? x - 15 : Math.round(lo + (width * (x - l)) / (r - l + 1));
              // Permit small registration and shading changes, never erase
              // a whole row just because its outer contour overlaps.
              for (let dy = -4; dy <= 4; dy += 2) {
                const row = profiles[3][y + dy];
                if (!row) continue;
                const reach = y > 550 ? width : side ? 5 : Math.ceil(width * 0.36);
                for (
                  let xx = Math.max(row[0], rx - reach);
                  xx <= Math.min(row[1], rx + reach);
                  xx += 2
                ) {
                  const j = idx(xx, y + dy);
                  if (ref[j + 3] < 64) continue;
                  const err =
                    Math.abs(pixels[k] - ref[j]) +
                    Math.abs(pixels[k + 1] - ref[j + 1]) +
                    Math.abs(pixels[k + 2] - ref[j + 2]);
                  if (err < best) best = err;
                  if (best < 20) break;
                }
                if (best < 20) break;
              }
              if (best < (y > 550 ? 145 : side ? 91 : 119)) matches.push(x);
            }
            if (matches.length < (r - l + 1) * 0.32) {
              if (++miss > 3) break;
              continue;
            }
            miss = 0;
            prev = (l + r) / 2;
            if (sign === -1) profiles[view][y] = [l, r];
            const t = Math.min(1, (y - 284) / 23),
              weight = t * t * (3 - 2 * t);
            for (const x of matches) pixels[idx(x, y) + 3] *= 1 - weight;
          }
        }
        ctx.putImageData(image, 0, 0);
        if (!side) {
          // Do not sample preserved clothing again as part of the moving
          // thigh. Fill occluded texels from the registered single leg.
          const tg = tex[view].image.getContext('2d');
          const moving = tg.getImageData(0, 0, n, n);
          for (let y = 284; y < 510; y++) {
            const [lo, hi] = profiles[3][y],
              row = profiles[view][y];
            const r = Math.min(312, row[1]),
              l = Math.max(row[0], r - Math.round((hi - lo) * 1.06));
            profiles[view][y] = [l, r];
            for (let x = l; x <= r; x++) {
              const k = idx(x, y);
              if (pixels[k + 3] < 100 && moving.data[k + 3] > 100) continue;
              const rx = Math.round(lo + 2 + ((hi - lo - 4) * (x - l)) / Math.max(1, r - l));
              const j = idx(rx, y);
              if (ref[j + 3] > 127) moving.data.set(ref.subarray(j, j + 4), k);
            }
          }
          tg.putImageData(moving, 0, 0);
        }
      }
    }
    const N = 64,
      S = 16;
    const rings = Array.from({ length: S + 1 }, (_, i) => [
      Math.cos((i * 2 * Math.PI) / S),
      Math.sin((i * 2 * Math.PI) / S),
    ]);
    function leg() {
      let g = new T.BufferGeometry(),
        idx = [];
      for (let j = 0; j < N; j++)
        for (let k = 0; k < S; k++) {
          let q = j * (S + 1) + k;
          idx.push(q, q + 1, q + S + 1, q + 1, q + S + 2, q + S + 1);
        }
      for (let [name, size] of [
        ['position', 3],
        ['uv', 2],
      ])
        g.setAttribute(
          name,
          new T.BufferAttribute(new Float32Array((N + 1) * (S + 1) * size), size),
        );
      g.setIndex(idx);
      let m = new T.Mesh(
        g,
        new T.MeshBasicMaterial({ map: tex[3], side: T.DoubleSide, alphaTest: 0.2 }),
      );
      m.frustumCulled = false;
      scene.add(m);
      return m;
    }
    // Turn the painted torso around the waist. Always start from the
    // original vertices, so repeated reversals cannot accumulate distortion.
    let gaze = 0,
      shoulders = 0,
      pelvis = 0;
    function turnBody(mesh, view, dt, step, reset) {
      const profile = view === 1;
      const target = v * (profile ? Math.cos(angle) : Math.sin(angle)) * 1.25;
      const follow = (x, rate) => (reset ? target : x + (target - x) * (1 - Math.exp(-rate * dt)));
      gaze = follow(gaze, 32);
      shoulders = follow(shoulders, 18);
      pelvis = follow(pelvis, 12);
      const g = mesh.geometry,
        rest = g.userData.rest,
        { position, color } = g.attributes;
      for (let j = 0; j < position.count; j++) {
        const x = rest[j * 3],
          y = rest[j * 3 + 1],
          row = 313.5 - y;
        const head = 1 - smooth((row - 89) / 48),
          waist = smooth((row - 175) / 106);
        const chest = 1 - head - waist,
          tail = smooth((row - 294) / 210);
        const yaw = head * gaze + chest * shoulders + waist * pelvis;
        const side = Math.tanh(x / 58),
          strength = Math.abs(yaw);
        const turn = (view === 2 ? -1 : 1) * yaw;
        const width = profile
          ? 1 + 0.105 * strength
          : 1 - strength * (0.045 * head + 0.14 * chest + 0.085 * waist);
        const drift = turn * (head * 13 + chest * 8 + waist * 1.5) * (profile ? -0.62 : 1);
        const twist = 1.8 * v * Math.sin(step + 0.6) * chest;
        const dx = (width - 1) * x + drift + twist + turn * side * side * 4 * chest;
        position.setXYZ(j, x + dx * (1 - tail) - tail * pelvis * 5, y + side * turn * chest * 3, 0);
        const shade = 1 - Math.max(0, side * turn) * (0.1 * head + 0.2 * chest + 0.12 * waist);
        color.setXYZ(j, shade, shade, shade);
      }
      position.needsUpdate = color.needsUpdate = true;
    }
    function pose(m, side, p, bob) {
      const lateral = dir === 1 || dir === 3,
        fx = Math.sin(angle),
        fy = Math.cos(angle);
      // Keep planted travel in world space, restrain the apparent shoe yaw.
      const baseAngle = lateral ? Math.PI / 2 : dir === 2 ? Math.PI : 0;
      const visual = baseAngle + (angle - baseAngle) * 0.68;
      const shoeX = Math.sin(visual),
        shoeY = Math.cos(visual);
      let t = Math.max(0, (p - stance) / (1 - stance)),
        arc = Math.sin(Math.PI * t);
      let x =
        (p < stance
          ? range * ((2 * p) / stance - 1)
          : range *
            (1 -
              2 * t * t * (3 - 2 * t) +
              ((2 * (1 - stance)) / stance) * t * (1 - t) * (1 - 2 * t))) * v;
      // A low, early arc leaves time to settle before heel contact.
      let lift =
        (18 + 28 * pace) *
        (1 - 0.32 * fy * fy) *
        arc *
        arc *
        (1 + 0.32 * Math.cos(Math.PI * t)) *
        v;
      const footState = m.userData;
      const hx = side * track * fy,
        hy = -side * track * fx;
      let lateralOffset = 0;
      if (active && p < stance && v > 0.18) {
        if (!footState.anchor) footState.anchor = [X + hx - fx * x, Y / 0.38 + hy - fy * x];
        const ax = footState.anchor[0] - X - hx,
          ay = footState.anchor[1] - Y / 0.38 - hy;
        x = -ax * fx - ay * fy;
        lateralOffset = ax * fy - ay * fx;
      } else {
        footState.anchor = null;
        if (p >= stance && footState.planted) {
          footState.start = [footState.lastX, footState.lastY];
        }
        if (active && t > 0 && footState.start) {
          const e = t * t * (3 - 2 * t),
            [sx, sy] = footState.start;
          // Hermite endpoint slopes match the ground-relative stance velocity.
          const roll = ((2 * range * (1 - stance)) / stance) * t * (1 - t) * (1 - 2 * t);
          x = (1 - e) * (-sx * fx - sy * fy) + (roll - e * range) * v;
          lateralOffset = (1 - e) * (sx * fy - sy * fx - side * track);
        }
        if (!active || v < 0.18) footState.start = null;
      }
      // Release the actual locked position, not a guessed phase pose.
      if (!active && footState.release) {
        const start = footState.release;
        const u = Math.min(1, stopTime / stopDuration);
        const close = smooth(start.swing ? u / 0.85 : (u - 0.12) / 0.88);
        x = start.x * (1 - close);
        lateralOffset = start.offset * (1 - close);
        lift = start.lift * (1 - smooth(u / 0.74));
      }
      footState.pose = { x, offset: lateralOffset, lift, swing: p >= stance };
      footState.planted = p < stance;
      footState.lastX = hx - fx * x + fy * lateralOffset;
      footState.lastY = hy - fy * x - fx * lateralOffset;
      let dy = 272 + bob - lift,
        bend = Math.acos(Math.min(1, Math.hypot(x, dy) / 272)),
        pitchAngle = Math.atan2(x, dy);
      let a = pitchAngle - bend,
        b = pitchAngle + bend,
        tip = arc * (1 - t) * (0.32 + 0.38 * pace) * v;
      let g = m.geometry.attributes,
        view = lateral ? 3 : dir;
      m.material.map = tex[view];
      m.material.color.setScalar(side * fx > 0.4 ? 0.63 : 1);
      for (let j = 0; j <= N; j++) {
        let y = 275 + (324 * j) / N,
          row = Math.round(y),
          s = profiles[3][row],
          f = profiles[0][row],
          uv = profiles[view][lateral ? row : Math.max(300, row)];
        let w = y - 287,
          k = Math.min(w, 136),
          q = Math.min(136, Math.max(0, w - 136)),
          foot = Math.max(0, w - 272);
        let cx = k * Math.sin(a) + q * Math.sin(b) + foot * Math.sin(tip),
          cy = k * Math.cos(a) + q * Math.cos(b) + foot * Math.cos(tip);
        let mix = (z) => Math.min(1, Math.max(0, z)),
          rot = a + (b - a) * mix((w - 116) / 40) + (tip - b) * mix((w - 258) / 22);
        for (let i = 0; i <= S; i++) {
          let u = rings[i][0],
            z = rings[i][1],
            off = (s[0] + s[1]) / 2 - 298 + (u * (s[1] - s[0])) / 2;
          const root = mix(w / 58),
            blend = root * root * (3 - 2 * root);
          let X = cx * blend + off * Math.cos(rot * blend),
            Y = w + (cy - w) * blend - off * Math.sin(rot * blend),
            // Keep ankle tracks parallel and leave clearance for the actual shoe width.
            Z =
              side * (hip + (track - hip) * smooth(w / 240)) +
              lateralOffset * mix(w / 272) +
              (z * (f[1] - f[0])) / 2;
          let n = j * (S + 1) + i;
          g.position.setXYZ(
            n,
            -fx * X + fy * Z + (fx - shoeX) * off * mix(foot / 20),
            26 + bob - Y + (0.29 * fy * X + 0.19 * fx * Z) * v * mix(w / 272),
            -fy * X - fx * Z,
          );
          g.uv.setXY(
            n,
            ((uv[0] + uv[1]) / 2 +
              ((lateral
                ? Math.abs(shoeX) * u - Math.sign(shoeX) * shoeY * z
                : -side * Math.sign(shoeY) * (shoeY * z - shoeX * u)) *
                Math.max(0, uv[1] - uv[0] - 6)) /
                2) /
              627,
            1 - (lateral ? y : Math.max(300, y)) / 627,
          );
        }
      }
      g.position.needsUpdate = g.uv.needsUpdate = true;
    }

    parts = [0, 1, 2, 3].map(measure);
    match();
    for (let i = 0; i < 4; i++) cell(i);
    separateLegs();
    const shoes = profiles[0]
      .slice(559, 594)
      .map(([l, r]) => r - l)
      .sort((a, b) => a - b);
    const clearance = Math.min(37, shoes[Math.floor(shoes.length * 0.8)] * 0.5 + 6);
    hip = Math.max(22, Math.min(40, 313 - mid(profiles[0][385])));
    track = Math.max(24, clearance, Math.min(35, 313 - mid(profiles[0][505])));
    parts = [];
    legs = [leg(), leg()];
    const smooth = (u) => {
      u = Math.min(1, Math.max(0, u));
      return u * u * (3 - 2 * u);
    };
    let stopTime = 0,
      stopDuration = 0.2,
      stopWeight = 0,
      previousFacing = 1;
    let turnTime = 0,
      turnDuration = 0,
      previousFrame,
      turnMirror = false;
    function advance(dt, distance, depth, pitch, facing = 1, lookDepth = null) {
      const wasMoving = active,
        oldDir = dir,
        oldV = v;
      active = distance > 0.00001;
      if (wasMoving && !active) {
        stopTime = 0;
        stopWeight = v;
        stopDuration = 0.19 + 0.055 * pace;
        for (const m of legs) m.userData.release = m.userData.pose;
      }
      // A stationary speaker can switch views without advancing the gait.
      if (!active && Number.isFinite(lookDepth)) {
        const viewDir = Math.abs(lookDepth) < .72 ? 3 : lookDepth > 0 ? 0 : 2;
        if (!v && dir === viewDir) return null;
        dir = viewDir;
        angle = Math.acos(lookDepth);
        if (!v) {
          previousFacing = facing;
          return idle[dir === 3 ? 1 : dir];
        }
      } else if (!active && !v) return null;
      clock += dt;
      const move = Math.min(42, (distance * 627) / idle[dir === 3 ? 1 : dir].ratio);
      if (active) {
        const speed = distance / dt;
        const goal = Math.max(0, Math.min(1, (speed - 0.62) / 0.34));
        pace += (goal - pace) * (1 - Math.exp(-9 * dt));
        stance = 0.6 - 0.16 * pace;
        // Distance drives phase and stride together, including diagonal travel.
        // One cycle contains two steps. Derive excursion from the same
        // ground distance as the foot anchors, in unscaled rig coordinates.
        const cadence = 1.55 + 0.36 * smooth(speed / 0.44) + 0.84 * pace;
        const desired = Math.max(35, Math.min(97 + pace * 23, ((move / dt) * stance) / cadence));
        range += (desired - range) * (v === 0 ? 1 : 1 - Math.exp(-dt * 14));
        const target = Math.acos(Math.max(-1, Math.min(1, depth)));
        if (Math.abs(target - angle) > 0.85 || previousFacing !== facing)
          for (const m of legs) m.userData = {};
        if (!wasMoving && v > 0.05) {
          for (const m of legs) {
            const f = m.userData;
            if (f.pose?.swing) f.start = [f.lastX, f.lastY];
          }
        }
        angle += (target - angle) * (v < 0.02 ? 1 : 1 - Math.exp(-20 * dt));
        const side = Math.sin(angle);
        if (side > 0.83) dir = 3;
        else if (side < 0.74 || dir !== 3) dir = Math.cos(angle) > 0 ? 0 : 2;
        X += move * Math.sin(target);
        Y += move * Math.cos(target) * 0.38;
        phase = (phase + (move * stance) / (2 * range)) % 1;
      }
      if (active) {
        v += (1 - v) * (1 - Math.exp(-dt * 15));
      } else {
        stopTime += dt;
        v = stopWeight * (1 - smooth(stopTime / stopDuration));
      }
      // Pivot through a real front pose on reversals. Keep just one
      // silhouette visible; blending mirrored heads creates a double face.
      if (oldV > 0 && (oldDir !== dir || previousFacing !== facing)) {
        if (!previousFrame) {
          previousFrame = document.createElement('canvas');
          previousFrame.width = previousFrame.height = pixels;
        }
        const snapshot = previousFrame.getContext('2d');
        snapshot.clearRect(0, 0, 627, 627);
        snapshot.drawImage(frame, 0, 0);
        turnMirror = previousFacing !== facing;
        turnDuration = turnMirror && oldDir === 3 && dir === 3 ? 0.146 : 0.083;
        turnTime = 0;
      }
      previousFacing = facing;
      turnTime += dt;
      const turn = turnTime < turnDuration ? smooth(turnTime / turnDuration) : 1;
      const view = dir === 3 ? 1 : dir;
      ctx.clearRect(0, 0, 627, 627);
      if (!active && v < 0.035) {
        v = phase = pace = turnDuration = 0;
        for (const m of legs) m.userData = {};
        ctx.drawImage(idle[view], 0, 0);
        return frame;
      }
      const step = phase * Math.PI * 2,
        bob =
          -2.2 * Math.sin(turn * Math.PI) +
          v * ((4.5 + 7 * pace) * Math.sin(step - 0.28) ** 2 - (6.5 + 5 * pace));
      for (let i = 0; i < 3; i++) {
        let m = tops[i];
        m.visible = i === (dir === 3 ? 1 : dir);
        if (!m.visible) continue;
        turnBody(m, i, dt, step, oldDir !== dir || !oldV);
        let flip = dir === 3 ? -1 : 1;
        m.scale.set(flip * idle[i].ratio, idle[i].upper, 1);
        m.rotation.z = v * 0.007 * Math.sin(step - 0.35);
        m.position.set(
          0 + v * Math.sin(step) * 1.6,
          bob + 297.5 * (1 - idle[i].upper) + Math.sin(clock * 1.8) * 0.9 * v,
          150,
        );
      }
      for (const leg of legs) {
        leg.scale.set(idle[view].ratio, idle[view].ratio, 1);
        leg.position.y = -286.5 * (1 - idle[view].ratio) + bob * (1 - idle[view].ratio);
        leg.position.x = v * Math.sin(step) * 1.6;
      }
      pose(legs[0], 1, phase, bob);
      pose(legs[1], -1, (phase + 0.5) % 1, bob);

      const c = renderer.domElement;
      if (c.width < pixels || c.height < pixels)
        renderer.setSize(Math.max(pixels, c.width), Math.max(pixels, c.height), false);
      renderer.setViewport(0, 0, pixels, pixels);
      renderer.render(scene, cam);
      const t = Math.min(1, Math.max(0, (v - 0.035) / 0.34)),
        mix = t * t * (3 - 2 * t);
      ctx.globalAlpha = mix;
      ctx.drawImage(c, 0, c.height - pixels, pixels, pixels, 0, 0, 627, 627);
      if (mix < 1) {
        ctx.globalCompositeOperation = 'lighter';
        ctx.globalAlpha = 1 - mix;
        ctx.drawImage(idle[view], 0, 0);
        ctx.globalAlpha = 1;
      }
      if (turn < 1) {
        const pivot = turnDuration > 0.12;
        const before = turn < (pivot ? 0.17 : 0.31);
        const middle = pivot && !before && turn < 0.78;
        const width = 1 - 0.065 * Math.sin(Math.PI * turn);
        const height = 1 - 0.009 * Math.sin(Math.PI * turn);
        // Replace the frame with a foot-anchored pose. No alpha overlap.
        ctx.globalCompositeOperation = 'copy';
        ctx.save();
        ctx.translate(313.5, 600);
        ctx.scale(before && turnMirror ? -width : width, height);
        ctx.drawImage(before ? previousFrame : middle ? idle[0] : frame, -313.5, -600, 627, 627);
        ctx.restore();
      }
      ctx.globalCompositeOperation = 'source-over';
      return frame;
    }
    function dispose() {
      for (const m of [...legs, ...tops]) {
        m.geometry.dispose();
        m.material.dispose();
      }
      for (const t of tex) t.dispose();
      for (const m of tops) m.material.map.dispose();
    }
    return { advance, dispose, padding: 1, fit };
  }
  function setStyle(map, style) {
    const data = map?.userData;
    if (!style || !data?.sourcePose || data.characterStyle === style) return;
    // Reallocate GPU storage while retaining the rig, gait and facing.
    if (data.releaseRig) map.removeEventListener('dispose', data.releaseRig);
    map.dispose();
    if (data.releaseRig) map.addEventListener('dispose', data.releaseRig);
    data.characterStyle = style;
    finePixels(map, data.sourcePose, data.walkPadding ?? 1);
  }
  return { bind, tick, setStyle };
})();
