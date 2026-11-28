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
void pool_step(Pool* p){
 if(!p->moving)return;
 for(int sub=0;sub<4;sub++){
 for(int i=0;i<16;i++){auto &b=p->balls[i];if(b.pocket>=0)continue;
 b.x+=b.vx*dt;b.y+=b.vy*dt;
 for(int h=0;h<6;h++)if(std::hypot(b.x-holes[h][0],b.y-holes[h][1])<20){b.pocket=h;b.vx=b.vy=b.spin=0;break;}
 if(b.pocket>=0)continue;
 bool rail=false;
 if((b.x<R&&b.vx<0)||(b.x>W-R&&b.vx>0)){b.x=std::clamp(b.x,R,W-R);b.vy+=b.spin*(b.vx<0?1:-1)*.28;b.spin*=.5;b.vx*=-.85;rail=true;}
 if((b.y<R&&b.vy<0)||(b.y>H-R&&b.vy>0)){b.y=std::clamp(b.y,R,H-R);b.vx+=b.spin*(b.vy<0?-1:1)*.28;b.spin*=.5;b.vy*=-.85;rail=true;}
 if(rail&&p->first>=0){p->rail=true;if(i)p->rails|=1u<<i;}
 double speed=std::hypot(b.vx,b.vy);double k=speed>0?std::max(0.,1.-(74.+.13*speed)*dt/speed):0;
 b.vx*=k;b.vy*=k;b.spin*=.9992;
 }
 for(int i=0;i<16;i++)for(int j=i+1;j<16;j++){auto &a=p->balls[i];auto &b=p->balls[j];if(a.pocket>=0||b.pocket>=0)continue;
 double x=b.x-a.x,y=b.y-a.y,d=std::hypot(x,y);if(d>=2*R)continue;
 double nx=d>1e-8?x/d:1,ny=d>1e-8?y/d:0,over=(2*R-d)*.5;
 a.x-=nx*over;a.y-=ny*over;b.x+=nx*over;b.y+=ny*over;
 double impulse=((a.vx-b.vx)*nx+(a.vy-b.vy)*ny)*.975;
 if(impulse>0){a.vx-=nx*impulse;a.vy-=ny*impulse;b.vx+=nx*impulse;b.vy+=ny*impulse;if(i==0&&p->first<0)p->first=j;}
 }
 }
 p->moving=false;for(auto &b:p->balls)if(b.pocket<0&&(b.vx||b.vy))p->moving=true;
}
double pool_read(const Pool* p,int f,int i){if(i<0||i>15)return -1;auto &b=p->balls[i];
 switch(f){case 0:return b.x;case 1:return b.y;case 2:return b.pocket;case 3:return p->moving;case 4:return p->first;case 5:return p->rail;case 6:return std::popcount(p->rails);default:return -1;}}
}
