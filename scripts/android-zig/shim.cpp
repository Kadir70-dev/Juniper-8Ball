// operator new/delete over the platform C allocator, so the library needs no C++ runtime on Android.
#include <cstddef>
extern "C" void* malloc(std::size_t);
extern "C" void free(void*);
extern "C" void abort(void);
void* operator new(std::size_t n){void* p=malloc(n?n:1);if(!p)abort();return p;}
void* operator new[](std::size_t n){return operator new(n);}
void operator delete(void* p) noexcept{free(p);}
void operator delete[](void* p) noexcept{free(p);}
void operator delete(void* p,std::size_t) noexcept{free(p);}
void operator delete[](void* p,std::size_t) noexcept{free(p);}
