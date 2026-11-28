#include "pool.h"
#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
struct Ball {double x=0,y=0,vx=0,vy=0,spin=0; int pocket=-1;};
struct Pool {std::array<Ball,16> balls{}; int first=-1; unsigned rails=0; bool rail=false,moving=false;};
constexpr double W=800,H=400,R=10,dt=1./480;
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
 for(auto &h:holes)if(std::hypot(x-h[0],y-h[1])<24)return false;
 for(int i=0;i<16;i++){auto &b=p->balls[i];if(i!=id&&b.pocket<0&&std::hypot(b.x-x,b.y-y)<2*R+.01)return false;}
 return true;
}
int pool_place(Pool* p,double x,double y){if(p->moving||!clear(p,0,x,y))return 0;p->balls[0]={x,y};return 1;}
int pool_respot_eight(Pool* p){for(int x=560;x<780;x++)if(clear(p,8,x,200)){p->balls[8]={double(x),200};return 1;}
 for(int y=20;y<390;y+=21){
  for(int x=20;x<790;x+=21){
   if(clear(p,8,x,y)){p->balls[8]={double(x),double(y)};return 1;}
  }
 }
 return 0;
}
int pool_strike(Pool* p,double a,double power,double spin){
 if(p->moving||p->balls[0].pocket>=0||!std::isfinite(a+power+spin)||power<=0||power>1||std::abs(spin)>1)return 0;
 auto &b=p->balls[0];b.vx=std::cos(a)*power*1400;b.vy=std::sin(a)*power*1400;b.spin=spin*120;
 p->first=-1;p->rails=0;p->rail=false;p->moving=true;return 1;
}
// Distance from point (px,py) to the segment (ax,ay)-(bx,by).
static double seg_dist(double ax,double ay,double bx,double by,double px,double py){
 double dx=bx-ax,dy=by-ay,l=dx*dx+dy*dy,t=l>0?std::clamp(((px-ax)*dx+(py-ay)*dy)/l,0.,1.):0;
 return std::hypot(ax+t*dx-px,ay+t*dy-py);
}
// Ball motion, rails and pocket capture for one micro-step of length h.
static void move_balls(Pool* p,double h){
 for(int i=0;i<16;i++){auto &b=p->balls[i];if(b.pocket>=0)continue;
 double ox=b.x,oy=b.y;
 b.x+=b.vx*h;b.y+=b.vy*h;
 // Capture is tested along the path up to the cushion line, so the mouth edge does not depend on step phase or speed.
 double cx=std::clamp(b.x,R,W-R),cy=std::clamp(b.y,R,H-R);
 for(int k=0;k<6;k++)if(seg_dist(ox,oy,cx,cy,holes[k][0],holes[k][1])<20){b.pocket=k;b.vx=b.vy=b.spin=0;break;}
 if(b.pocket>=0)continue;
 bool rail=false;
 if((b.x<R&&b.vx<0)||(b.x>W-R&&b.vx>0)){b.x=std::clamp(b.x,R,W-R);b.vy+=b.spin*(b.vx<0?1:-1)*.28;b.spin*=.5;b.vx*=-.85;rail=true;}
 if((b.y<R&&b.vy<0)||(b.y>H-R&&b.vy>0)){b.y=std::clamp(b.y,R,H-R);b.vx+=b.spin*(b.vy<0?-1:1)*.28;b.spin*=.5;b.vy*=-.85;rail=true;}
 if(rail&&p->first>=0){p->rail=true;if(i)p->rails|=1u<<i;}
 double speed=std::hypot(b.vx,b.vy);double k=speed>0?std::max(0.,1.-(74.+.13*speed)*h/speed):0;
 b.vx*=k;b.vy*=k;b.spin*=std::pow(.9992,h/dt);
 }
}
// Ball-ball contacts are gathered first and solved together (projected Jacobi),
// so simultaneous contacts do not depend on ball numbering. Each contact's relaxation weight is shared by both balls, so momentum is conserved. A lone contact reduces to restitution 0.95.
struct Contact{int i,j;double nx,ny,vn0,lambda;};
static void collide(Pool* p){
 std::array<Contact,120> c;int n=0;
 std::array<double,16> dx{},dy{};std::array<int,16> count{},active{};
 for(int i=0;i<16;i++)for(int j=i+1;j<16;j++){auto &a=p->balls[i];auto &b=p->balls[j];if(a.pocket>=0||b.pocket>=0)continue;
  double x=b.x-a.x,y=b.y-a.y,d=std::hypot(x,y);if(d>=2*R)continue;
  double nx=d>1e-8?x/d:1,ny=d>1e-8?y/d:0,over=(2*R-d)*.5;
  dx[i]-=nx*over;dy[i]-=ny*over;dx[j]+=nx*over;dy[j]+=ny*over;count[i]++;count[j]++;
  c[n++]={i,j,nx,ny,(b.vx-a.vx)*nx+(b.vy-a.vy)*ny,0};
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
  double fast=0;for(auto &b:p->balls)if(b.pocket<0)fast=std::max(fast,std::hypot(b.vx,b.vy));
  int steps=std::clamp(int(std::ceil(fast*dt/(R*.5))),1,4096);
  for(int s=0;s<steps;s++){move_balls(p,dt/steps);collide(p);}
 }
 p->moving=false;for(auto &b:p->balls)if(b.pocket<0&&(b.vx||b.vy))p->moving=true;
}
int pool_version(){return 2;}
int pool_set_ball(Pool* p,int id,double x,double y,double vx,double vy){
 if(id<0||id>15||!std::isfinite(x+y+vx+vy))return 0;
 p->balls[id]={x,y,vx,vy,0,-1};p->first=-1;p->rails=0;p->rail=false;
 p->moving=false;for(auto &b:p->balls)if(b.pocket<0&&(b.vx||b.vy))p->moving=true;return 1;}
int pool_remove(Pool* p,int id){if(id<0||id>15)return 0;p->balls[id]={0,0,0,0,0,0};return 1;}
double pool_read(const Pool* p,int f,int i){if(i<0||i>15)return -1;auto &b=p->balls[i];
 switch(f){case 0:return b.x;case 1:return b.y;case 2:return b.pocket;case 3:return p->moving;case 4:return p->first;case 5:return p->rail;case 6:return std::popcount(p->rails);case 7:return b.vx;case 8:return b.vy;default:return -1;}}
}
