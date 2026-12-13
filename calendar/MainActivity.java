package com.straitmarinesurveys.marine_calendar;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.ContentUris;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.provider.CalendarContract;
import android.text.Html;
import android.view.Gravity;
import android.view.View;
import android.widget.*;
import java.text.SimpleDateFormat;
import java.util.*;

public class MainActivity extends Activity {
    private static final String NAME="Strait Marine Surveys - Inspections";
    private static final int BG=0xff10243a, PANEL=0xff203d58, WHITE=0xfff0f5ff, MUTED=0xffb5cce4, BLUE=0xff2563a9;
    private LinearLayout root, body;
    private Calendar month=Calendar.getInstance();
    private final Locale es=new Locale("es","ES");
    private final TimeZone tz=TimeZone.getTimeZone("Europe/Madrid");
    private long calId=-1;
    private String accountName, accountType, readError="";
    private boolean refreshRequested=false;
    private long lastRead=0;
    private final Runnable recheck=()->load();
    private final Runnable recheckLater=()->load();
    private final Runnable recheckFinal=()->{refreshRequested=false;load();};
    private TextView syncStatus;
    private String syncMessage="";
    private int dayFilter=0;
    private final android.os.Handler handler=new android.os.Handler(android.os.Looper.getMainLooper());
    private final Runnable tick=new Runnable(){public void run(){if(hasPermission()&&!refreshRequested) load(); handler.postDelayed(this,60000);}};
    private static class Event {long id,start,end;String title,desc,location;boolean allDay;}
    private final List<Event> events=new ArrayList<>();
    @Override public void onCreate(Bundle b){
        super.onCreate(b);month=Calendar.getInstance(tz);month.set(Calendar.DAY_OF_MONTH,1);
        if(b!=null){month.setTimeInMillis(b.getLong("month",month.getTimeInMillis()));dayFilter=b.getInt("day");}
        root=new LinearLayout(this);root.setOrientation(1);root.setBackgroundColor(BG);root.setPadding(dp(14),dp(10),dp(14),dp(12));
        root.setOnApplyWindowInsetsListener((v,i)->{if(android.os.Build.VERSION.SDK_INT>=30){android.graphics.Insets a=i.getInsets(android.view.WindowInsets.Type.systemBars()|android.view.WindowInsets.Type.displayCutout());v.setPadding(dp(14)+a.left,dp(10)+a.top,dp(14)+a.right,dp(12)+a.bottom);}return i;});
        setContentView(root);root.requestApplyInsets();
        if(!hasPermission()) requestPermissions(new String[]{Manifest.permission.READ_CALENDAR},7);
        render();
    }
    private int dp(int x){return Math.round(x*getResources().getDisplayMetrics().density);}
    private boolean hasPermission(){return checkSelfPermission(Manifest.permission.READ_CALENDAR)==PackageManager.PERMISSION_GRANTED;}
    @Override protected void onResume(){super.onResume();handler.removeCallbacks(tick);handler.post(tick);}
    @Override protected void onPause(){handler.removeCallbacks(tick);handler.removeCallbacks(recheck);handler.removeCallbacks(recheckLater);handler.removeCallbacks(recheckFinal);refreshRequested=false;super.onPause();}
    @Override protected void onSaveInstanceState(Bundle b){b.putLong("month",month.getTimeInMillis());b.putInt("day",dayFilter);super.onSaveInstanceState(b);}
    @Override public void onRequestPermissionsResult(int r,String[] p,int[] g){super.onRequestPermissionsResult(r,p,g);if(r==7)load();}
    private TextView txt(String s,int size,int color,boolean bold){TextView t=new TextView(this);t.setText(s);t.setTextColor(color);t.setTextSize(size);if(bold)t.setTypeface(null,Typeface.BOLD);return t;}
    private GradientDrawable shape(int color){GradientDrawable g=new GradientDrawable();g.setColor(color);g.setCornerRadius(dp(10));return g;}
    private Button btn(String s,Runnable r){Button b=new Button(this);b.setText(s);b.setAllCaps(false);b.setTextColor(WHITE);b.setBackground(shape(BLUE));b.setOnClickListener(v->r.run());return b;}
    private void space(LinearLayout l,int n){View v=new View(this);l.addView(v,new LinearLayout.LayoutParams(1,dp(n)));}
    private void open(String url){try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(url)));}catch(Exception e){Toast.makeText(this,"No se pudo abrir el enlace",Toast.LENGTH_SHORT).show();}}
    private String fmt(long time,String pattern,boolean utc){SimpleDateFormat f=new SimpleDateFormat(pattern,es);f.setTimeZone(utc?TimeZone.getTimeZone("UTC"):tz);return f.format(new Date(time));}
    private Calendar first(){Calendar c=(Calendar)month.clone();c.set(Calendar.DAY_OF_MONTH,1);c.set(Calendar.HOUR_OF_DAY,0);c.set(Calendar.MINUTE,0);c.set(Calendar.SECOND,0);c.set(Calendar.MILLISECOND,0);return c;}
    private void load(){
        events.clear();calId=-1;readError="";accountName=null;accountType=null;
        if(!hasPermission()){render();return;}
        try(Cursor c=getContentResolver().query(CalendarContract.Calendars.CONTENT_URI,new String[]{"_id","calendar_displayName","sync_events","account_name","account_type"}, "calendar_displayName = ?",new String[]{NAME},null)){
            if(c!=null)while(c.moveToNext()){if(c.getInt(2)==1){calId=c.getLong(0);accountName=c.getString(3);accountType=c.getString(4);break;}}
        }catch(Exception e){render();return;}
        if(calId<0){render();return;}
        Calendar a=first(), b=(Calendar)a.clone();b.add(Calendar.MONTH,1);
        Uri.Builder uri=CalendarContract.Instances.CONTENT_URI.buildUpon();ContentUris.appendId(uri,a.getTimeInMillis()-86400000L);ContentUris.appendId(uri,b.getTimeInMillis()+86400000L);
        try(Cursor c=getContentResolver().query(uri.build(),new String[]{"event_id","title","description","eventLocation","begin","end","allDay"},"calendar_id = ? AND (eventStatus IS NULL OR eventStatus != 2)",new String[]{Long.toString(calId)},"begin ASC")){
            if(c!=null)while(c.moveToNext()){
                Event e=new Event();e.id=c.getLong(0);e.title=c.getString(1);e.desc=c.getString(2);e.location=c.getString(3);e.start=c.getLong(4);e.end=c.getLong(5);e.allDay=c.getInt(6)==1;
                if(fmt(e.start,"yyyy-MM",e.allDay).equals(fmt(a.getTimeInMillis(),"yyyy-MM",false)))events.add(e);
            }
         }catch(Exception e){readError="No se pudieron leer las instancias del calendario.";}
        // Direct event read as fallback for non-recurring inspections, including all-day events.
        try(Cursor c=getContentResolver().query(CalendarContract.Events.CONTENT_URI,
            new String[]{"_id","title","description","eventLocation","dtstart","dtend","allDay","eventStatus","deleted","rrule"},
            "calendar_id = ? AND dtstart >= ? AND dtstart < ?",
            new String[]{Long.toString(calId),Long.toString(a.getTimeInMillis()-86400000L),Long.toString(b.getTimeInMillis()+86400000L)},null)){
            if(c!=null)while(c.moveToNext()){
                if(c.getInt(7)==2||c.getInt(8)==1||!c.isNull(9)&&!c.getString(9).isEmpty())continue;
                Event e=new Event();e.id=c.getLong(0);e.title=c.getString(1);e.desc=c.getString(2);e.location=c.getString(3);e.start=c.getLong(4);e.end=c.getLong(5);e.allDay=c.getInt(6)==1;
                if(!fmt(e.start,"yyyy-MM",e.allDay).equals(fmt(a.getTimeInMillis(),"yyyy-MM",false)))continue;
                boolean exists=false;for(Event other:events)if(other.id==e.id&&other.start==e.start){exists=true;break;}
                if(!exists)events.add(e);
            }
            if(c!=null)readError="";
        }catch(Exception e){if(events.isEmpty())readError="Error al consultar eventos locales. Comprueba el permiso de calendario.";}
        events.sort(Comparator.comparingLong(e->e.start));lastRead=System.currentTimeMillis();
        render();
    }
    private void refresh(){
        if(refreshRequested){Toast.makeText(this,"Actualización en curso",Toast.LENGTH_SHORT).show();return;}
        refreshRequested=true;
        syncMessage="Actualizando calendario…";
        if(syncStatus!=null)syncStatus.setText(syncMessage);
        Toast.makeText(this,"Actualizando inspecciones…",Toast.LENGTH_SHORT).show();
        handler.postDelayed(()->{if(!isFinishing()&&refreshRequested)requestCalendarSync();},150);
    }
    private void requestCalendarSync(){
        load();
        if(accountName!=null&&accountType!=null){
            try{
                Bundle extras=new Bundle();
                extras.putBoolean(android.content.ContentResolver.SYNC_EXTRAS_MANUAL,true);
                extras.putBoolean(android.content.ContentResolver.SYNC_EXTRAS_EXPEDITED,true);
                android.content.ContentResolver.requestSync(new android.accounts.Account(accountName,accountType),CalendarContract.AUTHORITY,extras);
                syncMessage="Sincronización solicitada · comprobando cambios…";
            }catch(Exception e){syncMessage="No se pudo solicitar la sincronización. Actualiza Google Calendar.";}
        }else{syncMessage="Calendario no disponible en Android. Comprueba su sincronización.";}
        render();handler.removeCallbacks(recheck);handler.removeCallbacks(recheckLater);handler.removeCallbacks(recheckFinal);handler.postDelayed(recheck,3000);handler.postDelayed(recheckLater,10000);handler.postDelayed(recheckFinal,25000);
    }
    private int day(Event e){return Integer.parseInt(fmt(e.start,"d",e.allDay));}
    private String clean(String s){return s==null?"":(s.contains("<")?Html.fromHtml(s.replace("\\n","<br>"),Html.FROM_HTML_MODE_LEGACY).toString():s).trim();}
    private String ship(Event e){String t=clean(e.title);if(t.startsWith("[SMS]"))t=t.substring(5).trim();return t.split("\\s*\\|\\s*",2)[0].trim();}
    private void ais(Event e,String domain){String q=ship(e);java.util.regex.Matcher m=java.util.regex.Pattern.compile("(?i)IMO\\s*[:#]?\\s*(\\d{7})").matcher(clean(e.desc));if(m.find())q="IMO "+m.group(1);open("https://www.google.com/search?q="+Uri.encode("site:"+domain+" "+q));}
    private void details(Event e){
        LinearLayout l=new LinearLayout(this);l.setOrientation(1);l.setPadding(dp(18),dp(12),dp(18),dp(12));
        TextView info=txt(fmt(e.start,e.allDay?"EEEE d MMMM":"EEEE d MMMM · HH:mm",e.allDay)+(e.allDay?" · Hora por confirmar":" · hora peninsular")+"\n"+clean(e.location)+"\n\n"+clean(e.desc),15,WHITE,false);
        l.setBackgroundColor(PANEL);l.addView(info);space(l,10);l.addView(btn("Consultar MarineTraffic",()->ais(e,"marinetraffic.com")));space(l,6);l.addView(btn("Consultar VesselFinder",()->ais(e,"vesselfinder.com")));space(l,6);l.addView(btn("Abrir evento en calendario",()->{try{startActivity(new Intent(Intent.ACTION_VIEW,ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI,e.id)));}catch(Exception ex){open("https://calendar.google.com");}}));
        ScrollView s=new ScrollView(this);s.addView(l);new AlertDialog.Builder(this,android.R.style.Theme_Material_Dialog_Alert).setTitle(clean(e.title)).setView(s).setPositiveButton("Cerrar",null).show();
    }
    private void render(){
        root.removeAllViews();
        root.addView(txt("⚓ STRAIT MARINE SURVEYS",21,WHITE,true));root.addView(txt("INSPECTION CALENDAR · EUROPE/MADRID",12,MUTED,false));space(root,12);
        if(!hasPermission()){root.addView(txt("Permite leer el calendario para mostrar las inspecciones. No se accede al correo.",16,WHITE,false));space(root,8);root.addView(btn("Dar permiso",()->requestPermissions(new String[]{Manifest.permission.READ_CALENDAR},7)));return;}
        if(calId<0){root.addView(txt("Calendario privado no encontrado o sin sincronizar",18,WHITE,true));space(root,8);root.addView(txt("Crea o acepta el calendario «"+NAME+"» en Google Calendar y activa su sincronización en Android. No se muestran calendarios personales.",15,MUTED,false));space(root,12);root.addView(btn("Abrir Google Calendar",()->open("https://calendar.google.com")));space(root,8);root.addView(btn("Comprobar de nuevo",()->{Toast.makeText(this,"Comprobando calendario…",Toast.LENGTH_SHORT).show();load();}));return;}
        LinearLayout nav=new LinearLayout(this);nav.setGravity(Gravity.CENTER_VERTICAL);Button prev=btn("‹",()->{month.add(Calendar.MONTH,-1);dayFilter=0;load();});nav.addView(prev,new LinearLayout.LayoutParams(dp(46),dp(42)));
        TextView title=txt(fmt(month.getTimeInMillis(),"MMMM yyyy",false),19,WHITE,true);title.setGravity(Gravity.CENTER);nav.addView(title,new LinearLayout.LayoutParams(0,dp(44),1));
        nav.addView(btn("›",()->{month.add(Calendar.MONTH,1);dayFilter=0;load();}),new LinearLayout.LayoutParams(dp(46),dp(42)));root.addView(nav);space(root,8);
        Calendar a=first();Calendar now=Calendar.getInstance(tz);boolean currentMonth=a.get(Calendar.YEAR)==now.get(Calendar.YEAR)&&a.get(Calendar.MONTH)==now.get(Calendar.MONTH);int today=currentMonth?now.get(Calendar.DAY_OF_MONTH):0;int offset=(a.get(Calendar.DAY_OF_WEEK)+5)%7,max=a.getActualMaximum(Calendar.DAY_OF_MONTH);String[] ds={"L","M","X","J","V","S","D"};
        LinearLayout weekdays=new LinearLayout(this);for(String d:ds){TextView t=txt(d,13,MUTED,true);t.setGravity(Gravity.CENTER);weekdays.addView(t,new LinearLayout.LayoutParams(0,dp(25),1));}root.addView(weekdays);
        for(int w=0;w<(offset+max+6)/7;w++){LinearLayout row=new LinearLayout(this);for(int k=0;k<7;k++){int d=w*7+k-offset+1;TextView v=txt(d<1||d>max?"":Integer.toString(d),15,WHITE,true);v.setGravity(Gravity.CENTER);LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(0,dp(37),1);p.setMargins(dp(2),dp(2),dp(2),dp(2));row.addView(v,p);if(d>=1&&d<=max){boolean hit=false;for(Event e:events)if(day(e)==d)hit=true;v.setBackground(shape(d==dayFilter?BLUE:d==today?0xff435b83:hit?0xff285e53:PANEL));if(hit)v.setText(d+" •");if(d==today)v.setContentDescription("Hoy, "+d+(hit?", con inspecciones":""));final int n=d;v.setOnClickListener(x->{dayFilter=dayFilter==n?0:n;render();});}}root.addView(row);}
        space(root,10);LinearLayout bar=new LinearLayout(this);bar.addView(btn("Hoy",()->{Calendar current=Calendar.getInstance(tz);dayFilter=current.get(Calendar.DAY_OF_MONTH);month=(Calendar)current.clone();month.set(Calendar.DAY_OF_MONTH,1);Toast.makeText(this,"Hoy: "+fmt(current.getTimeInMillis(),"d MMMM",false),Toast.LENGTH_SHORT).show();load();}),new LinearLayout.LayoutParams(0,dp(44),1));bar.addView(btn("Todo el mes",()->{dayFilter=0;render();}),new LinearLayout.LayoutParams(0,dp(44),1));bar.addView(btn("Actualizar",()->refresh()),new LinearLayout.LayoutParams(0,dp(44),1));root.addView(bar);space(root,6);
        root.addView(txt("v1.2 · "+events.size()+" inspecciones locales · "+(lastRead==0?"sin lectura":fmt(lastRead,"HH:mm:ss",false)),12,MUTED,false));syncStatus=txt(refreshRequested?syncMessage:lastRead==0?"Sin lectura del calendario":"Última lectura local: "+fmt(lastRead,"HH:mm:ss",false),13,0xff8ad4c1,false);root.addView(syncStatus);if(!readError.isEmpty())root.addView(txt(readError,13,0xfff4cb70,false));space(root,7);
        ScrollView scroll=new ScrollView(this);body=new LinearLayout(this);body.setOrientation(1);scroll.addView(body);root.addView(scroll,new LinearLayout.LayoutParams(-1,0,1));
        int count=0;for(Event e:events){if(dayFilter!=0&&day(e)!=dayFilter)continue;count++;LinearLayout card=new LinearLayout(this);card.setOrientation(1);card.setBackground(shape(PANEL));card.setPadding(dp(12),dp(10),dp(12),dp(10));card.addView(txt(clean(e.title),16,WHITE,true));card.addView(txt(fmt(e.start,e.allDay?"d MMMM":"d MMMM · HH:mm",e.allDay)+(e.allDay?" · sin hora confirmada":""),14,MUTED,false));if(e.location!=null&&!e.location.isEmpty())card.addView(txt(clean(e.location),13,MUTED,false));String desc=clean(e.desc);for(String line:desc.split("\\n")){if(line.startsWith("Estado:")||line.startsWith("ETA agente:")||line.startsWith("ETA AIS:"))card.addView(txt(line,13,0xff8ad4c1,false));}card.setOnClickListener(v->details(e));body.addView(card);space(body,8);}
        if(count==0){body.addView(txt(dayFilter==0?"No hay inspecciones en la copia local de este mes.":"No hay inspecciones para el día "+dayFilter+".",16,MUTED,false));if(dayFilter==0){space(body,8);body.addView(btn("Abrir Google Calendar",()->open("https://calendar.google.com")));if(refreshRequested)body.addView(txt("Comprobando si llegan cambios al calendario local.",13,MUTED,false));}}
    }
}
