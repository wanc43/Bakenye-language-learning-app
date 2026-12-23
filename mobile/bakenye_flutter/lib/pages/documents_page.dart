import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:xml/xml.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key});
  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  static const _storageKey = 'bakenye.local_documents.v1';
  static const _maxFileBytes = 60 * 1024 * 1024;
  final _searchController = TextEditingController();
  List<_LocalDocument> _documents = [];
  bool _loading = true;
  bool _importing = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadDocuments();
    _searchController.addListener(() {
      if (mounted) setState(() => _query = _searchController.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<Directory> _documentsDirectory() async {
    final root = await getApplicationDocumentsDirectory();
    final directory = Directory('${root.path}${Platform.pathSeparator}BakenyeDocuments');
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  Future<void> _loadDocuments() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_storageKey);
      final decoded = raw == null ? <dynamic>[] : jsonDecode(raw) as List<dynamic>;
      final records = decoded.whereType<Map<String, dynamic>>()
          .map(_LocalDocument.fromJson).toList()
        ..removeWhere((document) => !File(document.path).existsSync());
      if (!mounted) return;
      setState(() {
        _documents = records..sort((a, b) => b.addedAt.compareTo(a.addedAt));
        _loading = false;
      });
      await _saveDocuments();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveDocuments() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_storageKey,
        jsonEncode(_documents.map((document) => document.toJson()).toList()));
  }

  Future<void> _importDocument() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'docx'],
      );
      if (result.isEmpty) return;
      final directory = await _documentsDirectory();
      var imported = 0;
      for (final picked in result) {
        final extension = (picked.extension ?? '').toLowerCase();
        if (!['pdf', 'docx'].contains(extension)) continue;
        final pickedSize = picked.lengthSync() ?? await picked.length();
        if (pickedSize > _maxFileBytes) {
          _notice('${picked.name} is larger than the 60 MB limit.');
          continue;
        }
        Uint8List bytes;
        try {
          bytes = await picked.readAsBytes();
        } catch (_) {
          _notice('Could not read ${picked.name}. Try selecting it again.');
          continue;
        }
        final originalName = picked.name.split(RegExp(r'[/\\]')).last;
        final storedName = '${DateTime.now().microsecondsSinceEpoch}_$originalName';
        final destination = File('${directory.path}${Platform.pathSeparator}$storedName');
        await destination.writeAsBytes(bytes, flush: true);
        _documents.insert(0, _LocalDocument(
          name: originalName,
          path: destination.path,
          extension: extension,
          size: bytes.length,
          addedAt: DateTime.now(),
        ));
        imported++;
      }
      await _saveDocuments();
      if (mounted) setState(() {});
      if (imported > 0) _notice('$imported document${imported == 1 ? '' : 's'} added.');
    } catch (error) {
      _notice('Import failed: $error');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _deleteDocument(_LocalDocument document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove document?'),
        content: Text('"${document.name}" will be removed from this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final file = File(document.path);
      if (await file.exists()) await file.delete();
      _documents.removeWhere((item) => item.path == document.path);
      await _saveDocuments();
      if (mounted) setState(() {});
    } catch (error) {
      _notice('Could not remove this document: $error');
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final visible = _documents.where((document) => document.name.toLowerCase().contains(_query)).toList();
    return Scaffold(
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                  sliver: SliverToBoxAdapter(
                    child: Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(color: const Color(0xFF142B45), borderRadius: BorderRadius.circular(24)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Row(children: [
                          Icon(Icons.folder_copy_rounded, color: Color(0xFFD6A84F), size: 22),
                          SizedBox(width: 9),
                          Text('BAKENYE DOCUMENTS', style: TextStyle(color: Color(0xFFD6A84F), fontWeight: FontWeight.w800, letterSpacing: 1.2, fontSize: 11)),
                        ]),
                        const SizedBox(height: 14),
                        const Text('Your reading space.', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 7),
                        const Text('Keep your PDFs and Word documents together, ready to read.', style: TextStyle(color: Colors.white70, height: 1.45)),
                        const SizedBox(height: 18),
                        SizedBox(width: double.infinity, child: FilledButton.icon(
                          onPressed: _importing ? null : _importDocument,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD6A84F), foregroundColor: const Color(0xFF142B45), padding: const EdgeInsets.symmetric(vertical: 14)),
                          icon: _importing ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_rounded),
                          label: Text(_importing ? 'Importing…' : 'Import documents'),
                        )),
                      ]),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  sliver: SliverToBoxAdapter(child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search your documents',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isEmpty ? null : IconButton(onPressed: _searchController.clear, icon: const Icon(Icons.close_rounded)),
                      filled: true,
                      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    ),
                  )),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  sliver: SliverToBoxAdapter(child: Row(children: [
                    Text('My library', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: colors.primary)),
                    const Spacer(),
                    Text('${_documents.length} files', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                  ])),
                ),
                if (visible.isEmpty)
                  SliverFillRemaining(hasScrollBody: false, child: _EmptyLibrary(searching: _query.isNotEmpty, onImport: _importDocument))
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                    sliver: SliverList.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final document = visible[index];
                        return _DocumentTile(
                          document: document,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _DocumentReaderPage(document: document))),
                          onDelete: () => _deleteDocument(document),
                        );
                      },
                    ),
                  ),
              ]),
      ),
    );
  }
}

class _DocumentReaderPage extends StatefulWidget {
  const _DocumentReaderPage({required this.document});
  final _LocalDocument document;
  @override
  State<_DocumentReaderPage> createState() => _DocumentReaderPageState();
}

class _DocumentReaderPageState extends State<_DocumentReaderPage> {
  PdfController? _pdfController;
  PdfControllerPinch? _pdfPinchController;
  late final Future<String> _wordText;

  @override
  void initState() {
    super.initState();
    if (widget.document.extension == 'pdf') {
      final document = PdfDocument.openFile(widget.document.path);
      if (Platform.isWindows) {
        _pdfController = PdfController(document: document);
      } else {
        _pdfPinchController = PdfControllerPinch(document: document);
      }
    } else {
      _wordText = File(widget.document.path).readAsBytes().then(_extractDocxText);
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    _pdfPinchController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPdf = widget.document.extension == 'pdf';
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.document.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Padding(padding: const EdgeInsets.only(right: 12), child: Center(child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: isPdf ? const Color(0xFFFFE9E7) : const Color(0xFFE8F0FF), borderRadius: BorderRadius.circular(20)),
            child: Text(isPdf ? 'PDF' : 'WORD', style: TextStyle(color: isPdf ? const Color(0xFFB42318) : const Color(0xFF2456A6), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .6)),
          ))),
        ],
      ),
      backgroundColor: isPdf ? const Color(0xFF5E6670) : Theme.of(context).scaffoldBackgroundColor,
      body: isPdf
          ? Column(
              children: [
                _PdfPageToolbar(
                  pageListenable: Platform.isWindows
                      ? _pdfController!.pageListenable
                      : _pdfPinchController!.pageListenable,
                  pageCount: Platform.isWindows
                      ? _pdfController!.pagesCount
                      : _pdfPinchController!.pagesCount,
                  onPrevious: () => Platform.isWindows
                      ? _pdfController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut)
                      : _pdfPinchController!.previousPage(duration: const Duration(milliseconds: 180), curve: Curves.easeOut),
                  onNext: () => Platform.isWindows
                      ? _pdfController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn)
                      : _pdfPinchController!.nextPage(duration: const Duration(milliseconds: 180), curve: Curves.easeIn),
                ),
                Expanded(
                  child: Platform.isWindows
                      ? PdfView(
                          controller: _pdfController!,
                          scrollDirection: Axis.vertical,
                          builders: PdfViewBuilders<DefaultBuilderOptions>(
                            options: const DefaultBuilderOptions(),
                            documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                            pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                            errorBuilder: (_, error) => Center(child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text('Could not open this PDF.\\n$error', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                            )),
                          ),
                        )
                      : PdfViewPinch(
                          controller: _pdfPinchController!,
                          builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
                            options: const DefaultBuilderOptions(),
                            documentLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                            pageLoaderBuilder: (_) => const Center(child: CircularProgressIndicator()),
                            errorBuilder: (_, error) => Center(child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text('Could not open this PDF.\\n$error', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                            )),
                          ),
                        ),
                ),
              ],
            )
          : FutureBuilder<String>(
              future: _wordText,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                if (snapshot.hasError || !snapshot.hasData) return const Center(child: Text('Could not read this Word document.'));
                return ColoredBox(
                  color: const Color(0xFFE9EDF2),
                  child: Center(child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.all(12),
                      padding: const EdgeInsets.fromLTRB(32, 28, 32, 40),
                      color: Colors.white,
                      child: SelectableText(
                        snapshot.data!,
                        style: const TextStyle(color: Color(0xFF202124), fontSize: 16, height: 1.65),
                      ),
                    ),
                  )),
                );
              },
            ),
    );
  }
}



Future<String> _extractDocxText(Uint8List bytes) async {
  final archive = ZipDecoder().decodeBytes(bytes);
  final documentFiles = archive.files.where((file) => file.name == 'word/document.xml').toList();
  if (documentFiles.isEmpty) {
    throw const FormatException('This Word file does not contain a readable document body.');
  }
  final xmlBytes = documentFiles.first.content;
  if (xmlBytes is! List<int>) {
    throw const FormatException('The Word document body is invalid.');
  }
  final xml = XmlDocument.parse(utf8.decode(xmlBytes));
  final paragraphs = xml.findAllElements('w:p').map((paragraph) {
    return paragraph.findAllElements('w:t').map((node) => node.innerText).join();
  }).where((text) => text.isNotEmpty);
  return paragraphs.join('\\n\\n');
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
              IconButton(
                tooltip: 'Previous page',
                onPressed: page <= 1 ? null : onPrevious,
                color: Colors.white,
                disabledColor: Colors.white30,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Text(
                '$page / ${pageCount ?? '…'}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              IconButton(
                tooltip: 'Next page',
                onPressed: pageCount != null && page >= pageCount! ? null : onNext,
                color: Colors.white,
                disabledColor: Colors.white30,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
      );
}

class _DocumentTile extends StatelessWidget {
  const _DocumentTile({required this.document, required this.onTap, required this.onDelete});
  final _LocalDocument document;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isPdf = document.extension == 'pdf';
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        leading: Container(
          width: 48, height: 52,
          decoration: BoxDecoration(color: isPdf ? const Color(0xFFFFF0EE) : const Color(0xFFEDF3FF), borderRadius: BorderRadius.circular(13)),
          child: Icon(isPdf ? Icons.picture_as_pdf_rounded : Icons.description_rounded, color: isPdf ? const Color(0xFFCC4438) : const Color(0xFF315DA8), size: 27),
        ),
        title: Text(document.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Padding(padding: const EdgeInsets.only(top: 5), child: Text(
          '${isPdf ? 'PDF document' : 'Word document'}  •  ${_formatBytes(document.size)}  •  ${_formatDate(document.addedAt)}',
          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
        )),
        trailing: PopupMenuButton<String>(
          tooltip: 'Document actions',
          onSelected: (value) { if (value == 'open') onTap(); if (value == 'remove') onDelete(); },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'open', child: ListTile(leading: Icon(Icons.open_in_new_rounded), title: Text('Open'))),
            PopupMenuItem(value: 'remove', child: ListTile(leading: Icon(Icons.delete_outline_rounded), title: Text('Remove'))),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.searching, required this.onImport});
  final bool searching;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) => Center(child: Padding(
    padding: const EdgeInsets.all(28),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 76, height: 76, decoration: BoxDecoration(color: const Color(0xFFECEFF3), borderRadius: BorderRadius.circular(24)), child: const Icon(Icons.folder_open_rounded, size: 38, color: Color(0xFF142B45))),
      const SizedBox(height: 18),
      Text(searching ? 'No matching files' : 'Your library is empty', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 7),
      Text(searching ? 'Try another search term.' : 'Import a PDF or Word document to start building your reading library.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.45)),
      if (!searching) ...[
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: onImport, icon: const Icon(Icons.add_rounded), label: const Text('Import a file')),
      ],
    ]),
  ));
}

class _LocalDocument {
  const _LocalDocument({required this.name, required this.path, required this.extension, required this.size, required this.addedAt});
  final String name;
  final String path;
  final String extension;
  final int size;
  final DateTime addedAt;

  Map<String, Object> toJson() => {'name': name, 'path': path, 'extension': extension, 'size': size, 'addedAt': addedAt.toIso8601String()};

  factory _LocalDocument.fromJson(Map<String, dynamic> json) => _LocalDocument(
    name: json['name'] as String,
    path: json['path'] as String,
    extension: json['extension'] as String,
    size: json['size'] as int,
    addedAt: DateTime.parse(json['addedAt'] as String),
  );
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
}
