package com.hypego.voicechat;

import android.app.*;
import android.content.*;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.media.*;
import android.media.audiofx.*;
import android.os.*;
import android.provider.Settings;
import android.view.*;
import android.widget.*;
import java.util.*;
import java.util.concurrent.*;
import okhttp3.*;
import okio.ByteString;
import org.json.JSONObject;

public class Voice extends Service {
    static Voice live;
    static String message="Не подключено";
    String near="";
    volatile boolean muted, silent, running, waiting;
    boolean compact, ending;
    final Handler ui=new Handler(Looper.getMainLooper());

    final OkHttpClient client=new OkHttpClient.Builder().pingInterval(12,TimeUnit.SECONDS).build();
    volatile WebSocket socket;
    volatile Core core;
    volatile boolean opus;
    WindowManager wm;
    LinearLayout bar;
    WindowManager.LayoutParams pos;
    public IBinder onBind(Intent intent){return null;}
    static boolean show(Context c){return c.getSharedPreferences("ui",0).getBoolean("show",true);}
    public int onStartCommand(Intent intent,int flags,int id){
        if("stop".equals(intent.getAction())){finishCall("Отключено");return START_NOT_STICKY;}
        if(live!=null) return START_NOT_STICKY;
        live=this;
        message="Подключение…";
        NotificationManager nm=getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("voice","Эфир",NotificationManager.IMPORTANCE_LOW));
        PendingIntent open=PendingIntent.getActivity(this,0,new Intent(this,Main.class),PendingIntent.FLAG_IMMUTABLE);
        PendingIntent stop=PendingIntent.getService(this,1,new Intent(this,Voice.class).setAction("stop"),PendingIntent.FLAG_IMMUTABLE);
        startForeground(17,new Notification.Builder(this,"voice").setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("HypeVoice").setContentText("Голосовой чат • открыть управление")
            .setContentIntent(open).setOngoing(true).addAction(0,"Отключиться",stop).build());
        host=intent.getStringExtra("host");
        open(intent.getStringExtra("pin"));
        return START_NOT_STICKY;
    }
    void reconnect(WebSocket ws,String reason){
        ui.post(()->{
            if(ending || ws!=socket)return;
            socket=null;
            stopAudio();
            if(!automatic() || key().isEmpty()){finishCall(reason);return;}
            message="Ожидание сети или входа в Minecraft…";
            near="";
            ui.postDelayed(()->{if(!ending)open("watch:"+key());},Math.min(30000,1500L<<Math.min(5,failures++)));
        });
    }
    void open(String pin){
        standby=false;opus=false;
        try {
            Request req=new Request.Builder().url("wss://"+host+"/voice").header("X-HypeVoice-Codec","opus1").header("X-HypeVoice-Platform","android").header("Origin","https://"+host).build();
            socket=client.newWebSocket(req,new WebSocketListener(){
                public void onOpen(WebSocket ws,Response response){ws.send(pin);}
                public void onMessage(WebSocket ws,String text){
                    try{
                        JSONObject data=new JSONObject(text);
                        if(data.optBoolean("standby")){
                            ui.post(()->{
                                if(ws!=socket || ending)return;
                                standby=true;
                                message="Ожидание входа в Minecraft";
                                near="Микрофон не используется";
                            });
                            return;
                        }
                        if(ws!=socket || ending)return;
                        opus="opus1".equals(data.optString("codec"));
                        String name=data.getString("name");
                        if(data.has("token"))getSharedPreferences("players",0).edit()
                            .putString("key:"+host,data.getString("token")).putString("name:"+host,name).apply();
                        JSONObject peers=data.getJSONObject("near");
                        JSONObject pan=data.optJSONObject("pan");
                        List<String> names=new ArrayList<>();
                        Set<String> ids=new HashSet<>();
                        for(Iterator<String> it=peers.keys();it.hasNext();){
                            String key=it.next();ids.add(key);names.add(peers.getString(key));
                            voices.computeIfAbsent(key,k->new Speech.Jitter()).pan=pan==null?0:
                                (float)Math.max(-1,Math.min(1,pan.optDouble(key,0)));
                        }
                        voices.keySet().retainAll(ids);
                        ui.post(()->{
                            if(ending || ws!=socket)return;
                            standby=true;failures=0;
                            waiting=data.optBoolean("waiting",false);
                            message=name+(waiting?" · Вернитесь в Minecraft":"  ·  В эфире");
                            near=names.isEmpty()?"Пока никого рядом":"Рядом · "+String.join(", ",names);
                            if(waiting)stopAudio();else startAudio();
                        });
                    }catch(Exception e){fail("Неверный ответ сервера");}
                }
                public void onMessage(WebSocket ws,ByteString bytes){
                    Core current=core;
                    if(ws!=socket||!running||silent||current==null)return;
                    byte[] pcm=current.decode(bytes.toByteArray());
                    if(pcm==null||current!=core)return;
                    String key=bytes.substring(1,37).utf8();
                    voices.computeIfAbsent(key,k->new Speech.Jitter()).add(pcm,SystemClock.elapsedRealtime());
                }
                public void onFailure(WebSocket ws,Throwable t,Response r){reconnect(ws,"Нет связи. Проверьте адрес и HTTPS.");}
                public void onClosing(WebSocket ws,int code,String reason){
                    ws.close(1000,null);
                    if(code==4001 || code==1001 || code==1012){reconnect(ws,"Сеанс завершён");return;}
                    if(code==4004)getSharedPreferences("players",0).edit().remove("key:"+host).apply();
                    fail(code==4006?"Подождите минуту перед новой попыткой":code==4007?"Код уже использован. Получите новый через /voice":code==4005?"Войдите на сервер и завершите другие сеансы":code==4004?"Повторите привязку через /voice":code==4003?"Код неверный или истёк. Получите новый через /voice":"Сеанс завершён. Получите новый код.");
                }
            });
            WebSocket attempt=socket;
            ui.postDelayed(()->{if(socket==attempt&&!standby&&!running&&!ending)attempt.cancel();},15000);
        }catch(Exception e){finishCall("Проверьте адрес сервера");}
    }
    private final Map<String,Speech.Jitter> voices=new ConcurrentHashMap<>();
    private AudioManager manager;
    private int oldMode;
    private boolean oldSpeaker;
    private volatile int generation;
    private boolean standby;
    private String host;
    private int failures;
    private boolean automatic(){return getSharedPreferences("players",0).getBoolean("auto",true);}
    private String key(){return getSharedPreferences("players",0).getString("key:"+host,"");}

    private void startAudio(){
        if(running || ending || waiting)return;
        manager=getSystemService(AudioManager.class);
        oldMode=manager.getMode(); oldSpeaker=manager.isSpeakerphoneOn();
        try { configureRoute(); } catch (RuntimeException unavailable) { /* Use the system route. */ }
        int epoch=++generation;
        core=new Core();
        running=true;
        new Thread(()->capture(epoch),"HypeVoice input").start();
        new Thread(()->play(epoch),"HypeVoice mix").start();
        panel();
    }
    private void configureRoute(){
        manager.setMode(AudioManager.MODE_IN_COMMUNICATION);
        boolean external=false;
        for(AudioDeviceInfo d:manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)){
            int t=d.getType();
            if(t==AudioDeviceInfo.TYPE_WIRED_HEADSET || t==AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
               t==AudioDeviceInfo.TYPE_BLUETOOTH_A2DP || t==AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
               t==AudioDeviceInfo.TYPE_USB_HEADSET || t==AudioDeviceInfo.TYPE_BLE_HEADSET)external=true;
        }
        if(!external)manager.setSpeakerphoneOn(true);
    }
    private void stopAudio(){
        running=false;
        generation++;
        Core old=core;core=null;
        if(old!=null)old.close();
        voices.clear();
        hide();
        if(manager!=null){
            try {manager.setSpeakerphoneOn(oldSpeaker);} catch(RuntimeException ignored){}
            try {manager.setMode(oldMode);} catch(RuntimeException ignored){}
            manager=null;
        }
    }
    void capture(int epoch){
        android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_AUDIO);
        AudioRecord mic=null;
        AcousticEchoCanceler aec=null;
        NoiseSuppressor ns=null;
        try{
            mic=new AudioRecord(MediaRecorder.AudioSource.VOICE_COMMUNICATION,16000,AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,Math.max(3200,AudioRecord.getMinBufferSize(16000,16,2)));
            int session=mic.getAudioSessionId();
            try{
                if(AcousticEchoCanceler.isAvailable()){
                    aec=AcousticEchoCanceler.create(session);
                    if(aec!=null)aec.setEnabled(true);
                }
            }catch(RuntimeException ignored){}
            try{
                if(NoiseSuppressor.isAvailable()){
                    ns=NoiseSuppressor.create(session);
                    if(ns!=null)ns.setEnabled(true);
                }
            }catch(RuntimeException ignored){}
            if(epoch!=generation)return;
            mic.startRecording();
            byte[] frame=new byte[640];
            int offset=0;
            while(epoch==generation && running){
                int n=mic.read(frame,offset,640-offset,AudioRecord.READ_BLOCKING);
                if(n<=0)throw new IllegalStateException();
                offset+=n;
                if(offset!=640)continue;
                offset=0;
                WebSocket ws=socket;
                Core current=core;
                if(epoch==generation && !waiting && !muted && ws!=null && current!=null && ws.queueSize()<15360){
                    byte[] packet=current.encode(frame,opus);
                    if(packet!=null && epoch==generation && !muted && ws==socket)ws.send(ByteString.of(packet));
                }
            }
        }catch(Exception e){if(epoch==generation)fail("Микрофон недоступен");}
        finally{
            if(aec!=null)aec.release();
            if(ns!=null)ns.release();
            if(mic!=null)mic.release();
        }
    }
    void play(int epoch){
        android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_AUDIO);
        AudioTrack track=null;
        try{
            int channels=AudioFormat.CHANNEL_OUT_STEREO;
            int min=AudioTrack.getMinBufferSize(16000,channels,AudioFormat.ENCODING_PCM_16BIT);
            boolean stereo=min>0;
            if(!stereo){
                channels=AudioFormat.CHANNEL_OUT_MONO;
                min=AudioTrack.getMinBufferSize(16000,channels,AudioFormat.ENCODING_PCM_16BIT);
            }
            track=new AudioTrack.Builder().setAudioAttributes(new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                .setAudioFormat(new AudioFormat.Builder().setSampleRate(16000).setChannelMask(channels)
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
                .setBufferSizeInBytes(Math.max(stereo?5120:2560,min)).build();
            track.play();
            short[] pcm=new short[stereo?640:320];
            int[] mix=new int[pcm.length];
            while(epoch==generation && running){
                Arrays.fill(mix,0);
                for(Speech.Jitter q:voices.values()){
                    byte[] data=q.next();
                    if(data==null)continue;
                    float pan=q.pan;
                    float left=(float)Math.sqrt(1-Math.max(0,pan));
                    float right=(float)Math.sqrt(1+Math.min(0,pan));
                    for(int i=0;i<320;i++){
                        int j=37+i*2;
                        int sample=((data[j]&255)|(data[j+1]<<8))*(data[0]&255)/255;
                        if(stereo){mix[i*2]+=(int)(sample*left);mix[i*2+1]+=(int)(sample*right);}
                        else mix[i]+=sample;
                    }
                }
                for(int i=0;i<pcm.length;i++){
                    int v=silent?0:mix[i];
                    pcm[i]=(short)(Math.abs(v)<24576?v:Math.copySign(24576+8191*Math.tanh((Math.abs(v)-24576)/8191.),v));
                }
                for(int i=0;i<pcm.length && epoch==generation;){
                    int n=track.write(pcm,i,pcm.length-i,AudioTrack.WRITE_BLOCKING);
                    if(n<=0)throw new IllegalStateException();
                    i+=n;
                }
            }
        }catch(Exception e){if(epoch==generation)fail("Ошибка воспроизведения");}
        finally{if(track!=null)track.release();}
    }
    void fail(String error){ui.post(()->finishCall(error));}
    void finishCall(String reason){
        if(ending)return;
        ending=true;stopAudio();message=reason;
        if(socket!=null)socket.cancel();
        stopForeground(true);stopSelf();
    }
    public void onDestroy(){
        finishCall("Отключено");live=null;ui.removeCallbacksAndMessages(null);
        client.dispatcher().executorService().shutdown();
        super.onDestroy();
    }
    void toggleMic(){muted=!muted;panel();}
    void toggleSound(){silent=!silent;panel();}
    int dp(int n){return Math.round(n*getResources().getDisplayMetrics().density);}
    void hide(){if(bar!=null){wm.removeViewImmediate(bar);bar=null;}}
    View chip(int kind,String description,boolean off,Runnable action){
        View b=new PanelIcon(this,kind,off,description);
        if(action!=null)b.setOnClickListener(v->action.run());
        bar.addView(b,dp(kind==PanelIcon.GRIP||kind==PanelIcon.FOLD?36:46),dp(46));
        return b;
    }
    void panel(){
        hide();
        if(!running || !show(this) || !Settings.canDrawOverlays(this))return;
        wm=getSystemService(WindowManager.class);
        SharedPreferences prefs=getSharedPreferences("ui",0);
        if(pos==null){
            pos=new WindowManager.LayoutParams(-2,-2,WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE|WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,PixelFormat.TRANSLUCENT);
            pos.gravity=Gravity.TOP|Gravity.LEFT;
            pos.x=prefs.getInt("x",dp(12));pos.y=prefs.getInt("y",dp(96));compact=prefs.getBoolean("compact",false);
        }
        bar=new LinearLayout(this);
        GradientDrawable bg=new GradientDrawable();
        bg.setCornerRadius(dp(24));bg.setColor(compact?(muted?0xeed34750:0xee007aff):0xed171a22);
        bg.setStroke(dp(1),0x38ffffff);bar.setBackground(bg);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setBaselineAligned(false);
        View handle;
        if(compact){
            handle=chip(PanelIcon.MIC,"Развернуть",false,()->collapse(false));
        }else{
            handle=chip(PanelIcon.GRIP,"Переместить",false,null);
            chip(PanelIcon.MIC,muted?"Включить микрофон":"Выключить микрофон",muted,this::toggleMic);
            chip(PanelIcon.SPEAKER,silent?"Включить звук":"Выключить звук",silent,this::toggleSound);
            chip(PanelIcon.FOLD,"Свернуть",false,()->collapse(true));
        }
        handle.setOnTouchListener(new View.OnTouchListener(){
            float x,y;int sx,sy;boolean dragged;
            public boolean onTouch(View v,MotionEvent e){
                switch(e.getActionMasked()){
                    case MotionEvent.ACTION_DOWN:x=e.getRawX();y=e.getRawY();sx=pos.x;sy=pos.y;dragged=false;break;
                    case MotionEvent.ACTION_MOVE:
                        int dx=(int)(e.getRawX()-x),dy=(int)(e.getRawY()-y);
                        if(Math.abs(dx)+Math.abs(dy)>dp(5))dragged=true;
                        if(dragged){pos.x=sx+dx;pos.y=sy+dy;clamp();wm.updateViewLayout(bar,pos);}break;
                    case MotionEvent.ACTION_UP:
                        if(!dragged)v.performClick();
                        else prefs.edit().putInt("x",pos.x).putInt("y",pos.y).apply();break;
                }
                return true;
            }
        });
        clamp();
        try{wm.addView(bar,pos);}catch(RuntimeException denied){bar=null;}
    }
    void clamp(){
        android.util.DisplayMetrics m=getResources().getDisplayMetrics();
        pos.x=Math.max(0,Math.min(pos.x,m.widthPixels-dp(compact?46:164)));
        pos.y=Math.max(0,Math.min(pos.y,m.heightPixels-dp(82)));
    }
    void collapse(boolean value){
        compact=value;getSharedPreferences("ui",0).edit().putBoolean("compact",value).apply();panel();
    }
    public void onConfigurationChanged(android.content.res.Configuration c){super.onConfigurationChanged(c);panel();}
}
