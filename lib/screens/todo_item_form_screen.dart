// lib/screens/todo_item_form_screen.dart
// Formulär för att skapa en ny uppgift eller redigera en befintlig.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:kvalprak_app/models/todo_models.dart';
import 'package:kvalprak_app/providers/todo_provider.dart';
import 'package:kvalprak_app/services/todolist_service.dart';
import 'package:kvalprak_app/services/checklist_service.dart';
import 'package:kvalprak_app/models/api_checklist_models.dart';
import 'package:kvalprak_app/services/document_service.dart';
import 'package:kvalprak_app/models/document_models.dart';
import 'package:kvalprak_app/services/user_service.dart';
import 'package:kvalprak_app/models/clinic_user.dart';
import 'package:kvalprak_app/services/connectable_service.dart';
import 'package:kvalprak_app/login_screen.dart';
import 'package:kvalprak_app/services/exceptions.dart';

class TodoItemFormScreen extends StatefulWidget {
  // Om item != null redigerar vi, annars skapar vi en ny uppgift.
  final TodoItem? item;

  const TodoItemFormScreen({this.item, super.key});

  @override
  State<TodoItemFormScreen> createState() => _TodoItemFormScreenState();
}

class _TodoItemFormScreenState extends State<TodoItemFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _commentsController;
  late String _priority;
  late String _status;
  String? _finishDate;
  bool _isSaving = false;

  final TodolistService _todoService = TodolistService();
  TodoConnection? _connection;
  bool _loadingConnection = false;
  String? _connectionName; // Namnet på det kopplade objektet, om vi kan slå upp det

  List<ClinicUser> _users = [];
  String? _responsibleUserId;

  bool get _isEditing => widget.item != null;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _nameController = TextEditingController(text: item?.name ?? '');
    _descriptionController = TextEditingController(text: item?.description ?? '');
    _commentsController = TextEditingController(text: item?.comments ?? '');
    _priority = item?.priority ?? 'medium';
    _status = item?.status ?? 'not_started';
    _finishDate = item?.finishDate;
    // Säkerställ att sparade värden finns bland alternativen (annars null).
    if (!TodoLabels.priorities.containsKey(_priority)) _priority = 'medium';
    if (!TodoLabels.statuses.containsKey(_status)) _status = 'not_started';
    _responsibleUserId = item?.responsibleUserId;
    _loadUsers();
    if (_isEditing) _loadConnection();
  }

  Future<void> _loadUsers() async {
    try {
      final users = await UserService().getUsers();
      if (!mounted) return;
      setState(() {
        _users = users;
        // Om sparat id inte finns bland användarna, nollställ så dropdownen blir giltig.
        if (_responsibleUserId != null &&
            !users.any((u) => u.userId == _responsibleUserId)) {
          _responsibleUserId = null;
        }
      });
    } catch (e) {
      debugPrint('Kunde inte ladda användare: $e');
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _commentsController.dispose();
    super.dispose();
  }

  // ---------- Kopplingar ----------

  Future<void> _loadConnection() async {
    setState(() => _loadingConnection = true);
    try {
      final conn = await _todoService.getConnection(widget.item!.id);
      if (!mounted) return;
      setState(() {
        _connection = conn;
        _connectionName = null;
        _loadingConnection = false;
      });
      // Slå upp namnet på det kopplade objektet så användaren ser vilket det är.
      if (conn.hasConnection) {
        try {
          if (conn.connectedType == 'checklist') {
            final checklists = await ChecklistService().getChecklists();
            final match = checklists
                .where((c) => c.page.pageId == conn.connectedPageId)
                .toList();
            if (mounted && match.isNotEmpty) {
              setState(() => _connectionName = match.first.name);
            }
          } else if (conn.connectedType == 'document') {
            final doc = await DocumentService().getDocumentDetails(conn.connectedPageId!);
            if (mounted && doc.name.isNotEmpty) {
              setState(() => _connectionName = doc.name);
            }
          } else {
            // Avvikelse, händelseanalys eller riskbedömning: slå upp rubriken
            // i motsvarande lista.
            final entities = await ConnectableService().getForType(conn.connectedType!);
            final match = entities.where((e) => e.id == conn.connectedPageId).toList();
            if (mounted && match.isNotEmpty) {
              setState(() => _connectionName = match.first.name);
            }
          }
        } catch (e) {
          debugPrint('Kunde inte slå upp namnet på kopplingen: $e');
        }
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingConnection = false);
      debugPrint('Kunde inte ladda koppling: $e');
    }
  }

  Future<void> _disconnect() async {
    try {
      final ok = await _todoService.disconnectItem(widget.item!.id);
      if (!mounted) return;
      if (ok) {
        setState(() => _connection = TodoConnection());
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kunde inte koppla bort.'), backgroundColor: Colors.red),
        );
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    }
  }

  Future<void> _connectToChecklist() async {
    List<ApiChecklist> checklists;
    try {
      checklists = await ChecklistService().getChecklists();
    } on SessionExpiredException {
      _handleSessionExpired();
      return;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kunde inte ladda checklistor: $e'), backgroundColor: Colors.red),
      );
      return;
    }

    if (!mounted) return;
    if (checklists.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inga checklistor att koppla till.')),
      );
      return;
    }

    final selected = await showDialog<ApiChecklist>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Välj checklista'),
        children: checklists
            .map((c) => SimpleDialogOption(
                  onPressed: () => Navigator.of(ctx).pop(c),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Text(c.name),
                  ),
                ))
            .toList(),
      ),
    );
    if (selected == null) return;

    try {
      final ok = await _todoService.connectItem(
        widget.item!.id,
        connectedPageId: selected.page.pageId,
        connectedType: 'checklist',
      );
      if (!mounted) return;
      if (ok) {
        await _loadConnection();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kunde inte koppla. Spara uppgiften först om den är ny.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    }
  }

  // Visar valen av vad uppgiften kan kopplas till.
  Future<void> _showConnectionTypePicker() async {
    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text('Koppla uppgiften till',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.checklist),
              title: const Text('Checklista'),
              onTap: () => Navigator.of(ctx).pop('checklist'),
            ),
            ListTile(
              leading: const Icon(Icons.article_outlined),
              title: const Text('Dokument'),
              onTap: () => Navigator.of(ctx).pop('document'),
            ),
            ListTile(
              leading: const Icon(Icons.warning_amber_rounded),
              title: const Text('Avvikelse'),
              onTap: () => Navigator.of(ctx).pop('deviation'),
            ),
            ListTile(
              leading: const Icon(Icons.analytics_outlined),
              title: const Text('Händelseanalys'),
              onTap: () => Navigator.of(ctx).pop('eventanalysis'),
            ),
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: const Text('Riskbedömning'),
              onTap: () => Navigator.of(ctx).pop('riskassessment'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (type == null || !mounted) return;

    switch (type) {
      case 'checklist':
        await _connectToChecklist();
        break;
      case 'document':
        await _connectToDocument();
        break;
      default:
        await _connectToEntity(type);
    }
  }

  // Hämtar och låter användaren välja bland avvikelser, händelseanalyser
  // eller riskbedömningar.
  Future<void> _connectToEntity(String type) async {
    final label = TodoLabels.connectionTypeLabel(type);

    List<ConnectableEntity> entities;
    try {
      entities = await ConnectableService().getForType(type);
    } on SessionExpiredException {
      _handleSessionExpired();
      return;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kunde inte ladda $label: $e'), backgroundColor: Colors.red),
      );
      return;
    }

    if (!mounted) return;
    if (entities.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Det finns inga $label att koppla till.')),
      );
      return;
    }

    final selected = await showDialog<ConnectableEntity>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Välj $label'),
        content: SizedBox(
          width: double.maxFinite,
          height: 360,
          child: ListView.builder(
            itemCount: entities.length,
            itemBuilder: (context, index) {
              final e = entities[index];
              return ListTile(
                title: Text(e.name),
                subtitle: e.subtitle != null ? Text(e.subtitle!) : null,
                onTap: () => Navigator.of(ctx).pop(e),
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Avbryt')),
        ],
      ),
    );
    if (selected == null) return;

    try {
      final ok = await _todoService.connectItem(
        widget.item!.id,
        connectedPageId: selected.id,
        connectedType: type,
      );
      if (!mounted) return;
      if (ok) {
        await _loadConnection();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Kunde inte koppla till vald $label.'), backgroundColor: Colors.red),
        );
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    }
  }

  // Låter användaren söka fram och välja ett dokument att koppla till.
  Future<void> _connectToDocument() async {
    final selected = await showDialog<DocumentSearchResult>(
      context: context,
      builder: (ctx) => const _DocumentPickerDialog(),
    );
    if (selected == null) return;

    try {
      final ok = await _todoService.connectItem(
        widget.item!.id,
        connectedPageId: selected.id,
        connectedType: 'document',
      );
      if (!mounted) return;
      if (ok) {
        await _loadConnection();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kunde inte koppla till dokumentet.'), backgroundColor: Colors.red),
        );
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    }
  }

  Widget _buildConnectionSection() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text('Kopplingar',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (_loadingConnection)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8.0),
            child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (_connection?.hasConnection ?? false)
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.link),
              title: Text(_connectionName ?? TodoLabels.connectionTypeLabel(_connection!.connectedType!)),
              subtitle: Text(TodoLabels.connectionTypeLabel(_connection!.connectedType!)),
              trailing: IconButton(
                icon: const Icon(Icons.link_off, color: Colors.red),
                tooltip: 'Koppla bort',
                onPressed: _disconnect,
              ),
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ingen koppling.', style: TextStyle(color: Colors.grey[600])),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.add_link),
                label: const Text('Koppla till...'),
                onPressed: _showConnectionTypePicker,
              ),
            ],
          ),
      ],
    );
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

  Future<void> _selectFinishDate() async {
    DateTime initial = DateTime.now();
    if (_finishDate != null) {
      initial = DateTime.tryParse(_finishDate!) ?? DateTime.now();
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2101),
    );
    if (picked != null) {
      setState(() => _finishDate = DateFormat('yyyy-MM-dd').format(picked));
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    final provider = context.read<TodoProvider>();

    try {
      bool success;
      if (_isEditing) {
        success = await provider.updateItem(
          id: widget.item!.id,
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          priority: _priority,
          status: _status,
          comments: _commentsController.text.trim(),
          finishDate: _finishDate,
          responsibleUserId: _responsibleUserId,
        );
      } else {
        success = await provider.createItem(
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          finishDate: _finishDate,
          priority: _priority,
          status: _status,
          comments: _commentsController.text.trim(),
          responsibleUserId: _responsibleUserId,
        );
      }

      if (!mounted) return;
      setState(() => _isSaving = false);

      if (success) {
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEditing ? 'Kunde inte spara ändringarna.' : 'Kunde inte skapa uppgiften.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ett fel uppstod: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Redigera uppgift' : 'Ny uppgift'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Namn *',
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.sentences,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Namn är obligatoriskt.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Beskrivning',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _priority,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Prioritet',
                border: OutlineInputBorder(),
              ),
              items: TodoLabels.priorities.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (value) => setState(() => _priority = value ?? 'medium'),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _status,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Status',
                border: OutlineInputBorder(),
              ),
              items: TodoLabels.statuses.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (value) => setState(() => _status = value ?? 'not_started'),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              value: _responsibleUserId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Ansvarig',
                border: const OutlineInputBorder(),
                helperText: _users.isEmpty ? 'Hämtar användare...' : null,
              ),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Ingen ansvarig')),
                ..._users.map((u) => DropdownMenuItem<String?>(
                      value: u.userId,
                      child: Text(u.displayName, overflow: TextOverflow.ellipsis),
                    )),
              ],
              onChanged: (value) => setState(() => _responsibleUserId = value),
            ),
            const SizedBox(height: 16),
            TextFormField(
              readOnly: true,
              controller: TextEditingController(text: _finishDate ?? ''),
              decoration: const InputDecoration(
                labelText: 'Förfaller',
                hintText: 'Valfritt',
                border: OutlineInputBorder(),
                suffixIcon: Icon(Icons.calendar_today),
              ),
              onTap: _selectFinishDate,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _commentsController,
              decoration: const InputDecoration(
                labelText: 'Kommentarer',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
            ),
            if (_isEditing) _buildConnectionSection(),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: _isSaving ? null : _save,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: _isSaving
                  ? const SizedBox(
                      height: 20, width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(_isEditing ? 'Spara ändringar' : 'Skapa uppgift'),
            ),
          ],
        ),
      ),
    );
  }
}

// Dialog för att söka fram och välja ett dokument att koppla en uppgift till.
class _DocumentPickerDialog extends StatefulWidget {
  const _DocumentPickerDialog();

  @override
  State<_DocumentPickerDialog> createState() => _DocumentPickerDialogState();
}

class _DocumentPickerDialogState extends State<_DocumentPickerDialog> {
  final TextEditingController _controller = TextEditingController();
  final DocumentService _service = DocumentService();
  List<DocumentSearchResult> _results = [];
  bool _searching = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    if (query.trim().length < 3) {
      setState(() {
        _results = [];
        _error = null;
      });
      return;
    }

    setState(() {
      _searching = true;
      _error = null;
    });

    try {
      final res = await _service.searchDocuments(query.trim());
      if (!mounted) return;
      setState(() {
        _results = res;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = 'Kunde inte söka: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Välj dokument'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Sök dokument...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: _search,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 280,
              child: _buildResults(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Avbryt'),
        ),
      ],
    );
  }

  Widget _buildResults() {
    if (_searching) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
      );
    }
    if (_controller.text.trim().length < 3) {
      return Center(
        child: Text('Skriv minst 3 tecken för att söka.',
            style: TextStyle(color: Colors.grey[600])),
      );
    }
    if (_results.isEmpty) {
      return Center(
        child: Text('Inga dokument matchade.', style: TextStyle(color: Colors.grey[600])),
      );
    }
    return ListView.builder(
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final doc = _results[index];
        return ListTile(
          leading: const Icon(Icons.article_outlined),
          title: Text(doc.name),
          subtitle: (doc.menuName.isNotEmpty || doc.folderName.isNotEmpty)
              ? Text('${doc.menuName} > ${doc.folderName}')
              : null,
          onTap: () => Navigator.of(context).pop(doc),
        );
      },
    );
  }
}
