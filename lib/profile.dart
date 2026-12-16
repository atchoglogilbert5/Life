import 'package:material_ui/material_ui.dart';
import 'design.dart';
import 'shift_tools.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static Future<Supabase>? _initialization;
  Map<String, dynamic>? profile;
  String? photoUrl;
  String? message;
  bool loading = false;
  bool signedIn = false;
  bool get configured => _url.startsWith('https://') && _anonKey.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (configured) {
      load();
    }
  }

  Future<SupabaseClient> client() async {
    _initialization ??= Supabase.initialize(url: _url, publishableKey: _anonKey);
    await _initialization;
    return Supabase.instance.client;
  }

  Future<void> load() async {
    setState(() { loading = true; message = null; });
    try {
      final db = await client();
      final user = db.auth.currentUser;
      final data = user == null ? null : await db.from('profiles')
          .select('full_name,country,age,place_of_birth,highest_education,photo_path')
          .eq('user_id', user.id).maybeSingle();
      String? url;
      final path = data?['photo_path'];
      if (path is String && path.isNotEmpty) {
        try {
          url = await db.storage.from('profile-photos').createSignedUrl(path, 300);
        } catch (_) {
          url = null;
        }
      }
      if (!mounted) return;
      setState(() {
        signedIn = user != null;
        profile = data;
        photoUrl = url;
        message = user == null ? 'Sign in to view your externally managed profile.' :
            data == null ? 'Your profile has not been provisioned in the database.' : null;
      });
    } catch (_) {
      if (mounted) setState(() => message = 'Could not load the profile. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> signIn() async {
    final email = TextEditingController();
    final password = TextEditingController();
    final credentials = await showDialog<List<String>>(context: context, builder: (context) => AlertDialog(
      title: const Text('Sign in'),
      scrollable:true,content: Column(spacing:16,mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
        TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, [email.text.trim(), password.text]), child: const Text('Sign in')),
      ],
    ));
    email.dispose();
    password.dispose();
    if (!mounted || credentials == null) return;
    setState(() => loading = true);
    try {
      final db = await client();
      await db.auth.signInWithPassword(email: credentials[0], password: credentials[1]);
      if (mounted) await load();
    } catch (_) {
      if (mounted) setState(() => message = 'Sign-in failed. Check your credentials.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Row(children:[Expanded(child:Text('Profile', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w600,letterSpacing:-0.8))),
        IconButton(tooltip:'Gmail settings',onPressed:()=>openTool(context,const Applications(settings:true)),icon:const Icon(Icons.settings_outlined))]),
      const SizedBox(height: 18),
      Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(18)),
      child: Row(children:[SizedBox.square(dimension: 68, child: ClipOval(
        child: photoUrl == null
            ? const ColoredBox(color: Color(0xff222222), child: Icon(Icons.person_outline, size: 48))
            : Image.network(photoUrl!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.person_outline, size: 48)),
      )),
      const SizedBox(width:16),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(profile?['full_name']?.toString() ?? 'Personal profile',style:const TextStyle(fontWeight:FontWeight.w600,fontSize:18)),
        const SizedBox(height:6),const Text('Read only',style:TextStyle(color:muted,fontSize:13))])),
      ])),
      const SizedBox(height: 24),
      const Text('PERSONAL DETAILS',style:TextStyle(fontSize:11,color:muted,letterSpacing:1.3,fontWeight:FontWeight.w600)),
      const SizedBox(height:12),
      Container(decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16)),child:Column(children:[
      for (final entry in const {
        'Full name': 'full_name',
        'Country': 'country',
        'Age': 'age',
        'Place of birth': 'place_of_birth',
        'Highest education': 'highest_education',
      }.entries)
        Padding(padding:const EdgeInsets.all(16),child:Row(children:[Expanded(child:Text(entry.key,style:const TextStyle(color:muted))),Expanded(child:Text(profile?[entry.value]?.toString() ?? '—',textAlign:TextAlign.end))])),
      ])),
      const SizedBox(height:16),
      if (!configured) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Profile details will appear when the database is connected.')),
      if (message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(message!)),
      if (loading) const Center(child: CircularProgressIndicator())
      else if (configured) TextButton(onPressed: signedIn ? load : signIn, child: Text(signedIn ? 'Refresh profile' : 'Sign in')),
    ],
  );
}
