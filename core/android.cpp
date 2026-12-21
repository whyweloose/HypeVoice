#include "voice.h"
#include <jni.h>
extern "C" JNIEXPORT jlong JNICALL Java_com_hypego_voicechat_Core_create(JNIEnv*,jclass){
    return reinterpret_cast<jlong>(hv_create());
}
extern "C" JNIEXPORT void JNICALL Java_com_hypego_voicechat_Core_destroy(JNIEnv*,jclass,jlong handle){
    hv_destroy(reinterpret_cast<HVSession*>(handle));
}
extern "C" JNIEXPORT jbyteArray JNICALL Java_com_hypego_voicechat_Core_process(
    JNIEnv *env,jclass,jlong handle,jbyteArray data,jboolean send,jboolean opus){
    int n=env->GetArrayLength(data);
    if(n>677 || (send && n!=640))return nullptr;
    uint8_t in[677],out[677];
    env->GetByteArrayRegion(data,0,n,reinterpret_cast<jbyte*>(in));
    auto *s=reinterpret_cast<HVSession*>(handle);
    int size=send?hv_send(s,in,opus,out):hv_receive(s,in,n,out);
    if(!size)return nullptr;
    auto result=env->NewByteArray(size);
    if(result)env->SetByteArrayRegion(result,0,size,reinterpret_cast<jbyte*>(out));
    return result;
}
