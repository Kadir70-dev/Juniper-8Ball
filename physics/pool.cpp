// Replays must be bit-identical across architectures: never fuse multiply-add. Builds also pass -ffp-contract=off; this keeps
// toolchains that cannot take that flag (cgo's allow-list rejects it) correct too. Clang takes only the flag.
#if defined(__GNUC__) && !defined(__clang__)
#pragma GCC optimize("fp-contract=off")
#endif
#include "pool.h"
#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <cstring>
#include <initializer_list>
// wx,wy: top/back spin as the velocity the ball surface would roll at (a rolling ball has w = v). Slip is v - w.
struct Ball {double x=0,y=0,vx=0,vy=0,spin=0; int pocket=-1; double wx=0,wy=0;};
struct Pool {std::array<Ball,16> balls{}; int first=-1; unsigned rails=0; bool rail=false,moving=false;};
constexpr double W=800,H=400,R=10,dt=1./480;
constexpr double MAX_SPEED=1400;   // strike speed at power 1, px/s
constexpr double ROLL_A0=74,ROLL_A1=.13;   // rolling drag deceleration = ROLL_A0 + ROLL_A1 * speed, px/s^2
// Cloth sliding deceleration = mu_slide * g * scale. Scale: a 57.15 mm ball is 2R = 20 px, so 350 px/m. mu_slide 0.2 is a typical
// cloth value from the billiards-physics literature (quoted range 0.15 to 0.4, from memory, not re-checked against a source);
// treat it as a tuning assumption. 0.2 * 9.81 * 350 = 687 px/s^2. (v8 used 330.)
constexpr double SLIDE_A=687;
// Replays must be bit-identical across architectures, so the engine uses only IEEE +,-,*,/,sqrt and fmod
// (no libm hypot/sin/cos/pow, whose last bit differs between libraries) and is built with -ffp-contract=off.
static double len(double x,double y){return std::sqrt(x*x+y*y);}
static void sincos_det(double a,double &s,double &c){
 constexpr double pi=3.14159265358979323846,half=pi/2,half_lo=6.123233995736766e-17;
 a=std::fmod(a,2*pi);
 double q=std::nearbyint(a/half),r=(a-q*half)-q*half_lo,r2=r*r;
 double sn=r*(1+r2*(-1./6+r2*(1./120+r2*(-1./5040+r2*(1./362880+r2*(-1./39916800+r2*(1./6227020800.-r2/1307674368000.)))))));
 double cs=1+r2*(-.5+r2*(1./24+r2*(-1./720+r2*(1./40320+r2*(-1./3628800+r2*(1./479001600-r2/87178291200.))))));
 switch(((int(q)%4)+4)%4){case 0:s=sn;c=cs;break;case 1:s=cs;c=-sn;break;case 2:s=-sn;c=-cs;break;default:s=-cs;c=sn;}
}
constexpr double holes[6][2]={{0,0},{400,0},{800,0},{800,400},{400,400},{0,400}};
extern "C" {
Pool* pool_create(){auto p=new Pool;pool_rack(p);return p;}
void pool_free(Pool* p){delete p;}
void pool_rack(Pool* p){
 *p=Pool{};p->balls[0]={200,200};
 constexpr int order[]={1,10,3,6,8,14,9,2,13,5,7,11,4,15,12};
 int n=0;for(int i=0;i<5;i++)for(int j=0;j<=i;j++)p->balls[order[n++]]={560+i*17.4,200+(j-i*.5)*20.1};
}
static bool clear(Pool* p,int id,double x,double y){
 if(!std::isfinite(x+y)||x<R||x>W-R||y<R||y>H-R)return false;
 for(auto &h:holes)if(len(x-h[0],y-h[1])<24)return false;
 for(int i=0;i<16;i++){auto &b=p->balls[i];if(i!=id&&b.pocket<0&&len(b.x-x,b.y-y)<2*R+.01)return false;}
 return true;
}
int pool_place(Pool* p,double x,double y){if(p->moving||!clear(p,0,x,y))return 0;p->balls[0]={x,y};return 1;}
static int respot(Pool* p,int id){for(int x=560;x<780;x++)if(clear(p,id,x,200)){p->balls[id]={double(x),200};return 1;}
 for(int y=20;y<390;y+=21){
  for(int x=20;x<790;x+=21){
   if(clear(p,id,x,y)){p->balls[id]={double(x),double(y)};return 1;}
  }
 }
 return 0;
}
int pool_respot_eight(Pool* p){return respot(p,8);}
int pool_respot_nine(Pool* p){return respot(p,9);}
// vert in [-1,1]: -1 full draw, 0 stun (centre hit, no spin), +1 full follow. The tip offset at |vert|=1 is half a ball radius,
// which gives a spin velocity of 5/2*0.5 = 1.25 times the cue ball speed.
constexpr double VERT_SPIN=1.25;
int pool_strike_ex(Pool* p,double a,double power,double spin,double vert){
 if(p->moving||p->balls[0].pocket>=0||!std::isfinite(a+power+spin+vert)||power<=0||power>1||std::abs(spin)>1||std::abs(vert)>1)return 0;
 auto &b=p->balls[0];double s,co;sincos_det(a,s,co);b.vx=co*power*MAX_SPEED;b.vy=s*power*MAX_SPEED;b.spin=spin*120;
 b.wx=b.vx*vert*VERT_SPIN;b.wy=b.vy*vert*VERT_SPIN;
 p->first=-1;p->rails=0;p->rail=false;p->moving=true;return 1;
}
int pool_strike(Pool* p,double a,double power,double spin){return pool_strike_ex(p,a,power,spin,0);}
// Straight-line model of a struck ball with no spin on bare cloth, using the engine's own friction constants: distance
// covered and speed reached, stopping at `limit` px or when the ball is almost still. Used to size shots, not to simulate them.
static void roll_out(double v0,double limit,double &dist,double &speed){
 double v=v0,w=0,d=0,h=1./120;
 for(int i=0;i<1200&&v>1&&d<limit;i++){
  double slip=v-w;
  if(std::abs(slip)>1e-9){
   double dv=SLIDE_A*h,sg=slip>0?1.:-1.;
   if(3.5*dv>=std::abs(slip)){v=(5*v+2*w)/7;w=v;}
   else{v-=sg*dv;w+=sg*dv*2.5;}
  }else{v=std::max(0.,v-(ROLL_A0+ROLL_A1*v)*h);w=v;}
  d+=v*h;
 }
 dist=d;speed=v;
}
double pool_shot_power(double cue_to_ghost,double object_to_pocket,double alignment){
 if(!std::isfinite(cue_to_ghost+object_to_pocket+alignment))return .5;
 double align=std::max(.45,alignment),d,v;
 // Object ball must roll its distance to the pocket plus a margin (5 percent and 40 px).
 double lo=100,hi=MAX_SPEED;
 for(int i=0;i<14;i++){double mid=(lo+hi)/2;roll_out(mid,1e18,d,v);if(d>=object_to_pocket*1.05+40)hi=mid;else lo=mid;}
 double contact=std::min(MAX_SPEED,hi/align);
 lo=100;hi=MAX_SPEED;
 for(int i=0;i<14;i++){double mid=(lo+hi)/2;roll_out(mid,cue_to_ghost,d,v);if(v>=contact)hi=mid;else lo=mid;}
 return std::clamp(hi/MAX_SPEED,.2,.85);
}
// Cushions end in rounded jaw tips (radius KR, centre recessed KR behind the cushion line so a ball hugging the rail
// brushes the tip tangentially). A ball drops when its centre crosses the mouth line between the tips: the straight
// line between them for corners, the cushion line for side pockets.
constexpr double KR=4,KE=.7,KC=28,KS=30.7;
constexpr double tips[12][2]={{KC,-KR},{-KR,KC},{W-KC,-KR},{W+KR,KC},{W-KC,H+KR},{W+KR,H-KC},{KC,H+KR},{-KR,H-KC},
 {W/2-KS,-KR},{W/2+KS,-KR},{W/2-KS,H+KR},{W/2+KS,H+KR}};
// Cushion restitution falls with impact speed. Published cushion measurements put it near 0.9 for slow impacts and
// 0.6 to 0.75 around 4 m/s (quoted from memory, not re-checked against a source), so this is a tuning assumption:
// e = 0.90 - 0.00012 * v_n, floored at 0.6, with v_n in px/s (350 px/m: 1 m/s = 350 px/s). v7-v9 used a constant 0.85.
static double cushion_e(double vn){return std::max(.6,.9-.00012*std::abs(vn));}
static bool on_long_cushion(double x){return (x>=KC&&x<=W/2-KS)||(x>=W/2+KS&&x<=W-KC);}
// Ball motion for one micro-step of length h. Cushion hits, jaw-tip hits and captures are solved as exact
// time-of-impact events in order, so results do not depend on step phase or speed.
static void move_balls(Pool* p,double h){
 for(int i=0;i<16;i++){auto &b=p->balls[i];if(b.pocket>=0)continue;
 bool rail=false;
 double left=h;
 for(int guard=0;guard<8&&left>1e-12&&b.pocket<0;guard++){
  enum{NONE,WALL_X,WALL_Y,TIP,HOLE} what=NONE;double best=left;int which=0;
  // Pocket capture: a centre crossing the mouth line (or already past it).
  for(int k=0;k<6;k++){
   double cx=holes[k][0],cy=holes[k][1];bool side=k==1||k==4;double t=-1;
   if(side){double sy=cy==0?1:-1,w=(b.y-cy)*sy,vw=b.vy*sy;
    if(std::abs(b.x-cx)<KS){if(w<=0)t=0;else if(vw<0){t=-w/vw;if(std::abs(b.x+b.vx*t-cx)>=KS)t=-1;}}}
   else{double sx=cx==0?1:-1,sy=cy==0?1:-1,u=(b.x-cx)*sx,w=(b.y-cy)*sy,s=b.vx*sx+b.vy*sy;
    if(u>=-KR&&w>=-KR){if(u+w<=KC)t=0;else if(s<0)t=(KC-(u+w))/s;}}
   if(t>=0&&t<=best){best=t;what=HOLE;which=k;}
  }
  // Straight cushions (only where there is cushion, not in a mouth).
  if(b.vx!=0){double lim=b.vx<0?R:W-R,t=std::max(0.,(lim-b.x)/b.vx);
   double y=b.y+b.vy*t;if(y>=KC&&y<=H-KC&&t<best){best=t;what=WALL_X;}}
  if(b.vy!=0){double lim=b.vy<0?R:H-R,t=std::max(0.,(lim-b.y)/b.vy);
   double x=b.x+b.vx*t;if(on_long_cushion(x)&&t<best){best=t;what=WALL_Y;}}
  // Jaw tips.
  double sp2=b.vx*b.vx+b.vy*b.vy;
  if(sp2>0)for(int k=0;k<12;k++){
   double dx=b.x-tips[k][0],dy=b.y-tips[k][1],dv=dx*b.vx+dy*b.vy;if(dv>=0)continue;
   double cross=dx*b.vy-dy*b.vx,rr=(R+KR)*(R+KR),disc=sp2*rr-cross*cross;if(disc<=1e-7*sp2)continue;
   double t=std::max(0.,(-dv-std::sqrt(disc))/sp2);if(t<best){best=t;what=TIP;which=k;}
  }
  b.x+=b.vx*best;b.y+=b.vy*best;left-=best;
  if(what==HOLE){b.pocket=which;b.vx=b.vy=b.spin=b.wx=b.wy=0;}
  else if(what==WALL_X){b.x=b.vx<0?R:W-R;b.vy+=b.spin*(b.vx<0?1:-1)*.28;b.spin*=.5;double e=cushion_e(b.vx);b.vx*=-e;b.wx*=-e;rail=true;}
  else if(what==WALL_Y){b.y=b.vy<0?R:H-R;b.vx+=b.spin*(b.vy<0?-1:1)*.28;b.spin*=.5;double e=cushion_e(b.vy);b.vy*=-e;b.wy*=-e;rail=true;}
  else if(what==TIP){double nx=b.x-tips[which][0],ny=b.y-tips[which][1],l=len(nx,ny);nx/=l;ny/=l;
   double vn=b.vx*nx+b.vy*ny;b.vx-=(1+KE)*vn*nx;b.vy-=(1+KE)*vn*ny;double wn=b.wx*nx+b.wy*ny;b.wx-=(1+KE)*wn*nx;b.wy-=(1+KE)*wn*ny;b.spin*=.5;rail=true;}
  else break;
 }
 if(b.pocket>=0)continue;
 if(rail&&p->first>=0){p->rail=true;if(i)p->rails|=1u<<i;}
 // Cloth friction. A slipping ball (v != w) is pushed along the slip direction until it rolls at (5v+2w)/7; w gains
 // 5/2 of the speed change (solid sphere). A rolling ball feels rolling drag.
 double ux=b.vx-b.wx,uy=b.vy-b.wy,slip=len(ux,uy);
 if(slip>1e-9){
  double dv=SLIDE_A*h;
  if(3.5*dv>=slip){double fx=(5*b.vx+2*b.wx)/7,fy=(5*b.vy+2*b.wy)/7;b.vx=b.wx=fx;b.vy=b.wy=fy;}
  else{double ex=ux/slip,ey=uy/slip;b.vx-=ex*dv;b.vy-=ey*dv;b.wx+=ex*dv*2.5;b.wy+=ey*dv*2.5;}
 }else{
  double speed=len(b.vx,b.vy),drag=ROLL_A0+ROLL_A1*speed;
  double k=speed>0?std::max(0.,1.-drag*h/speed):0;
  b.vx*=k;b.vy*=k;b.wx=b.vx;b.wy=b.vy;
 }
 b.spin*=h==dt?.9992:1-.0008*(h/dt);
 // A ball that stops beyond the cushion line is over a pocket mouth with nothing under it: it drops into the nearest hole.
 if(b.vx==0&&b.vy==0&&b.wx==0&&b.wy==0&&(b.x<R-1e-9||b.x>W-R+1e-9||b.y<R-1e-9||b.y>H-R+1e-9)){
  int best=0;double bd=1e18;for(int k=0;k<6;k++){double d=len(b.x-holes[k][0],b.y-holes[k][1]);if(d<bd){bd=d;best=k;}}
  b.pocket=best;b.spin=0;}
 }
}
// Ball-ball contacts are gathered first and solved together (projected Jacobi),
// so simultaneous contacts do not depend on ball numbering. Each contact's relaxation weight is shared by both balls, so momentum is conserved. A lone contact reduces to restitution 0.95.
struct Contact{int i,j;double nx,ny,vn0,lambda;};
static void collide(Pool* p){
 std::array<Contact,120> c;int n=0;
 std::array<double,16> dx{},dy{};std::array<int,16> count{},active{};
 for(int i=0;i<16;i++)for(int j=i+1;j<16;j++){auto &a=p->balls[i];auto &b=p->balls[j];if(a.pocket>=0||b.pocket>=0)continue;
  double x=b.x-a.x,y=b.y-a.y,d=len(x,y);if(d>=2*R)continue;
  double nx=d>1e-8?x/d:1,ny=d>1e-8?y/d:0,over=(2*R-d)*.5;
  dx[i]-=nx*over;dy[i]-=ny*over;dx[j]+=nx*over;dy[j]+=ny*over;count[i]++;count[j]++;
  // Impulse acts along the line of centres at the instant of first touch: rewind by tau, the time since the
  // distance was exactly 2R (positive root of |dp-dv*tau|=2R), so cut angles do not depend on step overlap.
  double ux=b.vx-a.vx,uy=b.vy-a.vy,aa=ux*ux+uy*uy,q=x*ux+y*uy;
  double ix=nx,iy=ny;
  if(aa>1e-9&&q<0){double tau=std::min((q+std::sqrt(q*q+aa*(2*R*2*R-d*d)))/aa,dt);
   double cx=x-ux*tau,cy=y-uy*tau,cl=len(cx,cy);if(cl>1e-8){ix=cx/cl;iy=cy/cl;}}
  c[n++]={i,j,ix,iy,ux*ix+uy*iy,0};
 }
 if(!n)return;
 for(int i=0;i<16;i++)if(count[i]){p->balls[i].x+=dx[i]/count[i];p->balls[i].y+=dy[i]/count[i];}
 int m=0;
 for(int k=0;k<n;k++)if(c[k].vn0<0){c[m++]=c[k];if(c[k].i==0&&p->first<0)p->first=c[k].j;}
 for(int k=0;k<m;k++){active[c[k].i]++;active[c[k].j]++;}
 for(int iter=0;iter<16&&m;iter++){
  std::array<double,16> dvx{},dvy{};
  for(int k=0;k<m;k++){auto &t=c[k];auto &a=p->balls[t.i];auto &b=p->balls[t.j];
   double vn=(b.vx-a.vx)*t.nx+(b.vy-a.vy)*t.ny,want=-.95*t.vn0;
   double w=1./std::max(active[t.i],active[t.j]);
   double next=std::max(0.,t.lambda+(want-vn)*.5*w),step=next-t.lambda;t.lambda=next;
   dvx[t.i]-=t.nx*step;dvy[t.i]-=t.ny*step;dvx[t.j]+=t.nx*step;dvy[t.j]+=t.ny*step;
  }
  for(int i=0;i<16;i++){p->balls[i].vx+=dvx[i];p->balls[i].vy+=dvy[i];}
 }
}
void pool_step(Pool* p){
 if(!p->moving)return;
 for(int sub=0;sub<4;sub++){
  // No ball travels more than half a radius per micro-step; at legal speeds this is exactly one step.
  double fast=0;for(auto &b:p->balls)if(b.pocket<0)fast=std::max(fast,len(b.vx,b.vy));
  int steps=std::clamp(int(std::ceil(fast*dt/(R*.5))),1,4096);
  for(int s=0;s<steps;s++){move_balls(p,dt/steps);collide(p);}
 }
 p->moving=false;for(auto &b:p->balls)if(b.pocket<0&&(b.vx||b.vy||b.wx||b.wy))p->moving=true;
}
#define SIM_VERSION 10
#define STR2(x) #x
#define STR(x) STR2(x)
__attribute__((used)) const char pool_sim_tag[]="JUNIPER_SIM_VERSION=" STR(SIM_VERSION);
int pool_version(){return SIM_VERSION;}
unsigned long long pool_replay_digest_trace(double out[4],PoolTick tick,void* user){
 Pool* p=pool_create();unsigned long long h=1469598103934665603ull;
 // Three break-style shots (the last two with draw and follow), then four jaw and pocket scenarios: rail-hugging into a corner, a clip of a side-pocket tip,
 // a shallow corner shot and a straight side-pocket drop.
 const double shots[3][4]={{0.0,1.0,0.0,0.0},{0.31,0.6,-0.5,-0.8},{-0.7,0.8,1.0,0.6}};   // angle, power, side spin, top/back spin
 const double setups[4][6]={{2,150,10,-450,0,0},{3,424,150,0,-600,0},{4,700,40,450,-120,0},{5,400,300,30,600,0}};
 for(int shot=0;shot<7;shot++){
  if(shot<3){
   if(pool_read(p,2,0)>=0)pool_place(p,200,200);
   pool_strike_ex(p,shots[shot][0],shots[shot][1],shots[shot][2],shots[shot][3]);
  }else{auto &s=setups[shot-3];pool_set_ball(p,int(s[0]),s[1],s[2],s[3],s[4]);}
  for(int n=0;n<6000&&(n==0||pool_read(p,3,0));n++){pool_step(p);if(tick)tick(p,shot,n,user);}
  for(int i=0;i<16;i++)for(int f=0;f<3;f++){double v=pool_read(p,f,i);unsigned long long bits;std::memcpy(&bits,&v,sizeof bits);h=(h^bits)*1099511628211ull;}
 }
 out[0]=pool_read(p,0,0);out[1]=pool_read(p,1,0);out[2]=pool_read(p,0,8);out[3]=pool_read(p,1,8);
 pool_free(p);return h;
}
unsigned long long pool_replay_digest(double out[4]){return pool_replay_digest_trace(out,nullptr,nullptr);}
int pool_set_ball(Pool* p,int id,double x,double y,double vx,double vy){
 if(id<0||id>15||!std::isfinite(x+y+vx+vy))return 0;
 p->balls[id]={x,y,vx,vy,0,-1,vx,vy};p->first=-1;p->rails=0;p->rail=false;
 p->moving=false;for(auto &b:p->balls)if(b.pocket<0&&(b.vx||b.vy))p->moving=true;return 1;}
int pool_remove(Pool* p,int id){if(id<0||id>15)return 0;p->balls[id]={0,0,0,0,0,0};return 1;}
double pool_read(const Pool* p,int f,int i){if(i<0||i>15)return -1;auto &b=p->balls[i];
 switch(f){case 0:return b.x;case 1:return b.y;case 2:return b.pocket;case 3:return p->moving;case 4:return p->first;case 5:return p->rail;case 6:return std::popcount(p->rails);case 7:return b.vx;case 8:return b.vy;case 9:return b.spin;case 10:return b.wx;case 11:return b.wy;default:return -1;}}
}
