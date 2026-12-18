#version 460 core
#include <flutter/runtime_effect.glsl>

// Translucent material behind the emitters. The local clock is also used
// by particle_batch.dart, so pausing the hit freezes the turbulent fields.
uniform vec4 track; // local time, material, variant, gain
uniform vec3 primary;
uniform vec3 accent;
out vec4 frag;

float rand2(vec2 x) {
    vec3 z = fract(x.xyx*vec3(.1031,.1030,.0973));
    z += dot(z,z.yzx+33.33);
    return fract((z.x+z.y)*z.z);
}

float noise2(vec2 p) {
    vec2 i=floor(p), f=fract(p);
    f*=f*(3.-2.*f);
    return mix(mix(rand2(i),rand2(i+vec2(1,0)),f.x),
               mix(rand2(i+vec2(0,1)),rand2(i+vec2(1,1)),f.x),f.y);
}

float fb(vec2 p){
    float v=.0, a=.51;
    for(int i=0;i<5;i++){
        v+=noise2(p)*a;
        p=mat2(1.67,1.27,-1.27,1.67)*p+vec2(8.37,13.4);
        a*=.51;
    }
    return v;
}

float fall(float x){return exp(-abs(x));}
float sq(float x){return x*x;}
float ease(float t){return 1.-pow(1.-clamp(t,0.,1.),3.);}
vec3 thermal(float f) {
    float k=max(f,0.);
    return primary*k*.94+accent*sq(k)*.52+vec3(1.,.89,.68)*pow(k,5.)*.18;
}

void main(){
    vec2 p=FlutterFragCoord().xy/720.;
    int mode=int(track.y);
    int variant=int(track.z);
    float t=track.x, u=ease(t), r=length(p)+.0001;
    vec3 col=vec3(0.);
    float absorb=0.;
    float vignette=1.-smoothstep(.65,.87,r);
    if(mode==0){
        // Shear the noise coordinates to roll the fire around the updraft.
        float h=(variant==0?.1:.29)-p.y;
        float w=variant==1?.34:.20;
        vec2 v=vec2(p.x*8.,h*4.-t*5.);
        float plume=fb(v);
        float tongues=fb(v*2.5+vec2(4.*plume,plume));
        float f=(plume+.66*tongues-.24-abs(p.x+.15*(plume-.5))/w*.54
            -.58*h/(.25+.75*u));
        float body=smoothstep(-.08,.085,h)*(1.-smoothstep(.18,.75,h));
        col=thermal(f*1.45)*body;
    }else if(mode==1){
        vec2 q=p/(.12+.65*u);
        float n=fb(q*4.1+vec2(0.,t*2.3));
        float g=fb(q*14.+n*5.);
        float front=length(q)-.43-.51*(n-.48);
        float heat=fall(front*6.4)*(.17+g)*(.54+n);
        col=thermal(heat*(variant==1?1.61:1.08)+fall(8.*r)*(1.-t)*1.65)*(1.-t);
        absorb=.7*fall(7.*front)*t;
    }else if(mode==2){
        vec2 q=p;
        if(variant==2)q.y+=.44;
        if(variant==3)q.x-=t*1.6;
        float n=fb(q*vec2(3.6,6.)+vec2(.3,t*1.27));
        float g=fb(q*12.+vec2(n*4.,n*2.+t));
        float haze=smoothstep(.18,.89,.58*n+.42*g);
        float a=variant>1?fall(3.7*q.y):fall(length(q*vec2(2.2,1.86)));
        absorb=haze*a*1.42;
        col=mix(primary,accent,g*g)*sq(haze)*a*(variant==0?.38:1.05);
        vignette=1.-smoothstep(.67,.94,length(p*vec2(.55,1.)));
    }else if(mode==3){
        float m=fb(vec2(3.*p.x-t,1.8*p.y+t*.24));
        float curtain=fall((p.y+.21*sin(5.*p.x+t*4.)+m*.38)*5.);
        float line=noise2(vec2(p.x*114.+p.y*31.,t*1.3));
        col=mix(primary,accent,m)*(variant==0?curtain*(.27+line*.42):m*.41*(.79-p.y));
        vignette=1.-smoothstep(.68,.94,length(p*vec2(.55,1.)));
    }else if(mode==4||mode==5){
        vec2 q=mode==4?p:p.yx;
        if(mode==4 && variant==2)q.y-=.0396*q.x*q.x;
        float width=mode==4?(variant==1?.03:.012):(variant==0?.124:.047);
        float g=fb(vec2(q.x*5.-t*7.,q.y*31.));
        float d=abs(q.y+(g-.5)*width*.42)/width;
        float l=fall(.64*d)*(.45+g)+fall(d*5.)*.96;
        col=thermal(l*.93);
        vignette=(1.-smoothstep(.16,mode==4?.285:.48,abs(q.y))) *
             (1.-smoothstep(.84,mode==4?1.68:1.32,abs(q.x)));
        if(mode==5)vignette*=1.-smoothstep(.19,.63,q.x);
        if(mode==4 && variant==2)vignette*=fall((q.x-(1.75*u-.875))*3.6);
    }else if(mode==6){
        float radius=variant==0?.23*(1.-.59*u):variant==1?.47:.395;
        float g=fb(p*9.+t);
        float lace=fb(p*31.+g*4.);
        float d=r-radius+.045*(g-.5);
        col=thermal(fall(d*32.)*(g+lace*.84)+fall(d*8.)*.26);
        absorb=(1.-smoothstep(-.12,.01,d))*(variant==0?.79:.34);
    }else if(mode==7){
        vec2 q=p-vec2(.47*(u-.65),.05);
        float g=fb(6.*q+vec2(-t,t));
        float foam=fb(q*22.+g*3.);
        float d=variant==0?abs(length(q)-.34+.13*(g-.5)):abs(q.x+.21*(g-.5));
        col=thermal(fall(d*11.)*(.36+g*foam*2.))*fall(p.y*1.53);
    }else if(mode==8){
        float g=fb(p*5.+t*.34);
        float caustic=abs(fb(p*21.+g*2.)-.51);
        float body=fall(length((p-vec2(0.,.14))*vec2(4.7,3.75)));
        col=(primary*.78+accent*fall(caustic*28.)*1.1)*body;
    }else{
        vec2 q=p;
        if(variant==1)q.y*=3.7;
        if(variant==2)q.x+=.046*sin(8.*q.y+t*5.);
        float rr=length(q);
        float d=variant==2?abs(q.x)-.14+.3*q.y:rr-.32;
        vec2 v=vec2(d*32.,(variant==2?q.y:rr)*6.-5.*t);
        float n=fb(v+fb(v*.6+q)*1.22);
        col=thermal(fall(d*13.)*(.45+n))*fall(1.6*abs(p.y));
        if(variant==0)absorb=.78*(1.-smoothstep(.19,.326,rr));
    }
    float gain=track.w*vignette;
    vec3 rgb=1.-exp(-max(vec3(0.),col)*gain);
    float a=max(max(rgb.r,rgb.g),max(rgb.b,min(1.,absorb*gain)));
    frag=vec4(rgb,a);
}
