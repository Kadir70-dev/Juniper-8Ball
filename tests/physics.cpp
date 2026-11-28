#include <initializer_list>
#include "../physics/pool.h"
#include "fixtures.h"
#include <cassert>
#include <cmath>
#include <cstdio>
#include <limits>
void settle(Pool* p) {
    for(int n=0; n<3600 && pool_read(p,3,0); ++n) pool_step(p);
    assert(pool_read(p,3,0)==0);
}
double cushion(double spin) {
    Pool* p=pool_create();
    assert(pool_place(p,140,50));
    assert(pool_strike(p,-std::acos(-1.0)/2,.27,spin));
    settle(p);
    assert(pool_read(p,1,0)>50 && pool_read(p,2,0)<0);
    double x=pool_read(p,0,0);
    pool_free(p);
    return x;
}
int main() {
    auto a=pool_create(), b=pool_create();
    assert(!pool_place(a,560,200) && !pool_place(a,0,0));
    assert(!pool_strike(a,0,std::numeric_limits<double>::quiet_NaN(),0));
    for(auto p:{a,b}) {
        assert(pool_strike(p,0,.95,0));
        assert(!pool_place(p,200,100) && !pool_strike(p,0,.5,0));
        settle(p);
        assert(pool_read(p,4,0)==1);
        assert(pool_read(p,0,1)!=560);
    }
    double delta=0;
    for(int i=0;i<16;i++) for(int f=0;f<3;f++)
        delta+=std::abs(pool_read(a,f,i)-pool_read(b,f,i));
    assert(delta==0);
    pool_rack(a);
    assert(pool_place(a,400,85));
    assert(pool_strike(a,-std::acos(-1.0)/2,.4,0));
    settle(a);
    assert(pool_read(a,2,0)==1 && !pool_strike(a,0,.5,0));
    assert(pool_place(a,300,250));
    assert(std::abs(cushion(1)-cushion(0))>5);
    pool_free(a);pool_free(b);
    if(fx::run_all()){std::printf("%d gate-1 fixture checks failed\n",fixture_failures);return 1;}
    std::printf("Collision, cushion, pocket, side spin, settling, input gates, scratch recovery, high-speed, pocket-jaw and simultaneous-contact fixtures passed. Same-build replay summed absolute delta = %.1f\n",delta);
}
