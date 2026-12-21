#include "voice.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <fstream>
#include <iostream>
#include <random>
#include <vector>
#include <cstdlib>
using namespace std;
void check(bool value){if(!value){cerr<<"check failed\n";exit(1);}}
using Frame=array<int16_t,320>;
auto dataOf(Frame &b){return reinterpret_cast<uint8_t*>(b.data());}
int main(int argc,char **argv){
    vector<int16_t> speech(320*450);
    if(argc>1){
        ifstream file(argv[1],ios::binary);
        file.read(reinterpret_cast<char*>(speech.data()),speech.size()*2);
        check(file.gcount()>160000);
    }else{
        mt19937 gen(741);
        double v=0;
        for(auto &x:speech){v=.8*v+int(gen()%6001)-3000;x=int16_t(v);}
    }
    auto *s=hv_create();check(s);
    uint8_t packet[677]={255},out[677]={};
    Frame input{},output{};
    for(int n=0;n<40;n++)check(!hv_receive(s,packet,n,out));
    check(!hv_receive(s,packet,678,out));
    for(int test=0;test<3;test++){
        hv_clear_playback(s);
        double before=0,after=0,nearEnergy=0,retained=0;
        for(int f=0;f<450;f++){
            auto *src=&speech[f*320];
            memcpy(packet+37,src,640);
            check(hv_receive(s,packet,677,out)==677);
            for(int i=0;i<320;i++){
                int t=f*320+i;
                int near=test?speech[(t+43517)%speech.size()]/2:0;
                int echo=test==2||t<1851?0:(speech[t-1811]/4+speech[t-1851]/32);
                input[i]=near+echo;
            }
            check(hv_send(s,dataOf(input),0,dataOf(output))==640);
            for(int i=0;i<320;i++){
                int near=test?speech[(f*320+i+43517)%speech.size()]/2:0;
                before+=pow(input[i]-near,2);after+=pow(output[i]-near,2);
                nearEnergy+=double(near)*near;retained+=double(near)*output[i];
            }
        }
        double db=10*log10((before+1)/(after+1));
        if(test!=2)cout<<(test?"double talk":"echo only")<<": error reduction "<<db<<" dB"<<endl;
        if(test)cout<<"near gain "<<retained/(nearEnergy+1)<<endl;
        if(!test)check(db>8);
        if(test)check(retained/nearEnergy>.96);
        if(test==2)check(after<nearEnergy*.001);
    }
    hv_clear_playback(s);
    int bytes=0;
    vector<int16_t> decoded;
    for(int f=0;f<450;f++){
        memcpy(input.data(),&speech[320*f],640);
        int n=hv_send(s,dataOf(input),1,packet+37);
        check(n>=3&&n<=402);bytes+=n;
        if(f==100 || f==101)continue;
        check(hv_receive(s,packet,37+n,out)==677);
        memcpy(output.data(),out+37,640);
        decoded.insert(decoded.end(),output.begin(),output.end());
    }
    double best=0;
    for(int lag=0;lag<320;lag++){
        double dot=0,a=1,b=1;
        for(int i=0;i<31500;i++){
            double x=speech[i],y=decoded[i+lag];dot+=x*y;a+=x*x;b+=y*y;
        }
        best=max(best,dot/sqrt(a*b));
    }
    cout<<"Opus "<<bytes*8/9000.<<" kbit/s, correlation "<<best<<endl;
    check(best>.7 && bytes<450*150);
    hv_destroy(s);
}
