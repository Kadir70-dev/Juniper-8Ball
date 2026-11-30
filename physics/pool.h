#pragma once
#ifdef __cplusplus
extern "C" {
#endif
typedef struct Pool Pool;
Pool* pool_create(void);
void pool_free(Pool*);
void pool_rack(Pool*);
void pool_step(Pool*);
int pool_strike(Pool*,double angle,double power,double spin);
// vert: -1 draw, 0 stun, +1 follow (top/back spin). pool_strike is pool_strike_ex with vert 0.
int pool_strike_ex(Pool*,double angle,double power,double spin,double vert);
// Power (0..1) a computer player should use: the cue ball covers cue_to_ghost px, hits at `alignment` (cosine between the cue
// path and the object ball's path to the pocket) and the object ball must then roll object_to_pocket px. Built from the engine's
// own friction constants so tuning them retunes the computer too.
double pool_shot_power(double cue_to_ghost,double object_to_pocket,double alignment);
int pool_place(Pool*,double x,double y);
int pool_respot_nine(Pool*);
int pool_respot_eight(Pool*);
double pool_read(const Pool*,int field,int index);
// Replay/test hooks. pool_set_ball puts a ball on the cloth with velocity (no side spin);
// pool_remove pockets it in hole 0. pool_version changes whenever replay-affecting behavior does.
int pool_set_ball(Pool*,int id,double x,double y,double vx,double vy);
int pool_remove(Pool*,int id);
int pool_version(void);
// Fixed three-shot replay shared by the native tests and the debug replay runner on devices. Returns an FNV-1a
// digest over x, y and pocket of all balls after each shot; out receives the final cue and 8-ball x, y.
unsigned long long pool_replay_digest(double out[4]);
// Same replay, calling tick(pool, shot, tick_index, user) after every simulation tick (used for cross-architecture traces).
typedef void (*PoolTick)(const Pool*,int shot,int tick,void* user);
unsigned long long pool_replay_digest_trace(double out[4],PoolTick tick,void* user);
// Readable in a stripped library: strings libpool.so | grep JUNIPER_SIM_VERSION
extern const char pool_sim_tag[];
// Fields 0/1 x/y, 2 pocket (-1 on cloth), 3 moving, 4 first contact,
// 5 post-contact rail, 6 distinct object balls hitting a rail this shot, 7/8 vx/vy, 9 side spin, 10/11 top/back spin velocity wx/wy.
#ifdef __cplusplus
}
#endif
