#include <initializer_list>
#include "gdextension_interface.h"
#include "pool.h"
#include <cstddef>
namespace {
GDExtensionInterfaceGetProcAddress resolve;
GDExtensionClassLibraryPtr library;
Pool* game;
unsigned long long replay;
double replay_xy[4];
template<class T>T api(const char* n){return reinterpret_cast<T>(resolve(n));}
auto from_type(){return api<GDExtensionInterfaceGetVariantFromTypeConstructor>("get_variant_from_type_constructor");}
struct alignas(std::max_align_t) Slot{unsigned char bytes[64]{};};
void invoke(void*,const GDExtensionConstVariantPtr* args,GDExtensionInt count,GDExtensionVariantPtr out,GDExtensionCallError* err){
 double v[5]{},result=-1;
 auto type=api<GDExtensionInterfaceVariantGetType>("variant_get_type");
 auto convert=api<GDExtensionInterfaceGetVariantToTypeConstructor>("get_variant_to_type_constructor");
 bool valid=count>=1&&count<=5;
 for(int i=0;valid&&i<count;i++){auto t=type(args[i]);if(t==GDEXTENSION_VARIANT_TYPE_INT){int64_t a;convert(t)(&a,const_cast<void*>(args[i]));v[i]=double(a);}
 else if(t==GDEXTENSION_VARIANT_TYPE_FLOAT)convert(t)(&v[i],const_cast<void*>(args[i]));else valid=false;}
 if(valid)switch(int(v[0])){case 0:pool_rack(game);break;case 1:pool_step(game);break;case 2:result=pool_strike_ex(game,v[1],v[2],v[3],v[4]);break;
 case 3:result=pool_read(game,int(v[1]),int(v[2]));break;case 4:result=pool_place(game,v[1],v[2]);break;case 5:result=pool_respot_eight(game);break;
 case 6:result=pool_set_ball(game,int(v[1]),v[2],v[3],0,0);break;case 7:result=pool_remove(game,int(v[1]));break;
 case 8:replay=pool_replay_digest(replay_xy);result=pool_version();break;
 case 9:result=double((v[1]==0?replay>>32:replay)&0xffffffffull);break;
 case 10:result=replay_xy[int(v[1])&3];break;
 case 12:result=pool_respot_nine(game);break;
 case 11:result=pool_shot_power(v[1],v[2],v[3]);break;}
 err->error=GDEXTENSION_CALL_OK;from_type()(GDEXTENSION_VARIANT_TYPE_FLOAT)(out,&result);
}
void metadata(bool install){
 auto name=api<GDExtensionInterfaceStringNameNewWithUtf8Chars>("string_name_new_with_utf8_chars");
 auto destroy=api<GDExtensionInterfaceVariantGetPtrDestructor>("variant_get_ptr_destructor");
 Slot eng,method,key,obj,tag,callback,callable,ret;name(&eng,"Engine");name(&method,install?"set_meta":"remove_meta");name(&key,"pool_native");
 auto instance=api<GDExtensionInterfaceGlobalGetSingleton>("global_get_singleton")(&eng);
 from_type()(GDEXTENSION_VARIANT_TYPE_OBJECT)(&obj,&instance);from_type()(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&tag,&key);
 if(install){GDExtensionCallableCustomInfo2 info{};info.token=library;info.call_func=invoke;
 api<GDExtensionInterfaceCallableCustomCreate2>("callable_custom_create2")(&callable,&info);
 from_type()(GDEXTENSION_VARIANT_TYPE_CALLABLE)(&callback,&callable);destroy(GDEXTENSION_VARIANT_TYPE_CALLABLE)(&callable);}
 GDExtensionConstVariantPtr args[]={&tag,&callback};GDExtensionCallError err{};
 api<GDExtensionInterfaceVariantCall>("variant_call")(&obj,&method,args,install?2:1,&ret,&err);
 auto drop=api<GDExtensionInterfaceVariantDestroy>("variant_destroy");drop(&ret);drop(&obj);drop(&tag);if(install)drop(&callback);
 for(auto ptr:{&eng,&method,&key})destroy(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(ptr);
}
void init(void*,GDExtensionInitializationLevel l){if(l==GDEXTENSION_INITIALIZATION_SCENE){game=pool_create();metadata(true);}}
void finish(void*,GDExtensionInitializationLevel l){if(l==GDEXTENSION_INITIALIZATION_SCENE){metadata(false);pool_free(game);}}
}
extern "C" GDExtensionBool pool_init(GDExtensionInterfaceGetProcAddress r,GDExtensionClassLibraryPtr lib,GDExtensionInitialization* init_info){
 resolve=r;library=lib;*init_info={GDEXTENSION_INITIALIZATION_SCENE,nullptr,init,finish};return 1;}
