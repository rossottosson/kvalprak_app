// lib/screens/todo_search_screen.dart
// Sök bland uppgifter (med filter på status och prioritet).

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:kvalprak_app/models/todo_models.dart';
import 'package:kvalprak_app/providers/todo_provider.dart';
import 'package:kvalprak_app/screens/todo_items_screen.dart';
import 'package:kvalprak_app/login_screen.dart';
import 'package:kvalprak_app/services/exceptions.dart';

class TodoSearchScreen extends StatefulWidget {
  const TodoSearchScreen({super.key});

  @override
  State<TodoSearchScreen> createState() => _TodoSearchScreenState();
}

class _TodoSearchScreenState extends State<TodoSearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  String? _statusFilter; // null = alla
  String? _priorityFilter; // null = alla

  @override
  void initState() {
    super.initState();
    // Rensa ev. tidigare sökresultat när vyn öppnas.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TodoProvider>().clearSearch();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  Future<void> _runSearch() async {
    try {
      await context.read<TodoProvider>().searchItems(
            _searchController.text,
            status: _statusFilter,
            priority: _priorityFilter,
          );
    } on SessionExpiredException {
      _handleSessionExpired();
    } catch (e) {
      debugPrint('Ett annat fel uppstod vid sök: $e');
    }
  }


  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TodoProvider>();
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Sök uppgifter')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              controller: _searchController,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Sök på namn eller beskrivning...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          context.read<TodoProvider>().clearSearch();
                          setState(() {});
                        },
                      )
                    : null,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onChanged: (value) {
                setState(() {}); // uppdatera clear-ikonen
                if (value.trim().length >= 2) {
                  _runSearch();
                } else {
                  context.read<TodoProvider>().clearSearch();
                }
              },
              onSubmitted: (_) => _runSearch(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    value: _statusFilter,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Alla')),
                      ...TodoLabels.statuses.entries.map(
                        (e) => DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() => _statusFilter = value);
                      if (_searchController.text.trim().length >= 2) _runSearch();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    value: _priorityFilter,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Prioritet',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Alla')),
                      ...TodoLabels.priorities.entries.map(
                        (e) => DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() => _priorityFilter = value);
                      if (_searchController.text.trim().length >= 2) _runSearch();
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _buildResults(provider, textTheme)),
        ],
      ),
    );
  }

  Widget _buildResults(TodoProvider provider, TextTheme textTheme) {
    if (provider.isSearching) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.searchError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Text(
            'Kunde inte söka:\n${provider.searchError}',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(color: Colors.red),
          ),
        ),
      );
    }

    final query = _searchController.text.trim();
    if (query.length < 2) {
      return Center(
        child: Text(
          'Skriv minst 2 tecken för att söka.',
          style: textTheme.titleMedium?.copyWith(color: Colors.grey[600]),
        ),
      );
    }

    final results = provider.searchResults;
    if (results.isEmpty) {
      return Center(
        child: Text(
          'Inga uppgifter matchade "$query".',
          textAlign: TextAlign.center,
          style: textTheme.titleMedium?.copyWith(color: Colors.grey[600]),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
      itemCount: results.length,
      itemBuilder: (context, index) {
        final item = results[index];
        final listName = provider.listNameFor(item.todoListId);
        return Card(
          child: ListTile(
            leading: Icon(
              item.isChecked ? Icons.check_circle : Icons.radio_button_unchecked,
              color: item.isChecked ? Colors.green : Colors.grey,
            ),
            title: Text(
              item.name,
              style: textTheme.titleMedium?.copyWith(
                decoration: item.isChecked ? TextDecoration.lineThrough : null,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (listName != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2.0),
                    child: Text('Lista: $listName',
                        style: TextStyle(fontSize: 12, color: Colors.grey[700])),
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
                      Text(item.finishDate!,
                          style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                  ],
                ),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
            isThreeLine: listName != null,
            // Öppna listan uppgiften ligger i så man kan agera på den.
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TodoItemsScreen(
                    listId: item.todoListId,
                    listName: listName ?? 'Lista',
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
