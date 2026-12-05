// Reproducible physics measurements of the Juniper engine for the scenarios P1-P8 in docs/research/physics-measurements.md.
// Prints one CSV row per measurement, in ball diameters (BD = 20 px) and degrees, so the numbers can be compared with
// frame-by-frame measurements of a recorded reference video. Deterministic: same output on every architecture.
//   g++ -std=c++20 -O2 -ffp-contract=off physics/pool.cpp tests/measure.cpp -o /tmp/measure && /tmp/measure
#include "../physics/pool.h"
#include <cmath>
#include <cstdio>
#include <initializer_list>

namespace {
constexpr double BD = 20.0, PI = 3.14159265358979323846;
double rd(const Pool* p, int f, int i) { return pool_read(p, f, i); }
Pool* table_with(int keep_a, int keep_b) {  // cue ball plus up to two object balls; the rest leave the table
  Pool* p = pool_create();
  for (int i = 1; i < 16; i++)
    if (i != keep_a && i != keep_b) pool_remove(p, i);
  return p;
}
void settle(Pool* p) {
  for (int n = 0; n < 200000 && rd(p, 3, 0) != 0; n++) pool_step(p);
}
// Runs until the first ball-ball contact (field 4 becomes >= 0), returns the steps taken.
int to_contact(Pool* p) {
  int n = 0;
  while (n < 200000 && rd(p, 4, 0) < 0 && rd(p, 3, 0) != 0) {
    pool_step(p);
    n++;
  }
  return n;
}
double deg(double a) { return a * 180 / PI; }
}  // namespace

int main() {
  std::printf("id,scenario,input,metric,value,unit\n");
  // P1-P3: straight shot at two approach distances; powers low enough that neither ball reaches a rail (flagged if one does).
  // Cue-ball travel after contact (negative = drawn back) and object-ball travel, both to rest.
  const char* names[] = {"draw", "stun", "follow"};
  for (double gap : {0.25, 4.0})  // free approach before contact, in BD (0.25 = the native fixture's 5 px)
  for (int v = -1; v <= 1; v++)
    for (double power : {0.15, 0.20, 0.25}) {
      Pool* p = table_with(1, -1);
      pool_set_ball(p, 0, 300 - BD - gap * BD, 200, 0, 0);
      pool_set_ball(p, 1, 300, 200, 0, 0);
      pool_strike_ex(p, 0, power, 0, v);
      to_contact(p);
      double cx = rd(p, 0, 0);
      bool rail = false;
      for (int n = 0; n < 200000 && rd(p, 3, 0) != 0; n++) {
        pool_step(p);
        for (int b : {0, 1})
          if (rd(p, 2, b) < 0 && (rd(p, 0, b) < 10.5 || rd(p, 0, b) > 789.5 || rd(p, 1, b) < 10.5 || rd(p, 1, b) > 389.5)) rail = true;
      }
      const char* flag = rail ? " (a ball reached a rail)" : "";
      std::printf("P%d,straight %s gap %.2f BD,power %.2f,cue travel after contact,%.3f,BD%s\n", v + 2, names[v + 1], gap, power, (rd(p, 0, 0) - cx) / BD, flag);
      std::printf("P%d,straight %s gap %.2f BD,power %.2f,object travel,%.3f,BD%s\n", v + 2, names[v + 1], gap, power, (rd(p, 0, 1) - 300) / BD, flag);
      pool_free(p);
    }
  // P4: cut shots (stun, power 0.4): angle between the cue ball's and the object ball's directions just after contact.
  for (double cut : {30.0, 60.0}) {
    Pool* p = table_with(1, -1);
    pool_set_ball(p, 1, 500, 200, 0, 0);
    double c = cut * PI / 180;  // ghost ball 1 BD behind the object along the object's intended path (angle -cut)
    double gx = 500 - BD * std::cos(-c), gy = 200 - BD * std::sin(-c);
    pool_set_ball(p, 0, gx - 200, gy, 0, 0);
    pool_strike_ex(p, std::atan2(gy - gy, gx - (gx - 200)), 0.4, 0, 0);
    to_contact(p);
    for (int k = 0; k < 6; k++) pool_step(p);  // just past contact
    double a0 = std::atan2(rd(p, 8, 0), rd(p, 7, 0)), a1 = std::atan2(rd(p, 8, 1), rd(p, 7, 1));
    double sep = std::fabs(deg(a0 - a1));
    if (sep > 180) sep = 360 - sep;
    std::printf("P4,cut %.0f deg stun,power 0.4,cue/object separation angle,%.2f,deg\n", cut, sep);
    std::printf("P4,cut %.0f deg stun,power 0.4,object direction vs intended,%.2f,deg\n", cut, deg(a1) + cut);
    pool_free(p);
  }
  // P5/P6: one-rail bank at 45 degrees into the top rail, without and with side spin: rebound angle and speed kept.
  for (double side : {0.0, -1.0, 1.0}) {
    Pool* p = table_with(-1, -1);
    pool_set_ball(p, 0, 300, 200, 0, 0);
    pool_strike_ex(p, -PI / 4, 0.5, side, 0);
    double vx0 = 0, vy0 = 0;
    int n = 0;
    while (n++ < 100000 && rd(p, 8, 0) < 0) {
      vx0 = rd(p, 7, 0);
      vy0 = rd(p, 8, 0);
      pool_step(p);
    }
    for (int k = 0; k < 3; k++) pool_step(p);
    double vx1 = rd(p, 7, 0), vy1 = rd(p, 8, 0);
    double in = deg(std::atan2(-vy0, std::fabs(vx0))), out = deg(std::atan2(vy1, std::fabs(vx1)));
    std::printf("P%d,45 deg bank side %+.0f,power 0.5,rebound angle from rail,%.2f,deg (in %.2f)\n", side == 0 ? 5 : 6, side,
                out, in);
    std::printf("P%d,45 deg bank side %+.0f,power 0.5,speed kept,%.3f,ratio\n", side == 0 ? 5 : 6, side,
                std::hypot(vx1, vy1) / std::hypot(vx0, vy0));
    pool_free(p);
  }
  // P7: break from the head string at full power: balls potted, distinct object balls to a rail, cue ball rest position.
  {
    Pool* p = pool_create();
    pool_strike_ex(p, 0, 1.0, 0, 0);
    settle(p);
    int potted = 0;
    for (int i = 1; i < 16; i++) potted += rd(p, 2, i) >= 0;
    std::printf("P7,break,power 1.0,object balls potted,%d,balls\n", potted);
    std::printf("P7,break,power 1.0,distinct object balls to a rail,%d,balls\n", int(rd(p, 6, 0)));
    std::printf("P7,break,power 1.0,cue ball rest x,%.3f,BD from head rail%s\n", rd(p, 0, 0) / BD, rd(p, 2, 0) >= 0 ? " (scratched)" : "");
    pool_free(p);
  }
  // P8: a ball rolling along the top rail into the corner pocket at increasing speed: dropped, stopped short, or stayed out
  // after reaching the jaws (rattle).
  for (double speed : {250.0, 400.0, 600.0, 1000.0, 1600.0, 2400.0}) {
    Pool* p = table_with(-1, -1);
    pool_set_ball(p, 0, 600, 11.5, speed, 0);
    double reach = 0;
    for (int n = 0; n < 200000 && rd(p, 3, 0) != 0; n++) {
      pool_step(p);
      if (rd(p, 2, 0) < 0 && rd(p, 0, 0) > reach) reach = rd(p, 0, 0);
    }
    const char* what = rd(p, 2, 0) >= 0 ? "dropped" : (reach < 770 ? "stopped short" : "rattled out");
    std::printf("P8,rail-hugging ball into corner,speed %.0f px/s,outcome,%s,furthest x %.1f\n", speed, what, reach);
    pool_free(p);
  }
  return 0;
}
