import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminLearningStudioPage extends StatefulWidget {
  const AdminLearningStudioPage({super.key});
  @override
  State<AdminLearningStudioPage> createState() => _AdminLearningStudioPageState();
}

class _AdminLearningStudioPageState extends State<AdminLearningStudioPage> {
  final db = Supabase.instance.client;
  late Future<List<Map<String,dynamic>>> courses = loadCourses();

  Future<List<Map<String,dynamic>>> loadCourses() async {
    final rows = await db.from('learning_courses')
      .select('id,slug,title,description,level,status,review_status,is_demo,sort_order')
      .order('sort_order').order('title');
    return rows.map((e) => Map<String,dynamic>.from(e)).toList();
  }
  void refresh() => setState(() => courses = loadCourses());
  void message(String s) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s))); }

  Future<void> editCourse([Map<String,dynamic>? row]) async {
    if (row?['is_demo'] == true) { message('Demo courses are read-only.'); return; }
    final title = TextEditingController(text: row?['title']?.toString() ?? '');
    final slug = TextEditingController(text: row?['slug']?.toString() ?? '');
    final desc = TextEditingController(text: row?['description']?.toString() ?? '');
    final order = TextEditingController(text: (row?['sort_order'] ?? 0).toString());
    var level = row?['level']?.toString() ?? 'beginner';
    final save = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx,setDialog) => AlertDialog(
        title: Text(row == null ? 'Create course' : 'Edit course'),
        content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller:title,decoration:const InputDecoration(labelText:'Title')),
          TextField(controller:slug,decoration:const InputDecoration(labelText:'Unique slug')),
          TextField(controller:desc,minLines:2,maxLines:4,decoration:const InputDecoration(labelText:'Description')),
          DropdownButtonFormField<String>(value:level,decoration:const InputDecoration(labelText:'Level'),
            items: const ['beginner','intermediate','advanced'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),
            onChanged:(v)=>setDialog(()=>level=v ?? level)),
          TextField(controller:order,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Display order')),
        ]))),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save draft')),
        ],
      )));
    if (save == true) {
      try {
        if (title.text.trim().isEmpty || slug.text.trim().isEmpty) {
          throw const FormatException('Course title and unique slug are required.');
        }
        final payload = <String,dynamic>{
          'title':title.text.trim(),'slug':slug.text.trim(),'description':desc.text.trim(),
          'level':level,'sort_order':int.tryParse(order.text) ?? 0,
          'status':'draft','review_status':'pending','published_at':null,
          'updated_at':DateTime.now().toUtc().toIso8601String(),
        };
        if (row == null) {
          payload['created_by']=db.auth.currentUser?.id;
          await db.from('learning_courses').insert(payload);
        } else { await db.from('learning_courses').update(payload).eq('id',row['id']); }
        message('Course saved as draft; review is required before publication.'); refresh();
      } catch(e) { message('Course save failed: ' + e.toString()); }
    }
    title.dispose();slug.dispose();desc.dispose();order.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(title:const Text('Learning Studio'),actions:[
      IconButton(onPressed:refresh,icon:const Icon(Icons.refresh)),
      IconButton(onPressed:()=>editCourse(),icon:const Icon(Icons.add),tooltip:'Create course'),
    ]),
    body:FutureBuilder<List<Map<String,dynamic>>>(future:courses,builder:(context,s){
      if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(s.hasError)return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Could not load courses. Check learning-editor access.'),
        TextButton(onPressed:refresh,child:const Text('Retry')),
      ]));
      final rows=s.data ?? [];
      return ListView(padding:const EdgeInsets.all(16),children:[
        const Text('Course and lesson authoring',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        const Text('Changes are saved as drafts and require fresh review. Demo content is protected.'),
        for(final row in rows) Card(child:ListTile(
          leading:Icon(row['is_demo']==true?Icons.science_outlined:Icons.menu_book_outlined),
          title:Text(row['title'].toString()),
          subtitle:Text(row['level'].toString()+' · '+row['status'].toString()+' · '+row['review_status'].toString()),
          trailing:PopupMenuButton<String>(onSelected:(v){
            if(v=='open')Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>_StudioLessonsPage(course:row)));
            if(v=='edit')editCourse(row);
          },itemBuilder:(_)=>const[
            PopupMenuItem(value:'open',child:Text('Manage lessons')),
            PopupMenuItem(value:'edit',child:Text('Edit course')),
          ]),
          onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>_StudioLessonsPage(course:row))),
        )),
        if(rows.isEmpty) const Padding(padding:EdgeInsets.all(24),child:Text('No courses yet. Use + to create one.')),
      ]);
    }),
  );
}

class _StudioLessonsPage extends StatefulWidget {
  const _StudioLessonsPage({required this.course});
  final Map<String,dynamic> course;
  @override
  State<_StudioLessonsPage> createState()=>_StudioLessonsPageState();
}
class _StudioLessonsPageState extends State<_StudioLessonsPage>{
  final db=Supabase.instance.client;
  late Future<List<Map<String,dynamic>>> lessons=load();
  Future<List<Map<String,dynamic>>> load()async{
    final rows=await db.from('learning_lessons')
      .select('id,course_id,slug,title,summary,lesson_order,estimated_minutes,xp_reward,content,status,review_status,is_demo')
      .eq('course_id',widget.course['id']).order('lesson_order');
    return rows.map((e)=>Map<String,dynamic>.from(e)).toList();
  }
  void refresh(){if(mounted)setState(()=>lessons=load());}
  Future<void> openExercises(Map<String,dynamic> lesson)async{
    await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>_StudioExercisesPage(lesson:lesson)));
    refresh();
  }
  void msg(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}

  Future<void> editLesson([Map<String,dynamic>? row])async{
    if(widget.course['is_demo']==true||row?['is_demo']==true){msg('Demo lessons are read-only.');return;}
    final title=TextEditingController(text:row?['title']?.toString()??'');
    final slug=TextEditingController(text:row?['slug']?.toString()??'');
    final summary=TextEditingController(text:row?['summary']?.toString()??'');
    final existingLessons = await lessons;
    final nextLessonOrder = existingLessons.fold<int>(0, (highest, lesson) {
      final current = int.tryParse(lesson['lesson_order'].toString()) ?? 0;
      return current > highest ? current : highest;
    }) + 1;
    final order=TextEditingController(text:(row?['lesson_order']??nextLessonOrder).toString());
    final mins=TextEditingController(text:(row?['estimated_minutes']??5).toString());
    final xp=TextEditingController(text:(row?['xp_reward']??10).toString());
    final content=TextEditingController(text:const JsonEncoder.withIndent('  ').convert(row?['content']??[
      {'type':'heading','text':'Lesson heading'},{'type':'paragraph','text':'Write lesson text here.'}
    ]));
    final save=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(row==null?'Create lesson':'Edit lesson'),
      content:SizedBox(width:560,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:title,decoration:const InputDecoration(labelText:'Title')),
        TextField(controller:slug,decoration:const InputDecoration(labelText:'Slug')),
        TextField(controller:summary,decoration:const InputDecoration(labelText:'Summary')),
        Row(children:[
          Expanded(child:TextField(controller:order,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Order'))),
          Expanded(child:TextField(controller:mins,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Minutes'))),
          Expanded(child:TextField(controller:xp,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'XP'))),
        ]),
        TextField(controller:content,minLines:8,maxLines:15,decoration:const InputDecoration(
          labelText:'Content JSON array',helperText:'Use heading, paragraph, example, vocabulary, audio or image blocks.',border:OutlineInputBorder())),
      ]))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save draft')),
      ],
    ));
    if(save==true){
      try{
        if (title.text.trim().isEmpty || slug.text.trim().isEmpty) {
          throw const FormatException('Lesson title and slug are required.');
        }
        final parsed=jsonDecode(content.text);
        if(parsed is! List||parsed.any((e)=>e is! Map))throw const FormatException('Content must be a JSON array of objects.');
        final payload=<String,dynamic>{
          'slug':slug.text.trim(),'title':title.text.trim(),'summary':summary.text.trim(),
          'lesson_order':int.parse(order.text),'estimated_minutes':int.parse(mins.text),
          'xp_reward':int.parse(xp.text),'content':parsed,'status':'draft','review_status':'pending',
          'published_at':null,'updated_at':DateTime.now().toUtc().toIso8601String(),
        };
        if(row==null){payload['course_id']=widget.course['id'];payload['created_by']=db.auth.currentUser?.id;await db.from('learning_lessons').insert(payload);}
        else{await db.from('learning_lessons').update(payload).eq('id',row['id']);}
        msg('Lesson saved as draft; fresh review is required.');refresh();
      }catch(e){msg('Lesson save failed: '+e.toString());}
    }
    title.dispose();slug.dispose();summary.dispose();order.dispose();mins.dispose();xp.dispose();content.dispose();
  }

  Future<void> history(Map<String,dynamic> lesson)async{
    try{
      final result=await db.rpc('admin_get_lesson_revisions',params:{'p_lesson_id':lesson['id']});
      final rows=(result as List).map((e)=>Map<String,dynamic>.from(e)).toList();
      if(!mounted)return;
      await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
        title:Text('History · '+lesson['title'].toString()),
        content:SizedBox(width:480,height:340,child:rows.isEmpty?const Center(child:Text('No revisions yet.')):ListView(children:[
          for(final r in rows)ListTile(
            title:Text('Revision '+r['revision_id'].toString()),
            subtitle:Text(DateTime.parse(r['changed_at'].toString()).toLocal().toString()),
            trailing:TextButton(onPressed:()async{Navigator.pop(ctx);await restore(r['revision_id']);},child:const Text('Restore')),
          ),
        ])),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))],
      ));
    }catch(e){msg('History unavailable: '+e.toString());}
  }
  Future<void> restore(dynamic id)async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Restore lesson revision?'),
      content:const Text('Restored content returns to draft with review pending; it will not be published automatically.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Restore'))],
    ));
    if(ok!=true)return;
    try{await db.rpc('admin_restore_lesson_revision',params:{'p_revision_id':id});msg('Restored to draft.');refresh();}
    catch(e){msg('Restore failed: '+e.toString());}
  }

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text(widget.course['title'].toString())),
    floatingActionButton:widget.course['is_demo']==true?null:FloatingActionButton.extended(onPressed:()=>editLesson(),icon:const Icon(Icons.add),label:const Text('Add lesson')),
    body:FutureBuilder<List<Map<String,dynamic>>>(future:lessons,builder:(context,s){
      if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(s.hasError)return Center(child:Text('Could not load lessons: '+s.error.toString()));
      final rows=s.data??[];
      return ListView(padding:const EdgeInsets.all(16),children:[
        for(final row in rows)Card(child:ListTile(
          title:Text(row['lesson_order'].toString()+'. '+row['title'].toString()),
          subtitle:Text(row['status'].toString()+' · review '+row['review_status'].toString()),
          trailing:PopupMenuButton<String>(onSelected:(v){
            if(v=='edit')editLesson(row);
            if(v=='history')history(row);
            if(v=='exercises')openExercises(row);
          },itemBuilder:(_)=>const[
            PopupMenuItem(value:'edit',child:Text('Edit lesson')),
            PopupMenuItem(value:'history',child:Text('Revision history')),
            PopupMenuItem(value:'exercises',child:Text('Manage exercises')),
          ]),
          onTap:()=>openExercises(row),
        )),
        if(rows.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No lessons yet.')),
      ]);
    }),
  );
}

class _StudioExercisesPage extends StatefulWidget{
  const _StudioExercisesPage({required this.lesson});
  final Map<String,dynamic> lesson;
  @override
  State<_StudioExercisesPage> createState()=>_StudioExercisesPageState();
}
class _StudioExercisesPageState extends State<_StudioExercisesPage>{
  final db=Supabase.instance.client;
  late Future<List<Map<String,dynamic>>> exercises=load();
  Future<List<Map<String,dynamic>>> load()async{
    final rows=await db.from('learning_exercises').select('id,exercise_order,exercise_type,prompt,options,explanation,points,is_demo').eq('lesson_id',widget.lesson['id']).order('exercise_order');
    return rows.map((e)=>Map<String,dynamic>.from(e)).toList();
  }
  void refresh()=>setState(()=>exercises=load());
  void msg(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}

  Future<void> edit([Map<String,dynamic>? row])async{
    if(widget.lesson['is_demo']==true||row?['is_demo']==true){msg('Demo lessons and exercises are read-only.');return;}
    const supportedTypes = ['multiple_choice', 'true_false', 'fill_blank', 'short_answer'];
    if (row != null && !supportedTypes.contains(row['exercise_type'])) {
      msg('This exercise type is not supported by this editor yet. It has not been changed.');
      return;
    }

    final prompt=TextEditingController(text:row?['prompt']?.toString()??'');
    final explain=TextEditingController(text:row?['explanation']?.toString()??'');
    final answer=TextEditingController();
    final points=TextEditingController(text:(row?['points']??1).toString());
    final opts=(row?['options'] as List? ?? []).map((e)=>Map<String,dynamic>.from(e as Map)).toList();
    final a=TextEditingController(text:opts.isNotEmpty?opts[0]['label'].toString():'');
    final b=TextEditingController(text:opts.length>1?opts[1]['label'].toString():'');
    final c=TextEditingController(text:opts.length>2?opts[2]['label'].toString():'');
    final d=TextEditingController(text:opts.length>3?opts[3]['label'].toString():'');
    var type=row?['exercise_type']?.toString()??'multiple_choice';
    var correct=row==null?(type=='true_false'?'true':'a'):'';

    if (row != null && (type == 'fill_blank' || type == 'short_answer')) {
      try {
        final history = await db.rpc('admin_get_exercise_revisions',params:{'p_exercise_id':row['id']});
        final revisions = (history as List).map((e)=>Map<String,dynamic>.from(e)).toList();
        if (revisions.isNotEmpty) {
          final snapshot = Map<String,dynamic>.from(revisions.first['previous_snapshot'] as Map);
          final key = snapshot['answer_key'];
          if (key is Map && key['correct_answer'] != null) {
            answer.text = key['correct_answer'].toString();
          }
        }
      } catch (_) {
        // The protected answer is not exposed by the exercise list. The editor
        // intentionally requires the administrator to re-enter it.
      }
    }

    final save=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      title:Text(row==null?'Add exercise':'Edit exercise'),
      content:SizedBox(width:480,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'Exercise type'),
          items:const[
            DropdownMenuItem(value:'multiple_choice',child:Text('Multiple choice')),
            DropdownMenuItem(value:'true_false',child:Text('True / false')),
            DropdownMenuItem(value:'fill_blank',child:Text('Fill in the blank')),
            DropdownMenuItem(value:'short_answer',child:Text('Short answer')),
          ],
          onChanged:(v)=>setDialog(() {
            if(v==null||v==type)return;
            type=v;
            correct='';
            answer.clear();
          }),
        ),
        TextField(controller:prompt,minLines:2,maxLines:4,decoration:const InputDecoration(labelText:'Prompt')),
        if(type=='multiple_choice')...[
          TextField(controller:a,decoration:const InputDecoration(labelText:'Option A')),
          TextField(controller:b,decoration:const InputDecoration(labelText:'Option B')),
          TextField(controller:c,decoration:const InputDecoration(labelText:'Option C (optional)')),
          TextField(controller:d,decoration:const InputDecoration(labelText:'Option D (optional)')),
        ],
        if(type=='fill_blank'||type=='short_answer')
          TextField(controller:answer,decoration:InputDecoration(
            labelText:type=='fill_blank'?'Expected answer':'Accepted answer',
            helperText:'The learner response is checked against this answer after whitespace and case normalization.',
          )),
        if(type=='multiple_choice'||type=='true_false')
          DropdownButtonFormField<String>(key:ValueKey(type),value:correct.isEmpty?null:correct,
            decoration:const InputDecoration(labelText:'Correct answer',helperText:'For existing exercises, reselect the correct answer to confirm it before saving.'),
            items:(type=='true_false'?const['true','false']:const['a','b','c','d']).map((v)=>DropdownMenuItem(
              value:v,child:Text(type=='true_false'?(v=='true'?'True':'False'):'Option '+v.toUpperCase())
            )).toList(),
            onChanged:(v)=>setDialog(()=>correct=v??correct)),
        TextField(controller:explain,decoration:const InputDecoration(labelText:'Explanation')),
        if(type=='multiple_choice'||type=='true_false')
          TextField(controller:points,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Points')),
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save draft'))],
    )));
    if(save==true){
      try{
        if(prompt.text.trim().isEmpty)throw const FormatException('Exercise prompt is required.');
        if(type=='fill_blank'||type=='short_answer'){
          if(answer.text.trim().isEmpty)throw const FormatException('An expected answer is required.');
          await db.rpc('admin_save_text_learning_exercise',params:{
            'p_lesson_id':widget.lesson['id'],
            'p_exercise_id':row?['id'],
            'p_exercise_type':type,
            'p_prompt':prompt.text.trim(),
            'p_answer':answer.text.trim(),
            'p_explanation':explain.text.trim(),
          });
        }else{
          final options=type=='true_false'?[{'id':'true','label':'True'},{'id':'false','label':'False'}]:[
            {'id':'a','label':a.text.trim()},{'id':'b','label':b.text.trim()},
            if(c.text.trim().isNotEmpty){'id':'c','label':c.text.trim()},
            if(d.text.trim().isNotEmpty){'id':'d','label':d.text.trim()},
          ];
          if(type=='multiple_choice'&&options.any((e)=>(e['label'] as String).isEmpty)){
            throw const FormatException('Options A and B are required.');
          }
          if(!options.any((e)=>e['id']==correct))throw const FormatException('Select the correct answer before saving.');
          final pointValue=int.tryParse(points.text);
          if(pointValue==null||pointValue<1)throw const FormatException('Points must be a positive whole number.');
          final params=<String,dynamic>{
            'p_exercise_type':type,'p_prompt':prompt.text.trim(),'p_options':options,
            'p_correct_answer':correct,'p_explanation':explain.text.trim(),'p_points':pointValue,
          };
          if(row==null)await db.rpc('admin_create_learning_exercise',params:{'p_lesson_id':widget.lesson['id'],...params});
          else await db.rpc('admin_update_learning_exercise',params:{'p_exercise_id':row['id'],...params});
        }
        msg('Exercise saved; lesson returned to draft for review.');
        refresh();
      }catch(e){msg('Exercise save failed: '+e.toString());}
    }
    prompt.dispose();explain.dispose();answer.dispose();points.dispose();a.dispose();b.dispose();c.dispose();d.dispose();
  }
  Future<void> delete(Map<String,dynamic> row)async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Delete exercise?'),content:const Text('This also deletes its answer key.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete'))],
    ));
    if(ok!=true)return;
    try{await db.rpc('admin_delete_learning_exercise',params:{'p_exercise_id':row['id']});msg('Exercise deleted; lesson is draft.');refresh();}
    catch(e){msg('Delete failed: '+e.toString());}
  }
  Future<void> history(Map<String,dynamic> row)async{
    try{
      final result=await db.rpc('admin_get_exercise_revisions',params:{'p_exercise_id':row['id']});
      final rows=(result as List).map((e)=>Map<String,dynamic>.from(e)).toList();
      if(!mounted)return;
      await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('Exercise history'),
        content:SizedBox(width:460,height:320,child:rows.isEmpty?const Center(child:Text('No revisions yet.')):ListView(children:[
          for(final rev in rows)ListTile(title:Text('Revision '+rev['revision_id'].toString()),
            subtitle:Text(DateTime.parse(rev['changed_at'].toString()).toLocal().toString()),
            trailing:TextButton(onPressed:()async{Navigator.pop(ctx);await restore(rev['revision_id']);},child:const Text('Restore'))),
        ])),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))],
      ));
    }catch(e){msg('History unavailable: '+e.toString());}
  }
  Future<void> restore(dynamic id)async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Restore exercise?'),
      content:const Text('Exercise and answer key are restored. The lesson returns to draft and requires fresh review.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Restore'))],
    ));
    if(ok!=true)return;
    try{await db.rpc('admin_restore_exercise_revision',params:{'p_revision_id':id});msg('Exercise restored to draft.');refresh();}
    catch(e){msg('Restore failed: '+e.toString());}
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text('Exercises · '+widget.lesson['title'].toString())),
    floatingActionButton:widget.lesson['is_demo']==true?null:FloatingActionButton.extended(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add exercise')),
    body:FutureBuilder<List<Map<String,dynamic>>>(future:exercises,builder:(context,s){
      if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(s.hasError)return Center(child:Text('Could not load exercises: '+s.error.toString()));
      final rows=s.data??[];
      return ListView(padding:const EdgeInsets.all(16),children:[
        for(final row in rows)Card(child:ListTile(
          title:Text(row['exercise_order'].toString()+'. '+row['prompt'].toString()),
          subtitle:Text(row['exercise_type'].toString()+' · '+row['points'].toString()+' points'),
          trailing:PopupMenuButton<String>(onSelected:(v){
            if(v=='edit')edit(row);if(v=='history')history(row);if(v=='delete')delete(row);
          },itemBuilder:(_)=>const[
            PopupMenuItem(value:'edit',child:Text('Edit')),
            PopupMenuItem(value:'history',child:Text('Revision history')),
            PopupMenuItem(value:'delete',child:Text('Delete')),
          ]),
        )),
        if(rows.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No exercises yet.')),
      ]);
    }),
  );
}
