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
    } else {
      date.text = DateTime.now().toIso8601String().substring(0,10);
    }
    if (mounted) setState(() => ready = true);
  }
  Future<void> save() async {
    await prefs?.setString('draft', jsonEncode({
      'vessel': vessel.text, 'barge': barge.text, 'port': port.text,
      'date': date.text, 'notes': notes.text, 'mode': mode, 'grade': grade,
      'tanks': tanks, 'photos': photos,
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
    try {
      final picked = await picker.pickImage(source: source, imageQuality: 80, maxWidth: 1800);
      if (picked == null) return;
      final dir = await getApplicationDocumentsDirectory();
      final file = await File(picked.path).copy('${dir.path}/survey_${DateTime.now().microsecondsSinceEpoch}.jpg');
      if (!mounted) return;
      setState(() => photos.add(file.path));
      await save();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Photo unavailable: $e')));
    }
  }
  Future<void> report() async {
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
    for (final path in photos) {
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
        const Text('MARINE SURVEY • OFFLINE DRAFT',style:TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:12),
        DropdownButtonFormField<String>(value:mode,decoration:const InputDecoration(labelText:'Survey type'),
          items:['BQS','ROB','Condition Survey'].map((m)=>DropdownMenuItem(value:m,child:Text(m))).toList(),
          onChanged:(m){if(m!=null){setState(()=>mode=m);save();}}),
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
        field('Remarks / observed damage',notes,lines:4),
        Wrap(spacing:8,children:[
          OutlinedButton.icon(onPressed:()=>addPhoto(ImageSource.camera),icon:const Icon(Icons.camera_alt),label:const Text('Camera')),
          OutlinedButton.icon(onPressed:()=>addPhoto(ImageSource.gallery),icon:const Icon(Icons.photo),label:const Text('Gallery')),
        ]),
        for(final path in photos) ListTile(
          leading:Image.file(File(path),width:56,height:56,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.broken_image)),
          title:const Text('Survey photo'),
          trailing:IconButton(icon:const Icon(Icons.delete_outline),onPressed:(){setState(()=>photos.remove(path));save();})),
        FilledButton.icon(onPressed:report,icon:const Icon(Icons.picture_as_pdf),label:const Text('Export draft PDF')),
        const Text('One local draft. No server upload. Verify all quantities before issuing reports.'),
      ]),
  );
  @override
  void dispose(){
    for(final c in [vessel,barge,port,date,notes,volume,density]){c.dispose();}
    super.dispose();
  }
}
