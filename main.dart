import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:math_expressions/math_expressions.dart';

void main()=>runApp(const BookMathApp());

class Api {
  static String baseUrl='http://10.0.2.2:8000';
  static Future<Map<String,dynamic>> ask(String question,{String? book,String mode='tutor'}) async {
    final r=await http.post(Uri.parse('$baseUrl/ask'),headers:{'Content-Type':'application/json'},
      body:jsonEncode({'question':question,'book':book,'mode':mode,'language':'English and Urdu'})).timeout(const Duration(seconds:90));
    if(r.statusCode!=200) throw Exception('Server error ${r.statusCode}: ${r.body}');
    return jsonDecode(r.body) as Map<String,dynamic>;
  }
  static Future<List<dynamic>> books() async {
    final r=await http.get(Uri.parse('$baseUrl/books')).timeout(const Duration(seconds:30));
    if(r.statusCode!=200) throw Exception(r.body);
    return jsonDecode(r.body)['books'] as List<dynamic>;
  }
  static Future<String> upload(PlatformFile f) async {
    final req=http.MultipartRequest('POST',Uri.parse('$baseUrl/upload'));
    if(f.bytes!=null){req.files.add(http.MultipartFile.fromBytes('file',f.bytes!,filename:f.name));}
    else if(f.path!=null){req.files.add(await http.MultipartFile.fromPath('file',f.path!,filename:f.name));}
    else {throw Exception('File could not be read. Please select it again.');}
    final streamed=await req.send().timeout(const Duration(minutes:3));
    final body=await streamed.stream.bytesToString();
    if(streamed.statusCode!=200) throw Exception(body);
    return (jsonDecode(body)['book'] as String);
  }
}

class BookMathApp extends StatelessWidget{
 const BookMathApp({super.key});
 @override Widget build(BuildContext context)=>MaterialApp(title:'BookMath AI',debugShowCheckedModeBanner:false,
 theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff2457a7)),scaffoldBackgroundColor:const Color(0xfff5f7fb)),
 home:const Home());
}
class Home extends StatefulWidget{const Home({super.key});@override State<Home> createState()=>_HomeState();}
class _HomeState extends State<Home>{
 int tab=0;
 final titles=['AI Tutor','Math Solver','My Books','Statistics','Graphs'];
 final icons=[Icons.school,Icons.calculate,Icons.menu_book,Icons.bar_chart,Icons.show_chart];
 @override Widget build(BuildContext context){
 final pages=[const TutorPage(),const SolverPage(),const BooksPage(),const StatsPage(),const GraphPage()];
 return Scaffold(appBar:AppBar(title:const Text('BookMath AI',style:TextStyle(fontWeight:FontWeight.bold)),backgroundColor:Colors.white,
 actions:[IconButton(tooltip:'Backend settings',onPressed:()=>showDialog(context:context,builder:(_)=>const ServerDialog()),icon:const Icon(Icons.settings))]),
 body:pages[tab],bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),
 destinations:List.generate(5,(i)=>NavigationDestination(icon:Icon(icons[i]),label:titles[i]))));
 }
}
class ServerDialog extends StatefulWidget{const ServerDialog({super.key});@override State<ServerDialog> createState()=>_ServerDialogState();}
class _ServerDialogState extends State<ServerDialog>{
 late final c=TextEditingController(text:Api.baseUrl);
 @override Widget build(BuildContext context)=>AlertDialog(title:const Text('AI Server Connection'),
 content:Column(mainAxisSize:MainAxisSize.min,children:[const Text('Enter your backend server address. The AI key belongs on the backend, not inside this app.'),const SizedBox(height:12),
 TextField(controller:c,decoration:const InputDecoration(labelText:'Backend URL',hintText:'https://your-server.example.com'))]),
 actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),FilledButton(onPressed:(){Api.baseUrl=c.text.trim().replaceAll(RegExp(r'/$'),'');Navigator.pop(context);},child:const Text('Save'))]);
 }
}
class TutorPage extends StatefulWidget{const TutorPage({super.key});@override State<TutorPage> createState()=>_TutorPageState();}
class _TutorPageState extends State<TutorPage>{
 final q=TextEditingController(); String book=''; String response='Ask your mathematics question. To get answers grounded in your textbook, first add a PDF in My Books and enter its exact book name below.';
 bool busy=false;
 Future<void> ask()async{if(q.text.trim().isEmpty)return;setState(()=>busy=true);
 try{final d=await Api.ask(q.text.trim(),book:book.trim().isEmpty?null:book.trim());setState(()=>response=d['answer']?.toString()??'No answer returned.');}
 catch(e){setState(()=>response='AI connection failed: $e\n\nCheck the backend URL in Settings and make sure the backend is running with its API key configured.');}
 finally{setState(()=>busy=false);}}
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[
 const Header(icon:Icons.auto_awesome,title:'AI Mathematics Tutor',sub:'Ask questions and receive guided explanations.'),
 TextField(controller:q,minLines:2,maxLines:5,decoration:const InputDecoration(labelText:'Your mathematics question',hintText:'Explain eigenvalues step by step...',border:OutlineInputBorder())),
 const SizedBox(height:10),TextField(onChanged:(v)=>book=v,decoration:const InputDecoration(labelText:'Book name (optional)',hintText:'Exact PDF name from My Books',border:OutlineInputBorder())),
 const SizedBox(height:12),FilledButton.icon(onPressed:busy?null:ask,icon:busy?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.send),label:Text(busy?'Thinking...':'Ask BookMath AI')),
 const SizedBox(height:16),AnswerCard(text:response)
 ]);
}
class SolverPage extends StatefulWidget{const SolverPage({super.key});@override State<SolverPage> createState()=>_SolverPageState();}
class _SolverPageState extends State<SolverPage>{
 final c=TextEditingController();String result='Enter a numerical expression such as (2+3)*4 or sqrt(81).';
 void solve(){try{final e=Parser().parse(c.text);final v=e.evaluate(EvaluationType.REAL,ContextModel());setState(()=>result='Result: $v\n\nThis screen currently evaluates numerical expressions. For full symbolic calculus and step-by-step derivations, ask the AI Tutor.');}catch(_){setState(()=>result='Could not parse this expression. Try 2+3*4, sqrt(25), or sin(pi/2).');}}
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[const Header(icon:Icons.calculate,title:'Math Solver',sub:'Evaluate expressions and use AI Tutor for explanations.'),
 TextField(controller:c,decoration:const InputDecoration(labelText:'Expression',border:OutlineInputBorder())),const SizedBox(height:12),
 FilledButton(onPressed:solve,child:const Text('Calculate')),const SizedBox(height:16),AnswerCard(text:result)]);
}
class BooksPage extends StatefulWidget{const BooksPage({super.key});@override State<BooksPage> createState()=>_BooksPageState();}
class _BooksPageState extends State<BooksPage>{
 List<dynamic> books=[];String status='Your uploaded PDFs will appear here.';bool busy=false;
 Future<void> refresh()async{try{final b=await Api.books();setState(()=>books=b);}catch(e){setState(()=>status='Cannot reach backend yet. Configure the server in Settings.');}}
 Future<void> add()async{final f=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['pdf'],withData:true);if(f==null||f.files.isEmpty)return;
 setState(()=>busy=true);try{final name=await Api.upload(f.files.first);await refresh();setState(()=>status='Uploaded: $name');}catch(e){setState(()=>status='Upload failed: $e');}finally{setState(()=>busy=false);}}
 @override void initState(){super.initState();refresh();}
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[
 const Header(icon:Icons.menu_book,title:'PDF Books Library',sub:'Upload your textbooks to ask questions from their content.'),
 FilledButton.icon(onPressed:busy?null:add,icon:const Icon(Icons.upload_file),label:Text(busy?'Uploading...':'Upload PDF textbook')),
 const SizedBox(height:10),Text(status),const SizedBox(height:8),
 ...books.map((b)=>Card(child:ListTile(leading:const Icon(Icons.picture_as_pdf,color:Colors.red),title:Text(b['name']??'PDF'),subtitle:Text('${b['pages']??'?'} pages indexed'),trailing:const Icon(Icons.cloud_done)))),
 OutlinedButton(onPressed:refresh,child:const Text('Refresh library')),
 const Text('Uploaded books are stored on the backend. In the Tutor tab, enter the exact PDF filename to ground an answer in that book.')
 ]);
}
class StatsPage extends StatefulWidget{const StatsPage({super.key});@override State<StatsPage> createState()=>_StatsPageState();}
class _StatsPageState extends State<StatsPage>{
 final c=TextEditingController(text:'2, 4, 4, 6, 8');String out='Enter comma-separated values.';
 void calc(){try{final a=c.text.split(',').map((x)=>double.parse(x.trim())).toList()..sort();final n=a.length;if(n==0)throw Exception();final m=a.reduce((x,y)=>x+y)/n;final med=n.isOdd?a[n~/2]:(a[n~/2-1]+a[n~/2])/2;final map=<double,int>{};for(final x in a){map[x]=(map[x]??0)+1;}final k=map.values.reduce(math.max);final variance=a.map((x)=>(x-m)*(x-m)).reduce((x,y)=>x+y)/n;
 setState(()=>out='Sorted data: $a\\nMean: $m\\nMedian: $med\\nMode: ${k==1?'No repeated value':map.entries.where((e)=>e.value==k).map((e)=>e.key).toList()}\\nPopulation variance: $variance\\nStandard deviation: ${math.sqrt(variance)}');}catch(_){setState(()=>out='Enter valid numbers separated by commas.');}}
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[const Header(icon:Icons.bar_chart,title:'Statistics & Probability',sub:'Descriptive statistics calculator.'),
 TextField(controller:c,decoration:const InputDecoration(labelText:'Data values',border:OutlineInputBorder())),const SizedBox(height:12),FilledButton(onPressed:calc,child:const Text('Calculate')),const SizedBox(height:16),AnswerCard(text:out),
 const Text('This version calculates mean, median, mode, population variance and standard deviation. Probability and distribution tutoring is available through the AI Tutor.')]);
}
class GraphPage extends StatefulWidget{const GraphPage({super.key});@override State<GraphPage> createState()=>_GraphPageState();}
class _GraphPageState extends State<GraphPage>{
 final c=TextEditingController(text:'x^2');String expr='x^2';
 @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(16),children:[const Header(icon:Icons.show_chart,title:'2D Graph Plotter',sub:'Plot common single-variable functions.'),
 TextField(controller:c,decoration:const InputDecoration(labelText:'y = f(x)',border:OutlineInputBorder())),const SizedBox(height:10),FilledButton(onPressed:()=>setState(()=>expr=c.text),child:const Text('Draw graph')),
 const SizedBox(height:12),Container(height:300,decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(16)),child:CustomPaint(painter:PlotPainter(expr),child:const SizedBox.expand())),
 const Text('3D graph support is planned for a later release; the current plotter is 2D.')]);
}
class PlotPainter extends CustomPainter{
 final String expr;PlotPainter(this.expr);
 @override void paint(Canvas canvas,Size s){final cx=s.width/2,cy=s.height/2;final grid=Paint()..color=Colors.blueGrey.withOpacity(.18);final axis=Paint()..color=Colors.black54;
 for(int i=-5;i<=5;i++){canvas.drawLine(Offset(cx+i*s.width/12,0),Offset(cx+i*s.width/12,s.height),grid);canvas.drawLine(Offset(0,cy+i*s.height/12),Offset(s.width,cy+i*s.height/12),grid);}
 canvas.drawLine(Offset(0,cy),Offset(s.width,cy),axis);canvas.drawLine(Offset(cx,0),Offset(cx,s.height),axis);
 try{final e=Parser().parse(expr);final p=Paint()..color=const Color(0xff2457a7)..strokeWidth=2.5..style=PaintingStyle.stroke;final path=Path();bool start=false;
 for(int i=0;i<=400;i++){final x=-5+i/40;final y=e.evaluate(EvaluationType.REAL,ContextModel()..bindVariableName('x',Number(x)));if(!y.isFinite||y.abs()>100){start=false;continue;}final pt=Offset(cx+x*s.width/12,cy-y*s.height/12);if(!start){path.moveTo(pt.dx,pt.dy);start=true;}else{path.lineTo(pt.dx,pt.dy);}}canvas.drawPath(path,p);}catch(_){} }
 @override bool shouldRepaint(covariant PlotPainter old)=>old.expr!=expr;
}
class Header extends StatelessWidget{final IconData icon;final String title,sub;const Header({super.key,required this.icon,required this.title,required this.sub});
 @override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.only(bottom:18),child:Row(children:[CircleAvatar(radius:24,child:Icon(icon)),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.bold)),Text(sub,style:Theme.of(context).textTheme.bodySmall)]))]));}
class AnswerCard extends StatelessWidget{final String text;const AnswerCard({super.key,required this.text});
 @override Widget build(BuildContext context)=>Card(color:Colors.white,child:Padding(padding:const EdgeInsets.all(16),child:SelectableText(text,style:const TextStyle(height:1.5,fontSize:15))));}
