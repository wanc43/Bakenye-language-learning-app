import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/usage_cost_calculations.dart';

class AdminUsageCostDashboardPage extends StatefulWidget {
  const AdminUsageCostDashboardPage({super.key});
  @override
  State<AdminUsageCostDashboardPage> createState() => _AdminUsageCostDashboardPageState();
}

class _AdminUsageCostDashboardPageState extends State<AdminUsageCostDashboardPage> {
  late Future<_UsageData> _future = _load();

  Future<_UsageData> _load() async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return const _UsageData(allowed: false);
    final profile = await db.from('profiles').select('role,status')
        .eq('id', user.id).maybeSingle();
    if (profile == null || !UsageCostCalculations.canAccessDashboard(
      role: profile['role']?.toString(),
      status: profile['status']?.toString(),
    )) {
      return const _UsageData(allowed: false);
    }
    final results = await Future.wait([
      db.from('admin_usage_cost_snapshots').select()
          .order('month_start', ascending: false).limit(18),
      db.from('admin_usage_budget_settings').select().eq('id', true).maybeSingle(),
    ]);
    return _UsageData(
      allowed: true,
      snapshots: (results[0] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      settings: results[1] == null ? {} : Map<String, dynamic>.from(results[1] as Map),
    );
  }

  void _refresh() => setState(() => _future = _load());
  double _n(dynamic value) => value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
  String _usd(dynamic value) => '\${_n(value).toStringAsFixed(2)}';
  String _bytes(dynamic value) {
    final b = _n(value);
    return b >= 1073741824 ? '${(b / 1073741824).toStringAsFixed(2)} GB'
        : '${(b / 1048576).toStringAsFixed(2)} MB';
  }
  String _ugx(dynamic value, dynamic rate) => _n(rate) <= 0
      ? 'Set an exchange rate to show UGX'
      : 'UGX ${(_n(value) * _n(rate)).toStringAsFixed(0)}';

  Widget _field(TextEditingController c, String label, {bool numeric = true}) =>
      Padding(padding: const EdgeInsets.only(top: 10), child: TextField(
        controller: c,
        keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ));

  Future<void> _editSnapshot([Map<String, dynamic>? old]) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final parsed = DateTime.tryParse(old?['month_start']?.toString() ?? '') ?? DateTime.now();
    DateTime month = DateTime(parsed.year, parsed.month);
    final plan = ValueNotifier<String>(old?['supabase_plan']?.toString() ?? 'free');
    final play = ValueNotifier<String>(old?['play_console_status']?.toString() ?? 'not_registered');
    final ms = ValueNotifier<String>(old?['microsoft_store_status']?.toString() ?? 'not_registered');
    final c = <String, TextEditingController>{
      'planFee': TextEditingController(text: '${old?['supabase_plan_monthly_usd'] ?? 0}'),
      'bill': TextEditingController(text: '${old?['supabase_estimated_bill_usd'] ?? 0}'),
      'actual': TextEditingController(text: '${old?['actual_bill_usd'] ?? ''}'),
      'db': TextEditingController(text: '${old?['database_size_bytes'] ?? 0}'),
      'storage': TextEditingController(text: '${old?['storage_size_bytes'] ?? 0}'),
      'cached': TextEditingController(text: '${old?['cached_egress_gb'] ?? 0}'),
      'uncached': TextEditingController(text: '${old?['uncached_egress_gb'] ?? 0}'),
      'mau': TextEditingController(text: '${old?['monthly_active_users'] ?? 0}'),
      'playFee': TextEditingController(text: '${old?['play_console_fee_usd'] ?? 25}'),
      'msFee': TextEditingController(text: '${old?['microsoft_store_fee_usd'] ?? 0}'),
      'other': TextEditingController(text: '${old?['other_monthly_costs_usd'] ?? 0}'),
      'rate': TextEditingController(text: '${old?['exchange_rate_ugx_per_usd'] ?? 0}'),
      'notes': TextEditingController(text: '${old?['notes'] ?? ''}'),
    };
    final saved = await showDialog<bool>(context: context, builder: (dc) =>
      StatefulBuilder(builder: (context, setDialog) => AlertDialog(
        title: Text(old == null ? 'Record monthly report' : 'Edit monthly report'),
        content: SizedBox(width: 560, child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            ListTile(contentPadding: EdgeInsets.zero, title: const Text('Reporting month'),
              subtitle: Text('${month.year}-${month.month.toString().padLeft(2, '0')}'),
              trailing: IconButton(icon: const Icon(Icons.calendar_month), onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: month,
                  firstDate: DateTime(2025), lastDate: DateTime(2035));
                if (d != null) setDialog(() => month = DateTime(d.year, d.month));
              })),
            ValueListenableBuilder<String>(valueListenable: plan, builder: (_, v, __) =>
              DropdownButtonFormField<String>(value: v, decoration: const InputDecoration(labelText: 'Supabase plan'),
                items: const ['free','pro','team','enterprise'].map((x) =>
                  DropdownMenuItem(value: x, child: Text(x.toUpperCase()))).toList(),
                onChanged: (x) => plan.value = x ?? v)),
            _field(c['planFee']!, 'Supabase plan fee (USD/month)'),
            _field(c['bill']!, 'Estimated Supabase bill (USD)'),
            _field(c['actual']!, 'Actual Supabase invoice (USD, optional)'),
            _field(c['db']!, 'Database usage (bytes)'),
            _field(c['storage']!, 'Storage usage (bytes)'),
            _field(c['cached']!, 'Cached bandwidth (GB)'),
            _field(c['uncached']!, 'Uncached bandwidth (GB)'),
            _field(c['mau']!, 'Monthly active users (MAU)'),
            const Divider(),
            ValueListenableBuilder<String>(valueListenable: play, builder: (_, v, __) =>
              DropdownButtonFormField<String>(value: v, decoration: const InputDecoration(labelText: 'Google Play registration'),
                items: const ['not_registered','pending','registered'].map((x) =>
                  DropdownMenuItem(value: x, child: Text(x.replaceAll('_',' ')))).toList(),
                onChanged: (x) => play.value = x ?? v)),
            _field(c['playFee']!, 'Google Play one-time fee (USD)'),
            ValueListenableBuilder<String>(valueListenable: ms, builder: (_, v, __) =>
              DropdownButtonFormField<String>(value: v, decoration: const InputDecoration(labelText: 'Microsoft Store registration'),
                items: const ['not_registered','pending','registered'].map((x) =>
                  DropdownMenuItem(value: x, child: Text(x.replaceAll('_',' ')))).toList(),
                onChanged: (x) => ms.value = x ?? v)),
            _field(c['msFee']!, 'Microsoft Store one-time fee (USD)'),
            _field(c['other']!, 'Other monthly costs (USD)'),
            _field(c['rate']!, 'UGX per USD exchange rate'),
            _field(c['notes']!, 'Notes', numeric: false),
            const Padding(padding: EdgeInsets.only(top: 10), child: Text(
              'Enter monthly usage from Supabase billing/usage pages. Estimated and actual bills remain separate. Store registration fees are one-time costs.',
              style: TextStyle(fontSize: 12))),
          ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Text('Save report')),
        ],
      )));
    if (saved == true) {
      double v(String key) => double.tryParse(c[key]!.text.trim()) ?? 0;
      try {
        await Supabase.instance.client.from('admin_usage_cost_snapshots').upsert({
          'month_start': '${month.year}-${month.month.toString().padLeft(2, '0')}-01',
          'supabase_plan': plan.value, 'supabase_plan_monthly_usd': v('planFee'),
          'supabase_estimated_bill_usd': v('bill'),
          'actual_bill_usd': c['actual']!.text.trim().isEmpty ? null : v('actual'),
          'database_size_bytes': v('db').round(), 'storage_size_bytes': v('storage').round(),
          'cached_egress_gb': v('cached'), 'uncached_egress_gb': v('uncached'),
          'monthly_active_users': v('mau').round(), 'play_console_status': play.value,
          'play_console_fee_usd': v('playFee'), 'microsoft_store_status': ms.value,
          'microsoft_store_fee_usd': v('msFee'), 'other_monthly_costs_usd': v('other'),
          'exchange_rate_ugx_per_usd': v('rate'), 'notes': c['notes']!.text.trim(),
          'created_by': user.id, 'updated_by': user.id,
        }, onConflict: 'month_start');
        _refresh();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save report: $e')));
      }
    }
    for (final x in c.values) { x.dispose(); }
    plan.dispose(); play.dispose(); ms.dispose();
  }

  Future<void> _editBudget(Map<String, dynamic> current) async {
    final monthly = TextEditingController(text: '${current['monthly_budget_usd'] ?? 0}');
    final annual = TextEditingController(text: '${current['annual_budget_usd'] ?? 0}');
    final threshold = TextEditingController(text: '${current['warning_threshold_percent'] ?? 80}');
    final rate = TextEditingController(text: '${current['exchange_rate_ugx_per_usd'] ?? 0}');
    final saved = await showDialog<bool>(context: context, builder: (dc) => AlertDialog(
      title: const Text('Budget settings'),
      content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
        _field(monthly, 'Monthly budget (USD)'), _field(annual, 'Annual budget (USD)'),
        _field(threshold, 'Warning threshold (%)'), _field(rate, 'UGX per USD'),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dc, true), child: const Text('Save')),
      ],
    ));
    if (saved == true) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) await Supabase.instance.client.from('admin_usage_budget_settings').upsert({
        'id': true, 'monthly_budget_usd': double.tryParse(monthly.text) ?? 0,
        'annual_budget_usd': double.tryParse(annual.text) ?? 0,
        'warning_threshold_percent': (int.tryParse(threshold.text) ?? 80).clamp(1, 100),
        'exchange_rate_ugx_per_usd': double.tryParse(rate.text) ?? 0, 'updated_by': user.id,
      }, onConflict: 'id');
      _refresh();
    }
    monthly.dispose(); annual.dispose(); threshold.dispose(); rate.dispose();
  }

  Widget _metric(String title, String value, String detail, IconData icon) => Card(
    child: ListTile(leading: Icon(icon), title: Text(title),
      subtitle: Text(detail), trailing: Text(value, style: const TextStyle(fontWeight: FontWeight.bold))));

  @override
  Widget build(BuildContext context) => FutureBuilder<_UsageData>(future: _future,
    builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const Scaffold(
        body: Center(child: CircularProgressIndicator()));
      if (snap.hasError) return Scaffold(appBar: AppBar(title: const Text('Usage and costs')),
        body: Center(child: Text('Could not load usage reports: ${snap.error}')));
      final data = snap.data ?? const _UsageData(allowed: false);
      if (!data.allowed) return Scaffold(appBar: AppBar(title: const Text('Usage and costs')),
        body: const Center(child: Text('Restricted to active super administrators.')));
      final latest = data.snapshots.isEmpty ? null : data.snapshots.first;
      final settings = data.settings;
      final monthly = latest == null ? 0.0 : UsageCostCalculations.monthlyRecurring(
        _n(latest['supabase_estimated_bill_usd']),
        _n(latest['other_monthly_costs_usd']),
      );
      final annual = UsageCostCalculations.annualRecurring(monthly);
      final budget = _n(settings['monthly_budget_usd']);
      final warningAt = _n(settings['warning_threshold_percent'] ?? 80);
      final warning = UsageCostCalculations.overBudgetThreshold(monthly, budget, warningAt);
      final annualBudget = _n(settings['annual_budget_usd']);
      final annualWarning = UsageCostCalculations.overBudgetThreshold(annual, annualBudget, warningAt);
      final rate = settings['exchange_rate_ugx_per_usd'] ?? latest?['exchange_rate_ugx_per_usd'] ?? 0;
      final oneTime = latest == null ? 0.0 : UsageCostCalculations.pendingOneTimeFees(
        playRegistered: latest['play_console_status'] == 'registered',
        playFee: _n(latest['play_console_fee_usd']),
        microsoftStoreRegistered: latest['microsoft_store_status'] == 'registered',
        microsoftStoreFee: _n(latest['microsoft_store_fee_usd']),
      );
      return Scaffold(appBar: AppBar(title: const Text('Usage and costs'), actions: [
        IconButton(tooltip: 'Budget settings', onPressed: () => _editBudget(settings),
          icon: const Icon(Icons.tune_rounded)),
        IconButton(tooltip: 'Refresh', onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
      ]), body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Monthly infrastructure report ${latest == null ? '' : '· ${latest['month_start'].toString().substring(0,7)}'}',
          style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        if (warning) Card(color: Theme.of(context).colorScheme.errorContainer,
          child: ListTile(leading: const Icon(Icons.warning_amber_rounded),
            title: const Text('Monthly budget warning'),
            subtitle: Text('${_usd(monthly)} has reached ${warningAt.toStringAsFixed(0)}% of your ${_usd(budget)} monthly budget.'))),
        if (annualWarning) Card(color: Theme.of(context).colorScheme.errorContainer,
          child: ListTile(leading: const Icon(Icons.warning_amber_rounded),
            title: const Text('Annual budget warning'),
            subtitle: Text('${_usd(annual)} has reached ${warningAt.toStringAsFixed(0)}% of your ${_usd(annualBudget)} annual budget.'))),
        if (latest == null) const Card(child: Padding(padding: EdgeInsets.all(18),
          child: Text('No monthly report yet. Record the first report to begin tracking.'))),
        if (latest != null) ...[
          _metric('Estimated monthly operating cost', _usd(monthly), _ugx(monthly, rate), Icons.payments_outlined),
          _metric('Annual operating projection', _usd(annual), _ugx(annual, rate), Icons.calendar_month_outlined),
          _metric('Supabase plan and estimate', '${latest['supabase_plan'].toString().toUpperCase()} · ${_usd(latest['supabase_estimated_bill_usd'])}',
            'Plan fee: ${_usd(latest['supabase_plan_monthly_usd'])}', Icons.cloud_outlined),
          _metric('Database', _bytes(latest['database_size_bytes']), 'Recorded database size', Icons.storage_outlined),
          _metric('Storage', _bytes(latest['storage_size_bytes']), 'Recorded object storage size', Icons.folder_outlined),
          _metric('Bandwidth', '${latest['cached_egress_gb']} GB cached · ${latest['uncached_egress_gb']} GB uncached',
            'Monthly egress from Supabase usage report', Icons.swap_vert_rounded),
          _metric('Monthly active users', '${latest['monthly_active_users']} MAU', 'Monthly active users', Icons.people_alt_outlined),
          _metric('Google Play', latest['play_console_status'].toString().replaceAll('_',' '),
            'One-time fee: ${_usd(latest['play_console_fee_usd'])}', Icons.android_rounded),
          _metric('Microsoft Store', latest['microsoft_store_status'].toString().replaceAll('_',' '),
            'One-time fee: ${_usd(latest['microsoft_store_fee_usd'])}', Icons.desktop_windows_outlined),
          _metric('Pending one-time store fees', _usd(oneTime), 'Excluded from recurring monthly and annual costs', Icons.app_registration_rounded),
          if (latest['actual_bill_usd'] != null)
            _metric('Actual Supabase invoice', _usd(latest['actual_bill_usd']), 'Actual invoice amount recorded', Icons.receipt_long_outlined),
          if ((latest['notes'] ?? '').toString().isNotEmpty) Card(child: Padding(
            padding: const EdgeInsets.all(14), child: Text('Notes: ${latest['notes']}'))),
        ],
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: Text('Monthly history', style: Theme.of(context).textTheme.titleLarge)),
          FilledButton.icon(onPressed: () => _editSnapshot(), icon: const Icon(Icons.add),
            label: const Text('Record month')),
        ]),
        for (final row in data.snapshots) Card(child: ListTile(
          title: Text(row['month_start'].toString().substring(0,7)),
          subtitle: Text('${row['supabase_plan'].toString().toUpperCase()} · ${_usd(_n(row['supabase_estimated_bill_usd']) + _n(row['other_monthly_costs_usd']))} · ${row['monthly_active_users']} MAU'),
          trailing: const Icon(Icons.edit_outlined), onTap: () => _editSnapshot(row))),
        const SizedBox(height: 10),
        const Text('Usage and invoice values are monthly snapshots entered by a super administrator from Supabase billing/usage pages. Estimated and actual invoices are separate. Store registration fees are one-time costs.',
          style: TextStyle(fontSize: 12, height: 1.45)),
      ]));
    });
}

class _UsageData {
  const _UsageData({required this.allowed, this.snapshots = const [], this.settings = const {}});
  final bool allowed;
  final List<Map<String, dynamic>> snapshots;
  final Map<String, dynamic> settings;
}
