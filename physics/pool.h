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
int pool_place(Pool*,double x,double y);
int pool_respot_eight(Pool*);
double pool_read(const Pool*,int field,int index);
// Fields 0/1 x/y, 2 pocket (-1 on cloth), 3 moving, 4 first contact,
// 5 post-contact rail, 6 distinct object balls hitting a rail this shot.
#ifdef __cplusplus
}
#endif
