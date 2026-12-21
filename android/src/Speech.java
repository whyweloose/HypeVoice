package com.hypego.voicechat;

import java.util.ArrayDeque;

final class Speech {
    // All timing is in 20 ms frames. Keep independent playback clocks for each voice.
    static final class Jitter {
        private final ArrayDeque<byte[]> frames = new ArrayDeque<>();
        volatile float pan;
        private int target=6, stable;
        private boolean ready;
        private long last;
        synchronized void add(byte[] packet, long now) {
            if (now-last>480) { frames.clear(); ready=false; }
            last=now;
            if (frames.size()>=24) frames.removeFirst();
            frames.addLast(packet);
        }
        synchronized byte[] next() {
            if(ready && frames.isEmpty()){target=Math.min(10,target+1);stable=0;}
            if (!ready && frames.size()<target) return null;
            if(++stable>=250){stable=0;target=Math.max(6,target-1);}
            ready=!frames.isEmpty();
            return frames.pollFirst();
        }
    }
}
