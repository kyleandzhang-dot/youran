#version 460 core
#include <flutter/runtime_effect.glsl>

// Per-track uniforms. See _TrackPlan.paint for the matching layout.
uniform vec4 timing; // seconds, module index, progress, intensity
uniform vec4 geometry; // origin x/y, signed horizontal scale, vertical scale
uniform vec4 palette;
uniform vec4 highlight;
out vec4 frag;
#define t timing.x
#define primary palette.rgb
#define accent highlight.rgb
#define S smoothstep
#define sat(x) clamp(x,0.,1.)
float rnd(vec2 a){vec3 p=fract(a.xyx*vec3(.1031,.103,.0973));p+=dot(p,p.yzx+33.33);return fract((p.x+p.y)*p.z);}
float n(vec2 p){vec2 f=fract(p),i=floor(p);
f=f*f*(3.-2.*f);
return mix(mix(rnd(i),rnd(i+vec2(1,0)),f.x),mix(rnd(i+vec2(0,1)),rnd(i+vec2(1,1)),f.x),f.y);}
float fb(vec2 p){return .55*n(p)+.26*n(p*2.17)+.13*n(p*4.61)+.06*n(p*10.1);}
mat2 rot(float x){return mat2(cos(x),sin(x),-sin(x),cos(x));}

vec3 line(float x,float w,vec3 hue){float z=abs(x)/w;return hue*(.62*exp(-z*.13)+.32*exp(-z*.031))+vec3(1.,.84,1.)*1.5*exp(-z);}
vec3 lens(vec2 p){float r=length(p);return primary*.014/(r+.009)+vec3(.9,.75,1.)*(exp(-r*80.)*6.+2.*exp(-abs(p.y)*480.-abs(p.x)*9.)+exp(-abs(p.x)*720.-abs(p.y)*17.));}


float sq(float a){return a*a;}
float env(float u){return S(0.,.12,u)*(1.-S(.58,1.,u));}
float ray(float d,float w){return exp(-abs(d)/w);}
float rise(float x){return 1.-pow(1.-sat(x),3.);}
vec3 edge(float d,float w){return line(d,w,primary)*.58;}
vec3 orb(vec2 p,float u){
float a=atan(p.y,p.x),r=length(p),m=fb(p*25.+t);
float radius=.16*rise(u*4.)*(1.-S(.68,1.,u));
vec3 g=edge(r-radius+.018*(m-.5),.002)*(1.+m)+.36*lens(p);
for(int j=0;j<4;j++){float f=fract(a/6.283+float(j)*.25+t*.38);
g+=edge(r-radius-.22*f*f,.001)*sq(1.-f);}
return g*env(u);}
vec3 seal(vec2 p,float u){
p/=max(.03,rise(u*4.));float r=length(p),a=atan(p.y,p.x)+t*.53;
float z=abs(fract(a/6.283*12.)-.5),q=cos(z*.5236);
float v=ray(r-.257,.0013)+.8*ray(r-.267,.0009)+ray(r-.208,.001);
v+=ray(r*q-.234,.0009)+ray(z-.29,.023)*S(.213,.22,r)*(1.-S(.245,.251,r));
v+=ray(r-.155-.046*cos(a*6.),.0011)+ray(r-.155+.046*cos(a*6.),.0011);
v+=ray(r-.221,.006)*step(.55,cos(a*144.));
return (accent*v+primary*.22*ray(r-.236,.055))*env(u);}
vec3 cut(vec2 p,float u){
float x=p.x,y=p.y+.032*x*x;
float front=-1.1+2.35*S(0.,.26,u);
float m=fb(vec2(x*9.-t*6.,y*34.+t));
float k=.085*S(.08,.43,u)*(1.-S(.46,.98,u))*(1.-S(.0,1.,abs(x)))*(.8+.4*m);
float f=S(x-.045,x+.07,front)*(1.-S(.4+m*.25,1.,u));
vec3 z=edge(y,.0015)*.95+line(abs(y)-k,.0016,mix(primary,accent,m*.82))*(.36+m);
for(int j=0;j<4;j++){float l=float(j);float b=fb(vec2(x*10.,floor(t*16.)+l*9.));
float h=(mod(float(j),2.)==0.?1.:-1.)*(k+.008+.016*l)+.12*(b-.5);
z+=edge(y-h,.00085)*(.3+.45*sin(x*8.+l)*sin(x*8.+l));}
return f*z+lens(vec2(x-front,y))*.86;}
vec3 bolt(vec2 p,float u){
float y=p.y,h=floor(u*16.);
float x=p.x-(fb(vec2(y*9.,h))-.5)*.26*S(0.,.17,y)-.012*(n(vec2(y*110.,h))-.5);
vec3 z=line(x,.0026,primary)+primary*.52*ray(x,.07);
for(int j=0;j<5;j++){float i=float(j),g=.065+.068*i-y;
float b=x+(mod(float(j),2.)==0.?1.:-1.)*g*(.67+.2*sin(i+h))+(fb(vec2(y*24.,h+7.*i))-.5)*min(.16,abs(g)*2.);
z+=line(b,.00094,primary)*S(-.008,.012,g)*(1.-S(.028,.27,g));}
return (z*S(-.008,.006,y)*S(.56-u*6.,.59-u*6.,y)+lens(p)*.65)*(.7+.3*cos(h*6.))*env(u);}
vec3 wings(vec2 p,float u){
float spread=.15+.85*rise(u*3.);
p.x=abs(p.x)/spread;
float x=p.x,y=p.y+.05-.065*sin(6.28*u)*x*2.;
vec3 col=vec3(0.);
float turb=fb(vec2(x*18.-t*2.,y*14.+t*3.));
for(int j=0;j<16;j++){
float f=float(j)/15.,w=.56-.31*f,q=x/w;
float e=.08*sin(4.*q)+q*(.13-.27*f)+.21*pow(min(q,1.),4.)*(1.-.72*f);
float d=abs(y-e+(turb-.5)*.037*q);
float a=S(.0,.09,q)*(1.-S(.88,1.,q));
col+=a*(primary*ray(d,.012*(1.-sat(q))+.001)*.55+accent*ray(d,.0013)*.58);
}
float body=x-.035*exp(-sq((y-.05)*10.));
col+=edge(body,.0015)*S(-.21,.04,y)*(1.-S(.05,.15,y));
for(int j=0;j<4;j++){float f=float(j);col+=edge(x+.12*y*f+.042*sin(y*20.+f+t*4.),.0012)*S(-.36,-.18,y)*(1.-S(-.12,.03,y));}
return (col+.36*lens(vec2(x,y-.055)))*env(u);}
vec3 fire(vec2 p,float u){
float y=p.y/(.12+.88*rise(u*3.));
vec2 q=vec2(p.x*11.,y*6.-t*5.);
float b=fb(q+fb(q*1.7)*2.);
float f=sat((.185-abs(p.x+.032*sin(y*20.-t*6.))-.327*y)*5.+1.56*(b-.55));
return (primary*f*f*1.45+accent*pow(f,6.)*.95+primary*.15*f)*S(-.015,.04,y)*(1.-S(.31,.59,y))*env(u);}
vec3 frost(vec2 p,float u){
vec3 z=vec3(0.);
for(int j=0;j<13;j++){float f=float(j)-6.,seed=rnd(vec2(f,2.));
vec2 q=rot(f*.136)*(p-vec2(f*.027,0.));
float l=(.52-.029*abs(f))*(.65+.46*seed)*rise((u-.025*abs(f))*4.);
float y=q.y/max(.001,l);
float w=(.02+.026*seed)*(1.-.55*y);
float d=max(max(abs(q.x)-w,q.y-l+abs(q.x)*2.7),-q.y);
float k=1.-S(-.002,.001,d);
vec3 glass=mix(primary*.15,accent*.85,S(-.002,.002,q.x-.3*w*sin(y*7.+f)))*(.4+.6*y);
glass+=primary*.26*step(.58,fb(q*34.+seed));
z=mix(z,glass,k)+edge(d,.00095)*.55+accent*ray(q.x-.18*w,.001)*k;
}
return z*env(u);}
vec3 particles(vec2 p,float u,bool snow){
vec3 z=vec3(0.);
for(int i=0;i<3;i++){
float j=float(i);
vec2 v=snow?p*vec2(22.,15.)+vec2(-4.,7.)*t*(.5+j*.34):vec2(atan(p.y,p.x)*15.,length(p)*11.-rise(u)*7.*(1.+j*.32));
vec2 cell=floor(v);float h=rnd(cell);
vec2 q=fract(v)-.17-.64*vec2(h,rnd(cell+4.));
float r=length(q*vec2(1.,snow?.74:.19+u*.76));
z+=mix(primary,accent,h)*step(.63,h)*ray(r,.012+.028*h)*(snow?1.:S(.01,.12,length(p))*(1.-S(.32,.57,abs(length(p)-rise(u)*.62))));}
return z*env(u);}

void main(){
vec2 p=(FlutterFragCoord().xy-geometry.xy)/geometry.zw;
vec2 q=rot(palette.w)*p;
int k=int(timing.y);
float u=timing.z;
float mask=1.;
float r=length(q);
vec3 l=vec3(0.);
if(k == 0){l=orb(q,u);mask*=1.-.98*env(u)*(1.-S(.125,.17,r));}
if(k == 1){l=cut(q,u);mask*=1.-.82*env(u)*(1.-S(.01,.085,abs(q.y)));}
if(k == 2)l=bolt(q,u);
if(k == 3)l=env(u)*(line(q.y,.009,primary)+line(abs(q.y)-.035,.0015,accent));
if(k == 4)l=fire(q,u);
if(k == 5)l=frost(q,u);
if(k == 6)l=wings(q,u);
if(k == 7)l=seal(q,u);
if(k == 8){float h=r-.49*rise(u*1.7);l=env(u)*(edge(h,.0018)+primary*.6*ray(h,.11)*fb(q*41.+t)+primary*.22*step(h,0.));}
if(k == 9){float dr=r-.46*rise(u);l=(line(dr,.002,primary)*fb(q*27.)+lens(q)*.58+accent*.23*ray(dr,.066))*sq(1.-u);}
if(k == 10){float dr=length(q*vec2(1.,4.))-.74*rise(u);l=(edge(dr,.0022)+edge(dr+.028,.001)*.42)*sq(1.-u);}
if(k == 11||k == 12)l=particles(q,u,k == 12);
if(k == 13)l=lens(q)*(1.-u)*.72;

vec3 light=1.24*l*timing.w/(1.+.78*l*timing.w);
float alpha=clamp(max(1.-mask,max(light.r,max(light.g,light.b))),0.,1.);
frag=vec4(min(light,vec3(alpha)),alpha);
}
