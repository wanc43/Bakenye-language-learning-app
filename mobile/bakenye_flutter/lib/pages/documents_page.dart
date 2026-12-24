import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:xml/xml.dart';

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key, required this.supabaseConfigured});
  final bool supabaseConfigured;

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  static const _bucket = 'community-documents';
  static const _maxBytes = 25 * 1024 * 1024;
  late Future<List<List<Map<String, dynamic>>>> _library;
  StreamSubscription<AuthState>? _authSubscription;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _library = _loadLibrary();
    _listenForAuthChanges();
  }

  void _listenForAuthChanges() {
    if (!widget.supabaseConfigured || _authSubscription != null) return;
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      if (mounted) _refresh();
    });
  }

  @override
  void didUpdateWidget(covariant DocumentsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.supabaseConfigured && widget.supabaseConfigured) {
      _listenForAuthChanges();
      setState(() => _library = _loadLibrary());
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<List<List<Map<String, dynamic>>>> _loadLibrary() async {
    if (!widget.supabaseConfigured) return [[], []];
    final results = await Future.wait([
      _loadCommunity(),
      _loadMine(),
    ]);
    return results;
  }

  Future<List<Map<String, dynamic>>> _loadCommunity() async {
    final rows = await Supabase.instance.client
        .from('community_documents')
        .select('id,title,description,collection_key,file_name,storage_path,mime_type,file_size,contributor_display_name,review_status,created_at')
        .eq('review_status', 'approved')
        .eq('is_published', true)
        .order('created_at', ascending: false)
        .limit(60);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> _loadMine() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return [];
    final rows = await Supabase.instance.client
        .from('community_documents')
        .select('id,title,description,collection_key,file_name,storage_path,mime_type,file_size,contributor_display_name,review_status,created_at,reviewer_note')
        .eq('uploaded_by', user.id)
        .order('created_at', ascending: false)
        .limit(40);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _refresh() async {
    final next = _loadLibrary();
    setState(() => _library = next);
    await next;
  }

  Future<void> _uploadDocument() async {
    if (_uploading) return;
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      _notice('Sign in before contributing a document.');
      return;
    }
    setState(() => _uploading = true);
    final title = TextEditingController();
    final description = TextEditingController();
    final uploadedPaths = <String>[];
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowMultiple: true,
        allowedExtensions: const ['pdf', 'docx'],
      );
      if (picked.isEmpty) return;
      if (picked.length > 10) {
        _notice('Choose no more than 10 documents per submission.');
        return;
      }
      var totalBytes = 0;
      for (final file in picked) {
        final extension = (file.extension ?? '').toLowerCase();
        final selectedSize = file.lengthSync() ?? await file.length();
        totalBytes += selectedSize;
        if (!['pdf', 'docx'].contains(extension) || selectedSize == 0 || selectedSize > _maxBytes) {
          _notice('${file.name} must be a non-empty PDF or DOCX no larger than 25 MB.');
          return;
        }
      }

      if (totalBytes > 100 * 1024 * 1024) {
        _notice('The total document submission cannot exceed 100 MB.');
        return;
      }
            title.text = picked.first.name.replaceFirst(RegExp(r'\.[^.]+
      String? collectionKey;
      var permissionConfirmed = false;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('Contribute ${picked.length} document(s)'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    maxLength: 180,
                    decoration: const InputDecoration(labelText: 'Collection title'),
                  ),
                  DropdownButtonFormField<String>(
                    value: collectionKey,
                    decoration: const InputDecoration(labelText: 'Choose archive collection'),
                    items: const [
                      DropdownMenuItem(value: 'documents', child: Text('Documents & references')),
                      DropdownMenuItem(value: 'history', child: Text('History & origins')),
                      DropdownMenuItem(value: 'traditions', child: Text('Traditions & practices')),
                      DropdownMenuItem(value: 'oral_history', child: Text('Oral histories')),
                      DropdownMenuItem(value: 'language', child: Text('Lukenye language')),
                      DropdownMenuItem(value: 'photographs', child: Text('Photographs & visual records')),
                      DropdownMenuItem(value: 'community_stories', child: Text('Community stories')),
                    ],
                    onChanged: (value) => setDialogState(() => collectionKey = value),
                  ),
                  TextField(
                    controller: description,
                    maxLength: 2000,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                      alignLabelWithHint: true,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(picked.map((file) => file.name).join('\n'),
                      style: Theme.of(context).textTheme.bodySmall),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: permissionConfirmed,
                    onChanged: (value) => setDialogState(
                      () => permissionConfirmed = value ?? false,
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'I have permission to share these documents and they contain no private information.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  const Text(
                    'Your contributor name is attached automatically from your Bakenye profile. All files remain private until approved.',
                    style: TextStyle(fontSize: 12, height: 1.4),
                  ),
                ],
              )),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: title.text.trim().length < 3 || collectionKey == null || !permissionConfirmed
                    ? null
                    : () => Navigator.pop(dialogContext, true),
                child: const Text('Submit for approval'),
              ),
            ],
          ),
        ),
      );
      if (accepted != true) return;

      final metadata = <Map<String, dynamic>>[];
      for (var index = 0; index < picked.length; index++) {
        final file = picked[index];
        final extension = (file.extension ?? '').toLowerCase();
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > _maxBytes) {
          throw StateError('A selected file is empty or exceeds 25 MB.');
        }
        final mimeType = extension == 'pdf'
            ? 'application/pdf'
            : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
        final storagePath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}_${index}.$extension';
        await client.storage.from(_bucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
        uploadedPaths.add(storagePath);
        metadata.add({
          'title': picked.length == 1 ? title.text.trim() : '${title.text.trim()} · ${file.name}',
          'description': description.text.trim(),
          'collection_key': collectionKey!,
          'file_name': file.name,
          'storage_path': storagePath,
          'mime_type': mimeType,
          'file_size': bytes.length,
          'permission_confirmed': true,
          'review_status': 'pending',
          'is_published': false,
        });
      }
      await client.from('community_documents').insert(metadata);
      await _refresh();
      _notice('${metadata.length} document(s) submitted. They will appear after approval.');
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try { await client.storage.from(_bucket).remove(uploadedPaths); } catch (_) {}
      }
      _notice('Document upload failed. Check your connection and try again.');
    } finally {
      title.dispose();
      description.dispose();
      if (mounted) setState(() => _uploading = false);
    }
  }
  void _open(Map<String, dynamic> document) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CommunityDocumentReaderPage(document: document),
    ));
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<List<Map<String, dynamic>>>>(
        future: _library,
        builder: (context, snapshot) {
          final mine = snapshot.data == null ? <Map<String, dynamic>>[] : snapshot.data![1];
          final community = snapshot.data == null ? <Map<String, dynamic>>[] : snapshot.data![0];
          final mineIds = mine.map((document) => document['id']).toSet();
          final communityOnly = community
              .where((document) => !mineIds.contains(document['id']))
              .toList(growable: false);
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF142B45),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [
                        Icon(Icons.menu_book_rounded, color: Color(0xFFD6A84F), size: 22),
                        SizedBox(width: 9),
                        Text('BAKENYE COMMUNITY LIBRARY',
                          style: TextStyle(color: Color(0xFFD6A84F), fontWeight: FontWeight.w800, letterSpacing: 1.1, fontSize: 10)),
                      ]),
                      const SizedBox(height: 14),
                      const Text('Read. Share. Preserve.',
                        style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 7),
                      const Text('Discover community documents and contribute resources for others to read.',
                        style: TextStyle(color: Colors.white70, height: 1.45)),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: !widget.supabaseConfigured || _uploading ? null : _uploadDocument,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFD6A84F),
                            foregroundColor: const Color(0xFF142B45),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: _uploading
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.cloud_upload_outlined),
                          label: Text(_uploading ? 'Uploading…' : 'Contribute a document'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!widget.supabaseConfigured)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: _LibraryNotice(text: 'Connecting to the community library. Sign in to contribute documents.'),
                  ),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: _LibraryNotice(text: 'The library could not be loaded. Pull down to retry.'),
                  )
                else ...[
                  const SizedBox(height: 24),
                  const _LibraryHeading(title: 'My contributions', subtitle: 'Your uploads and their moderation status'),
                  const SizedBox(height: 10),
                  if (mine.isEmpty)
                    const _LibraryNotice(text: 'You have not uploaded any documents yet.')
                  else
                    for (final document in mine)
                      _CommunityDocumentCard(document: document, onTap: () => _open(document), showStatus: true),
                  const SizedBox(height: 24),
                  const _LibraryHeading(title: 'Community library', subtitle: 'Documents approved for everyone to read'),
                  const SizedBox(height: 10),
                  if (communityOnly.isEmpty)
                    const _LibraryNotice(text: 'No documents have been approved for publication yet. Contributed files will appear here after review.')
                  else
                    for (final document in communityOnly)
                      _CommunityDocumentCard(document: document, onTap: () => _open(document), showStatus: false),
                ],
              ],
            ),
          );
        },
      );
}

class _CommunityDocumentCard extends StatelessWidget {
  const _CommunityDocumentCard({
    required this.document,
    required this.onTap,
    required this.showStatus,
  });

  final Map<String, dynamic> document;
  final VoidCallback onTap;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final name = document['contributor_display_name']?.toString() ?? 'Bakenye member';
    final title = document['title']?.toString() ?? 'Community document';
    final description = document['description']?.toString() ?? '';
    final extension = document['mime_type'] == 'application/pdf' ? 'PDF' : 'WORD';
    final status = document['review_status']?.toString() ?? 'pending';
    final date = DateTime.tryParse(document['created_at']?.toString() ?? '');
    final statusLabel = status == 'approved' ? 'Approved' : status == 'rejected' ? 'Not approved' : 'Waiting approval';
    final statusColor = status == 'approved' ? Colors.green : status == 'rejected' ? Colors.redAccent : const Color(0xFFB7791F);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: status == 'rejected' ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: const Color(0xFFE8EDF3),
                  foregroundColor: const Color(0xFF142B45),
                  child: Text(name.trim().isEmpty ? 'B' : name.trim()[0].toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(
                      date == null ? 'Community contributor' : date.day.toString().padLeft(2, '0') + '/' + date.month.toString().padLeft(2, '0') + '/' + date.year.toString() + ' · Contributor',
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                )),
                if (showStatus) _DocumentStatus(label: statusLabel, color: statusColor),
              ]),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 48,
                  height: 54,
                  decoration: BoxDecoration(
                    color: extension == 'PDF' ? const Color(0xFFFFEFED) : const Color(0xFFEDF3FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    extension == 'PDF' ? Icons.picture_as_pdf_rounded : Icons.description_rounded,
                    color: extension == 'PDF' ? const Color(0xFFCC4438) : const Color(0xFF315DA8),
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(description, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.4)),
                    ],
                    const SizedBox(height: 6),
                    Text(extension + ' · ' + _formatBytes((document['file_size'] as num?)?.toInt() ?? 0),
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ],
                )),
                const Icon(Icons.menu_book_outlined),
              ]),
              if (showStatus && status == 'rejected' && (document['reviewer_note']?.toString().isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text('Review note: ' + document['reviewer_note'].toString(),
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ),
              if (!showStatus)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text('OPEN DOCUMENT  ›',
                      style: TextStyle(color: Color(0xFF142B45), fontWeight: FontWeight.w800, fontSize: 10, letterSpacing: .7)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentStatus extends StatelessWidget {
  const _DocumentStatus({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(30)),
    child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
  );
}

class _LibraryHeading extends StatelessWidget {
  const _LibraryHeading({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 3),
      Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
    ],
  );
}

class _LibraryNotice extends StatelessWidget {
  const _LibraryNotice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: const Color(0xFFFFF7E8), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF1E2C4))),
    child: Text(text, style: const TextStyle(color: Color(0xFF604B2B), height: 1.45)),
  );
}

class CommunityDocumentReaderPage extends StatefulWidget {
  const CommunityDocumentReaderPage({super.key, required this.document});
  final Map<String, dynamic> document;

  @override
  State<CommunityDocumentReaderPage> createState() => _CommunityDocumentReaderPageState();
}

class _CommunityDocumentReaderPageState extends State<CommunityDocumentReaderPage> {
  PdfController? _pdfController;
  PdfControllerPinch? _pdfPinchController;
  File? _temporaryPdf;
  String? _wordText;
  late final Future<void> _ready;

  bool get _isPdf => widget.document['mime_type'] == 'application/pdf';

  @override
  void initState() {
    super.initState();
    _ready = _prepareDocument();
  }

  Future<void> _prepareDocument() async {
    final bytes = await Supabase.instance.client.storage
        .from('community-documents')
        .download(widget.document['storage_path'] as String);
    if (_isPdf) {
      final temporaryDirectory = await getTemporaryDirectory();
      final id = widget.document['id'].toString().replaceAll('-', '');
      _temporaryPdf = File(temporaryDirectory.path + Platform.pathSeparator + 'bakenye_' + id + '.pdf');
      await _temporaryPdf!.writeAsBytes(bytes, flush: true);
      final pdf = PdfDocument.openFile(_temporaryPdf!.path);
      if (Platform.isWindows) {
        _pdfController = PdfController(document: pdf);
      } else {
        _pdfPinchController = PdfControllerPinch(document: pdf);
      }
    } else {
      _wordText = _extractDocxText(bytes);
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    _pdfPinchController?.dispose();
    final file = _temporaryPdf;
    if (file != null) unawaited(file.delete());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(documentTitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
    backgroundColor: _isPdf ? const Color(0xFF5E6670) : Theme.of(context).scaffoldBackgroundColor,
    body: FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const Center(child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('This document could not be opened. Check your connection and try again.', textAlign: TextAlign.center),
        ));
        if (_isPdf) {
          return Column(children: [
            _PdfPageToolbar(
              pageListenable: Platform.isWindows ? _pdfController!.pageListenable : _pdfPinchController!.pageListenable,
              pageCount: Platform.isWindows ? _pdfController!.pagesCount : _pdfPinchController!.pagesCount,
              onPrevious: () => Platform.isWindows
                  ? _pdfController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut)
                  : _pdfPinchController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut),
              onNext: () => Platform.isWindows
                  ? _pdfController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn)
                  : _pdfPinchController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn),
            ),
            Expanded(
              child: Platform.isWindows
                  ? PdfView(controller: _pdfController!, builders: PdfViewBuilders<DefaultBuilderOptions>(
                      options: const DefaultBuilderOptions(),
                      documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      errorBuilder: (_, error) => Center(child: Text('Could not open this PDF: $error', style: const TextStyle(color: Colors.white))),
                    ))
                  : PdfViewPinch(controller: _pdfPinchController!, builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
                      options: const DefaultBuilderOptions(),
                      documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      errorBuilder: (_, error) => Center(child: Text('Could not open this PDF: $error', style: const TextStyle(color: Colors.white))),
                    )),
            ),
          ]);
        }
        return ColoredBox(
          color: const Color(0xFFE9EDF2),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 40),
              color: Colors.white,
              child: SingleChildScrollView(
                child: SelectableText(_wordText ?? '',
                  style: const TextStyle(color: Color(0xFF202124), fontSize: 16, height: 1.65)),
              ),
            ),
          )),
        );
      },
    ),
  );

  String get documentTitle => widget.document['title']?.toString() ?? 'Community document';
}

class _PdfPageToolbar extends StatelessWidget {
  const _PdfPageToolbar({
    required this.pageListenable,
    required this.pageCount,
    required this.onPrevious,
    required this.onNext,
  });
  final ValueListenable<int> pageListenable;
  final int? pageCount;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFF142B45),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    child: ValueListenableBuilder<int>(
      valueListenable: pageListenable,
      builder: (context, page, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(tooltip: 'Previous page', onPressed: page <= 1 ? null : onPrevious,
            color: Colors.white, disabledColor: Colors.white30, icon: const Icon(Icons.chevron_left_rounded)),
          Text('$page / ' + (pageCount?.toString() ?? '…'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          IconButton(tooltip: 'Next page', onPressed: pageCount != null && page >= pageCount! ? null : onNext,
            color: Colors.white, disabledColor: Colors.white30, icon: const Icon(Icons.chevron_right_rounded)),
        ],
      ),
    ),
  );
}

String _extractDocxText(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final files = archive.files.where((file) => file.name == 'word/document.xml').toList();
  if (files.isEmpty) throw const FormatException('This Word file has no readable document body.');
  final xmlBytes = files.first.content as List<int>;
  final xml = XmlDocument.parse(utf8.decode(xmlBytes));
  final paragraphs = xml.findAllElements('w:p').map((paragraph) {
    return paragraph.findAllElements('w:t').map((node) => node.innerText).join();
  }).where((text) => text.isNotEmpty);
  return paragraphs.join('\n\n');
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return (bytes / 1024).toStringAsFixed(0) + ' KB';
  return (bytes / (1024 * 1024)).toStringAsFixed(1) + ' MB';
}
), '');
      String? collectionKey;
      var permissionConfirmed = false;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('Contribute ${picked.length} document(s)'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    maxLength: 180,
                    decoration: const InputDecoration(labelText: 'Collection title'),
                  ),
                  DropdownButtonFormField<String>(
                    value: collectionKey,
                    decoration: const InputDecoration(labelText: 'Choose archive collection'),
                    items: const [
                      DropdownMenuItem(value: 'documents', child: Text('Documents & references')),
                      DropdownMenuItem(value: 'history', child: Text('History & origins')),
                      DropdownMenuItem(value: 'traditions', child: Text('Traditions & practices')),
                      DropdownMenuItem(value: 'oral_history', child: Text('Oral histories')),
                      DropdownMenuItem(value: 'language', child: Text('Lukenye language')),
                      DropdownMenuItem(value: 'photographs', child: Text('Photographs & visual records')),
                      DropdownMenuItem(value: 'community_stories', child: Text('Community stories')),
                    ],
                    onChanged: (value) => setDialogState(() => collectionKey = value),
                  ),
                  TextField(
                    controller: description,
                    maxLength: 2000,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                      alignLabelWithHint: true,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(picked.map((file) => file.name).join('\n'),
                      style: Theme.of(context).textTheme.bodySmall),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: permissionConfirmed,
                    onChanged: (value) => setDialogState(
                      () => permissionConfirmed = value ?? false,
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'I have permission to share these documents and they contain no private information.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  const Text(
                    'Your contributor name is attached automatically from your Bakenye profile. All files remain private until approved.',
                    style: TextStyle(fontSize: 12, height: 1.4),
                  ),
                ],
              )),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: title.text.trim().length < 3 || collectionKey == null || !permissionConfirmed
                    ? null
                    : () => Navigator.pop(dialogContext, true),
                child: const Text('Submit for approval'),
              ),
            ],
          ),
        ),
      );
      if (accepted != true) return;

      final metadata = <Map<String, dynamic>>[];
      for (var index = 0; index < picked.length; index++) {
        final file = picked[index];
        final extension = (file.extension ?? '').toLowerCase();
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > _maxBytes) {
          throw StateError('A selected file is empty or exceeds 25 MB.');
        }
        final mimeType = extension == 'pdf'
            ? 'application/pdf'
            : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
        final storagePath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}_${index}.$extension';
        await client.storage.from(_bucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
        uploadedPaths.add(storagePath);
        metadata.add({
          'title': picked.length == 1 ? title.text.trim() : '${title.text.trim()} · ${file.name}',
          'description': description.text.trim(),
          'collection_key': collectionKey!,
          'file_name': file.name,
          'storage_path': storagePath,
          'mime_type': mimeType,
          'file_size': bytes.length,
          'permission_confirmed': true,
          'review_status': 'pending',
          'is_published': false,
        });
      }
      await client.from('community_documents').insert(metadata);
      await _refresh();
      _notice('${metadata.length} document(s) submitted. They will appear after approval.');
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try { await client.storage.from(_bucket).remove(uploadedPaths); } catch (_) {}
      }
      _notice('Document upload failed. Check your connection and try again.');
    } finally {
      title.dispose();
      description.dispose();
      if (mounted) setState(() => _uploading = false);
    }
  }
  void _open(Map<String, dynamic> document) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CommunityDocumentReaderPage(document: document),
    ));
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<List<Map<String, dynamic>>>>(
        future: _library,
        builder: (context, snapshot) {
          final mine = snapshot.data == null ? <Map<String, dynamic>>[] : snapshot.data![1];
          final community = snapshot.data == null ? <Map<String, dynamic>>[] : snapshot.data![0];
          final mineIds = mine.map((document) => document['id']).toSet();
          final communityOnly = community
              .where((document) => !mineIds.contains(document['id']))
              .toList(growable: false);
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF142B45),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [
                        Icon(Icons.menu_book_rounded, color: Color(0xFFD6A84F), size: 22),
                        SizedBox(width: 9),
                        Text('BAKENYE COMMUNITY LIBRARY',
                          style: TextStyle(color: Color(0xFFD6A84F), fontWeight: FontWeight.w800, letterSpacing: 1.1, fontSize: 10)),
                      ]),
                      const SizedBox(height: 14),
                      const Text('Read. Share. Preserve.',
                        style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 7),
                      const Text('Discover community documents and contribute resources for others to read.',
                        style: TextStyle(color: Colors.white70, height: 1.45)),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: !widget.supabaseConfigured || _uploading ? null : _uploadDocument,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFD6A84F),
                            foregroundColor: const Color(0xFF142B45),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: _uploading
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.cloud_upload_outlined),
                          label: Text(_uploading ? 'Uploading…' : 'Contribute a document'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!widget.supabaseConfigured)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: _LibraryNotice(text: 'Connecting to the community library. Sign in to contribute documents.'),
                  ),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: _LibraryNotice(text: 'The library could not be loaded. Pull down to retry.'),
                  )
                else ...[
                  const SizedBox(height: 24),
                  const _LibraryHeading(title: 'My contributions', subtitle: 'Your uploads and their moderation status'),
                  const SizedBox(height: 10),
                  if (mine.isEmpty)
                    const _LibraryNotice(text: 'You have not uploaded any documents yet.')
                  else
                    for (final document in mine)
                      _CommunityDocumentCard(document: document, onTap: () => _open(document), showStatus: true),
                  const SizedBox(height: 24),
                  const _LibraryHeading(title: 'Community library', subtitle: 'Documents approved for everyone to read'),
                  const SizedBox(height: 10),
                  if (communityOnly.isEmpty)
                    const _LibraryNotice(text: 'No documents have been approved for publication yet. Contributed files will appear here after review.')
                  else
                    for (final document in communityOnly)
                      _CommunityDocumentCard(document: document, onTap: () => _open(document), showStatus: false),
                ],
              ],
            ),
          );
        },
      );
}

class _CommunityDocumentCard extends StatelessWidget {
  const _CommunityDocumentCard({
    required this.document,
    required this.onTap,
    required this.showStatus,
  });

  final Map<String, dynamic> document;
  final VoidCallback onTap;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final name = document['contributor_display_name']?.toString() ?? 'Bakenye member';
    final title = document['title']?.toString() ?? 'Community document';
    final description = document['description']?.toString() ?? '';
    final extension = document['mime_type'] == 'application/pdf' ? 'PDF' : 'WORD';
    final status = document['review_status']?.toString() ?? 'pending';
    final date = DateTime.tryParse(document['created_at']?.toString() ?? '');
    final statusLabel = status == 'approved' ? 'Approved' : status == 'rejected' ? 'Not approved' : 'Waiting approval';
    final statusColor = status == 'approved' ? Colors.green : status == 'rejected' ? Colors.redAccent : const Color(0xFFB7791F);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: status == 'rejected' ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: const Color(0xFFE8EDF3),
                  foregroundColor: const Color(0xFF142B45),
                  child: Text(name.trim().isEmpty ? 'B' : name.trim()[0].toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(
                      date == null ? 'Community contributor' : date.day.toString().padLeft(2, '0') + '/' + date.month.toString().padLeft(2, '0') + '/' + date.year.toString() + ' · Contributor',
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                )),
                if (showStatus) _DocumentStatus(label: statusLabel, color: statusColor),
              ]),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 48,
                  height: 54,
                  decoration: BoxDecoration(
                    color: extension == 'PDF' ? const Color(0xFFFFEFED) : const Color(0xFFEDF3FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    extension == 'PDF' ? Icons.picture_as_pdf_rounded : Icons.description_rounded,
                    color: extension == 'PDF' ? const Color(0xFFCC4438) : const Color(0xFF315DA8),
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(description, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.4)),
                    ],
                    const SizedBox(height: 6),
                    Text(extension + ' · ' + _formatBytes((document['file_size'] as num?)?.toInt() ?? 0),
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ],
                )),
                const Icon(Icons.menu_book_outlined),
              ]),
              if (showStatus && status == 'rejected' && (document['reviewer_note']?.toString().isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text('Review note: ' + document['reviewer_note'].toString(),
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ),
              if (!showStatus)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text('OPEN DOCUMENT  ›',
                      style: TextStyle(color: Color(0xFF142B45), fontWeight: FontWeight.w800, fontSize: 10, letterSpacing: .7)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentStatus extends StatelessWidget {
  const _DocumentStatus({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(30)),
    child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
  );
}

class _LibraryHeading extends StatelessWidget {
  const _LibraryHeading({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 3),
      Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
    ],
  );
}

class _LibraryNotice extends StatelessWidget {
  const _LibraryNotice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: const Color(0xFFFFF7E8), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF1E2C4))),
    child: Text(text, style: const TextStyle(color: Color(0xFF604B2B), height: 1.45)),
  );
}

class CommunityDocumentReaderPage extends StatefulWidget {
  const CommunityDocumentReaderPage({super.key, required this.document});
  final Map<String, dynamic> document;

  @override
  State<CommunityDocumentReaderPage> createState() => _CommunityDocumentReaderPageState();
}

class _CommunityDocumentReaderPageState extends State<CommunityDocumentReaderPage> {
  PdfController? _pdfController;
  PdfControllerPinch? _pdfPinchController;
  File? _temporaryPdf;
  String? _wordText;
  late final Future<void> _ready;

  bool get _isPdf => widget.document['mime_type'] == 'application/pdf';

  @override
  void initState() {
    super.initState();
    _ready = _prepareDocument();
  }

  Future<void> _prepareDocument() async {
    final bytes = await Supabase.instance.client.storage
        .from('community-documents')
        .download(widget.document['storage_path'] as String);
    if (_isPdf) {
      final temporaryDirectory = await getTemporaryDirectory();
      final id = widget.document['id'].toString().replaceAll('-', '');
      _temporaryPdf = File(temporaryDirectory.path + Platform.pathSeparator + 'bakenye_' + id + '.pdf');
      await _temporaryPdf!.writeAsBytes(bytes, flush: true);
      final pdf = PdfDocument.openFile(_temporaryPdf!.path);
      if (Platform.isWindows) {
        _pdfController = PdfController(document: pdf);
      } else {
        _pdfPinchController = PdfControllerPinch(document: pdf);
      }
    } else {
      _wordText = _extractDocxText(bytes);
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    _pdfPinchController?.dispose();
    final file = _temporaryPdf;
    if (file != null) unawaited(file.delete());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(documentTitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
    backgroundColor: _isPdf ? const Color(0xFF5E6670) : Theme.of(context).scaffoldBackgroundColor,
    body: FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const Center(child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('This document could not be opened. Check your connection and try again.', textAlign: TextAlign.center),
        ));
        if (_isPdf) {
          return Column(children: [
            _PdfPageToolbar(
              pageListenable: Platform.isWindows ? _pdfController!.pageListenable : _pdfPinchController!.pageListenable,
              pageCount: Platform.isWindows ? _pdfController!.pagesCount : _pdfPinchController!.pagesCount,
              onPrevious: () => Platform.isWindows
                  ? _pdfController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut)
                  : _pdfPinchController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut),
              onNext: () => Platform.isWindows
                  ? _pdfController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn)
                  : _pdfPinchController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn),
            ),
            Expanded(
              child: Platform.isWindows
                  ? PdfView(controller: _pdfController!, builders: PdfViewBuilders<DefaultBuilderOptions>(
                      options: const DefaultBuilderOptions(),
                      documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      errorBuilder: (_, error) => Center(child: Text('Could not open this PDF: $error', style: const TextStyle(color: Colors.white))),
                    ))
                  : PdfViewPinch(controller: _pdfPinchController!, builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
                      options: const DefaultBuilderOptions(),
                      documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      errorBuilder: (_, error) => Center(child: Text('Could not open this PDF: $error', style: const TextStyle(color: Colors.white))),
                    )),
            ),
          ]);
        }
        return ColoredBox(
          color: const Color(0xFFE9EDF2),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 40),
              color: Colors.white,
              child: SingleChildScrollView(
                child: SelectableText(_wordText ?? '',
                  style: const TextStyle(color: Color(0xFF202124), fontSize: 16, height: 1.65)),
              ),
            ),
          )),
        );
      },
    ),
  );

  String get documentTitle => widget.document['title']?.toString() ?? 'Community document';
}

class _PdfPageToolbar extends StatelessWidget {
  const _PdfPageToolbar({
    required this.pageListenable,
    required this.pageCount,
    required this.onPrevious,
    required this.onNext,
  });
  final ValueListenable<int> pageListenable;
  final int? pageCount;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFF142B45),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    child: ValueListenableBuilder<int>(
      valueListenable: pageListenable,
      builder: (context, page, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(tooltip: 'Previous page', onPressed: page <= 1 ? null : onPrevious,
            color: Colors.white, disabledColor: Colors.white30, icon: const Icon(Icons.chevron_left_rounded)),
          Text('$page / ' + (pageCount?.toString() ?? '…'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          IconButton(tooltip: 'Next page', onPressed: pageCount != null && page >= pageCount! ? null : onNext,
            color: Colors.white, disabledColor: Colors.white30, icon: const Icon(Icons.chevron_right_rounded)),
        ],
      ),
    ),
  );
}

String _extractDocxText(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final files = archive.files.where((file) => file.name == 'word/document.xml').toList();
  if (files.isEmpty) throw const FormatException('This Word file has no readable document body.');
  final xmlBytes = files.first.content as List<int>;
  final xml = XmlDocument.parse(utf8.decode(xmlBytes));
  final paragraphs = xml.findAllElements('w:p').map((paragraph) {
    return paragraph.findAllElements('w:t').map((node) => node.innerText).join();
  }).where((text) => text.isNotEmpty);
  return paragraphs.join('\n\n');
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return (bytes / 1024).toStringAsFixed(0) + ' KB';
  return (bytes / (1024 * 1024)).toStringAsFixed(1) + ' MB';
}
), '');
      String? collectionKey;
      var permissionConfirmed = false;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('Contribute ${picked.length} document(s)'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    maxLength: 180,
                    decoration: const InputDecoration(labelText: 'Collection title'),
                  ),
                  DropdownButtonFormField<String>(
                    value: collectionKey,
                    decoration: const InputDecoration(labelText: 'Choose archive collection'),
                    items: const [
                      DropdownMenuItem(value: 'documents', child: Text('Documents & references')),
                      DropdownMenuItem(value: 'history', child: Text('History & origins')),
                      DropdownMenuItem(value: 'traditions', child: Text('Traditions & practices')),
                      DropdownMenuItem(value: 'oral_history', child: Text('Oral histories')),
                      DropdownMenuItem(value: 'language', child: Text('Lukenye language')),
                      DropdownMenuItem(value: 'photographs', child: Text('Photographs & visual records')),
                      DropdownMenuItem(value: 'community_stories', child: Text('Community stories')),
                    ],
                    onChanged: (value) => setDialogState(() => collectionKey = value),
                  ),
                  TextField(
                    controller: description,
                    maxLength: 2000,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                      alignLabelWithHint: true,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(picked.map((file) => file.name).join('\n'),
                      style: Theme.of(context).textTheme.bodySmall),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: permissionConfirmed,
                    onChanged: (value) => setDialogState(
                      () => permissionConfirmed = value ?? false,
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'I have permission to share these documents and they contain no private information.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  const Text(
                    'Your contributor name is attached automatically from your Bakenye profile. All files remain private until approved.',
                    style: TextStyle(fontSize: 12, height: 1.4),
                  ),
                ],
              )),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: title.text.trim().length < 3 || collectionKey == null || !permissionConfirmed
                    ? null
                    : () => Navigator.pop(dialogContext, true),
                child: const Text('Submit for approval'),
              ),
            ],
          ),
        ),
      );
      if (accepted != true) return;

      final metadata = <Map<String, dynamic>>[];
      for (var index = 0; index < picked.length; index++) {
        final file = picked[index];
        final extension = (file.extension ?? '').toLowerCase();
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > _maxBytes) {
          throw StateError('A selected file is empty or exceeds 25 MB.');
        }
        final mimeType = extension == 'pdf'
            ? 'application/pdf'
            : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
        final storagePath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}_${index}.$extension';
        await client.storage.from(_bucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
        uploadedPaths.add(storagePath);
        metadata.add({
          'title': picked.length == 1 ? title.text.trim() : '${title.text.trim()} · ${file.name}',
          'description': description.text.trim(),
          'collection_key': collectionKey!,
          'file_name': file.name,
          'storage_path': storagePath,
          'mime_type': mimeType,
          'file_size': bytes.length,
          'permission_confirmed': true,
          'review_status': 'pending',
          'is_published': false,
        });
      }
      await client.from('community_documents').insert(metadata);
      await _refresh();
      _notice('${metadata.length} document(s) submitted. They will appear after approval.');
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try { await client.storage.from(_bucket).remove(uploadedPaths); } catch (_) {}
      }
      _notice('Document upload failed. Check your connection and try again.');
    } finally {
      title.dispose();
      description.dispose();
      if (mounted) setState(() => _uploading = false);
    }
  }
  void _open(Map<String, dynamic> document) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CommunityDocumentReaderPage(document: document),
    ));
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<List<Map<String, dynamic>>>>(
        future: _library,
        builder: (context, snapshot) {
          final mine = snapshot.data == null ? <Map<String, dynamic>>[] : snapshot.data![1];
          final community = snapshot.data == null ? <Map<String, dynamic>>[] : snapshot.data![0];
          final mineIds = mine.map((document) => document['id']).toSet();
          final communityOnly = community
              .where((document) => !mineIds.contains(document['id']))
              .toList(growable: false);
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF142B45),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [
                        Icon(Icons.menu_book_rounded, color: Color(0xFFD6A84F), size: 22),
                        SizedBox(width: 9),
                        Text('BAKENYE COMMUNITY LIBRARY',
                          style: TextStyle(color: Color(0xFFD6A84F), fontWeight: FontWeight.w800, letterSpacing: 1.1, fontSize: 10)),
                      ]),
                      const SizedBox(height: 14),
                      const Text('Read. Share. Preserve.',
                        style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 7),
                      const Text('Discover community documents and contribute resources for others to read.',
                        style: TextStyle(color: Colors.white70, height: 1.45)),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: !widget.supabaseConfigured || _uploading ? null : _uploadDocument,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFD6A84F),
                            foregroundColor: const Color(0xFF142B45),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: _uploading
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.cloud_upload_outlined),
                          label: Text(_uploading ? 'Uploading…' : 'Contribute a document'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!widget.supabaseConfigured)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: _LibraryNotice(text: 'Connecting to the community library. Sign in to contribute documents.'),
                  ),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: _LibraryNotice(text: 'The library could not be loaded. Pull down to retry.'),
                  )
                else ...[
                  const SizedBox(height: 24),
                  const _LibraryHeading(title: 'My contributions', subtitle: 'Your uploads and their moderation status'),
                  const SizedBox(height: 10),
                  if (mine.isEmpty)
                    const _LibraryNotice(text: 'You have not uploaded any documents yet.')
                  else
                    for (final document in mine)
                      _CommunityDocumentCard(document: document, onTap: () => _open(document), showStatus: true),
                  const SizedBox(height: 24),
                  const _LibraryHeading(title: 'Community library', subtitle: 'Documents approved for everyone to read'),
                  const SizedBox(height: 10),
                  if (communityOnly.isEmpty)
                    const _LibraryNotice(text: 'No documents have been approved for publication yet. Contributed files will appear here after review.')
                  else
                    for (final document in communityOnly)
                      _CommunityDocumentCard(document: document, onTap: () => _open(document), showStatus: false),
                ],
              ],
            ),
          );
        },
      );
}

class _CommunityDocumentCard extends StatelessWidget {
  const _CommunityDocumentCard({
    required this.document,
    required this.onTap,
    required this.showStatus,
  });

  final Map<String, dynamic> document;
  final VoidCallback onTap;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final name = document['contributor_display_name']?.toString() ?? 'Bakenye member';
    final title = document['title']?.toString() ?? 'Community document';
    final description = document['description']?.toString() ?? '';
    final extension = document['mime_type'] == 'application/pdf' ? 'PDF' : 'WORD';
    final status = document['review_status']?.toString() ?? 'pending';
    final date = DateTime.tryParse(document['created_at']?.toString() ?? '');
    final statusLabel = status == 'approved' ? 'Approved' : status == 'rejected' ? 'Not approved' : 'Waiting approval';
    final statusColor = status == 'approved' ? Colors.green : status == 'rejected' ? Colors.redAccent : const Color(0xFFB7791F);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: status == 'rejected' ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: const Color(0xFFE8EDF3),
                  foregroundColor: const Color(0xFF142B45),
                  child: Text(name.trim().isEmpty ? 'B' : name.trim()[0].toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(
                      date == null ? 'Community contributor' : date.day.toString().padLeft(2, '0') + '/' + date.month.toString().padLeft(2, '0') + '/' + date.year.toString() + ' · Contributor',
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                )),
                if (showStatus) _DocumentStatus(label: statusLabel, color: statusColor),
              ]),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 48,
                  height: 54,
                  decoration: BoxDecoration(
                    color: extension == 'PDF' ? const Color(0xFFFFEFED) : const Color(0xFFEDF3FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    extension == 'PDF' ? Icons.picture_as_pdf_rounded : Icons.description_rounded,
                    color: extension == 'PDF' ? const Color(0xFFCC4438) : const Color(0xFF315DA8),
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(description, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.4)),
                    ],
                    const SizedBox(height: 6),
                    Text(extension + ' · ' + _formatBytes((document['file_size'] as num?)?.toInt() ?? 0),
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ],
                )),
                const Icon(Icons.menu_book_outlined),
              ]),
              if (showStatus && status == 'rejected' && (document['reviewer_note']?.toString().isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text('Review note: ' + document['reviewer_note'].toString(),
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ),
              if (!showStatus)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text('OPEN DOCUMENT  ›',
                      style: TextStyle(color: Color(0xFF142B45), fontWeight: FontWeight.w800, fontSize: 10, letterSpacing: .7)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentStatus extends StatelessWidget {
  const _DocumentStatus({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(30)),
    child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
  );
}

class _LibraryHeading extends StatelessWidget {
  const _LibraryHeading({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 3),
      Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
    ],
  );
}

class _LibraryNotice extends StatelessWidget {
  const _LibraryNotice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: const Color(0xFFFFF7E8), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF1E2C4))),
    child: Text(text, style: const TextStyle(color: Color(0xFF604B2B), height: 1.45)),
  );
}

class CommunityDocumentReaderPage extends StatefulWidget {
  const CommunityDocumentReaderPage({super.key, required this.document});
  final Map<String, dynamic> document;

  @override
  State<CommunityDocumentReaderPage> createState() => _CommunityDocumentReaderPageState();
}

class _CommunityDocumentReaderPageState extends State<CommunityDocumentReaderPage> {
  PdfController? _pdfController;
  PdfControllerPinch? _pdfPinchController;
  File? _temporaryPdf;
  String? _wordText;
  late final Future<void> _ready;

  bool get _isPdf => widget.document['mime_type'] == 'application/pdf';

  @override
  void initState() {
    super.initState();
    _ready = _prepareDocument();
  }

  Future<void> _prepareDocument() async {
    final bytes = await Supabase.instance.client.storage
        .from('community-documents')
        .download(widget.document['storage_path'] as String);
    if (_isPdf) {
      final temporaryDirectory = await getTemporaryDirectory();
      final id = widget.document['id'].toString().replaceAll('-', '');
      _temporaryPdf = File(temporaryDirectory.path + Platform.pathSeparator + 'bakenye_' + id + '.pdf');
      await _temporaryPdf!.writeAsBytes(bytes, flush: true);
      final pdf = PdfDocument.openFile(_temporaryPdf!.path);
      if (Platform.isWindows) {
        _pdfController = PdfController(document: pdf);
      } else {
        _pdfPinchController = PdfControllerPinch(document: pdf);
      }
    } else {
      _wordText = _extractDocxText(bytes);
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    _pdfPinchController?.dispose();
    final file = _temporaryPdf;
    if (file != null) unawaited(file.delete());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(documentTitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
    backgroundColor: _isPdf ? const Color(0xFF5E6670) : Theme.of(context).scaffoldBackgroundColor,
    body: FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const Center(child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('This document could not be opened. Check your connection and try again.', textAlign: TextAlign.center),
        ));
        if (_isPdf) {
          return Column(children: [
            _PdfPageToolbar(
              pageListenable: Platform.isWindows ? _pdfController!.pageListenable : _pdfPinchController!.pageListenable,
              pageCount: Platform.isWindows ? _pdfController!.pagesCount : _pdfPinchController!.pagesCount,
              onPrevious: () => Platform.isWindows
                  ? _pdfController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut)
                  : _pdfPinchController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut),
              onNext: () => Platform.isWindows
                  ? _pdfController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn)
                  : _pdfPinchController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn),
            ),
            Expanded(
              child: Platform.isWindows
                  ? PdfView(controller: _pdfController!, builders: PdfViewBuilders<DefaultBuilderOptions>(
                      options: const DefaultBuilderOptions(),
                      documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      errorBuilder: (_, error) => Center(child: Text('Could not open this PDF: $error', style: const TextStyle(color: Colors.white))),
                    ))
                  : PdfViewPinch(controller: _pdfPinchController!, builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
                      options: const DefaultBuilderOptions(),
                      documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      errorBuilder: (_, error) => Center(child: Text('Could not open this PDF: $error', style: const TextStyle(color: Colors.white))),
                    )),
            ),
          ]);
        }
        return ColoredBox(
          color: const Color(0xFFE9EDF2),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 40),
              color: Colors.white,
              child: SingleChildScrollView(
                child: SelectableText(_wordText ?? '',
                  style: const TextStyle(color: Color(0xFF202124), fontSize: 16, height: 1.65)),
              ),
            ),
          )),
        );
      },
    ),
  );

  String get documentTitle => widget.document['title']?.toString() ?? 'Community document';
}

class _PdfPageToolbar extends StatelessWidget {
  const _PdfPageToolbar({
    required this.pageListenable,
    required this.pageCount,
    required this.onPrevious,
    required this.onNext,
  });
  final ValueListenable<int> pageListenable;
  final int? pageCount;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFF142B45),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    child: ValueListenableBuilder<int>(
      valueListenable: pageListenable,
      builder: (context, page, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(tooltip: 'Previous page', onPressed: page <= 1 ? null : onPrevious,
            color: Colors.white, disabledColor: Colors.white30, icon: const Icon(Icons.chevron_left_rounded)),
          Text('$page / ' + (pageCount?.toString() ?? '…'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          IconButton(tooltip: 'Next page', onPressed: pageCount != null && page >= pageCount! ? null : onNext,
            color: Colors.white, disabledColor: Colors.white30, icon: const Icon(Icons.chevron_right_rounded)),
        ],
      ),
    ),
  );
}

String _extractDocxText(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final files = archive.files.where((file) => file.name == 'word/document.xml').toList();
  if (files.isEmpty) throw const FormatException('This Word file has no readable document body.');
  final xmlBytes = files.first.content as List<int>;
  final xml = XmlDocument.parse(utf8.decode(xmlBytes));
  final paragraphs = xml.findAllElements('w:p').map((paragraph) {
    return paragraph.findAllElements('w:t').map((node) => node.innerText).join();
  }).where((text) => text.isNotEmpty);
  return paragraphs.join('\n\n');
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return (bytes / 1024).toStringAsFixed(0) + ' KB';
  return (bytes / (1024 * 1024)).toStringAsFixed(1) + ' MB';
}
), '');
      String? collectionKey;
      var permissionConfirmed = false;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('Contribute ${picked.length} document(s)'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    maxLength: 180,
                    decoration: const InputDecoration(labelText: 'Collection title'),
                  ),
                  DropdownButtonFormField<String>(
                    value: collectionKey,
                    decoration: const InputDecoration(labelText: 'Choose archive collection'),
                    items: const [
                      DropdownMenuItem(value: 'documents', child: Text('Documents & references')),
                      DropdownMenuItem(value: 'history', child: Text('History & origins')),
                      DropdownMenuItem(value: 'traditions', child: Text('Traditions & practices')),
                      DropdownMenuItem(value: 'oral_history', child: Text('Oral histories')),
                      DropdownMenuItem(value: 'language', child: Text('Lukenye language')),
                      DropdownMenuItem(value: 'photographs', child: Text('Photographs & visual records')),
                      DropdownMenuItem(value: 'community_stories', child: Text('Community stories')),
                    ],
                    onChanged: (value) => setDialogState(() => collectionKey = value),
                  ),
                  TextField(
                    controller: description,
                    maxLength: 2000,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                      alignLabelWithHint: true,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(picked.map((file) => file.name).join('\n'),
                      style: Theme.of(context).textTheme.bodySmall),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: permissionConfirmed,
                    onChanged: (value) => setDialogState(
                      () => permissionConfirmed = value ?? false,
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'I have permission to share these documents and they contain no private information.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  const Text(
                    'Your contributor name is attached automatically from your Bakenye profile. All files remain private until approved.',
                    style: TextStyle(fontSize: 12, height: 1.4),
                  ),
                ],
              )),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: title.text.trim().length < 3 || collectionKey == null || !permissionConfirmed
                    ? null
                    : () => Navigator.pop(dialogContext, true),
                child: const Text('Submit for approval'),
              ),
            ],
          ),
        ),
      );
      if (accepted != true) return;

      final metadata = <Map<String, dynamic>>[];
      for (var index = 0; index < picked.length; index++) {
        final file = picked[index];
        final extension = (file.extension ?? '').toLowerCase();
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length > _maxBytes) {
          throw StateError('A selected file is empty or exceeds 25 MB.');
        }
        final mimeType = extension == 'pdf'
            ? 'application/pdf'
            : 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
        final storagePath = '${user.id}/${DateTime.now().microsecondsSinceEpoch}_${index}.$extension';
        await client.storage.from(_bucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
        uploadedPaths.add(storagePath);
        metadata.add({
          'title': picked.length == 1 ? title.text.trim() : '${title.text.trim()} · ${file.name}',
          'description': description.text.trim(),
          'collection_key': collectionKey!,
          'file_name': file.name,
          'storage_path': storagePath,
          'mime_type': mimeType,
          'file_size': bytes.length,
          'permission_confirmed': true,
          'review_status': 'pending',
          'is_published': false,
        });
      }
      await client.from('community_documents').insert(metadata);
      await _refresh();
      _notice('${metadata.length} document(s) submitted. They will appear after approval.');
    } catch (_) {
      if (uploadedPaths.isNotEmpty) {
        try { await client.storage.from(_bucket).remove(uploadedPaths); } catch (_) {}
      }
      _notice('Document upload failed. Check your connection and try again.');
    } finally {
      title.dispose();
      description.dispose();
      if (mounted) setState(() => _uploading = false);
    }
  }
  void _open(Map<String, dynamic> document) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CommunityDocumentReaderPage(document: document),
    ));
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<List<Map<String, dynamic>>>>(
        future: _library,
        builder: (context, snapshot) {
          final mine = snapshot.data == null ? <Map<String, dynamic>>[] : snapshot.data![1];
          final community = snapshot.data == null ? <Map<String, dynamic>>[] : snapshot.data![0];
          final mineIds = mine.map((document) => document['id']).toSet();
          final communityOnly = community
              .where((document) => !mineIds.contains(document['id']))
              .toList(growable: false);
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF142B45),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [
                        Icon(Icons.menu_book_rounded, color: Color(0xFFD6A84F), size: 22),
                        SizedBox(width: 9),
                        Text('BAKENYE COMMUNITY LIBRARY',
                          style: TextStyle(color: Color(0xFFD6A84F), fontWeight: FontWeight.w800, letterSpacing: 1.1, fontSize: 10)),
                      ]),
                      const SizedBox(height: 14),
                      const Text('Read. Share. Preserve.',
                        style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 7),
                      const Text('Discover community documents and contribute resources for others to read.',
                        style: TextStyle(color: Colors.white70, height: 1.45)),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: !widget.supabaseConfigured || _uploading ? null : _uploadDocument,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFD6A84F),
                            foregroundColor: const Color(0xFF142B45),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: _uploading
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.cloud_upload_outlined),
                          label: Text(_uploading ? 'Uploading…' : 'Contribute a document'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!widget.supabaseConfigured)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: _LibraryNotice(text: 'Connecting to the community library. Sign in to contribute documents.'),
                  ),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: _LibraryNotice(text: 'The library could not be loaded. Pull down to retry.'),
                  )
                else ...[
                  const SizedBox(height: 24),
                  const _LibraryHeading(title: 'My contributions', subtitle: 'Your uploads and their moderation status'),
                  const SizedBox(height: 10),
                  if (mine.isEmpty)
                    const _LibraryNotice(text: 'You have not uploaded any documents yet.')
                  else
                    for (final document in mine)
                      _CommunityDocumentCard(document: document, onTap: () => _open(document), showStatus: true),
                  const SizedBox(height: 24),
                  const _LibraryHeading(title: 'Community library', subtitle: 'Documents approved for everyone to read'),
                  const SizedBox(height: 10),
                  if (communityOnly.isEmpty)
                    const _LibraryNotice(text: 'No documents have been approved for publication yet. Contributed files will appear here after review.')
                  else
                    for (final document in communityOnly)
                      _CommunityDocumentCard(document: document, onTap: () => _open(document), showStatus: false),
                ],
              ],
            ),
          );
        },
      );
}

class _CommunityDocumentCard extends StatelessWidget {
  const _CommunityDocumentCard({
    required this.document,
    required this.onTap,
    required this.showStatus,
  });

  final Map<String, dynamic> document;
  final VoidCallback onTap;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final name = document['contributor_display_name']?.toString() ?? 'Bakenye member';
    final title = document['title']?.toString() ?? 'Community document';
    final description = document['description']?.toString() ?? '';
    final extension = document['mime_type'] == 'application/pdf' ? 'PDF' : 'WORD';
    final status = document['review_status']?.toString() ?? 'pending';
    final date = DateTime.tryParse(document['created_at']?.toString() ?? '');
    final statusLabel = status == 'approved' ? 'Approved' : status == 'rejected' ? 'Not approved' : 'Waiting approval';
    final statusColor = status == 'approved' ? Colors.green : status == 'rejected' ? Colors.redAccent : const Color(0xFFB7791F);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: status == 'rejected' ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: const Color(0xFFE8EDF3),
                  foregroundColor: const Color(0xFF142B45),
                  child: Text(name.trim().isEmpty ? 'B' : name.trim()[0].toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(
                      date == null ? 'Community contributor' : date.day.toString().padLeft(2, '0') + '/' + date.month.toString().padLeft(2, '0') + '/' + date.year.toString() + ' · Contributor',
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                )),
                if (showStatus) _DocumentStatus(label: statusLabel, color: statusColor),
              ]),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 48,
                  height: 54,
                  decoration: BoxDecoration(
                    color: extension == 'PDF' ? const Color(0xFFFFEFED) : const Color(0xFFEDF3FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    extension == 'PDF' ? Icons.picture_as_pdf_rounded : Icons.description_rounded,
                    color: extension == 'PDF' ? const Color(0xFFCC4438) : const Color(0xFF315DA8),
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(description, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.4)),
                    ],
                    const SizedBox(height: 6),
                    Text(extension + ' · ' + _formatBytes((document['file_size'] as num?)?.toInt() ?? 0),
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ],
                )),
                const Icon(Icons.menu_book_outlined),
              ]),
              if (showStatus && status == 'rejected' && (document['reviewer_note']?.toString().isNotEmpty ?? false))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text('Review note: ' + document['reviewer_note'].toString(),
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ),
              if (!showStatus)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text('OPEN DOCUMENT  ›',
                      style: TextStyle(color: Color(0xFF142B45), fontWeight: FontWeight.w800, fontSize: 10, letterSpacing: .7)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentStatus extends StatelessWidget {
  const _DocumentStatus({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(30)),
    child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
  );
}

class _LibraryHeading extends StatelessWidget {
  const _LibraryHeading({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 3),
      Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
    ],
  );
}

class _LibraryNotice extends StatelessWidget {
  const _LibraryNotice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: const Color(0xFFFFF7E8), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFF1E2C4))),
    child: Text(text, style: const TextStyle(color: Color(0xFF604B2B), height: 1.45)),
  );
}

class CommunityDocumentReaderPage extends StatefulWidget {
  const CommunityDocumentReaderPage({super.key, required this.document});
  final Map<String, dynamic> document;

  @override
  State<CommunityDocumentReaderPage> createState() => _CommunityDocumentReaderPageState();
}

class _CommunityDocumentReaderPageState extends State<CommunityDocumentReaderPage> {
  PdfController? _pdfController;
  PdfControllerPinch? _pdfPinchController;
  File? _temporaryPdf;
  String? _wordText;
  late final Future<void> _ready;

  bool get _isPdf => widget.document['mime_type'] == 'application/pdf';

  @override
  void initState() {
    super.initState();
    _ready = _prepareDocument();
  }

  Future<void> _prepareDocument() async {
    final bytes = await Supabase.instance.client.storage
        .from('community-documents')
        .download(widget.document['storage_path'] as String);
    if (_isPdf) {
      final temporaryDirectory = await getTemporaryDirectory();
      final id = widget.document['id'].toString().replaceAll('-', '');
      _temporaryPdf = File(temporaryDirectory.path + Platform.pathSeparator + 'bakenye_' + id + '.pdf');
      await _temporaryPdf!.writeAsBytes(bytes, flush: true);
      final pdf = PdfDocument.openFile(_temporaryPdf!.path);
      if (Platform.isWindows) {
        _pdfController = PdfController(document: pdf);
      } else {
        _pdfPinchController = PdfControllerPinch(document: pdf);
      }
    } else {
      _wordText = _extractDocxText(bytes);
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    _pdfPinchController?.dispose();
    final file = _temporaryPdf;
    if (file != null) unawaited(file.delete());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(documentTitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
    backgroundColor: _isPdf ? const Color(0xFF5E6670) : Theme.of(context).scaffoldBackgroundColor,
    body: FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const Center(child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('This document could not be opened. Check your connection and try again.', textAlign: TextAlign.center),
        ));
        if (_isPdf) {
          return Column(children: [
            _PdfPageToolbar(
              pageListenable: Platform.isWindows ? _pdfController!.pageListenable : _pdfPinchController!.pageListenable,
              pageCount: Platform.isWindows ? _pdfController!.pagesCount : _pdfPinchController!.pagesCount,
              onPrevious: () => Platform.isWindows
                  ? _pdfController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut)
                  : _pdfPinchController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut),
              onNext: () => Platform.isWindows
                  ? _pdfController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn)
                  : _pdfPinchController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn),
            ),
            Expanded(
              child: Platform.isWindows
                  ? PdfView(controller: _pdfController!, builders: PdfViewBuilders<DefaultBuilderOptions>(
                      options: const DefaultBuilderOptions(),
                      documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      errorBuilder: (_, error) => Center(child: Text('Could not open this PDF: $error', style: const TextStyle(color: Colors.white))),
                    ))
                  : PdfViewPinch(controller: _pdfPinchController!, builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
                      options: const DefaultBuilderOptions(),
                      documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                      errorBuilder: (_, error) => Center(child: Text('Could not open this PDF: $error', style: const TextStyle(color: Colors.white))),
                    )),
            ),
          ]);
        }
        return ColoredBox(
          color: const Color(0xFFE9EDF2),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.fromLTRB(32, 28, 32, 40),
              color: Colors.white,
              child: SingleChildScrollView(
                child: SelectableText(_wordText ?? '',
                  style: const TextStyle(color: Color(0xFF202124), fontSize: 16, height: 1.65)),
              ),
            ),
          )),
        );
      },
    ),
  );

  String get documentTitle => widget.document['title']?.toString() ?? 'Community document';
}

class _PdfPageToolbar extends StatelessWidget {
  const _PdfPageToolbar({
    required this.pageListenable,
    required this.pageCount,
    required this.onPrevious,
    required this.onNext,
  });
  final ValueListenable<int> pageListenable;
  final int? pageCount;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFF142B45),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    child: ValueListenableBuilder<int>(
      valueListenable: pageListenable,
      builder: (context, page, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(tooltip: 'Previous page', onPressed: page <= 1 ? null : onPrevious,
            color: Colors.white, disabledColor: Colors.white30, icon: const Icon(Icons.chevron_left_rounded)),
          Text('$page / ' + (pageCount?.toString() ?? '…'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          IconButton(tooltip: 'Next page', onPressed: pageCount != null && page >= pageCount! ? null : onNext,
            color: Colors.white, disabledColor: Colors.white30, icon: const Icon(Icons.chevron_right_rounded)),
        ],
      ),
    ),
  );
}

String _extractDocxText(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final files = archive.files.where((file) => file.name == 'word/document.xml').toList();
  if (files.isEmpty) throw const FormatException('This Word file has no readable document body.');
  final xmlBytes = files.first.content as List<int>;
  final xml = XmlDocument.parse(utf8.decode(xmlBytes));
  final paragraphs = xml.findAllElements('w:p').map((paragraph) {
    return paragraph.findAllElements('w:t').map((node) => node.innerText).join();
  }).where((text) => text.isNotEmpty);
  return paragraphs.join('\n\n');
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return (bytes / 1024).toStringAsFixed(0) + ' KB';
  return (bytes / (1024 * 1024)).toStringAsFixed(1) + ' MB';
}
