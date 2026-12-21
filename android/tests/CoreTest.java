package com.hypego.voicechat;

import java.util.Arrays;

public final class CoreTest {
    public static void main(String[] args) {
        byte[] pcm = new byte[640];
        Core mic = new Core();
        try (Core sink = new Core()) {
            assert sink.decode(new byte[4]) == null;
            assert sink.decode(new byte[678]) == null;
            for (int n=0; n<300; ++n) {
                for (int i=0; i<320; ++i) {
                    int sample=(int)(9000*Math.sin((320*n+i)*.15));
                    pcm[i*2]=(byte)sample;
                    pcm[i*2+1]=(byte)(sample>>8);
                }
                boolean opus = n<100 || n>=200;
                byte[] encoded=mic.encode(pcm,opus);
                assert opus ? encoded.length<=402 : encoded.length==640;
                byte[] packet=new byte[37+encoded.length];
                packet[0]=(byte)255;
                System.arraycopy(encoded,0,packet,37,encoded.length);
                byte[] result=sink.decode(packet);
                assert result.length==677;
                if(!opus)assert Arrays.equals(pcm,Arrays.copyOfRange(result,37,677));
                else if(n>1)assert !Arrays.equals(new byte[640],Arrays.copyOfRange(result,37,677));
            }
        } finally {
            mic.close();
        }
        assert mic.encode(pcm,true)==null;
        mic.close();
        System.out.println("JNI Opus, PCM fallback, re-entry and teardown passed");
    }
}
