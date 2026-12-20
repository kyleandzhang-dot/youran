// The Flux edit includes 192px of context on either side of the apartment.
window.composeAsagayaStreet = function (facade, apartment) {
  if (!apartment) {
    const image = document.createElement('canvas');
    image.width = facade.width;
    image.height = 724;
    const ctx = image.getContext('2d');
    ctx.drawImage(facade, 0, 0, image.width, 526, 0, 0, image.width, 526);
    ctx.drawImage(drawPaving(image.width), 0, 526);
    return image;
  }
  const cut = 1326;
  const context = 192;
  const insert = apartment.width - 2 * context;
  const height = 526;
  const right = facade.width - cut;
  const image = document.createElement('canvas');
  image.width = facade.width + insert;
  const road = drawPaving(image.width);
  image.height = height + road.height;
  const ctx = image.getContext('2d');
  ctx.drawImage(facade, 0, 0, cut, height, 0, 0, cut, height);
  ctx.drawImage(apartment, context, 0, insert, height, cut, 0, insert, height);
  ctx.drawImage(facade, cut, 0, right, height, cut + insert, 0, right, height);
  ctx.drawImage(road, 0, height);
  return image;

  function drawPaving(width) {
    const canvas = document.createElement('canvas'),
      w = (canvas.width = width),
      h = (canvas.height = 198);
    const c = canvas.getContext('2d');
    // Stable pattern across reloads.
    let seed = 41;
    function rand() {
      return (
        (seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 4294967296
      );
    }
    function box(x, y, a, b, color) {
      c.fillStyle = color;
      c.fillRect(x, y, a, b);
    }
    function stone(x, y, a, b, base) {
      const t = rand() * 17 - 9;
      c.fillStyle = 'rgb(' + base.map((v) => v + t).join(',') + ')';
      c.beginPath();
      c.roundRect(x, y, a - 0.7, b - 0.65, 1.3);
      c.fill();
      box(x + 1, y, a - 2, 0.85, '#fff7ce88');
      box(x + 0.2, y + 1, 0.8, b - 2, '#fff5d434');
      box(x + 1, y + b - 1.45, a - 2, 0.95, '#493b292b');
    }
    box(0, 0, w, h, '#867f73');
    for (let row = 0; row < 2; row++)
      for (let x = -24 * row; x < w; x += 48)
        stone(x, 10 * row, 48, 10, [189, 181, 162]);
    box(0, 19, w, 3, '#675f50');
    box(0, 22, w, 120, '#b49976');
    c.save();
    c.beginPath();
    c.rect(0, 22, w, 120);
    c.clip();
    for (let i = 0; i * 12 < w; i++) {
      const accent = [30, 31, 96, 97].includes(i);
      for (let y = 22 - (i % 2) * 12; y < 142; y += 24)
        stone(i * 12, y, 12, 24, accent ? [199, 140, 108] : [225, 196, 151]);
    }
    c.restore();
    // Curb and storm drains.
    box(0, 142, w, 3, '#766950');
    for (let x = 0; x < w; x += 64) {
      stone(x, 145, 64, 11, [184, 174, 153]);
      box(x, 156, 63, 5, '#665e51');
    }
    for (let x = -28; x < w; x += 48) stone(x, 161, 48, 17, [162, 155, 144]);
    for (let x = 100; x < w; x += 512) {
      box(x - 2, 160, 74, 18, '#655f52');
      box(x, 161, 70, 15, '#827b70');
      for (let i = 0; i < 11; i++) box(x + 3 + i * 6, 163, 4, 11, '#363532');
    }
    box(0, 178, w, 20, '#948e87');
    // Edge shading, scattered leaves and grain.
    const shade = c.createLinearGradient(0, 0, 0, h);
    for (const [y, a] of [
      [0, 0.34],
      [15, 0.09],
      [23, 0.16],
      [49, 0.01],
      [115, 0],
      [145, 0.16],
      [155, 0.02],
      [161, 0.3],
      [180, 0.02],
    ])
      shade.addColorStop(y / h, 'rgba(55,47,40,' + a + ')');
    box(0, 0, w, h, shade);
    for (let i = 0; i < 90; i++) {
      const x = rand() * w,
        y = rand() > 0.5 ? 142 : 21;
      for (let j = 0; j < 8; j++) {
        c.fillStyle = ['#736934', '#9f964a', '#bdae62', '#595936', '#9d7746'][
          j % 5
        ];
        c.beginPath();
        c.ellipse(
          x + rand() * 20,
          y - rand() * 5,
          1 + rand() * 3,
          1,
          rand() * 3,
          0,
          Math.PI * 2,
        );
        c.fill();
      }
    }
    const im = c.getImageData(0, 0, w, h);
    for (let y = 0; y < h; y++)
      for (let x = 0; x < w; x++) {
        const v =
          (rand() + rand() - 1) * 15 +
          4 * Math.sin(x * 0.033 + Math.cos(y * 0.12)) +
          3 * Math.cos(y * 0.2 + x * 0.08) +
          3 * Math.cos(x * 0.011 + y * 0.04);
        for (let j = 0; j < 3; j++) im.data[(y * w + x) * 4 + j] += v;
      }
    c.putImageData(im, 0, 0);
    return canvas;
  }
};

// Coordinates in the original street artwork, shared with the scene lamps.
window.asagayaShops = {
  runtime_153c8d343ab67e90: {left:244, right:565, door:398, color:0xffe6bf},
  scene_a272d7ee21: {left:593, right:926, door:780, color:0xffbc72},
  scene_4c1d87f906: {left:965, right:1313, door:1130, color:0xffcf91},
};

// Emission is a linear texture. Bake only when the set of open shops changes.
window.paintAsagayaLights = function (canvas, street, open, shops = window.asagayaShops) {
  const ctx = canvas.getContext('2d');
  ctx.save();
  ctx.fillStyle = '#000';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.globalCompositeOperation = 'lighter';

  function glow(x, y, rx, ry, color, strength) {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(rx, ry);
    const ramp = ctx.createRadialGradient(0, 0, 0, 0, 0, 1);
    ramp.addColorStop(0, color);
    ramp.addColorStop(.42, color + '83');
    ramp.addColorStop(1, color + '00');
    ctx.fillStyle = ramp;
    ctx.globalAlpha = strength;
    ctx.fillRect(-1, -1, 2, 2);
    ctx.restore();
  }

  for (const id of open) {
    const {left,right,color}=shops[id];
    const tint='#'+color.toString(16);
    const width=right-left, mid=(left+right)/2;
    // Long overhead fixtures fall off across the merchandise. The 3D lamps
    // handle the pavement and people, so the street texture stays unlit here.
    const strip=ctx.createLinearGradient(0,373,0,532);
    for(const [offset,alpha] of [[0,'00'],[.09,'a8'],[.3,'fa'],[.69,'bc'],[.91,'89'],[1,'00']]){
      strip.addColorStop(offset,tint+alpha);
    }
    ctx.fillStyle=strip;
    ctx.fillRect(left+12,373,width-24,159);
    for(let i=0;i<12;i++){
      ctx.globalAlpha=i/12;
      ctx.fillRect(left+i,373,1,159);
      ctx.fillRect(right-1-i,373,1,159);
    }
    ctx.globalAlpha=1;
    glow(mid,403,width*.69,94,tint,.23);
    for (const x of [left+width*.18,mid,right-width*.18]){
      glow(x,393,62,23,tint,.51);
    }
  }

  // Residential curtains behind the balcony railings, separate from retail lighting.
  function curtain(x, y, w, h, strength) {
    ctx.save();
    ctx.beginPath();
    ctx.rect(x, y, w, h);
    ctx.clip();
    glow(x + w / 2, y + h * .45, w * .96, h, '#ffab45', strength);
    ctx.restore();
  }
  if (shops === window.asagayaShops) {
  curtain(666, 193, 43, 79, .67);
  curtain(714, 193, 42, 79, .46);
  curtain(765, 193, 43, 79, .46);
  curtain(814, 193, 41, 79, .67);
  glow(759, 226, 167, 79, '#ff9936', .09);
  curtain(1595, 210, 38, 101, .57);
  curtain(1695, 210, 42, 101, .7);
  // Apartment landing and entrance lanterns are independent of shop hours.
  for (const [x, y] of [[1761, 218], [1540, 380]]) {
    glow(x, y + 25, 93, 105, '#ff9a34', .41);
    glow(x, y, 31, 36, '#ffad44', .69);
  }
  glow(1540, 525, 129, 79, '#ffab48', .21);
  }
  // Modulate the light with the original detail, keeping frames and shadows.
  ctx.globalCompositeOperation = 'multiply';
  ctx.globalAlpha = .98;
  ctx.drawImage(street, 0, 0);
  // Preserve dark shelves and lettering under bright display lights.
  ctx.globalAlpha=.48;
  ctx.drawImage(street, 0, 0);
  ctx.globalCompositeOperation = 'lighter';
  ctx.globalAlpha = 1;
  for (const id of open) {
    const {left,right,color}=shops[id];
    const tint='#'+color.toString(16);
    for(const f of [.18,.5,.82]){
      const x=left+(right-left)*f;
      glow(x,389,52,14,tint,.26);
      glow(x,388,25,2.6,tint,.91);
    }
  }
  if (shops === window.asagayaShops) for (const [x,y] of [[1761,218],[1540,380]]) {
    glow(x,y,10,14,'#ffb553',.95);
    glow(x,y,5,8,'#fff6bf',1);
  }
  ctx.restore();
};
