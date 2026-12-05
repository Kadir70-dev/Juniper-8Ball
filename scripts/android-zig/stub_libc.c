// Link-time stand-in for Android's libc.so: only the names matter, bionic provides the code at load time.
void* malloc(unsigned long n){return 0;} void free(void* p){} void abort(void){for(;;);}
void* memcpy(void* d,const void* s,unsigned long n){return d;} void* memset(void* d,int c,unsigned long n){return d;}
void* memmove(void* d,const void* s,unsigned long n){return d;} int __cxa_atexit(void(*f)(void*),void* a,void* d){return 0;}
void __cxa_finalize(void* d){}
