import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

void main() => runApp(const MarineApp());

class MarineApp extends StatelessWidget {
  const MarineApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Strait Marine Surveys',
    theme: ThemeData(colorSchemeSeed: const Color(0xff174b70), useMaterial3: true),
    home: const SurveyHome(),
  );
}

class SurveyHome extends StatefulWidget {
  const SurveyHome({super.key});
  @override
  State<SurveyHome> createState() => _SurveyHomeState();
}

class _SurveyHomeState extends State<SurveyHome> {
  final vessel = TextEditingController();
  final barge = TextEditingController();
  final port = TextEditingController();
  final date = TextEditingController();
  final notes = TextEditingController();
  final volume = TextEditingController();
  final density = TextEditingController();
  String mode = 'BQS';
  String grade = 'VLSFO';
  List<Map<String,dynamic>> tanks = [];
  List<String> photos = [];
  Map<String,Map<String,dynamic>> photoInfo = {};
  String visionUrl='', visionToken='', visionStatus='';
  bool analyzing=false, takingPhoto=false;
  static const sections=['Bridge','Accommodation','Hull','Main Deck','Mooring Station','Cargo Hold','Hatch Covers','Cargo Cranes','Engine Room','Safety Equipment','Other','Uncertain'];
  final layouts=['Photo and description','Written findings then photographs'];
  String layout='Photo and description';
  SharedPreferences? prefs;
  bool ready = false;
  final picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    load();
  }
  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    final raw = prefs!.getString('draft');
    if (raw != null) {
      final d = jsonDecode(raw) as Map<String,dynamic>;
      vessel.text = d['vessel'] ?? '';
      barge.text = d['barge'] ?? '';
      port.text = d['port'] ?? '';
      date.text = d['date'] ?? '';
      notes.text = d['notes'] ?? '';
      mode = d['mode'] ?? 'BQS';
      grade = d['grade'] ?? 'VLSFO';
      tanks = (d['tanks'] as List? ?? []).map((e) => Map<String,dynamic>.from(e)).toList();
      photos = List<String>.from(d['photos'] ?? []);
      photoInfo=(d['photoInfo'] as Map? ?? {}).map((k,v)=>MapEntry(k.toString(),Map<String,dynamic>.from(v as Map)));
      layout=d['layout']==layouts[1]?layouts[1]:layouts[0];
    } else {
      date.text = DateTime.now().toIso8601String().substring(0,10);
    }
    visionUrl=prefs!.getString('visionUrl') ?? '';
    if (mounted) setState(() => ready = true);
  }
  Future<void> save() async {
    await prefs?.setString('draft', jsonEncode({
      'vessel': vessel.text, 'barge': barge.text, 'port': port.text,
      'date': date.text, 'notes': notes.text, 'mode': mode, 'grade': grade,
      'tanks': tanks, 'photos': photos, 'photoInfo':photoInfo, 'layout':layout,
    }));
  }
  double? parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));
  void addTank() {
    final v = parse(volume.text), d = parse(density.text);
    if (v == null || d == null || v < 0 || d <= 0 || d >= 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid volume and density.')));
      return;
    }
    setState(() {
      tanks.add({'grade':grade, 'volume':v, 'density':d, 'mass':v*d});
      volume.clear(); density.clear();
    });
    save();
  }
  double total(String key, String g) => tanks.where((t) => t['grade']==g).fold<double>(0,(a,t)=>a+(t[key] as num).toDouble());
  Future<void> addPhoto(ImageSource source) async {
    if(takingPhoto)return;
    takingPhoto=true;
    try {
      final picked = await picker.pickImage(source: source, imageQuality: 80, maxWidth: 1800);
      if (picked == null) return;
      final dir = await getApplicationDocumentsDirectory();
      final file = await File(picked.path).copy('${dir.path}/survey_${DateTime.now().microsecondsSinceEpoch}.jpg');
      if (!mounted) return;
      setState((){photos.add(file.path);photoInfo[file.path]={'mode':mode,'state':'pending'};});
      await save();
      if(mode=='Condition Survey')unawaited(analyzeQueue());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Photo unavailable: $e')));
    }finally{takingPhoto=false;}
  }
  bool isCondition(String p)=>(photoInfo[p]?['mode']??mode)=='Condition Survey';
  List<String> visiblePhotos()=>photos.where((p)=>(photoInfo[p]?['mode']??mode)==mode).toList();
  String sectionFor(String p){
    final i=photoInfo[p];
    if(i==null||!['classified','reviewed'].contains(i['state']))return 'Pending review';
    final section=i['section'] as String? ?? 'Uncertain';
    final n=i['hold'] as int? ?? 0;
    return section=='Cargo Hold'&&n>0?'Cargo Hold No. $n':section;
  }
  String observationFor(String p)=>photoInfo[p]?['observation'] as String? ?? 'Not analyzed. Inspector review required.';
  Map<String,List<String>> photoGroups(){
    final g=<String,List<String>>{};
    for(final p in visiblePhotos()){g.putIfAbsent(sectionFor(p),()=>[]).add(p);}
    return g;
  }
  Future<void> configureVision() async {
    final url=TextEditingController(text:visionUrl), token=TextEditingController(text:visionToken);
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Visual AI connection'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Photos will be sent to your authorized HTTPS vision server for analysis. Only authorize if permitted by your client. API usage may incur charges. The access token stays in memory during this session.'),
        TextField(controller:url,keyboardType:TextInputType.url,decoration:const InputDecoration(labelText:'Server HTTPS URL')),
        TextField(controller:token,obscureText:true,decoration:const InputDecoration(labelText:'Server access token')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Authorize and connect'))]));
    final u=url.text.trim(), t=token.text.trim();url.dispose();token.dispose();
    if(ok!=true||!mounted)return;
    final parsed=Uri.tryParse(u);
    if(parsed==null||parsed.scheme!='https'||parsed.host.isEmpty||parsed.userInfo.isNotEmpty||parsed.hasQuery||parsed.hasFragment||t.isEmpty){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Valid HTTPS server and token required.')));return;
    }
    setState((){visionUrl=u.replaceFirst(RegExp(r'/+$'),'');visionToken=t;visionStatus='AI enabled';});
    await prefs?.setString('visionUrl',visionUrl);
    unawaited(analyzeQueue());
  }
  Future<String> copyToSection(String path,String section,int hold) async {
    final root=await getApplicationDocumentsDirectory();
    final folder=(section=='Cargo Hold'&&hold>0?'Cargo Hold No. $hold':section).replaceAll(RegExp(r'[^A-Za-z0-9 ._-]'),'_');
    final dir=await Directory('${root.path}/condition_classified/$folder').create(recursive:true);
    return (await File(path).copy('${dir.path}/${path.split('/').last}')).path;
  }
  Future<void> analyzeQueue() async {
    if(analyzing||!mounted||visionToken.isEmpty||mode!='Condition Survey')return;
    setState((){analyzing=true;visionStatus='Analyzing photographs...';});
    final attempted=<String>{};
    try{
      while(mounted&&visionToken.isNotEmpty&&mode=='Condition Survey'){
        final pending=photos.where((p)=>isCondition(p)&&!attempted.contains(p)&&!['classified','reviewed','review'].contains(photoInfo[p]?['state'])).toList();
        if(pending.isEmpty)break;
        final path=pending.first;attempted.add(path);
        final client=HttpClient()..connectionTimeout=const Duration(seconds:15);
        try{
          final index=photos.indexOf(path);
          final previous=index>0&&isCondition(photos[index-1])&&sectionFor(photos[index-1])!='Pending review'?sectionFor(photos[index-1]):'none';
          final data=await File(path).readAsBytes();
          final mime=data.length>8&&data[0]==137&&data[1]==80?'png':data.length>12&&data[0]==82&&data[8]==87?'webp':'jpeg';
          final req=await client.postUrl(Uri.parse('$visionUrl/classify')).timeout(const Duration(seconds:20));
          req.followRedirects=false;req.headers.contentType=ContentType.json;req.headers.set('Authorization','Bearer $visionToken');
          req.write(jsonEncode({'image':'data:image/$mime;base64,${base64Encode(data)}','previous':previous}));
          final res=await req.close().timeout(const Duration(seconds:105));
          final body=await res.transform(utf8.decoder).join().timeout(const Duration(seconds:20));
          if(res.statusCode!=200)throw HttpException('Vision server returned ${res.statusCode}');
          final result=Map<String,dynamic>.from(jsonDecode(body) as Map);
          final section=result['section'],hold=result['hold'],confidence=result['confidence'];
          if(!sections.contains(section)||hold is! int||hold<0||hold>99||!['high','medium','low'].contains(confidence)||!['possible_damage','no_obvious_damage','uncertain'].contains(result['damage'])||result['observation'] is! String||result['evidence'] is! String)throw const FormatException('Invalid AI classification');
          if(!mounted||!photos.contains(path))continue;
          final uncertain=section=='Uncertain'||confidence!='high'||(section=='Cargo Hold'&&hold==0)||result['damage']=='uncertain';
          final info=<String,dynamic>{...result,'mode':'Condition Survey','state':uncertain?'review':'classified'};
          if(!uncertain)info['classifiedPath']=await copyToSection(path,section as String,hold);
          if(!mounted||!photos.contains(path))continue;
          setState(()=>photoInfo[path]=info);await save();
        }catch(_){if(mounted)setState(()=>visionStatus='Analysis unavailable. Original retained.');}
        finally{client.close(force:true);}
      }
    }finally{
      if(mounted)setState((){analyzing=false;final remaining=photos.where((p)=>isCondition(p)&&!['classified','reviewed','review'].contains(photoInfo[p]?['state'])).length;visionStatus=remaining==0?'AI analysis complete. Review findings.':'$remaining photo(s) waiting for AI. Tap retry.';});
    }
  }
  Future<void> reviewPhoto(String path) async {
    final info=photoInfo[path]??{};
    String section=sections.contains(info['section'])?info['section'] as String:'Uncertain';
    final hold=TextEditingController(text:info['hold']==null||info['hold']==0?'':info['hold'].toString());
    final observation=TextEditingController(text:info['observation'] as String? ?? '');
    String damage=['possible_damage','no_obvious_damage','uncertain'].contains(info['damage'])?info['damage'] as String:'uncertain';
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      title:const Text('Inspector review'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Image.file(File(path),height:180,fit:BoxFit.contain,errorBuilder:(_,__,___)=>const Icon(Icons.broken_image)),
        Text(info['evidence'] as String? ?? 'No AI evidence available.'),
        DropdownButtonFormField<String>(value:section,items:sections.map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(x){if(x!=null)change(()=>section=x);}),
        if(section=='Cargo Hold')TextField(controller:hold,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Hold number')),
        DropdownButtonFormField<String>(value:damage,items:['possible_damage','no_obvious_damage','uncertain'].map((x)=>DropdownMenuItem(value:x,child:Text(x.replaceAll('_',' ')))).toList(),onChanged:(x){if(x!=null)change(()=>damage=x);}),
        TextField(controller:observation,maxLines:4,decoration:const InputDecoration(labelText:'Observation in English')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save review'))])));
    final n=int.tryParse(hold.text.trim())??0,text=observation.text.trim();hold.dispose();observation.dispose();
    if(ok!=true||!mounted||!photos.contains(path))return;
    if(section=='Uncertain'||(section=='Cargo Hold'&&(n<1||n>99))||text.isEmpty){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Choose an identified area and write an observation.')));return;
    }
    try{
      final dest=await copyToSection(path,section,n);
      final previous=info['classifiedPath'];
      if(previous is String&&previous!=dest){try{await File(previous).delete();}catch(_){}}
      if(!mounted)return;
      setState(()=>photoInfo[path]={...info,'mode':'Condition Survey','section':section,'hold':section=='Cargo Hold'?n:0,'observation':text,'damage':damage,'state':'reviewed','classifiedPath':dest});
      await save();
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not save review. Original retained.')));}
  }
  Future<void> removePhoto(String path) async {
    final info=photoInfo[path];
    setState((){photos.remove(path);photoInfo.remove(path);});await save();
    for(final p in [path,info?['classifiedPath']]){if(p is String){try{await File(p).delete();}catch(_){}}}
  }
  Future<void> conditionReport() async {
    await save();
    final pdf=pw.Document(),groups=photoGroups();
    pdf.addPage(pw.MultiPage(build:(_)=>[
      pw.Header(level:0,text:'CONDITION SURVEY - DRAFT'),
      pw.Text('Vessel: ${vessel.text}'),pw.Text('Port: ${port.text}'),pw.Text('Date: ${date.text}'),
      pw.Text('AI-assisted observations: inspector verification required. No structural certification is implied.'),
      pw.Text('Remarks: ${notes.text}'),
      if(layout==layouts[1])for(final entry in groups.entries)...[
        pw.Header(level:1,text:entry.key),
        for(final path in entry.value)pw.Paragraph(text:observationFor(path)),
      ],
    ]));
    for(final entry in groups.entries){
      for(final path in entry.value){
        final file=File(path);if(!await file.exists())continue;
        final img=pw.MemoryImage(await file.readAsBytes());
        pdf.addPage(pw.Page(build:(_)=>pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
          pw.Header(level:1,text:entry.key),
          pw.Text((photoInfo[path]?['damage']??'uncertain').toString().replaceAll('_',' ')),
          if(layout==layouts[0])pw.Paragraph(text:observationFor(path)),
          if(photoInfo[path]?['state']!='reviewed')pw.Text('Inspector verification required.'),
          pw.SizedBox(height:10),
          pw.Expanded(child:pw.Center(child:pw.Image(img,fit:pw.BoxFit.contain))),
        ])));
      }
    }
    await Printing.sharePdf(bytes:await pdf.save(),filename:'condition-survey-draft.pdf');
  }
  Future<void> report() async {
    if(mode=='Condition Survey'){await conditionReport();return;}
    await save();
    final pdf = pw.Document();
    pdf.addPage(pw.MultiPage(build: (context) => [
      pw.Header(level: 0, text: 'STRAIT MARINE SURVEYS'),
      pw.Header(level: 1, text: '$mode - DRAFT'),
      pw.Text('Vessel: ${vessel.text}'),
      pw.Text('Barge: ${barge.text}'),
      pw.Text('Port: ${port.text}'),
      pw.Text('Date: ${date.text}'),
      pw.SizedBox(height: 12),
      if (tanks.isNotEmpty) pw.TableHelper.fromTextArray(
        headers: ['Grade','Volume m3','Density t/m3','Mass MT'],
        data: tanks.map((t) => [t['grade'], (t['volume'] as num).toStringAsFixed(3),
          (t['density'] as num).toStringAsFixed(4), (t['mass'] as num).toStringAsFixed(3)]).toList()),
      for (final g in tanks.map((t)=>t['grade'] as String).toSet())
        pw.Text('$g: ${total('mass',g).toStringAsFixed(3)} MT'),
      pw.Text('Volumes and densities must refer to the same temperature. No VCF or trim/list correction applied.'),
      pw.SizedBox(height: 12),
      pw.Text('Remarks: ${notes.text}'),
    ]));
    for (final path in visiblePhotos()) {
      final file = File(path);
      if (!await file.exists()) continue;
      final img = pw.MemoryImage(await file.readAsBytes());
      pdf.addPage(pw.Page(build: (_) => pw.Column(children: [
        pw.Text('Condition photograph'), pw.SizedBox(height: 12),
        pw.Expanded(child: pw.Center(child: pw.Image(img,fit: pw.BoxFit.contain))),
      ])));
    }
    await Printing.sharePdf(bytes: await pdf.save(), filename:'marine-survey-draft.pdf');
  }
  Widget field(String label, TextEditingController controller, {bool numeric=false, int lines=1}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(controller:controller, maxLines:lines,
      keyboardType: numeric ? const TextInputType.numberWithOptions(decimal:true) : TextInputType.text,
      decoration: InputDecoration(labelText:label,border:const OutlineInputBorder()),
      onChanged: (_) {save();}));
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title:const Text('Strait Marine Surveys')),
    body: !ready ? const Center(child:CircularProgressIndicator()) : ListView(
      padding:const EdgeInsets.all(16), children:[
        const Text('MARINE SURVEY • DRAFT',style:TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:12),
        DropdownButtonFormField<String>(value:mode,decoration:const InputDecoration(labelText:'Survey type'),
          items:['BQS','ROB','Condition Survey'].map((m)=>DropdownMenuItem(value:m,child:Text(m))).toList(),
          onChanged:(m){if(m!=null){setState(()=>mode=m);save();if(mode=='Condition Survey')unawaited(analyzeQueue());}}),
        const SizedBox(height:12),
        field('Vessel name',vessel), field('Barge name',barge), field('Port',port), field('Inspection date',date),
        if(mode!='Condition Survey') ...[
          const Text('Quantity calculations',style:TextStyle(fontWeight:FontWeight.bold)),
          DropdownButtonFormField<String>(value:grade,decoration:const InputDecoration(labelText:'Grade'),
            items:['VLSFO','HSFO','ULSFO','LSMGO','MGO','Other'].map((g)=>DropdownMenuItem(value:g,child:Text(g))).toList(),
            onChanged:(g){if(g!=null){setState(()=>grade=g);save();}}),
          const SizedBox(height:12),
          field('Volume at reference temperature (m³)',volume,numeric:true),
          field('Density at same temperature (t/m³)',density,numeric:true),
          FilledButton(onPressed:addTank,child:const Text('Add quantity')),
          const Text('Draft estimate only: no VCF, trim or list corrections.'),
          for(int i=0;i<tanks.length;i++)
            ListTile(title:Text('${tanks[i]['grade']} • ${(tanks[i]['mass'] as num).toStringAsFixed(3)} MT'),
              subtitle:Text('${tanks[i]['volume']} m³ × ${tanks[i]['density']} t/m³'),
              trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:(){setState(()=>tanks.removeAt(i));save();})),
          for(final g in tanks.map((t)=>t['grade'] as String).toSet())
            Text('$g: ${total('mass',g).toStringAsFixed(3)} MT | Weighted density: ${total('volume',g)>0?(total('mass',g)/total('volume',g)).toStringAsFixed(4):"N/A"}'),
          const SizedBox(height:12),
        ],
        if(mode=='Condition Survey')...[
          DropdownButtonFormField<String>(value:layout,decoration:const InputDecoration(labelText:'Report structure (generic draft)'),
            items:layouts.map((m)=>DropdownMenuItem(value:m,child:Text(m))).toList(),
            onChanged:(m){if(m!=null){setState(()=>layout=m);save();}}),
          const SizedBox(height:12),
          OutlinedButton.icon(onPressed:analyzing?null:configureVision,icon:const Icon(Icons.psychology),label:Text(visionToken.isEmpty?'Enable visual AI':'AI connection')),
          Text(visionToken.isEmpty?'Photos remain on device until you authorize an AI server.':visionStatus),
          if(analyzing)const LinearProgressIndicator(),
          if(visionToken.isNotEmpty)TextButton(onPressed:analyzing?null:()=>analyzeQueue(),child:const Text('Retry pending analysis')),
          const Text('Take photographs in any order. AI sorts them and flags possible visible damage.'),
        ],
        field('Remarks / observed damage',notes,lines:4),
        Wrap(spacing:8,children:[
          OutlinedButton.icon(onPressed:()=>addPhoto(ImageSource.camera),icon:const Icon(Icons.camera_alt),label:const Text('Camera')),
          OutlinedButton.icon(onPressed:()=>addPhoto(ImageSource.gallery),icon:const Icon(Icons.photo),label:const Text('Gallery')),
        ]),
        if(mode=='Condition Survey')...[
          for(final group in photoGroups().entries)...[
            Padding(padding:const EdgeInsets.only(top:12),child:Text('${group.key} (${group.value.length})',style:const TextStyle(fontWeight:FontWeight.bold))),
            for(final path in group.value)ListTile(
              leading:Image.file(File(path),width:56,height:56,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.broken_image)),
              title:Text((photoInfo[path]?['damage']??'pending analysis').toString().replaceAll('_',' ')),
              subtitle:Text(observationFor(path),maxLines:3,overflow:TextOverflow.ellipsis),
              onTap:analyzing?null:()=>reviewPhoto(path),
              trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:analyzing?null:()=>removePhoto(path)),
            ),
          ],
        ]else for(final path in visiblePhotos())ListTile(
          leading:Image.file(File(path),width:56,height:56,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.broken_image)),
          title:const Text('Survey photo'),
          trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:()=>removePhoto(path))),
        FilledButton.icon(onPressed:analyzing?null:report,icon:const Icon(Icons.picture_as_pdf),label:const Text('Export draft PDF')),
        const Text('One local draft. AI upload only after authorization. Verify all findings and quantities before issuing reports.'),
      ]),
  );
  @override
  void dispose(){
    for(final c in [vessel,barge,port,date,notes,volume,density]){c.dispose();}
    super.dispose();
  }
}
