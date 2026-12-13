#version 460 core
#include <flutter/runtime_effect.glsl>
uniform vec2 uSize;
uniform float uTime;
uniform float uStrength;
uniform float uNightMix;
uniform float uHasNight;
uniform sampler2D uDay;
uniform sampler2D uNight;
uniform sampler2D uMask;
uniform sampler2D uSurf;
out vec4 fragColor;

float waterMask(vec2 uv) { return texture(uMask, clamp(uv, vec2(0.0), vec2(1.0))).a; }
void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  // Erode/feather inward: coast and rock pixels always remain the original plate.
  vec2 edge = vec2(0.0026, 0.0046);
  float mask = waterMask(uv);
  mask = min(mask, waterMask(uv + vec2(edge.x, 0.0)));
  mask = min(mask, waterMask(uv - vec2(edge.x, 0.0)));
  mask = min(mask, waterMask(uv + vec2(0.0, edge.y)));
  mask = min(mask, waterMask(uv - vec2(0.0, edge.y)));
  vec4 surf = texture(uSurf, uv);
  // Feather the configured run-up zone inward, preserving surrounding rocks.
  float surfAlpha = surf.a;
  surfAlpha = min(surfAlpha, texture(uSurf, uv + vec2(edge.x,0.0)).a);
  surfAlpha = min(surfAlpha, texture(uSurf, uv - vec2(edge.x,0.0)).a);
  surfAlpha = min(surfAlpha, texture(uSurf, uv + vec2(0.0,edge.y)).a);
  surfAlpha = min(surfAlpha, texture(uSurf, uv - vec2(0.0,edge.y)).a);
  if (mask < 0.001 && surfAlpha < 0.001) { fragColor = vec4(0.0); return; }
  float t = uTime;
  float a = sin(uv.y * 190.0 - t * 1.6 + sin(uv.x * 22.0 + t * 0.35));
  float b = sin(uv.x * 85.0 + uv.y * 62.0 - t * 1.1);
  vec2 shift = vec2(a * 0.00125, b * 0.00065) * uStrength * mask;
  vec2 sampleUv = clamp(uv + shift, vec2(0.001), vec2(0.999));
  // Never pull a rock/land texel into moving water.
  sampleUv = mix(uv, sampleUv, waterMask(sampleUv));
  vec3 day = texture(uDay, sampleUv).rgb;
  vec3 night = mix(mix(day, vec3(15.0,27.0,55.0)/255.0, 0.56),
                   texture(uNight, sampleUv).rgb, uHasNight);
  vec3 color = mix(day, night, uNightMix);
  float glint = pow(max(0.0, a * 0.5 + b * 0.5), 7.0);
  color += vec3(0.65,0.85,1.0) * glint * 0.045 * uStrength * (1.0-uNightMix*0.75);
  float depth = surf.r / max(surf.a, 0.001);
  float phase = fract(t / 6.0 + sin(uv.x * 17.0) * 0.025);
  // Quick push, pause, then slower retreat; each cycle starts and ends dry.
  float runup = smoothstep(0.02, 0.38, phase) * (1.0-smoothstep(0.50,0.95,phase));
  float ripple = sin(uv.x*155.0 + sin(uv.x*59.0)*2.0 + t*.7)*.023;
  float front = runup * .91 + ripple;
  float cover = (1.0-smoothstep(front-.028,front+.025,depth))
      * smoothstep(0.0,.10,runup);
  float wet = (1.0-smoothstep(.88,.98,depth)) * smoothstep(.08,.38,phase)
      * (1.0-smoothstep(.72,1.0,phase));
  float grain = .5+.5*sin(uv.x*1050.0 + sin(uv.y*710.0)*2.0);
  float foam = (1.0-smoothstep(.008,.065,abs(depth-front)))
      * smoothstep(.0,.12,runup) * (.35+.65*grain);
  float wash = surfAlpha * clamp(uStrength,0.0,1.0);
  color *= 1.0 - wet * wash * .22;
  color = mix(color, color*vec3(.90,1.02,1.07), cover*wash*.45);
  vec3 foamColor = mix(vec3(.90,.96,.97),vec3(.37,.48,.60),uNightMix);
  color = mix(color,foamColor,foam*wash*.88);
  float alpha = max(mask, wash * max(wet*.85,max(cover,foam)));
  fragColor = vec4(color * alpha, alpha);
}
