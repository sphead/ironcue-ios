#include <metal_stdlib>
using namespace metal;

// The iron in real 3D (approved Dec 24): the light and the shapes, exactly as in the approved preview.
// Same as Android ui/IronGL.kt. Painted by IronMetal.swift.

struct IronIn { float f, ang, H, V, X, al; int K; int pad; };
struct IronVertex { float4 a [[attribute(0)]]; float4 b [[attribute(1)]]; float4 r [[attribute(2)]]; };
struct IronOut { float4 pos [[position]]; float3 w; float3 q; float3 p0; float ao; };

constant float3 RED = float3(.80, .085, .165);
constant float3 STEEL = float3(.50, .50, .55);

static float2 ro(float2 v,float t){float c=cos(t),s=sin(t);return float2(v.x*c-v.y*s,v.x*s+v.y*c);}
static float turn(float x,float y){return x-y*floor(x/y);}

vertex IronOut ironVertex(IronVertex v [[stage_in]], constant IronIn &u [[buffer(3)]]) {
    IronOut o;
    o.q = mix(v.a.xyz, v.b.xyz, u.f) * 1.7; o.p0 = v.r.xyz * 1.7; o.ao = mix(v.a.w, v.b.w, u.f);
    float3 p = o.q; p.xz = ro(p.xz, -u.ang); p.yz = ro(p.yz, -.12); o.w = p / .94;
    float d = 6. - o.w.z;
    o.pos = float4(o.w.xy * 6. / 1.475, (-o.w.z * 1.2 + d) * .5, d);
    return o;
}

/// The shape as a formula, for exact normals at every pixel.
struct Iron {
float V,X;int K;
float st(float a,float x){float e=max(fwidth(x),.004);return smoothstep(a-e,a+e,x);}
float sm(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}
float bx(float x,float y,float e){float2 d=float2(x,y)+e;return min(max(d.x,d.y),0.)+length(max(d,0.))-e;}
float cyl(float3 p,float r,float h,float e){return bx(length(p.yz)-r,abs(p.x)-h,e);}
float hx(float2 p,float r){const float3 k=float3(-.8660254,.5,.5773503);p=abs(p);p-=2.*min(dot(k.xy,p),0.)*k.xy;p-=float2(clamp(p.x,-k.z*r,k.z*r),r);return length(p)*sign(p.y);}
float sg(float3 p,float3 a,float3 b){float3 q=p-a,c=b-a;return length(q-c*clamp(dot(q,c)/dot(c,c),0.,1.));}
float rb(float3 p,float3 b,float r){float3 q=abs(p)-b+r;return length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.)-r;}
float hm(float3 p){float3 q=p*2.7;return sin(q.x+1.7*sin(q.y*1.3))*sin(q.y*1.1+1.3*sin(q.z))*sin(q.z*1.2+q.x*.7);}
float fg(float3 p,float V){p.y+=.12;float r=pow(1.-V,1.3);float b=mix(length(p+float3(0,.3,0))-.74,rb(p+float3(0,.3,0),float3(.92,.58,.66),.16),1.-smoothstep(0.,.75,V));
b=-sm(-b,p.y+.92,.08);float3 h=p-float3(0,mix(-.30,.52,smoothstep(.1,.9,V)),0);h.y*=.92;float t=length(float2(length(h.xy)-.46,h.z))-mix(.24,.125,V);
float d=sm(b,t,mix(.42,.16,V));if(r>.001)d+=r*(.13*hm(p)+.035*hm(p*2.6+1.));return d*mix(.55,.95,V);}
float db(float3 p){p.xy=ro(p.xy,.42);float h=cyl(p,.12,.8,.03);float3 q=float3(abs(p.x)-.86,p.yz);h=min(h,bx(hx(q.zy,.55),abs(q.x)-.33,.10));
return min(h,cyl(q+float3(.37,0,0),.24,.05,.03));}
float hd(float3 p){p.y+=.05;float3 q=float3(abs(p.x),p.yz);float d=cyl(p-float3(0,-.62,0),.17,.60,.05);d=min(d,cyl(q-float3(.66,-.62,0),.23,.06,.04));
d=min(d,sg(q,float3(.70,-.62,0),float3(.10,.62,0))-.075);return min(d,length(float2(length(p.xy-float2(0,.80))-.21,p.z))-.075);}
float pl(float3 p,float s){float E=smoothstep(0.,1.,s),g=mix(.76,1.,E),h=mix(.52,.09,E);p.y+=.38*(1.-E);p/=g;p.xz=ro(p.xz,.6);p.xy=ro(p.xy,.2);
float l=length(p.xy),w=abs(p.z),d=bx(l-1.02,w-h,.04);d=min(d,length(float2(l-.94,max(w-(h-.09),0.)))-.15);d=min(d,bx(l-.34,w-h-.06,.04));
d=-sm(-d,-(mix(-.2,.13,smoothstep(.35,.85,s))-l),.03);float a=turn(atan2(p.y,p.x),2.0944)-1.0472;
d=-sm(-d,sg(float3(l*float2(cos(a),sin(a)),0),float3(.6,-.2,0),float3(.6,.2,0))-mix(-.2,.1,smoothstep(.45,.95,s)),.04);return (d+(E<1.?(1.-E)*.10*hm(p):0.))*g;}
float map(float3 p){if(K==0)return fg(p,V);float M=K==2?smoothstep(0.,.35,X):X*X*(3.-2.*X),d=0.;if(M<1.)d=fg(p,.02)*(1.-M);
if(M>0.)d+=M*(K==1?db(p):K==2?pl(p,X):hd(p));if(K!=2)d+=sin(3.14159*M)*.06*sin(5.*p.x+1.)*sin(5.*p.y+2.);return d;}
float3 fin(float3 p){if(K==0)return mix(RED,STEEL,st(.415,p.y));if(K==1){p.xy=ro(p.xy,.42);return mix(STEEL,RED,st(.51,abs(p.x)));
}if(K==2)return mix(STEEL,RED,st(.34,length(p)));return mix(RED,STEEL,st(-.41,p.y));}
float env(float3 r){float e=.10+.40*smoothstep(.6,1.,r.z)*(.75+.5*r.x+.4*r.y)+.42*smoothstep(-.5,.9,r.y);e+=1.7*smoothstep(.55,1.,r.y+.25*r.x);
e+=.95*(1.-smoothstep(.0,.13,abs(r.x-.62)-.08))*smoothstep(-.7,.1,r.y);e+=.5*(1.-smoothstep(.0,.15,abs(r.x+.75)-.05));return e;}
};

fragment float4 ironLit(IronOut i [[stage_in]], constant IronIn &u [[buffer(0)]]) {
    Iron s; s.V = u.V; s.X = u.X; s.K = u.K;
    float3 w=i.w,q=i.q,p0=i.p0;float ao=i.ao,H=u.H,V=u.V,ang=u.ang,al=u.al;int K=u.K;
float2 e=float2(1,-1)*.0025;float3 N=e.xyy*s.map(q+e.xyy)+e.yyx*s.map(q+e.yyx)+e.yxy*s.map(q+e.yxy)+e.xxx*s.map(q+e.xxx);N.xz=ro(N.xz,-ang);N.yz=ro(N.yz,-.12);
N=normalize(N);float3 rd=normalize(w-float3(0,0,6)),r=reflect(rd,N);
float3 m=mix(float3(.27,.23,.24),s.fin(p0),K==0?smoothstep(.15,.95,V+.25*sin(q.x*3.+q.y*4.)*(1.-V)):V*V*(3.-2.*V));
float h=clamp(H,0.,1.),x=max(H-1.,0.);m=mix(STEEL*.9,m,h);float fc=max(dot(N,-rd),0.),k=pow(1.-fc,4.),v=s.env(r);
float3 c=m*(v*1.05+.10)*mix(.42,1.,ao)+float3(1.,.93,.94)*(smoothstep(1.2,2.3,v)*.55+k*.35*v);float wh=pow(fc,2.5)*mix(.35,1.,ao);
float3 hot=mix(float3(.62,.03,.02),float3(1.35,.33,.05),wh)+float3(.75,.55,.12)*pow(fc,7.)*ao*ao;c=mix(c,hot+c*.30+float3(1.,.8,.5)*smoothstep(1.3,2.3,v)*.45,x*.92);c=c/(1.+.22*c);
return float4(pow(max(c,float3(0)),float3(.82)),1)*al;
}
fragment float4 ironFlat() { return float4(1); }

struct QuadIn { float4 box; float4 col; float2 d; float2 pad; };
struct QuadOut { float4 pos [[position]]; float2 u; };
vertex QuadOut quadVertex(uint i [[vertex_id]], constant QuadIn &q [[buffer(0)]]) {
    float2 a = float2(i & 1 ? 1. : -1., i & 2 ? 1. : -1.);
    QuadOut o; o.pos = float4(a * q.box.zw + q.box.xy, 0, 1); o.u = float2(a.x * .5 + .5, .5 - a.y * .5); return o;
}
constexpr sampler smooth_(filter::linear, address::clamp_to_edge);
fragment float4 quadBlur(QuadOut i [[stage_in]], constant QuadIn &q [[buffer(0)]], texture2d<float> t [[texture(0)]]) {
    float s = 0, w = 0;
    for (int k = -8; k <= 8; k++) { float g = exp(-float(k * k) / 26.); s += t.sample(smooth_, i.u + q.d * float(k)).r * g; w += g; }
    return float4(s / w);
}
fragment float4 quadTint(QuadOut i [[stage_in]], constant QuadIn &q [[buffer(0)]], texture2d<float> t [[texture(0)]]) { return q.col * t.sample(smooth_, i.u).r; }
fragment float4 quadEdge(QuadOut i [[stage_in]], constant QuadIn &q [[buffer(0)]], texture2d<float> t [[texture(0)]]) {
    float a = 1, b = 0;
    for (int k = 0; k < 20; k++) { float g = float(k) * .31416, v = t.sample(smooth_, i.u + q.d * float2(cos(g), sin(g)) * 2.2).r; a = min(a, v); b = max(b, v); }
    return float4(b - a);
}
fragment float4 quadSoft(QuadOut i [[stage_in]], constant QuadIn &q [[buffer(0)]], texture2d<float> t [[texture(0)]]) {
    float e = t.sample(smooth_, i.u).r, g = 0;
    for (int k = 0; k < 24; k++) { float z = float(k) * .7, r = float(k) * .55 + 1.; g += t.sample(smooth_, i.u + q.d * float2(cos(z), sin(z)) * r).r / 24.; }
    return float4(min(1., e * .8 + g * .9));
}
