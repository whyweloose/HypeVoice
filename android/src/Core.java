package com.hypego.voicechat;

final class Core implements AutoCloseable {
    static { System.loadLibrary("hypevoice"); }
    private static native long create();
    private static native void destroy(long handle);
    private static native byte[] process(long handle,byte[] data,boolean send,boolean opus);
    private long handle=create();
    synchronized byte[] encode(byte[] frame,boolean opus){
        return handle==0?null:process(handle,frame,true,opus);
    }
    synchronized byte[] decode(byte[] packet){
        return handle==0?null:process(handle,packet,false,false);
    }
    public synchronized void close(){destroy(handle);handle=0;}
}
