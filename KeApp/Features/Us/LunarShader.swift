// Same wave phases and petal pivots as 玫瑰水光 / 白山茶. Compile once, independent of the desktop Metal tools.
enum LunarShader {
    static let source = #"""
#include <metal_stdlib>
using namespace metal;
struct Vertex { float4 position [[position]]; float2 uv; };
vertex Vertex tideVertex(uint i [[vertex_id]]) {
  float2 uv=float2(i==1 ? 2. : 0.,i==2 ? 2. : 0.);
  return {float4(uv.x*2.-1.,1.-uv.y*2.,0.,1.),uv};
}
constant float3 sun=float3(1.78,.91,1.27);
constant float2 tideSize = float2(426.,181.);
constant float2 anchor = float2(155.4,99.);
constant float TAU=6.28318530718;
float3 seed(float2 p) {
  float3 h=fract(p.xyx*float3(.1031,.103,.0973));
  h+=dot(h,h.yzx+33.33);
  return fract((h.xxy+h.yzz)*h.zyx);
}
float sq(float s){return s*s;}
float blurSpot(float2 p) {return 1./sq(1.+dot(p,p));}
float oval(float2 d,float2 rad,float margin){
  d/=rad;
  return 1.-smoothstep(1.,sq(1.+margin),dot(d,d));
}
float2 rigid(float2 p,float2 center,float3 pose){
  float2 a=p-center-pose.xy;
  float s=sin(pose.z),c=cos(pose.z);
  return center+float2(c*a.x+s*a.y,c*a.y-s*a.x);
}
// Anisotropic ripples shorten toward the horizon. Independent wavelengths keep beats irregular.
float2 displace(float2 p,thread float3& light, float4 wave){
  float t=wave.x,k=wave.w;
  float x=p.x,y=p.y;
  float z=1.72*y/(1.+.006*y);
  float foreground=smoothstep(0.,125.,y);
  float2 a=p-anchor;
  float t1=.014*a.x+.081*a.y-1.43*t+.26;
  float t2=-.021*a.x+.132*a.y-1.03*t+1.9;
  float w1=sin(t1),w2=sin(t2);
  float w=.72*w1+.28*w2;
  float longWave=.78*cos(t1)+.22*cos(t2);
  float u=(z+1.35*w+.8*sin(.031*x+.071*y+t*.62))*k;
  float f1=sin(u*.48-.042*x-1.91*t+.54*cos(t1));
  float f2=cos(u*.73+.086*x-2.37*t+.9*sin(.033*x+t));
  float f3=sin(u*1.28-.114*x-1.85*t+.72*f1);
  float f4=sin(u*2.46+.185*x-3.27*t+.75*f2);
  float refl=exp(-sq((x-277.+15.*f1)/(83.+.22*y)));
  float height=smoothstep(.4,22.,y)*(.53+.56*foreground);
  float rippleF=.55*f1+.3*f2+.15*f3;
  float2 disp=float2(2.45*longWave-.9*f1+.36*f3,1.72*w+.39*rippleF+.09*f4);
  disp+=refl*sun.z*float2(3.4*rippleF+1.95*f2+.9*f4,.43*f2+.16*f3);
  float slope=.48*f1+.30*f2+.19*f3+.11*f4;
  float spec=smoothstep(.48,.98,slope+.17*w);
  float ridges=sin(u*2.66+.085*x-2.18*t+f2+f1+f3*.6);
  float caustic=smoothstep(.32,.95,.69*slope+.31*ridges+.09*w);
  light=float3(refl,caustic*.69+spec*.64,slope);
  return height*wave.z*disp;
}
// A sparse field of reflections. Each glint follows the underlying water, never the screen.
float3 glitter(float2 p,float refl,float slope,float4 wave){
  float2 g=float2(p.x*.043,(p.y*1.60/(1.+.0049*p.y))*.165);
  float2 id=floor(g);
  float3 h=seed(id);
  float f=wave.y*(.77+.79*h.z)+TAU*h.x;
  float pulse=.5+.5*sin(f+.7*cos(f*.47+6.*h.y));
  float live=smoothstep(.52,1.,pulse+.07*slope);
  float2 q=fract(g)-.5-(h.xy-.5)*float2(.42,.54);
  q.x+=.066*sin(f*1.14); q.y+=.046*cos(f);
  float keep=smoothstep(0.,.14,sun.y*(.8+.82*refl)-h.z);
  float2 d=q*float2(23.25,4.5+.026*p.y);
  d.y+=d.x*(.015+.035*sin(h.y*15.));
  float focus=.34+live*.75+.24*refl;
  float dotGlow=blurSpot(d/(focus*.87));
  float ray=blurSpot(d/float2(focus*(2.55+h.y*2.),.36));
  float halo=blurSpot(d/float2(3.35,2.25));
  float fall=smoothstep(.0,.14,.5-max(abs(q.x),abs(q.y)));
  float l=(dotGlow*1.18+ray*.94+halo*.24)*live*keep*fall;
  return float3(1.,.925,.68)*l;
}

float3 drift(float2 center,float2 amplitude,float tilt,float t) {
  float2 a=center-anchor;
  float p=.014*a.x+.081*a.y-1.43*t+.26;
  float q=-.021*a.x+.132*a.y-1.03*t+1.9;
  return float3(amplitude*float2(.78*cos(p)+.22*cos(q),.72*sin(p)+.28*sin(q)),
                tilt*(TAU/360.)*(.63*cos(p)-.37*cos(q)));
}

fragment float4 tideSurface(Vertex v [[stage_in]],texture2d<float> art [[texture(0)]],
                            constant float& seconds [[buffer(0)]]) {
  constexpr sampler linearSampler(coord::normalized,address::clamp_to_edge,filter::linear);
  float t=seconds*.79;
  float4 wave=float4(t,seconds*TAU/2.8,1.21,1.11);
  float2 uv=v.uv;
  float3 blossomPose=drift(anchor,float2(5.,3.),3.,t);
  float3 petalA=drift(float2(62.,105.),float2(5.6,2.46),4.32,t);
  float3 petalB=drift(float2(293.,128.),float2(6.55,3.09),4.05,t);
  float2 p=uv*tideSize;
  float3 light;
  float2 dw=displace(p,light,wave);
  float2 q=p-dw;
  float dry=0.;
  float2 f=rigid(p,anchor,blossomPose);
  // The whole cup and its rim move as a solid object, not as a wobbly piece of water.
  float2 delta=f-float2(155.,81.);
  float solid=max(oval(delta,float2(45.,29.),.39),oval(delta-float2(1.,11.),float2(48.,17.),.38));
  float2 b=rigid(p,float2(62.,105.),petalA);
  float2 c=rigid(p,float2(293.,128.),petalB);
  float l=oval(b-float2(62.,105.),float2(19.,7.4),.93);
  float r=oval(c-float2(293.,128.),float2(18.,7.4),.85);
  // Reflection trails below the base: reverse its tilt and fragment it into horizontal facets.
  float ref=oval(f-float2(155.,118.),float2(40.,15.),.65)*smoothstep(101.,122.,f.y);
  float2 wet=f-float2(155.,99.);
  float rip=length(wet*float2(1.,4.6));
  float ring=smoothstep(40.,51.,rip)*(1.-smoothstep(51.,88.,rip));
  float wakes=sin(rip*.53-wave.x*2.74+sin(wet.x*.096));
  q+=ring*wave.z*float2(.45,.29)*wakes;
  q=mix(q,float2(p.x-blossomPose.x-wet.y*blossomPose.z,p.y-blossomPose.y+wet.x*blossomPose.z)-dw*float2(1.8,1.1),ref);
  q=mix(q,f,solid);
  q=mix(q,b,l);
  q=mix(q,c,r);
  dry=max(solid,max(l,r));
  float depth=smoothstep(.4,21.,p.y)*(1.-smoothstep(137.,180.,p.y));
  float surface=(1.-dry)*depth;
  float3 rgb=art.sample(linearSampler,(q+float2(0.,245.))/426.).rgb;
  float bright=smoothstep(.85,1.,rgb.g);
  float silver=light.x*sun.z;
  float spec=light.y*(.26+silver*.87+.26*bright);
  float shade=(.028+.036*silver)*light.z-.016*(1.-bright);
  rgb+=surface*wave.z*(shade+ring*.032*wakes)*float3(.88,.97,1.);
  float shine=surface*sun.x;
  float3 sparkle=glitter(q,light.x,light.z,wave);
  float3 lum=float3(1.,.895,.69)*(.43*spec+.025*ring*wakes)+sparkle;
  rgb+=shine*lum*(float3(1.09)-rgb*.78);
  return float4(rgb,1.);
}
"""#
}
