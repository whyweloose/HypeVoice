#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
// One instance per call. Serialize calls. Audio is little-endian 16 kHz, 20 ms.
// Wire frames are either 640 PCM bytes or a 16-bit sequence plus Opus (<=402 bytes).
typedef struct HVSession HVSession;
HVSession *hv_create(void);
void hv_destroy(HVSession *s);
void hv_clear_playback(HVSession *s);
int hv_send(HVSession *s,const uint8_t *pcm,int opus,uint8_t *out);
int hv_receive(HVSession *s,const uint8_t *packet,int length,uint8_t *out);
#ifdef __cplusplus
}
#endif
