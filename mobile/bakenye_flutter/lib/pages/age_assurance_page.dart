import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AgeAssurancePage extends StatefulWidget {
  const AgeAssurancePage({super.key});

  @override
  State<AgeAssurancePage> createState() => _AgeAssurancePageState();
}

class _AgeAssurancePageState extends State<AgeAssurancePage> {
  DateTime? _dateOfBirth;
  final _guardianEmail = TextEditingController();
  bool _busy = false;
  String? _message;
  String? _status;
  bool _loadingStatus = true;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    try {
      final result = await Supabase.instance.client.functions.invoke(
        'age-assurance',
        method: HttpMethod.get,
      );
      final data = result.data;
      if (data is Map && data['status'] is String && mounted) {
        setState(() => _status = data['status'] as String);
      }
    } catch (_) {
      // The user can still submit the onboarding form; the server remains authoritative.
    } finally {
      if (mounted) setState(() => _loadingStatus = false);
    }
  }

  @override
  void dispose() {
    _guardianEmail.dispose();
    super.dispose();
  }

  Future<void> _chooseDateOfBirth() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 16, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Select your date of birth',
    );
    if (selected != null && mounted) {
      setState(() {
        _dateOfBirth = selected;
        _message = null;
      });
    }
  }

  Future<void> _submit() async {
    final dob = _dateOfBirth;
    if (dob == null) {
      setState(() => _message = 'Select your date of birth to continue.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await Supabase.instance.client.functions.invoke(
        'age-assurance',
        body: {
          'date_of_birth':
              '${dob.year.toString().padLeft(4, '0')}-${dob.month.toString().padLeft(2, '0')}-${dob.day.toString().padLeft(2, '0')}',
          'guardian_email': _guardianEmail.text.trim(),
        },
      );
      final data = result.data;
      if (data is Map && data['status'] is String) {
        _status = data['status'] as String;
        if (mounted) {
          setState(() => _message = _status == 'verified'
              ? 'Age assurance completed. Your account-based features can now be enabled.'
              : 'A consent email has been sent to the parent or legal guardian. Community features remain locked until they confirm.');
        }
      } else if (data is Map && data['error'] is String) {
        setState(() => _message = data['error'] as String);
      } else {
        setState(() => _message = 'The age-assurance request could not be completed.');
      }
    } on FunctionException catch (error) {
      final details = error.details;
      if (mounted) {
        setState(() => _message = details is Map && details['error'] is String
            ? details['error'] as String
            : 'Could not submit age assurance. Check your connection and try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'Could not submit age assurance. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Age assurance')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_loadingStatus)
            const LinearProgressIndicator(),
          if (_status == 'verified')
            Card(
              child: ListTile(
                leading: const Icon(Icons.verified_user, color: Colors.green),
                title: const Text('Age assurance completed'),
                subtitle: const Text('Your account has completed the required age assurance and consent checks.'),
              ),
            ),
          if (_status == 'pending_guardian')
            const Card(
              child: ListTile(
                leading: Icon(Icons.hourglass_top_rounded),
                title: Text('Waiting for guardian consent'),
                subtitle: Text('The one-time email link must be opened by your parent or legal guardian. Community features stay disabled until confirmation.'),
              ),
            ),
          if (_status != 'verified') ...[
          const Text(
            'A safer Bakenye account',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            'We use your date of birth to place your account in the correct age group. Your exact date of birth is checked by the server and is not saved.',
            style: TextStyle(height: 1.5),
          ),
          const SizedBox(height: 18),
          Card(
            child: ListTile(
              leading: const Icon(Icons.calendar_month_outlined),
              title: const Text('Date of birth'),
              subtitle: Text(_dateOfBirth == null
                  ? 'Required'
                  : '${_dateOfBirth!.day.toString().padLeft(2, '0')}/${_dateOfBirth!.month.toString().padLeft(2, '0')}/${_dateOfBirth!.year}'),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: _busy ? null : _chooseDateOfBirth,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _guardianEmail,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Parent or legal guardian email',
              helperText: 'Required only if you are aged 13–17.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'For ages 13–17, the parent or legal guardian must open a one-time email link and actively give consent. The guardian email and one-time token are erased after consent is confirmed. Pending accounts cannot use member discovery, messaging, community groups or online presence.',
              style: TextStyle(height: 1.5),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Submitting…' : 'Continue'),
          ),
          if (_message != null) ...[
            const SizedBox(height: 14),
            Text(_message!, style: const TextStyle(height: 1.5)),
          ],
          ],
        ],
      ),
    );
  }
}
