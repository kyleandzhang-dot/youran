#version 460 core
#include <flutter/runtime_effect.glsl>

// Rendered in the same local coordinates as the particle emitter.
uniform vec4 track; // normalized time, pass, envelope, density
uniform vec3 primary;
uniform vec3 accent;
out vec4 frag;

float hash21(vec2 p) {
    vec3 v = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
    v += dot(v, v.yzx + 33.33);
    return fract((v.x + v.y) * v.z);
}

float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f *= f * (3.0 - 2.0*f);
    return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
               mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}

float cloud(vec2 p) {
    mat2 stepper = mat2(1.66,1.29,-1.29,1.66);
    float v = 0.0, gain = .51;
    for (int i=0;i<5;i++) {
        v += gain * noise2(p);
        p = stepper * p + vec2(5.42,18.31);
        gain *= .50;
    }
    return v;
}

mat2 rotate2(float a) {
    return mat2(cos(a),sin(a),-sin(a),cos(a));
}

float fall(float x) {return exp(-abs(x));}
float sq(float x) {return x*x;}

// The two star layers drift independently, so the distant field doesn't
// spin with the gaseous arms. No per-frame random values.
float stars(vec2 p, float scale, float t) {
    vec2 s = p*scale;
    vec2 cell = floor(s);
    float id = hash21(cell);
    vec2 q = fract(s)-.23-.54*vec2(hash21(cell+5.),hash21(cell+12.));
    float brightness = smoothstep(.62,1.,id);
    return brightness * (.74+.26*sin(t*8.+id*770.)) *
        (exp(-dot(q,q)*740.) + .09*exp(-dot(q,q)*92.));
}

vec3 nebula(vec2 p, float t) {
    vec2 v = rotate2(.29)*p;
    vec2 w = v*3.8+vec2(-.11*t,.18*t);
    float gas = cloud(w);
    float lace = cloud(w*3.6+vec2(gas*4.3,gas*2.2));
    float fog = smoothstep(.34,.84,gas*.65+lace*.35) *
        fall(3.5*(v.y+.36*(gas-.45)));
    vec3 hue = mix(primary * vec3(.79,.52,1.),accent,smoothstep(.43,.81,lace));
    float dust = stars(p+vec2(.006*t,0.),57.,t)+.46*stars(p-vec2(0.,.011*t),99.,t);
    return (hue*fog*.72 + dust*mix(accent,vec3(1.),.73)*track.w) *
        (1.-smoothstep(.61,1.05,length(p*vec2(.78,1.))));
}

vec3 spiral(vec2 p, float t) {
    float size = (.45+.55*smoothstep(0.,.32,t))*(1.-.77*smoothstep(.54,.81,t));
    vec2 q = p*vec2(1.,2.32)/size;
    float r = length(q)+.0001;
    float a = 2.45*log(r+.102) - t*2.58 - .085*t/(.063+r);
    vec2 v = rotate2(a)*q;
    float dust = cloud(v*12.+.21*t);
    float filaments = cloud(v*46.+dust*2.8);
    float lane = abs(v.y + .14*(dust-.5) + .029*(filaments-.5));
    float arms = fall(lane/(.014+.135*r)) + .43*fall((v.x-.06*(dust-.5))/(.01+.12*r));
    float outer = 1.-smoothstep(.24,.81,r+.16*(.51-dust));
    float gas = smoothstep(.17,.91,dust*.61+filaments*.39);
    float level = (.32+arms*2.9)*outer*gas*gas;
    vec3 hue = mix(primary*vec3(.91,.45,1.),accent,gas*arms*.87);
    vec3 col = hue*level*1.68 + vec3(1.,.8,.7)*sq(level)*.31;
    col += (accent*.44+primary*.35)*fall(length(p)/(.205*size));
    col += vec3(1.,.81,.73)*fall(r*18.)*2.9;
    return col*(1.-smoothstep(.63,.86,length(p*vec2(1.,1.83))));
}

vec3 horizon(vec2 p, float t, out float cover) {
    // A thin foreground disk and a lensed rear arc in a tilted frame.
    vec2 q = rotate2(.315)*p;
    float r = length(q)+.00001;
    float radius = .157 + .018*sin(t*3.14159);
    float edge = r-radius;
    float x = q.x;
    float y = q.y-.015*sin(4.*q.x+t*3.);
    float shadow = 1.-smoothstep(-.003,.002,edge);
    cover = max(shadow,.81*fall(max(0.,edge)*14.));
    float orbit = length(vec2(x,y*5.5));
    float gas = noise2(vec2(orbit*156.-t*6.,x*7.+t*2.));
    float dust = noise2(vec2(orbit*82.+gas*1.3,x*19.+t*3.));
    float disc = fall((orbit-.27)*8.)*(.1+gas*gas*1.9+dust*dust);
    disc *= smoothstep(.145,.20,orbit)*(1.-smoothstep(.36,.66,orbit));
    disc *= 1.-shadow*(1.-smoothstep(-.018,.024,y));
    float bend = r-radius*(1.15-.17*q.y/r);
    float lens = fall(bend*54.)*(.43+.83*noise2(vec2(r*221.,q.x*19.-t*4.)));
    float rim = fall(edge*341.)*2.8 + fall(edge*66.)*.84;
    float beam = fall(y*104.)*fall(x*3.3)*(1.-shadow);
    vec3 hot = mix(accent,vec3(1.,.77,.56),smoothstep(-.12,.16,x));
    vec3 col = hot*(disc*1.62+rim+lens+beam)*(1.-.4*sin(x*6.));
    col += primary*(.42*fall(edge*13.)+.32*fall(13.*y)*fall(3.*x));
    col += vec3(1.)*(sq(disc)*.51+sq(rim)*.24);
    return col*(1.-smoothstep(.46,.69,length(p*vec2(1.,1.56))));
}

vec3 shock(vec2 p, float t) {
    float r = length(p)+.0002;
    vec2 axis = p/r;
    float expansion = 1.-pow(1.-t,3.);
    float ray = noise2(axis*76.);
    float fine = noise2(axis*217.);
    float ridges = cloud(axis*7.+p*3.-t*1.8);
    float plume = cloud(axis*19.+p*8.-t*3.);
    float front = (.39+.37*ridges+.09*plume)*expansion;
    float shell = fall((r-front)*52.)*sq(plume+.14)*1.7;
    float stream = sq(ridges+.12)*(.17+sq(ray)*2.+sq(fine));
    float rays = stream*fall(5.*r)*(1.-smoothstep(front,front+.16,r));
    float peak = fall((t-.115)*6.6);
    float disk = fall(p.y*155.)*fall(p.x*3.6)+.22*fall(p.y*28.)*fall(p.x*2.);
    float core = fall(r*21.)*(1.+peak*6.) + peak*disk*2.3;
    vec3 col = mix(primary,accent,ridges)*(shell+rays*4.)*(1.-t);
    col += vec3(1.,.86,.75)*core*2.+accent*fall(r*6.)*peak*2.;
    return col*(1.-smoothstep(.8,1.08,r));
}

void main(){
    vec2 p = FlutterFragCoord().xy/720.;
    float t = track.x;
    float cover = 0.;
    vec3 col;
    if(track.y<.5) col = spiral(p,t);
    else if(track.y<1.5) col = nebula(p,t);
    else if(track.y<2.5) col = horizon(p,t,cover);
    else col = shock(p,t);
    vec3 light = 1.-exp(-max(col,vec3(0.))*track.z);
    float alpha = max(max(light.r,light.g),max(light.b,min(1.,cover*track.z)));
    frag = vec4(light,alpha);
}
