// lib/screens/todo_items_screen.dart
// Uppgifterna i en lista, med samma flikar och filter som webbapplikationen:
// Mina uppgifter | Alla | Försenade | Arkiverade.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:kvalprak_app/models/todo_models.dart';
import 'package:kvalprak_app/providers/todo_provider.dart';
import 'package:kvalprak_app/screens/todo_item_form_screen.dart';
import 'package:kvalprak_app/services/auth_service.dart';
import 'package:kvalprak_app/login_screen.dart';
import 'package:kvalprak_app/services/exceptions.dart';

class TodoItemsScreen extends StatefulWidget {
  final String listId;
  final String listName;

  const TodoItemsScreen({
    required this.listId,
    required this.listName,
    super.key,
  });

  @override
  State<TodoItemsScreen> createState() => _TodoItemsScreenState();
}

class _TodoItemsScreenState extends State<TodoItemsScreen> {
  String? _myUserId;
  String _statusFilter = 'all'; // 'all' eller en statusnyckel

  @override
  void initState() {
    super.initState();
    _loadUserId();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchItems());
  }

  Future<void> _loadUserId() async {
    final id = await AuthService().getCurrentUserId();
    if (mounted) setState(() => _myUserId = id);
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

  Future<void> _fetchItems() async {
    try {
      await context.read<TodoProvider>().fetchItems(widget.listId);
      if (mounted) await context.read<TodoProvider>().fetchArchivedItems(widget.listId);
    } on SessionExpiredException {
      _handleSessionExpired();
    } catch (e) {
      debugPrint('Ett annat fel uppstod: $e');
    }
  }

  Future<void> _unarchive(TodoItem item) async {
    try {
      final success = await context.read<TodoProvider>().unarchiveItem(item.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success
                ? '"${item.name}" återställdes.'
                : 'Kunde inte återställa uppgiften.'),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    }
  }

  Future<void> _toggleChecked(TodoItem item, bool value) async {
    try {
      final success = await context.read<TodoProvider>().toggleChecked(item.id, value);
      if (!success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kunde inte ändra status.'), backgroundColor: Colors.red),
        );
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    }
  }

  Future<void> _openForm({TodoItem? item}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TodoItemFormScreen(item: item)),
    );
  }

  Future<void> _confirmDelete(TodoItem item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Radera uppgift'),
        content: Text('Är du säker på att du vill radera "${item.name}"? Detta går inte att ångra.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Avbryt')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Radera'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    try {
      final success = await context.read<TodoProvider>().deleteItem(item.id);
      if (mounted && !success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kunde inte radera uppgiften.'), backgroundColor: Colors.red),
        );
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    }
  }

  Future<void> _archive(TodoItem item) async {
    try {
      final success = await context.read<TodoProvider>().archiveItem(item.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success ? 'Uppgiften arkiverades.' : 'Kunde inte arkivera uppgiften.'),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
      }
    } on SessionExpiredException {
      _handleSessionExpired();
    }
  }

  bool _isOverdue(TodoItem item) => item.isOverdue();

  List<TodoItem> _filtered(List<TodoItem> all, int tabIndex) =>
      TodoItemFilter.apply(all, tabIndex: tabIndex, myUserId: _myUserId, status: _statusFilter);

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.listName, overflow: TextOverflow.ellipsis),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Mina uppgifter'),
              Tab(text: 'Alla'),
              Tab(text: 'Försenade'),
              Tab(text: 'Arkiverade'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openForm(),
          backgroundColor: TodoLabels.primaryGreen,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add),
          label: const Text('Ny uppgift'),
        ),
        body: Column(
          children: [
            _buildStatusFilters(),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(
                children: [
                  _buildTab(0),
                  _buildTab(1),
                  _buildTab(2),
                  _buildArchivedTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Statusfiltren, som webbens knapprad.
  Widget _buildStatusFilters() {
    final entries = <MapEntry<String, String>>[
      const MapEntry('all', 'Alla status'),
      ...TodoLabels.statuses.entries,
    ];

    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: entries.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final e = entries[index];
          final selected = _statusFilter == e.key;
          final color = e.key == 'all' ? Colors.blueGrey : TodoLabels.statusColor(e.key);
          return ChoiceChip(
            label: Text(e.value),
            selected: selected,
            onSelected: (_) => setState(() => _statusFilter = e.key),
            selectedColor: color.withValues(alpha: 0.18),
            labelStyle: TextStyle(
              color: selected ? color : Colors.black87,
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            ),
          );
        },
      ),
    );
  }

  Widget _buildArchivedTab() {
    final provider = context.watch<TodoProvider>();
    final textTheme = Theme.of(context).textTheme;

    if (provider.isLoadingArchived && provider.archivedItems.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.archivedError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Text(
            'Kunde inte ladda arkiverade uppgifter:\n${provider.archivedError}',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(color: Colors.red),
          ),
        ),
      );
    }

    final items = provider.archivedItems;
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _fetchItems,
        child: ListView(
          children: [
            const SizedBox(height: 100),
            Icon(Icons.archive_outlined, size: 56, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Center(
              child: Text(
                'Inga arkiverade uppgifter.',
                textAlign: TextAlign.center,
                style: textTheme.titleMedium?.copyWith(color: Colors.grey[600]),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchItems,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 88),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return Card(
            key: ValueKey('arch-${item.id}'),
            color: Colors.grey.shade50,
            child: ListTile(
              leading: Icon(Icons.archive_outlined, color: Colors.grey[600]),
              title: Text(
                item.name,
                style: textTheme.titleMedium?.copyWith(color: Colors.grey[800]),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2.0),
                      child: Text(item.description, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TodoBadge(
                        text: TodoLabels.priorityLabel(item.priority),
                        color: TodoLabels.priorityColor(item.priority),
                      ),
                      if (item.archivedDate != null && item.archivedDate!.isNotEmpty)
                        Text('Arkiverad: ${item.archivedDate}',
                            style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                    ],
                  ),
                ],
              ),
              trailing: TextButton.icon(
                icon: const Icon(Icons.unarchive_outlined, size: 18),
                label: const Text('Återställ'),
                onPressed: () => _unarchive(item),
              ),
              isThreeLine: item.description.isNotEmpty,
            ),
          );
        },
      ),
    );
  }

  Widget _buildTab(int tabIndex) {
    final provider = context.watch<TodoProvider>();
    final textTheme = Theme.of(context).textTheme;

    if (provider.isLoadingItems && provider.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.itemsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Text(
            'Kunde inte ladda uppgifter:\n${provider.itemsError}',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(color: Colors.red),
          ),
        ),
      );
    }

    final items = _filtered(provider.items, tabIndex);

    if (items.isEmpty) {
      String message;
      if (tabIndex == 0) {
        message = 'Inga uppgifter är tilldelade dig.';
      } else if (tabIndex == 2) {
        message = 'Inga försenade uppgifter.';
      } else {
        message = 'Inga uppgifter ännu.\nTryck på "Ny uppgift" för att lägga till.';
      }
      return RefreshIndicator(
        onRefresh: _fetchItems,
        child: ListView(
          children: [
            const SizedBox(height: 100),
            Icon(Icons.checklist_rtl, size: 56, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Center(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.titleMedium?.copyWith(color: Colors.grey[600]),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchItems,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 88),
        itemCount: items.length,
        itemBuilder: (context, index) => _buildItemCard(items[index], textTheme),
      ),
    );
  }

  Widget _buildItemCard(TodoItem item, TextTheme textTheme) {
    final overdue = _isOverdue(item);

    return Card(
      key: ValueKey(item.id),
      color: item.isChecked
          ? const Color(0xFFF1F9F4) // svagt grön, som webbens avslutade rader
          : (overdue ? const Color(0xFFFDF2F2) : null),
      child: ListTile(
        leading: Checkbox(
          value: item.isChecked,
          shape: const CircleBorder(),
          onChanged: (value) => _toggleChecked(item, value ?? false),
        ),
        title: Text(
          item.name,
          style: textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            decoration: item.isChecked ? TextDecoration.lineThrough : null,
            color: item.isChecked ? Colors.grey : null,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2.0),
                child: Text(item.description, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TodoBadge(
                  text: TodoLabels.statusLabel(item.status),
                  color: TodoLabels.statusColor(item.status),
                ),
                TodoBadge(
                  text: TodoLabels.priorityLabel(item.priority),
                  color: TodoLabels.priorityColor(item.priority),
                ),
                if (item.finishDate != null && item.finishDate!.isNotEmpty)
                  Text(
                    item.finishDate!,
                    style: TextStyle(
                      fontSize: 12,
                      color: overdue ? TodoLabels.overdueRed : Colors.grey[600],
                      fontWeight: overdue ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
              ],
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (choice) {
            if (choice == 'edit') _openForm(item: item);
            if (choice == 'archive') _archive(item);
            if (choice == 'delete') _confirmDelete(item);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit), title: Text('Redigera'))),
            PopupMenuItem(value: 'archive', child: ListTile(leading: Icon(Icons.archive_outlined), title: Text('Arkivera'))),
            PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline, color: Colors.red), title: Text('Radera'))),
          ],
        ),
        onTap: () => _openForm(item: item),
        isThreeLine: item.description.isNotEmpty,
      ),
    );
  }
}
