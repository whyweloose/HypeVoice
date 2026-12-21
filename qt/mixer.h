#pragma once
#include "voice.h"
#include <QByteArray>
#include <QHash>
#include <QQueue>
#include <QJsonObject>
#include <algorithm>
#include <cmath>
#include <memory>
#include <array>
#include <cstring>

class Mixer {
    struct Stream {
        QQueue<QByteArray> frames;
        int target=6, stable=0;
        bool playing=false;
        float pan=0;
    };
    QHash<QByteArray,Stream> streams;
    std::unique_ptr<HVSession,decltype(&hv_destroy)> core{hv_create(),hv_destroy};
public:
    bool ready() const {return bool(core);}
    QByteArray send(const QByteArray &pcm,bool opus){
        if(pcm.size()!=640)return {};
        QByteArray result(640,0);
        result.resize(hv_send(core.get(),reinterpret_cast<const uint8_t*>(pcm.constData()),opus,
                              reinterpret_cast<uint8_t*>(result.data())));
        return result;
    }
    void roster(const QJsonObject &near,const QJsonObject &pan){
        for(auto it=streams.begin();it!=streams.end();){
            if(!near.contains(QString::fromLatin1(it.key())))it=streams.erase(it);else ++it;
        }
        for(const auto &key:near.keys())
            streams[key.toLatin1()].pan=std::clamp(pan.value(key).toDouble(),-1.,1.);
    }
    void receive(const QByteArray &packet){
        auto it=streams.find(packet.mid(1,36));
        if(it==streams.end())return;
        QByteArray frame(677,0);
        if(!hv_receive(core.get(),reinterpret_cast<const uint8_t*>(packet.constData()),packet.size(),
                       reinterpret_cast<uint8_t*>(frame.data())))return;
        auto &q=it->frames;
        if(q.size()>=24)q.dequeue();
        q.enqueue(frame);
    }
    void clear(){
        for(auto &s:streams){s.frames.clear();s.playing=false;}
        hv_clear_playback(core.get());
    }
    // One 20 ms stereo block. Adapt the next pre-roll only after an underrun.
    QByteArray render(int rate,int channels){
        std::array<float,640> mix{};
        for(auto &s:streams){
            if(!s.playing && s.frames.size()<s.target)continue;
            if(s.frames.isEmpty()){
                s.playing=false;
                s.target=std::min(10,s.target+1);s.stable=0;
                continue;
            }
            s.playing=true;
            if(++s.stable==250){s.stable=0;s.target=std::max(6,s.target-1);}
            auto packet=s.frames.dequeue();
            float gain=uint8_t(packet[0])/255.f;
            float left=gain*std::sqrt(1-std::max(0.f,s.pan));
            float right=gain*std::sqrt(1+std::min(0.f,s.pan));
            for(int i=0;i<320;i++){
                int16_t v;
                std::memcpy(&v,packet.constData()+37+i*2,2);
                mix[2*i]+=v*left;mix[2*i+1]+=v*right;
            }
        }
        int count=rate/50;
        QByteArray pcm(count*channels*2,0);
        for(int i=0;i<count;i++){
            double pos=i*320./count;
            int k=int(pos),next=std::min(319,k+1);
            for(int ch=0;ch<channels;ch++){
                auto sample=[&](int n){return channels==1?(mix[2*n]+mix[2*n+1])*.5f:mix[2*n+ch];};
                double value=sample(k)+(sample(next)-sample(k))*(pos-k);
                int16_t v=int16_t(std::clamp(value,-32768.,32767.));
                std::memcpy(pcm.data()+2*(i*channels+ch),&v,2);
            }
        }
        return pcm;
    }
};
