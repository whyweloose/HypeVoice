package com.hypego.voicechat;

import java.util.ArrayDeque;

final class Speech {
    // All timing is in 20 ms frames. Keep independent playback clocks for each voice.
    static final class Jitter {
        private final ArrayDeque<byte[]> frames = new ArrayDeque<>();
        private boolean ready;
        private long last;
        synchronized void add(byte[] packet, long now) {
            if (now-last>480) { frames.clear(); ready=false; }
            last=now;
            if (frames.size()>=24) frames.removeFirst();
            frames.addLast(packet);
        }
        synchronized byte[] next() {
            if (!ready && frames.size()<6) return null;
            ready=!frames.isEmpty();
            return frames.pollFirst();
        }
    }
}
