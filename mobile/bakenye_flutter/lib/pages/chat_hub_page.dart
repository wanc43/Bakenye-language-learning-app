import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/adult_presence_service.dart';

class ChatHubPage extends StatefulWidget {
  const ChatHubPage({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<ChatHubPage> createState() => _ChatHubPageState();
}

class _ChatHubPageState extends State<ChatHubPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late Future<_ChatData> _future = _load();
  RealtimeChannel? _channel;
  SupabaseClient get _db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this, initialIndex: widget.initialTab);
    _channel = _db.channel('chat-hub:${_db.auth.currentUser?.id ?? 'guest'}',
      opts: const RealtimeChannelConfig(private: true))
      ..onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public',
        table: 'direct_message_requests', callback: (_) => _refresh())
      ..onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public',
        table: 'direct_conversations', callback: (_) => _refresh())
      ..onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public',
        table: 'direct_messages', callback: (_) => _refresh())
      ..subscribe();
  }

  @override
  void dispose() {
    _tabs.dispose();
    if (_channel != null) _db.removeChannel(_channel!);
    super.dispose();
  }

  Future<_ChatData> _load() async {
    final user = _db.auth.currentUser;
    if (user == null) return const _ChatData();
    final results = await Future.wait([
      _db.from('direct_message_requests').select('id,sender_id,recipient_id,intro_message,status,created_at')
        .eq('recipient_id', user.id).eq('status', 'pending').order('created_at', ascending: false),
      _db.from('direct_message_requests').select('id,sender_id,recipient_id,intro_message,status,created_at')
        .eq('sender_id', user.id).eq('status', 'pending').order('created_at', ascending: false),
      _db.from('direct_conversations').select('id,user_one,user_two,created_at')
        .or('user_one.eq.${user.id},user_two.eq.${user.id}').order('created_at', ascending: false),
    ]);
    final incoming = (results[0] as List).map((e) => Map<String,dynamic>.from(e)).toList();
    final outgoing = (results[1] as List).map((e) => Map<String,dynamic>.from(e)).toList();
    final conversations = (results[2] as List).map((e) => Map<String,dynamic>.from(e)).toList();
    final ids = <String>{
      ...incoming.map((e) => e['sender_id'].toString()),
      ...outgoing.map((e) => e['recipient_id'].toString()),
      ...conversations.map((e) => e['user_one'] == user.id ? e['user_two'].toString() : e['user_one'].toString()),
    };
    final Map<String,Map<String,dynamic>> people = {};
    if (ids.isNotEmpty) {
      final profiles = await _db.from('member_profiles')
        .select('user_id,username,display_name,show_online_status')
        .inFilter('user_id', ids.toList());
      for (final row in profiles) {
        final p = Map<String,dynamic>.from(row);
        people[p['user_id'].toString()] = p;
      }
    }
    return _ChatData(incoming: incoming, outgoing: outgoing,
      conversations: conversations, people: people);
  }

  void _refresh() {
    if (mounted) setState(() => _future = _load());
  }

  String _personName(_ChatData data, String id) =>
    data.people[id]?['display_name']?.toString() ?? data.people[id]?['username']?.toString() ?? 'Bakenye member';

  Future<void> _respond(String requestId, String status) async {
    try {
      await _db.from('direct_message_requests').update({'status':status}).eq('id',requestId);
      _refresh();
      _notice(status == 'accepted' ? 'Request accepted. You can now message each other.' : 'Request declined.');
    } on PostgrestException catch (e) { _notice(e.message); }
  }

  Future<void> _block(String userId) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Block this member?'),
      content: const Text('They will not be able to send you requests or messages. You will not see each other in messaging.'),
      actions: [
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Block')),
      ],
    ));
    if (confirmed != true) return;
    try {
      await _db.from('user_blocks').insert({'blocker_id':_db.auth.currentUser!.id,'blocked_id':userId});
      _notice('Member blocked.');
      _refresh();
    } catch (_) { _notice('Could not block this member.'); }
  }

  Future<void> _report(String userId) async {
    String reason='other';
    final details=TextEditingController();
    final submit=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      title:const Text('Report member'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:reason,items:const [
          DropdownMenuItem(value:'harassment',child:Text('Harassment')),
          DropdownMenuItem(value:'bullying',child:Text('Bullying')),
          DropdownMenuItem(value:'hate',child:Text('Hateful content')),
          DropdownMenuItem(value:'sexual_content',child:Text('Sexual content')),
          DropdownMenuItem(value:'spam',child:Text('Spam or scam')),
          DropdownMenuItem(value:'privacy',child:Text('Privacy concern')),
          DropdownMenuItem(value:'underage_safety',child:Text('Youth safety concern')),
          DropdownMenuItem(value:'other',child:Text('Other')),
        ],onChanged:(v)=>setDialog(()=>reason=v??reason)),
        TextField(controller:details,maxLength:2000,maxLines:3,decoration:const InputDecoration(labelText:'Details (optional)')),
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Submit report')),
      ],
    )));
    if(submit==true){
      try{
        await _db.from('user_safety_reports').insert({'reporter_id':_db.auth.currentUser!.id,'reported_user_id':userId,'reason':reason,'details':details.text.trim()});
        _notice('Report submitted to the safety team.');
      }catch(_){_notice('Could not submit the report.');}
    }
    details.dispose();
  }

  void _notice(String value) {
    if(!mounted)return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(title:const Text('Messages'),bottom:TabBar(controller:_tabs,tabs:const[
      Tab(text:'Conversations'),Tab(text:'Requests'),
    ]),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh_rounded))]),
    body:FutureBuilder<_ChatData>(future:_future,builder:(context,snapshot){
      if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(snapshot.hasError)return Center(child:Text('Messages unavailable: ${snapshot.error}'));
      final data=snapshot.data??const _ChatData();
      return TabBarView(controller:_tabs,children:[
        _conversationList(data),
        _requestList(data),
      ]);
    }),
  );

  Widget _conversationList(_ChatData data) {
    if(data.conversations.isEmpty)return const _EmptyChat('No conversations yet. Accept a message request to start a private conversation.');
    return ListView.separated(padding:const EdgeInsets.all(14),itemCount:data.conversations.length,
      separatorBuilder:(_,__)=>const SizedBox(height:8),
      itemBuilder:(context,index){
        final c=data.conversations[index];
        final user=_db.auth.currentUser!;
        final other=c['user_one']==user.id?c['user_two'].toString():c['user_one'].toString();
        final name=_personName(data,other);
        return Card(child:ListTile(
          leading:ValueListenableBuilder<Set<String>>(
            valueListenable:AdultPresenceService.instance.onlineUserIds,
            builder:(context,onlineIds,_)=>Stack(clipBehavior:Clip.none,children:[
              CircleAvatar(child:Text(name.isEmpty?'B':name[0].toUpperCase())),
              if(data.people[other]?['show_online_status']==true && onlineIds.contains(other))
                Positioned(right:-1,bottom:-1,child:Container(width:12,height:12,
                  decoration:BoxDecoration(color:Colors.green,shape:BoxShape.circle,
                    border:Border.all(color:Theme.of(context).colorScheme.surface,width:2)))),
            ]),
          ),
          title:Text(name),subtitle:Text('@${data.people[other]?['username']??'member'}'),
          trailing:PopupMenuButton<String>(onSelected:(v)=>v=='block'?_block(other):_report(other),itemBuilder:(_)=>const[
            PopupMenuItem(value:'block',child:Text('Block member')),
            PopupMenuItem(value:'report',child:Text('Report member')),
          ]),
          onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>DirectChatPage(
            conversationId:c['id'].toString(),otherUserId:other,otherName:name))),
        ));
      });
  }

  Widget _requestList(_ChatData data) {
    return ListView(padding:const EdgeInsets.all(14),children:[
      const Text('Received requests',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18)),
      if(data.incoming.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No pending requests.')),
      for(final r in data.incoming)
        Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(_personName(data,r['sender_id'].toString()),style:const TextStyle(fontWeight:FontWeight.bold)),
          const SizedBox(height:6),Text(r['intro_message'].toString()),
          const SizedBox(height:10),Wrap(spacing:8,children:[
            FilledButton(onPressed:()=>_respond(r['id'].toString(),'accepted'),child:const Text('Accept')),
            OutlinedButton(onPressed:()=>_respond(r['id'].toString(),'declined'),child:const Text('Decline')),
            TextButton(onPressed:()=>_block(r['sender_id'].toString()),child:const Text('Block')),
            TextButton(onPressed:()=>_report(r['sender_id'].toString()),child:const Text('Report')),
          ]),
        ]))),
      const SizedBox(height:18),
      const Text('Sent requests',style:TextStyle(fontWeight:FontWeight.bold,fontSize:18)),
      if(data.outgoing.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No pending sent requests.')),
      for(final r in data.outgoing)
        Card(child:ListTile(title:Text(_personName(data,r['recipient_id'].toString())),
          subtitle:Text(r['intro_message'].toString()),
          trailing:TextButton(onPressed:()=>_respond(r['id'].toString(),'cancelled'),child:const Text('Cancel')))),
    ]);
  }
}

class DirectChatPage extends StatefulWidget {
  const DirectChatPage({super.key,required this.conversationId,required this.otherUserId,required this.otherName});
  final String conversationId,otherUserId,otherName;
  @override State<DirectChatPage> createState()=>_DirectChatPageState();
}
class _DirectChatPageState extends State<DirectChatPage>{
  final _input=TextEditingController();
  final _scroll=ScrollController();
  List<Map<String,dynamic>> _messages=[];
  bool _loading=true,_sending=false;
  bool _otherAllowsPresence=false;
  RealtimeChannel? _channel;
  SupabaseClient get _db=>Supabase.instance.client;
  @override void initState(){super.initState();_load();_loadOtherProfile();_channel=_db.channel('dm:${widget.conversationId}',opts:const RealtimeChannelConfig(private:true))
    ..onPostgresChanges(event:PostgresChangeEvent.all,schema:'public',table:'direct_messages',
      filter:PostgresChangeFilter(type:PostgresChangeFilterType.eq,column:'conversation_id',value:widget.conversationId),callback:(_)=>_load())
    ..subscribe();}
  @override void dispose(){_input.dispose();_scroll.dispose();if(_channel!=null)_db.removeChannel(_channel!);super.dispose();}
  Future<void> _loadOtherProfile() async {
    try {
      final profile = await _db.from('member_profiles')
        .select('show_online_status')
        .eq('user_id', widget.otherUserId)
        .maybeSingle();
      if (mounted) setState(() => _otherAllowsPresence = profile?['show_online_status'] == true);
    } catch (_) {}
  }
  Future<void> _load()async{
    try{
      final rows=await _db.from('direct_messages').select('id,sender_id,body,created_at,read_at')
        .eq('conversation_id',widget.conversationId).order('created_at');
      if(!mounted)return;
      setState(()=>_messages=rows.map((r)=>Map<String,dynamic>.from(r)).toList());
      await _db.from('direct_messages').update({'read_at':DateTime.now().toUtc().toIso8601String()})
        .eq('conversation_id',widget.conversationId).neq('sender_id',_db.auth.currentUser!.id).isFilter('read_at',null);
      WidgetsBinding.instance.addPostFrameCallback((_){if(_scroll.hasClients)_scroll.jumpTo(_scroll.position.maxScrollExtent);});
    }catch(_){if(mounted)_notice('Could not load this conversation.');}
    finally{if(mounted)setState(()=>_loading=false);}
  }
  Future<void> _send()async{
    final body=_input.text.trim();if(body.isEmpty||_sending)return;
    setState(()=>_sending=true);
    try{
      await _db.from('direct_messages').insert({'conversation_id':widget.conversationId,'sender_id':_db.auth.currentUser!.id,'body':body});
      _input.clear();await _load();
    }catch(_){_notice('Message could not be sent. This conversation may be blocked.');}
    finally{if(mounted)setState(()=>_sending=false);}
  }
  void _notice(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> _reportMessage(Map<String,dynamic> message)async{
    String reason='other';
    final details=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(
      title:const Text('Report message'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(value:reason,items:const[
          DropdownMenuItem(value:'harassment',child:Text('Harassment')),
          DropdownMenuItem(value:'bullying',child:Text('Bullying')),
          DropdownMenuItem(value:'hate',child:Text('Hateful content')),
          DropdownMenuItem(value:'sexual_content',child:Text('Sexual content')),
          DropdownMenuItem(value:'spam',child:Text('Spam or scam')),
          DropdownMenuItem(value:'privacy',child:Text('Private information')),
          DropdownMenuItem(value:'underage_safety',child:Text('Youth safety')),
          DropdownMenuItem(value:'other',child:Text('Other')),
        ],onChanged:(v)=>setD(()=>reason=v??reason)),
        TextField(controller:details,maxLines:3,decoration:const InputDecoration(labelText:'Details')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Report'))],
    )));
    if(ok==true){
      try{await _db.from('user_safety_reports').insert({'reporter_id':_db.auth.currentUser!.id,'reported_user_id':widget.otherUserId,'message_id':message['id'],'reason':reason,'details':details.text.trim()});_notice('Message reported.');}
      catch(_){_notice('Could not submit report.');}
    }details.dispose();
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:ValueListenableBuilder<Set<String>>(
      valueListenable:AdultPresenceService.instance.onlineUserIds,
      builder:(context,onlineIds,_)=>Row(mainAxisSize:MainAxisSize.min,children:[
        Flexible(child:Text(widget.otherName,overflow:TextOverflow.ellipsis)),
        if(_otherAllowsPresence && onlineIds.contains(widget.otherUserId)) ...[
          const SizedBox(width:8),
          Container(width:9,height:9,decoration:const BoxDecoration(color:Colors.green,shape:BoxShape.circle)),
        ],
      ]),
    ),actions:[
      PopupMenuButton<String>(onSelected:(v)async{
        if(v=='block'){
          try{await _db.from('user_blocks').insert({'blocker_id':_db.auth.currentUser!.id,'blocked_id':widget.otherUserId});if(mounted)Navigator.pop(context);}
          catch(_){_notice('Could not block this member.');}
        }
      },itemBuilder:(_)=>const[PopupMenuItem(value:'block',child:Text('Block member'))]),
    ]),
    body:Column(children:[
      Expanded(child:_loading?const Center(child:CircularProgressIndicator()):ListView.builder(
        controller:_scroll,padding:const EdgeInsets.all(14),itemCount:_messages.length,
        itemBuilder:(context,i){
          final m=_messages[i];final mine=m['sender_id']==_db.auth.currentUser!.id;
          return Align(alignment:mine?Alignment.centerRight:Alignment.centerLeft,
            child:GestureDetector(onLongPress:mine?null:()=>_reportMessage(m),
              child:Container(margin:const EdgeInsets.symmetric(vertical:4),padding:const EdgeInsets.all(12),
                constraints:BoxConstraints(maxWidth:MediaQuery.sizeOf(context).width*.78),
                decoration:BoxDecoration(color:mine?Theme.of(context).colorScheme.primaryContainer:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(16)),
                child:Text(m['body'].toString()))));
        })),
      SafeArea(top:false,child:Padding(padding:const EdgeInsets.fromLTRB(12,8,12,10),child:Row(children:[
        Expanded(child:TextField(controller:_input,minLines:1,maxLines:4,maxLength:4000,
          decoration:const InputDecoration(hintText:'Write a message',border:OutlineInputBorder(),counterText:''))),
        const SizedBox(width:8),IconButton.filled(onPressed:_sending?null:_send,icon:_sending?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.send_rounded)),
      ]))),
    ]),
  );
}

class _ChatData{
 const _ChatData({this.incoming=const[],this.outgoing=const[],this.conversations=const[],this.people=const{}});
 final List<Map<String,dynamic>> incoming,outgoing,conversations;
 final Map<String,Map<String,dynamic>> people;
}
class _EmptyChat extends StatelessWidget{
 const _EmptyChat(this.message);final String message;
 @override Widget build(BuildContext context)=>Center(child:Padding(padding:const EdgeInsets.all(28),child:Text(message,textAlign:TextAlign.center,style:const TextStyle(height:1.5))));
}
