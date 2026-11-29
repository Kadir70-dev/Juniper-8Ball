#pragma once
// Gate 1 fixtures: high-speed, pocket-jaw and simultaneous-contact behavior.
// Failures are counted (not aborted) so one run lists every broken invariant.
#include "../physics/pool.h"
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

inline int fixture_failures = 0;
#define CHECK(cond, ...) do { if(!(cond)) { ++fixture_failures; std::printf("FIXTURE FAIL %s:%d ", __FILE__, __LINE__); std::printf(__VA_ARGS__); std::printf("\n"); } } while(0)

namespace fx {
constexpr double W = 800, H = 400, R = 10;

inline Pool* empty() {
    Pool* p = pool_create();
    for (int i = 1; i < 16; ++i) pool_remove(p, i);
    pool_remove(p, 0);
    return p;
}
inline bool run(Pool* p, int steps = 4000) {
    for (int n = 0; n < steps && (n == 0 || pool_read(p, 3, 0)); ++n) pool_step(p);
    return !pool_read(p, 3, 0);
}
inline double X(Pool* p, int i) { return pool_read(p, 0, i); }
inline double Y(Pool* p, int i) { return pool_read(p, 1, i); }
inline bool pocketed(Pool* p, int i) { return pool_read(p, 2, i) >= 0; }

// ---- deterministic trigonometry -------------------------------------------
// pool_strike uses the engine's own sin/cos (libm differs across architectures); it must still be accurate.
inline void strike_angles() {
    double worst = 0;
    for (double a = -50; a <= 50; a += 0.0137) {
        Pool* p = pool_create();
        pool_strike(p, a, 1.0, 0);
        worst = std::max({worst, std::abs(pool_read(p, 7, 0) - std::cos(a) * 1400), std::abs(pool_read(p, 8, 0) - std::sin(a) * 1400)});
        pool_free(p);
    }
    CHECK(worst < 1e-9, "strike velocity differs from libm by %.3g px/s", worst);
}

// ---- high speed ---------------------------------------------------------
inline void high_speed() {
    // Legal maximum break from every degree: nothing may leave the cloth, go non-finite or never settle.
    for (int deg = 0; deg < 360; deg += 3) {
        Pool* p = pool_create();
        pool_strike(p, deg * 3.14159265358979 / 180, 1.0, deg % 2 ? 1.0 : -1.0);
        bool settled = run(p, 6000);
        CHECK(settled, "full-power shot at %d deg never settled", deg);
        for (int i = 0; i < 16; ++i) {
            if (pocketed(p, i)) continue;
            bool ok = std::isfinite(X(p, i) + Y(p, i)) && X(p, i) >= R - 1e-6 && X(p, i) <= W - R + 1e-6 && Y(p, i) >= R - 1e-6 && Y(p, i) <= H - R + 1e-6;
            CHECK(ok, "ball %d left the table at %d deg (%.2f,%.2f)", i, deg, X(p, i), Y(p, i));
        }
        pool_free(p);
    }
    // Beyond-legal speeds (replay data, future servers): a fast ball must not pass through a ball or a rail.
    for (double v : {1400.0, 6000.0, 30000.0, 200000.0}) {
        Pool* p = fx::empty();
        pool_set_ball(p, 0, 200, 200, v, 0);
        pool_set_ball(p, 1, 400, 200, 0, 0);
        for (int n = 0; n < 4000 && pool_read(p, 4, 0) < 0; ++n) pool_step(p);   // up to first contact, before any rebound
        CHECK(pool_read(p, 4, 0) == 1, "speed %.0f: cue ball tunnelled through the object ball", v);
        CHECK(X(p, 1) > 400 && pool_read(p, 7, 1) > 0, "speed %.0f: object ball did not move forward at contact (x=%.2f, vx=%.1f)", v, X(p, 1), pool_read(p, 7, 1));
        run(p);
        CHECK(X(p, 0) < X(p, 1) - 2 * R + 0.5 || pocketed(p, 1) || pocketed(p, 0), "speed %.0f: balls overlap after impact", v);
        pool_free(p);
        p = fx::empty();
        pool_set_ball(p, 0, 700, 200, v, 3.0 * v / 7);
        run(p);
        CHECK(pocketed(p, 0) || (X(p, 0) <= W - R + 1e-6 && Y(p, 0) <= H - R + 1e-6 && Y(p, 0) >= R - 1e-6), "speed %.0f: ball escaped through the rail (%.1f,%.1f)", v, X(p, 0), Y(p, 0));
        pool_free(p);
    }
    // Head-on equal-mass collision at full speed transfers (almost) all momentum and never invents energy.
    Pool* p = fx::empty();
    pool_set_ball(p, 0, 100, 200, 1400, 0);
    pool_set_ball(p, 1, 300, 200, 0, 0);
    double e0 = 1400 * 1400, emax = 0;
    for (int n = 0; n < 4000 && (n == 0 || pool_read(p, 3, 0)); ++n) {
        pool_step(p);
        double e = 0;
        for (int i = 0; i < 2; ++i) e += std::pow(pool_read(p, 7, i), 2) + std::pow(pool_read(p, 8, i), 2);
        emax = std::max(emax, e);
    }
    CHECK(emax <= e0 * 1.0001, "kinetic energy grew during collision: %.0f > %.0f", emax, e0);
    pool_free(p);
}

// ---- pocket jaws --------------------------------------------------------
// A ball rolls straight at the top side pocket (centre x=400) offset by d. Returns whether it drops.
inline bool side_drop(double d, double speed, double phase) {
    Pool* p = fx::empty();
    pool_set_ball(p, 0, 400 + d, 120 + phase, 0, -speed);
    run(p);
    bool in = pocketed(p, 0);
    pool_free(p);
    return in;
}
inline double side_threshold(double speed, double phase) {   // largest |d| (0.25 px grid) that still drops
    double best = -1;
    for (double d = 0; d <= 40; d += 0.25) if (side_drop(d, speed, phase)) best = d;
    return best;
}
inline void pocket_jaws() {
    // Mouth symmetry and monotonicity: left/right mirror, and no gaps inside the drop region.
    for (double d = 0; d <= 40; d += 1.0) {
        CHECK(side_drop(d, 400, 0) == side_drop(-d, 400, 0), "side pocket not mirror-symmetric at d=%.0f", d);
    }
    CHECK(side_drop(0, 400, 0), "straight-in side pocket shot missed");
    // Clean entries drop at every speed and step phase; shots far outside the mouth never do; and for a given
    // speed the result does not depend on where in a step the ball is (jaw-tip rattles are allowed in between).
    for (double speed : {250.0, 700.0, 1400.0}) for (int k = 0; k < 12; ++k) {
        double phase = k * 0.25;
        for (double d : {0.0, 8.0, 14.0, 16.0}) CHECK(side_drop(d, speed, phase) && side_drop(-d, speed, phase), "clean side-pocket entry at d=%.0f missed (speed %.0f phase %.2f)", d, speed, phase);
        for (double d : {40.0, 60.0}) CHECK(!side_drop(d, speed, phase), "ball %.0f px off centre dropped (speed %.0f)", d, speed);
        CHECK(side_threshold(speed, phase) == side_threshold(speed, 0.0), "capture edge at speed %.0f moves with step phase %.2f", speed, phase);
    }
    // Corner mouth: a ball hugging the rail drops; a ball 3 diameters away from the corner jaw does not.
    for (int c = 0; c < 4; ++c) {
        double ix = c & 1 ? -1 : 1, iy = c & 2 ? -1 : 1;           // unit direction from the corner into the table
        double cx = c & 1 ? W : 0, cy = c & 2 ? H : 0;
        Pool* p = fx::empty();                                    // along the long rail into the corner
        pool_set_ball(p, 0, cx + ix * 150, cy + iy * R, -ix * 300, 0);
        run(p);
        CHECK(pocketed(p, 0), "rail-hugging ball missed corner %d", c);
        pool_free(p);
        p = fx::empty();                                          // diagonal into the corner
        pool_set_ball(p, 0, cx + ix * 100, cy + iy * 100, -ix * 300, -iy * 300);
        run(p);
        CHECK(pocketed(p, 0), "diagonal ball missed corner %d", c);
        pool_free(p);
        p = fx::empty();                                          // parallel to the rail, 3 diameters out
        pool_set_ball(p, 0, cx + ix * 150, cy + iy * 3 * R * 2, -ix * 300, 0);
        run(p);
        CHECK(!pocketed(p, 0), "ball 60px off the rail fell into corner %d", c);
        pool_free(p);
    }
}

// ---- simultaneous contact ------------------------------------------------
inline void simultaneous() {
    // Cue strikes two touching balls squarely: the outcome must be mirror-symmetric about y=200 and id-order independent.
    for (int swap = 0; swap < 2; ++swap) {
        Pool* p = fx::empty();
        int a = swap ? 2 : 1, b = swap ? 1 : 2;
        pool_set_ball(p, 0, 300, 200, 700, 0);
        pool_set_ball(p, a, 400, 190, 0, 0);
        pool_set_ball(p, b, 400, 210, 0, 0);
        run(p);
        CHECK(std::abs(Y(p, 0) - 200) < 0.5, "swap %d: cue drifted sideways to y=%.3f", swap, Y(p, 0));
        CHECK(std::abs((Y(p, 1) + Y(p, 2)) / 2 - 200) < 0.5, "swap %d: wedge hit pushed pair off-axis (%.3f,%.3f)", swap, Y(p, 1), Y(p, 2));
        CHECK(std::abs(X(p, 1) - X(p, 2)) < 0.5, "swap %d: pair not symmetric in x (%.3f vs %.3f)", swap, X(p, 1), X(p, 2));
        pool_free(p);
    }
    // Three-way: cue into a pair broadside must conserve x/y momentum direction on the first contact frame.
    {
        Pool* p = fx::empty();
        pool_set_ball(p, 0, 300, 200, 700, 0);
        pool_set_ball(p, 1, 400, 190, 0, 0);
        pool_set_ball(p, 2, 400, 210, 0, 0);
        for (int n = 0; n < 400 && pool_read(p, 4, 0) < 0; ++n) pool_step(p);   // stop right after first contact
        double mx = 0, my = 0;
        for (int i = 0; i < 3; ++i) { mx += pool_read(p, 7, i); my += pool_read(p, 8, i); }
        CHECK(mx > 700 * 0.9 && mx < 700 * 1.0001, "momentum x after wedge contact %.1f (expected ~700 minus friction)", mx);
        CHECK(std::abs(my) < 5, "net y momentum %.2f after symmetric wedge contact", my);
        pool_free(p);
    }
    // Newton's cradle: three touching balls in a row, only the last one leaves.
    {
        Pool* p = fx::empty();
        pool_set_ball(p, 0, 200, 200, 200, 0);
        pool_set_ball(p, 1, 300, 200, 0, 0);
        pool_set_ball(p, 2, 320, 200, 0, 0);
        pool_set_ball(p, 3, 340, 200, 0, 0);
        run(p);
        CHECK(X(p, 3) > 410, "cradle: last ball only reached %.1f", X(p, 3));
        CHECK(X(p, 1) < 330 && X(p, 2) < 350, "cradle: middle balls travelled to %.1f / %.1f", X(p, 1), X(p, 2));
        pool_free(p);
    }
    // A full-power break from either side leaves no overlapping balls.
    for (double a : {-0.02, 0.0, 0.03}) {
        Pool* p = pool_create();
        pool_strike(p, a, 1.0, 0);
        run(p, 6000);
        double worst = 0;
        for (int i = 0; i < 16; ++i) for (int j = i + 1; j < 16; ++j)
            if (!pocketed(p, i) && !pocketed(p, j)) worst = std::max(worst, 2 * R - std::hypot(X(p, i) - X(p, j), Y(p, i) - Y(p, j)));
        CHECK(worst < 0.5, "break at %.2f rad left balls overlapping by %.3f px", a, worst);
        pool_free(p);
    }
    // Replay: the same break twice is bit-identical.
    Pool *u = pool_create(), *v = pool_create();
    pool_strike(u, 0.01, 1.0, .5); pool_strike(v, 0.01, 1.0, .5);
    run(u, 6000); run(v, 6000);
    double delta = 0;
    for (int i = 0; i < 16; ++i) for (int f = 0; f < 3; ++f) delta += std::abs(pool_read(u, f, i) - pool_read(v, f, i));
    CHECK(delta == 0, "same-build break replay delta %.9f", delta);
    pool_free(u); pool_free(v);
}

// ---- cut angle (analytic time of impact) --------------------------------------
inline void cut_angle() {
    for (double v : {400.0, 1000.0, 1400.0}) for (double b : {2.0, 6.0, 10.0, 14.0, 18.0}) {
        Pool* p = fx::empty();
        pool_set_ball(p, 0, 200, 200, v, 0);
        pool_set_ball(p, 1, 400, 200 + b, 0, 0);
        for (int n = 0; n < 4000 && pool_read(p, 4, 0) < 0; ++n) pool_step(p);
        double got = std::atan2(pool_read(p, 8, 1), pool_read(p, 7, 1)) * 180 / 3.14159265358979, want = std::asin(b / 20) * 180 / 3.14159265358979;
        CHECK(std::abs(got - want) < 0.05, "v=%.0f offset %.0f: object ball left at %.3f deg, geometry says %.3f", v, b, got, want);
        pool_free(p);
    }
}

// ---- sliding to rolling ------------------------------------------------------------
inline void sliding_rolling() {
    for (double power : {0.3, 0.45, 0.6}) {   // the slide must finish on the cloth: stronger shots slide further than the table is long
        Pool* p = fx::empty();
        pool_place(p, 100, 200);
        pool_strike(p, 0, power, 0);
        double v0 = power * 1400, prev = v0, transition = -1, last_drag = 0;
        bool monotone = true;
        for (int n = 0; n < 3000 && pool_read(p, 3, 0); ++n) {
            pool_step(p);
            if (pool_read(p, 4, 0) >= 0 || pool_read(p, 5, 0)) break;
            double s = std::hypot(pool_read(p, 7, 0), pool_read(p, 8, 0));
            double drag = (prev - s) / (4 * (1. / 480) * (74 + .13 * s));   // rolling drag factor once the slip is gone
            if (transition < 0 && std::abs(pool_read(p, 10, 0) - pool_read(p, 7, 0)) < 1e-9) transition = s;
            if (s > prev + 1e-9) monotone = false;
            prev = s; last_drag = drag;
            if (s < 5) break;
        }
        CHECK(monotone, "power %.1f: cue ball sped up on bare cloth", power);
        CHECK(transition > 0 && std::abs(transition - v0 * 5 / 7) < v0 * 0.03, "power %.1f: slide ended at %.1f px/s, expected %.1f (5/7 of %.0f)", power, transition, v0 * 5 / 7, v0);
        CHECK(last_drag > 0.9 && last_drag < 1.1, "power %.1f: rolling drag factor %.2f", power, last_drag);
        pool_free(p);
    }
    // Calibration: sliding deceleration is mu*g*scale = 0.2 * 9.81 * 350 = 687 px/s^2 (tuning assumption, see docs/milestone.md).
    // A strike with no spin slides (12/49) v0^2 / a before it rolls, for a time (2/7) v0 / a.
    for (double power : {0.3, 0.45, 0.6}) {
        Pool* p = fx::empty();
        pool_place(p, 100, 200);
        pool_strike(p, 0, power, 0);
        double v0 = power * 1400, a = 687;
        int n = 0;
        while (n < 3000 && std::abs(pool_read(p, 10, 0) - pool_read(p, 7, 0)) > 1e-9) { pool_step(p); ++n; }
        double dist = pool_read(p, 0, 0) - 100, want = 12. / 49 * v0 * v0 / a, secs = n / 120., want_t = 2. / 7 * v0 / a;
        CHECK(std::abs(dist - want) < 0.03 * want + 1 && std::abs(secs - want_t) < 0.03 * want_t + 1. / 120, "power %.2f: slid %.1f px in %.3f s, closed form %.1f px in %.3f s", power, dist, secs, want, want_t);
        pool_free(p);
    }
    // After an impact the struck ball starts sliding again (higher drag than a plain roll at the same speed).
    Pool* p = fx::empty();
    pool_set_ball(p, 0, 300, 200, 300, 0);
    pool_set_ball(p, 1, 330, 200, 0, 0);
    double s1 = 0;
    for (int n = 0; n < 200 && pool_read(p, 4, 0) < 0; ++n) pool_step(p);
    s1 = std::hypot(pool_read(p, 7, 1), pool_read(p, 8, 1));
    pool_step(p); pool_step(p);
    double s2 = std::hypot(pool_read(p, 7, 1), pool_read(p, 8, 1));
    CHECK(s1 > 100 && (s1 - s2) / (8 * (1. / 480) * (74 + .13 * s2)) > 1.5 && std::abs(pool_read(p, 10, 1) - pool_read(p, 7, 1)) > 1, "struck ball did not start in the sliding phase (%.1f -> %.1f)", s1, s2);
    pool_free(p);
}

// ---- top and back spin ---------------------------------------------------------------
// Straight shot, angle, power and distance held constant; only the vertical tip offset changes. Reports the cue ball's
// signed travel along the shot line between first contact and rest (positive = follows through).
inline double cue_travel(double vert, double power, double* at_contact = nullptr) {
    Pool* p = fx::empty();
    pool_place(p, 225, 200);   // 5 px of free approach: spin is still almost intact at contact
    pool_set_ball(p, 1, 250, 200, 0, 0);
    CHECK(pool_strike_ex(p, 0, power, 0, vert), "strike with vert %.2f refused", vert);
    for (int n = 0; n < 4000 && pool_read(p, 4, 0) < 0; ++n) pool_step(p);
    double x0 = pool_read(p, 0, 0);
    if (at_contact) *at_contact = x0;
    run(p, 20000);
    double d = pool_read(p, 0, 0) - x0;
    // Layout precondition: no cushion or second contact muddies the measurement.
    CHECK(!pool_read(p, 5, 0) && pool_read(p, 0, 1) < 770 && pool_read(p, 0, 1) > pool_read(p, 0, 0) + 2 * R - 1e-6, "cue_travel layout touched a rail or re-hit (power %.2f vert %.2f)", power, vert);
    pool_free(p);
    return d;
}
inline void top_back_spin() {
    for (double power : {0.2, 0.25}) {
        double draw = cue_travel(-1, power), half_draw = cue_travel(-.5, power), stun = cue_travel(0, power),
               half_follow = cue_travel(.5, power), follow = cue_travel(1, power);
        CHECK(draw < -10 && half_draw < stun - 5, "power %.1f: draw does not pull back (%.1f, half %.1f, stun %.1f)", power, draw, half_draw, stun);
        CHECK(std::abs(stun) < 0.35 * std::abs(draw) && stun > draw && stun < follow, "power %.1f: stun travel %.1f is not between draw %.1f and follow %.1f", power, stun, draw, follow);
        CHECK(follow > 10 && half_follow > stun + 1 && half_follow < follow, "power %.1f: follow does not roll on (%.1f, half %.1f, stun %.1f)", power, follow, half_follow, stun);
        CHECK(draw < half_draw && half_draw < stun && stun < half_follow && half_follow < follow, "power %.1f: travel not monotone in spin: %.1f %.1f %.1f %.1f %.1f", power, draw, half_draw, stun, half_follow, follow);
        CHECK(cue_travel(-1, power) == draw && cue_travel(1, power) == follow, "power %.1f: spin shot is not repeatable", power);
        std::printf("  top/back spin power %.2f: draw %.1f  half-draw %.1f  stun %.1f  half-follow %.1f  follow %.1f px\n", power, draw, half_draw, stun, half_follow, follow);
    }
    // Spin without contact: the ball rolls out at (5v+2w)/7, so more top spin means a longer roll.
    double dist[3];
    int k = 0;
    for (double vert : {-1.0, 0.0, 1.0}) {
        Pool* p = fx::empty();
        pool_place(p, 60, 200);
        pool_strike_ex(p, 0, 0.2, 0, vert);
        run(p, 20000);
        dist[k++] = pool_read(p, 0, 0) - 60;
        pool_free(p);
    }
    CHECK(dist[0] < dist[1] && dist[1] < dist[2], "free roll distance not ordered by spin: %.1f %.1f %.1f", dist[0], dist[1], dist[2]);
    // Slip converges: the spin velocity ends equal to the ball velocity.
    Pool* p = fx::empty();
    pool_place(p, 100, 200);
    pool_strike_ex(p, 0.5, 0.6, 0, -1);
    for (int n = 0; n < 2000 && pool_read(p, 3, 0); ++n) pool_step(p);
    CHECK(std::abs(pool_read(p, 10, 0) - pool_read(p, 7, 0)) < 1e-9 && std::abs(pool_read(p, 11, 0) - pool_read(p, 8, 0)) < 1e-9, "slip did not converge to rolling");
    pool_free(p);
    // Refused inputs.
    p = fx::empty();
    pool_place(p, 100, 200);
    CHECK(!pool_strike_ex(p, 0, .5, 0, 1.01) && !pool_strike_ex(p, 0, .5, 0, std::nan("")), "out-of-range vertical spin accepted");
    pool_free(p);
}

// ---- shot power helper ---------------------------------------------------------------
// Numerical consistency only: pool_shot_power must agree with what the engine then does with the shot. This says nothing about
// whether the friction constants match a real table (they are tuning assumptions, see docs/milestone.md).
inline void shot_power_matches_engine() {
    for (double D : {100.0, 250.0, 450.0}) for (double gap : {60.0, 200.0, 400.0}) {
        if (D == 450 && gap == 400) continue;   // the object ball would reach the far cushion
        Pool* p = fx::empty();
        double obj_x = 40 + gap + 20, power = pool_shot_power(gap, D, 1.0);
        pool_place(p, 40, 200);
        pool_set_ball(p, 1, obj_x, 200, 0, 0);
        pool_strike(p, 0, power, 0);
        run(p, 20000);
        double travelled = X(p, 1) - obj_x, target = D * 1.05 + 40;
        CHECK(!pool_read(p, 5, 1) && travelled >= D && travelled <= target + 10, "gap %.0f, pocket distance %.0f: power %.3f rolled the object ball %.1f px (needs >= %.0f, target %.0f)", gap, D, power, travelled, D, target);
        CHECK(power >= .2 && power <= .85, "power %.3f outside the allowed range", power);
        pool_free(p);
    }
    CHECK(pool_shot_power(300, 300, 1.0) < pool_shot_power(300, 300, 0.5) && pool_shot_power(100, 300, 1.0) < pool_shot_power(500, 300, 1.0) && pool_shot_power(300, 100, 1.0) < pool_shot_power(300, 500, 1.0), "power is not monotone in alignment and distances");
    CHECK(pool_shot_power(std::nan(""), 300, 1.0) == .5, "non-finite input not handled");
}

// ---- side spin and cushion rebounds ----------------------------------------------------
inline double bank_x(double spin) {   // cue ball shot straight up at the top rail, returns where it ends
    Pool* p = fx::empty();
    pool_place(p, 300, 250);
    pool_strike(p, -3.14159265358979 / 2, 0.45, spin);
    run(p);
    double x = X(p, 0);
    pool_free(p);
    return x;
}
inline void spin_and_rebounds() {
    double l = bank_x(-1), z = bank_x(0), r = bank_x(1), r2 = bank_x(.5);
    CHECK(std::abs((r - z) + (l - z)) < 1.0, "side spin throw is not antisymmetric (%.2f vs %.2f)", r - z, l - z);
    CHECK(std::abs(r - z) > 5 && std::abs(r2 - z) > 1 && std::abs(r2 - z) < std::abs(r - z), "throw does not grow with spin: %.2f %.2f", r2 - z, r - z);
    // Spin decays on the cloth and is never created.
    Pool* p = fx::empty();
    pool_place(p, 200, 200);
    pool_strike(p, 0, 0.1, 1.0);
    double prev = pool_read(p, 9, 0);
    CHECK(prev > 100, "strike did not load side spin (%.1f)", prev);
    for (int n = 0; n < 40 && pool_read(p, 3, 0); ++n) { pool_step(p); double s = pool_read(p, 9, 0); CHECK(s <= prev, "spin grew %.3f -> %.3f", prev, s); prev = s; }
    pool_free(p);
    // Cushion beyond the jaws: speed reverses with the speed-dependent restitution and the sideways speed survives.
    for (double d : {-60.0, 60.0}) {
        p = fx::empty();
        pool_set_ball(p, 0, 400 + d, 80, 40, -600);
        double vy_in = -600;
        for (int n = 0; n < 400; ++n) { pool_step(p); if (pool_read(p, 8, 0) > 0) break; vy_in = pool_read(p, 8, 0); }
        double vy = pool_read(p, 8, 0);
        CHECK(!pocketed(p, 0) && vy > 0 && std::abs(vy / vy_in + (0.9 - 0.00012 * std::abs(vy_in))) < 0.03, "cushion rebound vy %.1f from %.1f (ratio %.3f)", vy, vy_in, -vy / vy_in);
        CHECK(pool_read(p, 7, 0) > 20, "cushion rebound lost its sideways speed (%.1f)", pool_read(p, 7, 0));
        pool_free(p);
    }
    // Calibration: restitution e = 0.90 - 0.00012 v_n (floor 0.6), v_n in px/s (tuning assumption, see docs/milestone.md).
    for (double v : {200.0, 500.0, 900.0, 1400.0, 3000.0}) {
        p = fx::empty();
        pool_set_ball(p, 0, 200, 80, 0, -v);
        double vy_in = -v;
        for (int n = 0; n < 400; ++n) { pool_step(p); if (pool_read(p, 8, 0) > 0) break; vy_in = pool_read(p, 8, 0); }
        double e = std::max(0.6, 0.9 - 0.00012 * std::abs(vy_in)), got = pool_read(p, 8, 0) / -vy_in;
        CHECK(std::abs(got - e) < 0.03, "cushion at %.0f px/s: rebound ratio %.3f, model says %.3f", -vy_in, got, e);
        pool_free(p);
    }
    // Jaw tip: a ball that clips the rounded tip is pushed back toward the table and toward the mouth, losing energy.
    for (double d : {-24.0, 24.0}) {
        p = fx::empty();
        pool_set_ball(p, 0, 400 + d, 80, 0, -600);
        double e0 = 600.0 * 600.0;
        bool bounced = false;
        for (int n = 0; n < 400 && !bounced; ++n) { pool_step(p); bounced = pool_read(p, 8, 0) > 0; }
        double vx = pool_read(p, 7, 0), vy = pool_read(p, 8, 0);
        CHECK(bounced && !pocketed(p, 0), "ball %.0f px off centre did not rebound from the jaw tip", d);
        CHECK(vx * d < -1e-9, "tip rebound at %.0f deflected away from the mouth (vx=%.1f)", d, vx);
        CHECK(vx * vx + vy * vy < e0, "tip rebound gained energy (%.0f vs %.0f)", vx * vx + vy * vy, e0);
        pool_free(p);
    }
    // A ball that grazes the tip tangentially (rail-hugging into a corner) is not deflected.
    for (double d : {60.0}) {
        p = fx::empty();
        pool_set_ball(p, 0, 200, 10, -300, 0);
        run(p);
        CHECK(pocketed(p, 0), "rail-hugging ball was deflected by the corner tip (d=%.0f)", d);
        pool_free(p);
    }
    // A captured ball reports the pocket it fell in and stops dead; all six pockets.
    const double holes[6][3] = {{0, 0, 0}, {400, 0, 1}, {800, 0, 2}, {800, 400, 3}, {400, 400, 4}, {0, 400, 5}};
    for (auto& h : holes) {
        p = fx::empty();
        double ix = h[0] == 0 ? 1 : (h[0] == 800 ? -1 : 0), iy = h[1] == 0 ? 1 : -1;
        double sx = ix * 90 + (ix == 0 ? 0 : 0), sy = iy * 90;
        pool_set_ball(p, 0, h[0] + sx, h[1] + sy, -sx * 4, -sy * 4);
        run(p);
        CHECK(pool_read(p, 2, 0) == h[2], "ball aimed at pocket %.0f fell in %.0f", h[2], pool_read(p, 2, 0));
        CHECK(pool_read(p, 7, 0) == 0 && pool_read(p, 8, 0) == 0, "captured ball kept moving");
        pool_free(p);
    }
}

// Library replay (three break-style shots plus four jaw/pocket scenarios): prints a bit-exact digest plus full-precision
// coordinates so x86-64 and ARM64 runs can be diffed; REPLAY_TRACE writes one line per tick.
inline void replay_tick(const Pool* p, int shot, int tick, void* user) {
    std::FILE* trace = static_cast<std::FILE*>(user);
    if (!trace) return;
    std::fprintf(trace, "%d %d", shot, tick);
    for (int i = 0; i < 16; ++i) std::fprintf(trace, " %.17g %.17g %.17g %.17g", pool_read(p, 0, i), pool_read(p, 1, i), pool_read(p, 7, i), pool_read(p, 8, i));
    std::fprintf(trace, "\n");
}
inline void replay_report() {
    const char* trace_path = std::getenv("REPLAY_TRACE");
    std::FILE* trace = trace_path ? std::fopen(trace_path, "w") : nullptr;
    double xy[4];
    unsigned long long h = pool_replay_digest_trace(xy, replay_tick, trace);
    if (trace) std::fclose(trace);
    CHECK(pool_replay_digest(xy) == h, "replay digest is not repeatable");
    std::printf("REPLAY sim_version=%d digest=%016llx cue=(%.17g,%.17g) ball8=(%.17g,%.17g)\n", pool_version(), h, xy[0], xy[1], xy[2], xy[3]);
}

inline int run_all() {
    replay_report();
    strike_angles(); cut_angle(); sliding_rolling(); spin_and_rebounds(); top_back_spin(); shot_power_matches_engine(); high_speed(); pocket_jaws(); simultaneous();
    return fixture_failures;
}
}  // namespace fx
