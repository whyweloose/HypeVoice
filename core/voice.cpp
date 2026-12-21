#include "voice.h"
#include <opus.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <memory>
#include <new>
#include <vector>

namespace {
constexpr int N=320, History=26*N, Prefix=37;
using Block=std::array<int16_t,N>;
struct Peer {
    std::array<uint8_t,36> id{};
    std::array<int16_t,History> reference{};
    int used=0;
    uint64_t last=0;
    OpusDecoder *decoder=nullptr;
    unsigned expected=0;
    bool started=false;
    ~Peer(){ if(decoder) opus_decoder_destroy(decoder); }
    void append(const Block &b,uint64_t tick){
        if(tick>last+26) used=0;
        last=tick;
        if(used==History){
            std::memmove(reference.data(),reference.data()+N,(History-N)*sizeof(int16_t));
            used-=N;
        }
        std::copy(b.begin(),b.end(),reference.begin()+used);
        used+=N;
    }
};
// Look for a delayed copy of received speech, never gate on volume alone.
// Check four frames to reject accidental short matches during double talk.
struct Match {
    double confidence=0;
    const int16_t *ref=nullptr;
    void search(const Peer &peer,const int16_t *mic,double energy){
        if(peer.used<4*N)return;
        const auto *r=peer.reference.data();
        int best=-1;
        double score=0;
        for(int lag=0;lag<=peer.used-4*N;lag+=2){
            double dot=0,power=1;
            for(int i=0;i<4*N;i+=12){
                double v=r[lag+i]; dot+=v*mic[i];power+=v*v;
            }
            double test=dot*dot/power;
            if(test>score){best=lag;score=test;}
        }
        if(best<0)return;
        for(int lag=std::max(0,best-1);lag<=std::min(peer.used-4*N,best+1);lag++){
            double dot=0,power=1;
            for(int i=0;i<4*N;i++){
                double v=r[lag+i];dot+=v*mic[i];power+=v*v;
            }
            double c=dot*dot/(energy*power);
            if(c>confidence && power>energy*1.25){confidence=c;ref=r+lag+3*N;}
        }
    }
};
}
struct HVSession {
    OpusEncoder *encoder=nullptr;
    uint16_t sequence=0;
    uint64_t tick=0;
    std::vector<std::unique_ptr<Peer>> peers;
    std::array<int16_t,4*N> mic{};
    ~HVSession(){if(encoder)opus_encoder_destroy(encoder);}
    Peer &get(const uint8_t *id){
        for(auto &p:peers)if(!std::memcmp(p->id.data(),id,36))return *p;
        if(peers.size()>=48){
            peers.erase(std::min_element(peers.begin(),peers.end(),
                [](auto &a,auto &b){return a->last<b->last;}));
        }
        peers.emplace_back(std::make_unique<Peer>());
        std::copy_n(id,36,peers.back()->id.begin());
        return *peers.back();
    }
    void suppress(Block &b){
        ++tick;
        std::memmove(mic.data(),mic.data()+N,3*N*sizeof(int16_t));
        std::copy(b.begin(),b.end(),mic.begin()+3*N);
        double energy=1;
        for(double x:mic)energy+=x*x;
        if(energy<4*N*16*16)return;
        Match m;
        // Bound DSP work independently of the size of the room.
        int searched=0;
        for(auto &p:peers)if(tick-p->last<=26 && searched++<6)
            m.search(*p,mic.data(),energy);
        if(m.confidence<.83)return;
        double dot=0,power=1,local=1;
        for(int i=0;i<N;i++){
            double r=m.ref[i];dot+=r*b[i];power+=r*r;local+=double(b[i])*b[i];
        }
        if(dot*dot<.90*power*local)return;
        double scale=std::clamp(dot/power,-.9,.9)*std::min(.97,(m.confidence-.83)*7);
        for(int i=0;i<N;i++)b[i]=int16_t(std::clamp(b[i]-scale*m.ref[i],-32768.,32767.));
    }
};
HVSession *hv_create(){
    auto *s=new(std::nothrow) HVSession;
    if(!s)return nullptr;
    int err;
    s->encoder=opus_encoder_create(16000,1,OPUS_APPLICATION_VOIP,&err);
    if(!s->encoder){delete s;return nullptr;}
    opus_encoder_ctl(s->encoder,OPUS_SET_BITRATE(32000));
    opus_encoder_ctl(s->encoder,OPUS_SET_COMPLEXITY(5));
    return s;
}
void hv_destroy(HVSession *s){delete s;}
void hv_clear_playback(HVSession *s){if(s){s->peers.clear();s->mic.fill(0);}}
int hv_send(HVSession *s,const uint8_t *pcm,int opus,uint8_t *out){
    if(!s||!pcm||!out)return 0;
    Block b;
    std::memcpy(b.data(),pcm,640);
    s->suppress(b);
    if(!opus){std::memcpy(out,b.data(),640);return 640;}
    int bytes=opus_encode(s->encoder,b.data(),N,out+2,400);
    if(bytes<=0)return 0;
    out[0]=s->sequence>>8;out[1]=s->sequence++;
    return bytes+2;
}
int hv_receive(HVSession *s,const uint8_t *packet,int length,uint8_t *out){
    if(!s||!packet||!out||length<Prefix+3||(length>Prefix+402 && length!=677))return 0;
    Block b;
    auto &peer=s->get(packet+1);
    auto *payload=packet+Prefix;
    if(length==677){
        std::memcpy(b.data(),payload,640);
        peer.started=false;
    }else{
        int size=length-Prefix-2;
        if(opus_packet_get_nb_samples(payload+2,size,16000)!=N)return 0;
        if(!peer.decoder){int err;peer.decoder=opus_decoder_create(16000,1,&err);}
        if(!peer.decoder)return 0;
        unsigned seq=(payload[0]<<8)|payload[1];
        unsigned gap=(seq-peer.expected)&65535;
        if(!peer.started||gap>3)opus_decoder_ctl(peer.decoder,OPUS_RESET_STATE);
        else for(unsigned i=0;i<gap;i++)if(opus_decode(peer.decoder,nullptr,0,b.data(),N,0)!=N)return 0;
        if(opus_decode(peer.decoder,payload+2,size,b.data(),N,0)!=N)return 0;
        peer.expected=(seq+1)&65535;peer.started=true;
    }
    std::memcpy(out,packet,Prefix);std::memcpy(out+Prefix,b.data(),640);
    if(packet[0])peer.append(b,s->tick);
    return 677;
}
