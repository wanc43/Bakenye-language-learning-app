import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/adult_presence_service.dart';

class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key});
  @override State<GroupsPage> createState()=>_GroupsPageState();
}
class _GroupsPageState extends State<GroupsPage>{
  SupabaseClient get _db=>Supabase.instance.client;
  late Future<_GroupData> _future=_load();
  Future<_GroupData> _load()async{
    final user=_db.auth.currentUser;
    if(user==null)return const _GroupData();
    final profile=await _db.from('profiles').select('role').eq('id',user.id).maybeSingle();
    final admin=profile!=null&&['admin','super_admin'].contains(profile['role']);
    final rows=await _db.from('community_groups').select('id,name,description,visibility,created_at')
      .eq('is_active',true).eq('visibility','listed').order('name');
    final groups=rows.map((r)=>Map<String,dynamic>.from(r)).toList();
    final memberRows=await _db.from('community_group_members').select('group_id').eq('user_id',user.id);
    final memberships=memberRows.map((r)=>r['group_id'].toString()).toSet();
    final requests=admin?await _db.from('community_group_join_requests')
      .select('id,group_id,user_id,message,created_at').eq('status','pending').order('created_at').limit(100):<Map<String,dynamic>>[];
    return _GroupData(groups:groups,memberships:memberships,requests:requests.map((r)=>Map<String,dynamic>.from(r)).toList(),admin:admin);
  }
  void _refresh()=>setState(()=>_future=_load());
  void _notice(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> _createGroup()async{
    final name=TextEditingController(),description=TextEditingController();
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Create community group'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,maxLength:80,decoration:const InputDecoration(labelText:'Group name')),
        TextField(controller:description,maxLength:1000,maxLines:3,decoration:const InputDecoration(labelText:'Description')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Create'))],
    ));
    if(yes==true&&name.text.trim().length>=3){
      try{await _db.from('community_groups').insert({'name':name.text.trim(),'description':description.text.trim(),'visibility':'listed','created_by':_db.auth.currentUser!.id});
        _notice('Group created. Add members by approving their join requests.');_refresh();
      }catch(_){_notice('Could not create group. Admin permissions are required.');}
    }
    name.dispose();description.dispose();
  }
  Future<void> _requestJoin(String id)async{
    try{await _db.from('community_group_join_requests').insert({'group_id':id,'user_id':_db.auth.currentUser!.id});
      _notice('Join request sent to administrators.');_refresh();
    }catch(_){_notice('You may already have a request or membership for this group.');}
  }
  Future<void> _reviewJoin(Map<String,dynamic> request,bool approve)async{
    try{
      if(approve){
        await _db.from('community_group_members').insert({'group_id':request['group_id'],'user_id':request['user_id'],'added_by':_db.auth.currentUser!.id});
      }
      await _db.from('community_group_join_requests').update({'status':approve?'approved':'declined','reviewed_by':_db.auth.currentUser!.id,'reviewed_at':DateTime.now().toUtc().toIso8601String()}).eq('id',request['id']);
      _notice(approve?'Member added to group.':'Join request declined.');_refresh();
    }catch(_){_notice('Could not update membership.');}
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Community groups'),actions:[
      IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh_rounded)),
    ]),
    body:FutureBuilder<_GroupData>(future:_future,builder:(context,s){
      if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(s.hasError)return Center(child:Text('Groups unavailable: ${s.error}'));
      final data=s.data??const _GroupData();
      return ListView(padding:const EdgeInsets.all(16),children:[
        if(data.admin)FilledButton.icon(onPressed:_createGroup,icon:const Icon(Icons.add),label:const Text('Create group')),
        const Text('Discover groups',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        if(data.groups.isEmpty)const Text('No public groups have been created yet.'),
        for(final group in data.groups)
          Card(child:ListTile(
            leading:const CircleAvatar(child:Icon(Icons.groups_rounded)),
            title:Text(group['name'].toString()),
            subtitle:Text(group['description'].toString(),maxLines:2,overflow:TextOverflow.ellipsis),
            trailing:data.memberships.contains(group['id'].toString())
              ?const Icon(Icons.chevron_right_rounded):TextButton(onPressed:()=>_requestJoin(group['id'].toString()),child:const Text('Request to join')),
            onTap:data.memberships.contains(group['id'].toString())?()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>GroupChatPage(groupId:group['id'].toString(),groupName:group['name'].toString()))):null,
          )),
        if(data.admin)...[
          const SizedBox(height:22),
          Text('Pending join requests · ${data.requests.length}',style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
          if(data.requests.isEmpty)const Text('No pending requests.'),
          for(final request in data.requests)
            Card(child:ListTile(
              title:Text('Member ${request['user_id'].toString().substring(0,8)}'),
              subtitle:Text('Group: ${data.groups.firstWhere((g)=>g['id']==request['group_id'],orElse:()=>{'name':'Group'} )['name']}\n${request['message']}'),
              trailing:Wrap(children:[
                IconButton(onPressed:()=>_reviewJoin(request,true),icon:const Icon(Icons.check_circle_outline)),
                IconButton(onPressed:()=>_reviewJoin(request,false),icon:const Icon(Icons.close_rounded)),
              ]),
            )),
        ],
      ]);
    }),
  );
}

class GroupChatPage extends StatefulWidget{
 const GroupChatPage({super.key,required this.groupId,required this.groupName});
 final String groupId,groupName;
 @override State<GroupChatPage> createState()=>_GroupChatPageState();
}
class _GroupChatPageState extends State<GroupChatPage>{
 final _input=TextEditingController();
 List<Map<String,dynamic>> _messages=[];
 List<Map<String,dynamic>> _members=[];
 bool _loading=true,_sending=false;
 RealtimeChannel? _channel;
 SupabaseClient get _db=>Supabase.instance.client;
 @override void initState(){super.initState();_load();_loadMembers();_channel=_db.channel('group:${widget.groupId}',opts:const RealtimeChannelConfig(private:true))
  ..onPostgresChanges(event:PostgresChangeEvent.insert,schema:'public',table:'community_group_messages',
    filter:PostgresChangeFilter(type:PostgresChangeFilterType.eq,column:'group_id',value:widget.groupId),callback:(_)=>_load())
  ..subscribe();}
 @override void dispose(){_input.dispose();if(_channel!=null)_db.removeChannel(_channel!);super.dispose();}
 Future<void> _load()async{
  try{final rows=await _db.from('community_group_messages').select('id,sender_id,body,created_at').eq('group_id',widget.groupId).order('created_at').limit(100);
   if(mounted)setState(()=>_messages=rows.map((r)=>Map<String,dynamic>.from(r)).toList());
  }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not load group messages.')));}
  finally{if(mounted)setState(()=>_loading=false);}
 }
 Future<void> _loadMembers() async {
  try {
    final rows = await _db.from('community_group_members')
      .select('user_id').eq('group_id', widget.groupId);
    final ids = rows.map((r) => r['user_id'].toString()).toList();
    if (ids.isEmpty) return;
    final profiles = await _db.from('member_profiles')
      .select('user_id,username,display_name,show_online_status')
      .inFilter('user_id', ids);
    if (mounted) setState(() => _members = profiles.map((r) => Map<String,dynamic>.from(r)).toList());
  } catch (_) {}
 }
 void _showMembers() {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: SizedBox(
        height: 420,
        child: Column(children: [
          const Padding(padding: EdgeInsets.all(16), child: Text('Group members', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          Expanded(child: ListView.builder(
            itemCount: _members.length,
            itemBuilder: (context, index) {
              final member = _members[index];
              final id = member['user_id'].toString();
              final name = member['display_name']?.toString() ?? member['username']?.toString() ?? 'Bakenye member';
              return ValueListenableBuilder<Set<String>>(
                valueListenable: AdultPresenceService.instance.onlineUserIds,
                builder: (context, onlineIds, _) => ListTile(
                  leading: Stack(clipBehavior: Clip.none, children: [
                    CircleAvatar(child: Text(name.substring(0,1).toUpperCase())),
                    if (member['show_online_status'] == true && onlineIds.contains(id))
                      Positioned(right: -1, bottom: -1, child: Container(
                        width: 12, height: 12,
                        decoration: BoxDecoration(color: Colors.green, shape: BoxShape.circle,
                          border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2)),
                      )),
                  ]),
                  title: Text(name),
                  subtitle: Text('@${member['username'] ?? 'member'}'),
                ),
              );
            },
          )),
        ]),
      ),
    ),
  );
 }

 Future<void> _send()async{
  final text=_input.text.trim();if(text.isEmpty||_sending)return;setState(()=>_sending=true);
  try{await _db.from('community_group_messages').insert({'group_id':widget.groupId,'sender_id':_db.auth.currentUser!.id,'body':text});_input.clear();await _load();}
  catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Message could not be sent.')));}
  finally{if(mounted)setState(()=>_sending=false);}
 }
 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:Text(widget.groupName),actions:[IconButton(onPressed:_showMembers,tooltip:'Group members',icon:const Icon(Icons.people_outline_rounded))]),
  body:Column(children:[
   Expanded(child:_loading?const Center(child:CircularProgressIndicator()):ListView.builder(padding:const EdgeInsets.all(14),itemCount:_messages.length,itemBuilder:(context,i){
    final m=_messages[i];final mine=m['sender_id']==_db.auth.currentUser!.id;
    return Align(alignment:mine?Alignment.centerRight:Alignment.centerLeft,child:Container(margin:const EdgeInsets.symmetric(vertical:4),padding:const EdgeInsets.all(12),constraints:BoxConstraints(maxWidth:MediaQuery.sizeOf(context).width*.8),decoration:BoxDecoration(color:mine?Theme.of(context).colorScheme.primaryContainer:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(14)),child:Text(m['body'].toString())));
   })),
   SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[
    Expanded(child:TextField(controller:_input,minLines:1,maxLines:4,maxLength:4000,decoration:const InputDecoration(hintText:'Message the group',border:OutlineInputBorder(),counterText:''))),
    IconButton.filled(onPressed:_sending?null:_send,icon:const Icon(Icons.send_rounded)),
   ]))),
  ]),
 );
}
class _GroupData{
 const _GroupData({this.groups=const[],this.memberships=const{},this.requests=const[],this.admin=false});
 final List<Map<String,dynamic>> groups,requests;
 final Set<String> memberships;
 final bool admin;
}
