import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_hub_page.dart';
import 'groups_page.dart';

class NotificationsPage extends StatefulWidget{
 const NotificationsPage({super.key});
 @override State<NotificationsPage> createState()=>_NotificationsPageState();
}
class _NotificationsPageState extends State<NotificationsPage>{
 late Future<List<Map<String,dynamic>>> _future=_load();
 RealtimeChannel? _channel;
 SupabaseClient get _db=>Supabase.instance.client;
 @override void initState(){super.initState();_channel=_db.channel('notifications:${_db.auth.currentUser?.id}',opts:const RealtimeChannelConfig(private:true))
  ..onPostgresChanges(event:PostgresChangeEvent.insert,schema:'public',table:'app_notifications',
   callback:(_)=>_refresh())
  ..subscribe();}
 @override void dispose(){if(_channel!=null)_db.removeChannel(_channel!);super.dispose();}
 Future<List<Map<String,dynamic>>> _load()async{
  final rows=await _db.from('app_notifications').select('id,notification_type,title,body,entity_id,is_read,created_at')
    .eq('user_id',_db.auth.currentUser!.id).order('created_at',ascending:false).limit(100);
  return rows.map((r)=>Map<String,dynamic>.from(r)).toList();
 }
 void _refresh()=>setState(()=>_future=_load());
 Future<void> _markRead(Map<String,dynamic> n)async{
  if(n['is_read']==true)return;
  try{await _db.from('app_notifications').update({'is_read':true}).eq('id',n['id']);_refresh();}
  catch(_){}
 }
 Future<void> _openNotification(Map<String,dynamic> n) async {
  await _markRead(n);
  if (!mounted) return;
  final type = n['notification_type']?.toString();
  if (type == 'message_request' || type == 'direct_message') {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatHubPage(initialTab: type == 'message_request' ? 1 : 0)));
  } else if (type == 'group_message' || type == 'group_join_request') {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GroupsPage()));
  }
 }
 IconData _icon(String type)=>switch(type){
  'message_request'=>Icons.mark_chat_unread_outlined,
  'direct_message'=>Icons.chat_bubble_outline_rounded,
  'group_message'=>Icons.groups_outlined,
  'group_join_request'=>Icons.group_add_outlined,
  _=>Icons.notifications_outlined,
 };
 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:const Text('Notifications'),actions:[IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh_rounded))]),
  body:FutureBuilder<List<Map<String,dynamic>>>(future:_future,builder:(context,s){
   if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
   if(s.hasError)return const Center(child:Text('Could not load notifications.'));
   final items=s.data??[];
   if(items.isEmpty)return const Center(child:Text('You have no notifications.'));
   return ListView.separated(padding:const EdgeInsets.all(12),itemCount:items.length,
    separatorBuilder:(_,__)=>const SizedBox(height:6),
    itemBuilder:(context,i){final n=items[i];return Card(
     child:ListTile(
      leading:CircleAvatar(child:Icon(_icon(n['notification_type'].toString()))),
      title:Text(n['title'].toString(),style:TextStyle(fontWeight:n['is_read']==true?FontWeight.normal:FontWeight.bold)),
      subtitle:Text(n['body'].toString(),maxLines:3,overflow:TextOverflow.ellipsis),
      trailing:n['is_read']==true?null:const Icon(Icons.circle,size:9,color:Colors.blue),
      onTap:()=>_openNotification(n),
     ),
    );},
   );
  }),
 );
}
