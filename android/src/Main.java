package com.hypego.voicechat;

import android.app.*;
import android.content.*;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.*;
import android.provider.Settings;
import android.text.InputType;
import android.view.*;
import android.widget.*;
import java.util.*;

public class Main extends Activity {
    private final Handler ui = new Handler(Looper.getMainLooper());
    private TextView status, nearby;
    private Button connect, mic, sound, overlay;
    private EditText code;
    private String domain;
    private boolean autoTried;
    private TextView identity,server;
    private final TextView[] permissions=new TextView[3];
    private final String fallback="voice.hypego.dev";
    private SharedPreferences devices(){return getSharedPreferences("players",0);}
    private String token(){return devices().getString("key:"+domain,"");}
    private void configure(){
        EditText field=new EditText(this);
        field.setText(domain);field.setSingleLine();
        new AlertDialog.Builder(this).setTitle("Голосовой сервер").setView(field)
            .setPositiveButton("Сохранить",(d,i)->{
                String value=field.getText().toString().trim().toLowerCase(Locale.ROOT).replaceFirst("^https://","").replaceFirst("/$","");
                if(value.isEmpty())value=fallback;
                if(!value.matches("[a-z0-9.-]+(:[0-9]{1,5})?")){Voice.message="Проверьте адрес";return;}
                domain=value;getPreferences(0).edit().putString("host",domain).apply();
                code.setText("");
            }).setNeutralButton("Забыть игрока",(d,i)->devices().edit().remove("key:"+domain).remove("name:"+domain).apply())
            .setNegativeButton("Отмена",null).show();
    }
    private void permission(int i){
        if(i==1){startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,Uri.parse("package:"+getPackageName())));return;}
        String name=i==0?"android.permission.RECORD_AUDIO":"android.permission.POST_NOTIFICATIONS";
        if((i==0||Build.VERSION.SDK_INT>=33)&&checkSelfPermission(name)!=0 &&
           (!devices().getBoolean(name,false)||shouldShowRequestPermissionRationale(name))){
            devices().edit().putBoolean(name,true).apply();
            requestPermissions(new String[]{name},8);return;
        }
        startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+getPackageName())));
    }
    private void refreshPermissions(){
        boolean[] ok={checkSelfPermission("android.permission.RECORD_AUDIO")==0,Settings.canDrawOverlays(this),
                getSystemService(NotificationManager.class).areNotificationsEnabled()};
        for(int i=0;i<3;i++){
            permissions[i].setText(ok[i]?"✓  Разрешено":"Настроить  ›");
            permissions[i].setTextColor(ok[i]?0xff14b68c:0xff2788ff);
        }
    }
    private int ink, surface;
    private LinearLayout body;
    private int dp(int x) { return Math.round(x*getResources().getDisplayMetrics().density); }
    private void add(View v, int height) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, height<0 ? -2 : dp(height));
        lp.topMargin=dp(12);
        body.addView(v,lp);
    }
    private TextView label(String name, int size) {
        TextView t=new TextView(this);
        t.setText(name); t.setTextSize(size); t.setTextColor(ink);
        if(size>19) t.setTypeface(Typeface.DEFAULT_BOLD);
        add(t,-1);
        return t;
    }
    private void style(View v,int color) {
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(color); bg.setCornerRadius(dp(16));
        v.setBackground(bg); v.setPadding(dp(16),0,dp(16),0);
    }
    private EditText field(String hint,int type) {
        EditText e=new EditText(this);
        e.setSingleLine(); e.setInputType(type); e.setHint(hint);
        e.setTextColor(ink); e.setHintTextColor(0xff898993);
        style(e,surface); add(e,56); return e;
    }
    private Button button(String text,Runnable action) {
        Button b=new Button(this);
        b.setText(text); b.setAllCaps(false); b.setTextSize(16); b.setTextColor(ink);
        style(b,surface); b.setOnClickListener(v->action.run()); add(b,52); return b;
    }
    public void onCreate(Bundle state) {
        super.onCreate(state);
        boolean dark=(getResources().getConfiguration().uiMode & 48)==32;
        ink=dark?Color.WHITE:0xff17171b; surface=dark?0xff212126:Color.WHITE;
        ScrollView scroll=new ScrollView(this);
        scroll.setBackgroundColor(dark?0xff0d0d10:0xfff2f3f8);
        body=new LinearLayout(this); body.setOrientation(LinearLayout.VERTICAL);
        body.setPadding(dp(22),dp(40),dp(22),dp(44));
        scroll.addView(body); setContentView(scroll);
        domain=getPreferences(0).getString("host",fallback);
        if(domain.isEmpty())domain=fallback;
        label("HypeVoice   ·   2.0 β1",27);
        server=label("",15);server.setTextColor(0xff2788ff);
        server.setOnClickListener(v->{if(Voice.live==null)configure();});
        status=label("",16);style(status,surface);status.setMinHeight(dp(52));status.setGravity(Gravity.CENTER_VERTICAL);
        label("РАЗРЕШЕНИЯ",13).setTextColor(0xff8493ae);
        LinearLayout card=new LinearLayout(this);card.setOrientation(LinearLayout.VERTICAL);
        style(card,surface);add(card,-1);
        String[] names={"Микрофон","Поверх других окон","Уведомления"};
        int[] icons={android.R.drawable.ic_btn_speak_now,android.R.drawable.ic_menu_view,android.R.drawable.ic_popup_reminder};
        for(int i=0;i<3;i++){
            final int item=i;
            LinearLayout row=new LinearLayout(this);row.setGravity(Gravity.CENTER_VERTICAL);
            ImageView icon=new ImageView(this);icon.setImageResource(icons[i]);icon.setColorFilter(0xff18b68f);
            row.addView(icon,dp(28),dp(28));
            LinearLayout texts=new LinearLayout(this);texts.setOrientation(LinearLayout.VERTICAL);texts.setPadding(dp(13),0,0,0);
            TextView title=new TextView(this);title.setText(names[i]);title.setTextColor(ink);title.setTypeface(Typeface.DEFAULT_BOLD);title.setTextSize(16);
            texts.addView(title);permissions[i]=new TextView(this);texts.addView(permissions[i]);row.addView(texts);
            row.setOnClickListener(v->permission(item));card.addView(row,-1,dp(66));
            if(i<2){View line=new View(this);line.setBackgroundColor(0x30888899);card.addView(line,-1,1);}
        }
        label("АВТООПРЕДЕЛЕНИЕ ИГРОКА",13).setTextColor(0xff8493ae);
        identity=label("",15);style(identity,surface);identity.setPadding(dp(15),dp(13),dp(15),dp(13));
        Switch auto=new Switch(this);
        auto.setText("Автоподключение при входе");
        auto.setTextColor(ink);
        auto.setChecked(devices().getBoolean("auto",true));
        auto.setOnCheckedChangeListener((view,value)->{
            devices().edit().putBoolean("auto",value).apply();
            if(!value && Voice.live!=null && !Voice.live.running)Voice.live.finishCall("Ожидание выключено");
            if(value){autoTried=false;autoJoin();}
        });
        add(auto,46);
        code=field("5 цифр из /voice",InputType.TYPE_CLASS_NUMBER);
        code.setFilters(new android.text.InputFilter[]{new android.text.InputFilter.LengthFilter(5)});
        code.setSaveEnabled(false);
        connect=button("",this::toggle);
        style(connect,0xff007aff); connect.setTextColor(Color.WHITE);
        mic=button("",()->{if(Voice.live!=null) Voice.live.toggleMic();});
        sound=button("",()->{if(Voice.live!=null) Voice.live.toggleSound();});
        overlay=button("",()->{
            if (!Settings.canDrawOverlays(this)) {
                startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,Uri.parse("package:"+getPackageName())));
            } else {
                getSharedPreferences("ui",0).edit().putBoolean("show",!Voice.show(this)).apply();
                if (Voice.live!=null) Voice.live.panel();
            }
        });
        nearby=label("",16);
        label("В игре введите /voice. Для панели поверх Minecraft разрешите показ поверх других приложений. Тяните за точки, нажмите ‹ для сворачивания.",15).setTextColor(0xff85858e);
    }
    private void autoJoin(){
        if(autoTried || Voice.live!=null || token().isEmpty() || !devices().getBoolean("auto",true)
                || checkSelfPermission("android.permission.RECORD_AUDIO")!=0)return;
        autoTried=true;
        toggle();
    }
    private void toggle() {
        autoTried=true;
        if(Voice.live!=null){Voice.live.finishCall("Отключено");return;}
        if(checkSelfPermission("android.permission.RECORD_AUDIO")!=0){
            requestPermissions(Build.VERSION.SDK_INT>=33 ? new String[]{"android.permission.RECORD_AUDIO","android.permission.POST_NOTIFICATIONS"} : new String[]{"android.permission.RECORD_AUDIO"},7);
            return;
        }
        
        String pin=token().isEmpty()?code.getText().toString():(devices().getBoolean("auto",true)?"watch:":"resume:")+token();
        if(!domain.matches("[a-zA-Z0-9.-]+(:[0-9]{1,5})?") || token().isEmpty() && !pin.matches("[0-9]{5}")){
            Voice.message="Проверьте адрес и код из игры"; return;
        }
        getPreferences(0).edit().putString("host",domain).apply();
        startForegroundService(new Intent(this,Voice.class).putExtra("host",domain).putExtra("pin",pin));
        code.setText("");
    }
    public void onRequestPermissionsResult(int req,String[] permissions,int[] results){
        super.onRequestPermissionsResult(req,permissions,results);
        if(req==8){refreshPermissions();autoJoin();return;}
        if(req==7 && results.length>0 && results[0]==0) toggle();
        else Voice.message="Разрешите доступ к микрофону в настройках";
    }
    private final Runnable render=new Runnable(){
        public void run(){
            Voice v=Voice.live;
            status.setText(v!=null && v.bar!=null?"●  Плашка запущена · "+Voice.message:"●  "+Voice.message);
            server.setText(domain+(v==null?"   ›":""));
            boolean known=!token().isEmpty();
            identity.setText(Build.MANUFACTURER+" "+Build.MODEL+" · Android "+Build.VERSION.RELEASE+"\n"+
                (known?devices().getString("name:"+domain,"Игрок")+" · Привязка сохранена": "Для первой привязки введите /voice в игре"));
            code.setVisibility(v==null&&!known?0:8);
            connect.setText(v==null?(known?"Подключиться":"Привязать и подключиться"):"Отключиться");
            mic.setVisibility(v!=null && v.running?0:8);sound.setVisibility(v!=null && v.running?0:8);
            if(v!=null){
                mic.setText(v.muted?"Включить микрофон":"Выключить микрофон");
                sound.setText(v.silent?"Включить звук":"Выключить звук");
            }
            overlay.setText(!Settings.canDrawOverlays(Main.this)?"Разрешить оверлей":Voice.show(Main.this)?"Скрыть оверлей":"Показать оверлей");
            nearby.setText(v==null?"Радиус слышимости · 32 блока":v.near);
            ui.postDelayed(this,300);
        }
    };
    public void onResume(){super.onResume();refreshPermissions();autoJoin();ui.post(render);if(Voice.live!=null) Voice.live.panel();}
    public void onPause(){ui.removeCallbacks(render);super.onPause();}
}
