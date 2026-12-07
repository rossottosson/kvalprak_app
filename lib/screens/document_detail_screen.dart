// lib/screens/document_detail_screen.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:kvalprak_app/providers/document_provider.dart';
import 'package:kvalprak_app/models/document_models.dart';
import 'package:kvalprak_app/services/auth_service.dart';
import 'package:kvalprak_app/login_screen.dart';
import 'package:kvalprak_app/services/exceptions.dart';

class DocumentDetailScreen extends StatefulWidget {
  final String documentId;
  final String documentName;

  const DocumentDetailScreen({
    required this.documentId,
    required this.documentName,
    super.key,
  });

  @override
  State<DocumentDetailScreen> createState() => _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends State<DocumentDetailScreen> {
  // Bilagor som just nu laddas ner (visar en spinner på raden).
  final Set<String> _downloading = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchData();
    });
  }

  void _handleSessionExpired() {
    if (!mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Din session har gått ut. Vänligen logga in igen.'),
        backgroundColor: Colors.orange,
      ),
    );
    
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (Route<dynamic> route) => false,
    );
  }

  Future<void> _fetchData() async {
    try {
      await context.read<DocumentProvider>().fetchDocumentDetails(widget.documentId);
    } on SessionExpiredException {
      _handleSessionExpired();
    } catch (e) {
      debugPrint("Ett annat fel uppstod: $e");
    }
  }

  // Laddar ner bilagan och öppnar den i enhetens egen dokumentvisare.
  // Filen sparas i appens temporära mapp, som systemet städar automatiskt.
  Future<void> _openAttachment(Attachment att, String baseUrl) async {
    if (_downloading.contains(att.id)) return;
    setState(() => _downloading.add(att.id));

    final url = Uri.parse('$baseUrl/${att.id}${att.fileExt}');

    try {
      final token = await AuthService().getToken();
      final response = await http.get(
        url,
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        throw Exception('Servern svarade ${response.statusCode}');
      }

      final dir = await getTemporaryDirectory();
      final safeName = _safeFileName(att.fileName, att.fileExt);
      final file = File('${dir.path}/$safeName');
      await file.writeAsBytes(response.bodyBytes);

      if (!mounted) return;
      setState(() => _downloading.remove(att.id));

      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done && mounted) {
        if (result.type == ResultType.noAppToOpen) {
          // Enheten saknar app för filtypen. Att försöka igen hjälper inte,
          // så vi visar i stället vad användaren behöver installera.
          _showError(_missingAppMessage(att.fileExt), att, baseUrl, canRetry: false);
        } else {
          _showError('Kunde inte öppna dokumentet.', att, baseUrl);
        }
      }
    } catch (e) {
      debugPrint('Kunde inte hämta bilagan: $e');
      if (!mounted) return;
      setState(() => _downloading.remove(att.id));
      _showError('Kunde inte hämta dokumentet. Kontrollera din uppkoppling.', att, baseUrl);
    }
  }

  // Gör om dokumentnamnet till ett giltigt filnamn med rätt filändelse.
  String _safeFileName(String name, String ext) {
    var base = name.replaceAll(RegExp(r'[^\w\sÅÄÖåäö.-]'), '').trim();
    if (base.isEmpty) base = 'dokument';
    if (base.toLowerCase().endsWith(ext.toLowerCase())) {
      base = base.substring(0, base.length - ext.length);
    }
    if (base.length > 60) base = base.substring(0, 60);
    return '$base$ext';
  }

  IconData _iconForExt(String ext) {
    switch (ext.toLowerCase()) {
      case '.doc':
      case '.docx':
        return Icons.description_outlined;
      case '.xls':
      case '.xlsx':
        return Icons.table_chart_outlined;
      case '.ppt':
      case '.pptx':
        return Icons.slideshow_outlined;
      case '.pdf':
        return Icons.picture_as_pdf_outlined;
      case '.jpg':
      case '.jpeg':
      case '.png':
      case '.gif':
        return Icons.image_outlined;
      default:
        return Icons.attach_file;
    }
  }

  // Föreslår en app som klarar filtypen, i stället för att bara säga nej.
  String _missingAppMessage(String ext) {
    switch (ext.toLowerCase()) {
      case '.doc':
      case '.docx':
        return 'Din enhet saknar en app som kan visa Word-dokument. '
            'Installera till exempel Google Dokument eller Microsoft Word.';
      case '.xls':
      case '.xlsx':
        return 'Din enhet saknar en app som kan visa Excel-filer. '
            'Installera till exempel Google Kalkylark eller Microsoft Excel.';
      case '.ppt':
      case '.pptx':
        return 'Din enhet saknar en app som kan visa PowerPoint-filer. '
            'Installera till exempel Google Presentationer eller Microsoft PowerPoint.';
      default:
        final typ = ext.replaceFirst('.', '').toUpperCase();
        return 'Din enhet saknar en app som kan visa ${typ.isEmpty ? "den här" : typ}-filer. '
            'Installera en app för filtypen och försök igen.';
    }
  }

  void _showError(String message, Attachment att, String baseUrl, {bool canRetry = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: Duration(seconds: canRetry ? 6 : 8),
        action: canRetry
            ? SnackBarAction(
                label: 'Försök igen',
                textColor: Colors.white,
                onPressed: () => _openAttachment(att, baseUrl),
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DocumentProvider>();
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.documentName,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _buildBody(provider, textTheme),
    );
  }

  Widget _buildBody(DocumentProvider provider, TextTheme textTheme) {
    if (provider.isLoading && provider.documentDetail == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.detailError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Text(
            'Kunde inte ladda dokument:\n${provider.detailError}',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(color: Colors.red),
          ),
        ),
      );
    }

    final doc = provider.documentDetail;
    if (doc == null) {
      return const Center(child: Text('Dokumentet kunde inte hittas.'));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(doc.name, style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.info_outline),
            title: Text('Status: ${doc.status}'),
            dense: true,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_outline),
            title: Text('Skapad av: ${doc.createdBy}'),
            dense: true,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text('Skapad: ${doc.createdDate}'),
            dense: true,
          ),
          const Divider(height: 32),
          Text('Bilagor', style: textTheme.titleLarge),
          const SizedBox(height: 8),
          if (doc.attachments.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8.0),
              child: Text('Inga bilagor hittades.'),
            )
          else
            ...doc.attachments.map((att) {
              final isDownloading = _downloading.contains(att.id);
              return Card(
                child: ListTile(
                  leading: Icon(_iconForExt(att.fileExt)),
                  title: Text(att.fileName),
                  subtitle: Text(
                    isDownloading
                        ? 'Hämtar dokument...'
                        : att.fileExt.replaceFirst('.', '').toUpperCase(),
                  ),
                  trailing: isDownloading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.open_in_new),
                  onTap: isDownloading ? null : () => _openAttachment(att, doc.baseUrl),
                ),
              );
            }),
        ],
      ),
    );
  }
}