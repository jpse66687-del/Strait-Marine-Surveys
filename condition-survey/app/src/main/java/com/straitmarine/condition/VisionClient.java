package com.straitmarine.condition;
import android.graphics.*;
import android.media.ExifInterface;
import android.util.Base64;
import org.json.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import javax.net.ssl.HttpsURLConnection;
final class VisionClient{
 static JSONObject classify(File f,String endpoint,String token,String previous)throws Exception{
  URL url=new URL(endpoint.replaceAll("/+$","")+"/classify");
  if(!"https".equals(url.getProtocol())||url.getUserInfo()!=null||url.getQuery()!=null||url.getRef()!=null)throw new IOException("HTTPS required");
  if(token==null||token.trim().isEmpty())throw new IOException("Missing service token");
  BitmapFactory.Options o=new BitmapFactory.Options();o.inJustDecodeBounds=true;BitmapFactory.decodeFile(f.getPath(),o);o.inSampleSize=1;while(Math.max(o.outWidth,o.outHeight)/o.inSampleSize>2200)o.inSampleSize*=2;o.inJustDecodeBounds=false;
  Bitmap b=BitmapFactory.decodeFile(f.getPath(),o);if(b==null)throw new IOException("Cannot decode photograph");
  try{
   int v=new ExifInterface(f.getPath()).getAttributeInt(ExifInterface.TAG_ORIENTATION,1);Matrix m=new Matrix();switch(v){case 2:m.setScale(-1,1);break;case 3:m.setRotate(180);break;case 4:m.setScale(1,-1);break;case 5:m.setRotate(90);m.postScale(-1,1);break;case 6:m.setRotate(90);break;case 7:m.setRotate(270);m.postScale(-1,1);break;case 8:m.setRotate(270);break;}
   if(!m.isIdentity()){Bitmap rotated=Bitmap.createBitmap(b,0,0,b.getWidth(),b.getHeight(),m,true);if(rotated!=b){b.recycle();b=rotated;}}
  }catch(Exception ignored){}
  ByteArrayOutputStream image=new ByteArrayOutputStream();try{if(!b.compress(Bitmap.CompressFormat.JPEG,88,image))throw new IOException("Cannot compress photo");}finally{b.recycle();}
  JSONObject payload=new JSONObject().put("image","data:image/jpeg;base64,"+Base64.encodeToString(image.toByteArray(),Base64.NO_WRAP)).put("previous",previous);
  byte[] bytes=payload.toString().getBytes(StandardCharsets.UTF_8);if(bytes.length>9500000)throw new IOException("Photo too large for analysis");
  HttpsURLConnection c=(HttpsURLConnection)url.openConnection();try{
   c.setConnectTimeout(15000);c.setReadTimeout(105000);c.setInstanceFollowRedirects(false);c.setRequestMethod("POST");c.setDoOutput(true);c.setRequestProperty("Authorization","Bearer "+token);c.setRequestProperty("Content-Type","application/json");c.setFixedLengthStreamingMode(bytes.length);
   try(OutputStream out=c.getOutputStream()){out.write(bytes);}
   int status=c.getResponseCode();if(status!=200)throw new IOException("Vision service HTTP "+status);
   ByteArrayOutputStream out=new ByteArrayOutputStream();try(InputStream in=c.getInputStream()){byte[] buf=new byte[4096];int n;while((n=in.read(buf))!=-1){if(out.size()+n>100000)throw new IOException("Response too large");out.write(buf,0,n);}}
   JSONObject r=new JSONObject(out.toString("UTF-8"));
   if(!java.util.Arrays.asList("high","medium","low").contains(r.getString("confidence"))||!java.util.Arrays.asList("possible_damage","no_obvious_damage","uncertain").contains(r.getString("damage"))||r.getString("observation").length()>3000||r.getString("evidence").length()>3000)throw new IOException("Invalid classification");
   r.getString("section");r.getInt("hold");return r;
  }finally{c.disconnect();}
 }
}