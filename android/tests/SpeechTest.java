package com.hypego.voicechat;

public class SpeechTest {
    public static void main(String[] args) {
        Speech.Jitter q=new Speech.Jitter();
        for(int i=0;i<5;i++) q.add(new byte[]{(byte)i},1000);
        assert q.next()==null;
        q.add(new byte[]{5},1020);
        // Deliver 100 ms bursts with an extra 60 ms delay every other burst.
        int sent=6;
        for(int tick=0;tick<500;tick++){
            long now=1040+20*tick;
            if(tick%10==3 || tick%10==5)
                for(int j=0;j<5;j++)q.add(new byte[]{(byte)sent++},now);
            byte[] frame=q.next();
            assert frame!=null && frame[0]==(byte)tick : tick;
        }
        for(int i=0;i<30;i++)q.add(new byte[]{(byte)i},12000);
        assert q.next()[0]==6;
        q.add(new byte[]{42},13000);
        assert q.next()==null;
        System.out.println("500 frames in sequence, overflow and rebuffer passed");
    }
}
