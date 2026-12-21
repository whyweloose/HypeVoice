#include "mixer.h"
#include <iostream>
int main(){
    Mixer mixer;
    QString id(36,'a');
    mixer.roster({{id,"Alex"}},{{id,1}});
    QByteArray frame(640,12),header=QByteArray(1,char(255))+id.toLatin1();
    for(int i=0;i<5;i++)mixer.receive(header+frame);
    if(mixer.render(48000,2)!=QByteArray(3840,0))return 1;
    mixer.receive(header+frame);
    auto stereo=mixer.render(48000,2);
    if(stereo[0]!=char(0)||stereo[2]!=char(12))return 2;
    mixer.clear();
    for(int i=0;i<6;i++)mixer.receive(header+mixer.send(frame,true));
    if(mixer.render(44100,2)==QByteArray(3528,0))return 3;
    mixer.roster({},{});
    if(mixer.render(16000,1)!=QByteArray(640,0))return 4;
    std::cout<<"PCM + Opus, stereo, pre-roll and removal OK\n";
}
