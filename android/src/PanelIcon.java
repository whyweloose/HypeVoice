package com.hypego.voicechat;

import android.content.Context;
import android.graphics.*;
import android.view.View;

final class PanelIcon extends View {
    static final int MIC=0, SPEAKER=1, GRIP=2, FOLD=3;
    private final Paint pen=new Paint(Paint.ANTI_ALIAS_FLAG);
    private final int kind;
    private final boolean off;
    PanelIcon(Context context,int kind,boolean off,String label){
        super(context);
        this.kind=kind;this.off=off;
        setContentDescription(label);
        pen.setStrokeCap(Paint.Cap.ROUND);
        pen.setStrokeJoin(Paint.Join.ROUND);
    }
    protected void onDraw(Canvas c){
        c.save();
        c.translate(getWidth()*.5f,getHeight()*.5f);
        float unit=getResources().getDisplayMetrics().density;
        c.scale(unit,unit);
        pen.setColor(off?0xffff747c:kind==GRIP?0xffaeb7c6:Color.WHITE);
        pen.setStyle(Paint.Style.STROKE);
        pen.setStrokeWidth(2);
        if(kind==MIC){
            c.drawRoundRect(-3,-10,3,2,3,3,pen);
            c.drawArc(-7,-8,7,6,0,180,false,pen);
            c.drawLine(0,6,0,10,pen);c.drawLine(-3,10,3,10,pen);
        }else if(kind==SPEAKER){
            Path p=new Path();p.moveTo(-10,-3);p.lineTo(-6,-3);p.lineTo(-1,-8);
            p.lineTo(-1,8);p.lineTo(-6,3);p.lineTo(-10,3);p.close();
            c.drawPath(p,pen);
            c.drawArc(-5,-5,5,5,-45,90,false,pen);
            c.drawArc(-10,-10,10,10,-45,90,false,pen);
        }else if(kind==FOLD){
            c.drawLine(3,-6,-3,0,pen);c.drawLine(-3,0,3,6,pen);
        }else{
            pen.setStyle(Paint.Style.FILL);
            for(int x=-3;x<=3;x+=6)for(int y=-6;y<=6;y+=6)c.drawCircle(x,y,1.45f,pen);
        }
        if(off){
            pen.setStrokeWidth(4.5f);pen.setColor(0xff171a22);c.drawLine(-9,-9,9,9,pen);
            pen.setStrokeWidth(2);pen.setColor(0xffff747c);c.drawLine(-9,-9,9,9,pen);
        }
        c.restore();
    }
}
