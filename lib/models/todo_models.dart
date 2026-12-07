// lib/models/todo_models.dart
// Modeller för Todolist-API:et (listor och items/uppgifter).

import 'package:flutter/material.dart';

// Hjälpfunktion: tolkar ett värde som kan vara bool, "1"/"0", "true"/"false".
bool _parseBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final v = value.trim().toLowerCase();
    return v == 'true' || v == '1';
  }
  return false;
}

class TodoList {
  final String id;
  final String name;
  final String description;
  final String? usId;
  final String? repeatType;
  final String? repeatValue;
  final String? finishDate;
  final String? createdDate;
  final String? updatedDate;

  TodoList({
    required this.id,
    required this.name,
    required this.description,
    this.usId,
    this.repeatType,
    this.repeatValue,
    this.finishDate,
    this.createdDate,
    this.updatedDate,
  });

  factory TodoList.fromJson(Map<String, dynamic> json) {
    return TodoList(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Namnlös lista',
      description: json['description']?.toString() ?? '',
      usId: json['us_id']?.toString(),
      repeatType: json['repeat_type']?.toString(),
      repeatValue: json['repeat_value']?.toString(),
      finishDate: json['finish_date']?.toString(),
      createdDate: json['created_date']?.toString(),
      updatedDate: json['updated_date']?.toString(),
    );
  }
}

class TodoItem {
  final String id;
  final String todoListId;
  final String name;
  final String description;
  final String? responsibleUserId;
  final String? finishDate;
  final String priority; // low | medium | high
  final String status; // not_started | in_progress | waiting | clear | approved
  final bool isChecked;
  final String? checkedDate;
  final String? checkedUserId;
  final String comments;
  final String? connectedPageId;
  final String? connectedType;
  final String? createdDate;
  final String? updatedDate;
  final bool isArchived;
  final String? archivedDate;

  TodoItem({
    required this.id,
    required this.todoListId,
    required this.name,
    required this.description,
    this.responsibleUserId,
    this.finishDate,
    required this.priority,
    required this.status,
    required this.isChecked,
    this.checkedDate,
    this.checkedUserId,
    required this.comments,
    this.connectedPageId,
    this.connectedType,
    this.createdDate,
    this.updatedDate,
    required this.isArchived,
    this.archivedDate,
  });

  factory TodoItem.fromJson(Map<String, dynamic> json) {
    return TodoItem(
      id: json['id']?.toString() ?? '',
      todoListId: json['todo_list_id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Namnlös uppgift',
      description: json['description']?.toString() ?? '',
      responsibleUserId: json['responsible_user_id']?.toString(),
      finishDate: json['finish_date']?.toString(),
      priority: json['priority']?.toString() ?? 'medium',
      status: json['status']?.toString() ?? 'not_started',
      isChecked: _parseBool(json['is_checked']),
      checkedDate: json['checked_date']?.toString(),
      checkedUserId: json['checked_user_id']?.toString(),
      comments: json['comments']?.toString() ?? '',
      connectedPageId: json['connected_page_id']?.toString(),
      connectedType: json['connected_type']?.toString(),
      createdDate: json['created_date']?.toString(),
      updatedDate: json['updated_date']?.toString(),
      isArchived: _parseBool(json['is_archived']),
      archivedDate: json['archived_date']?.toString(),
    );
  }

  // Är uppgiften försenad? Dvs förfallodatum passerat och inte avbockad.
  // [now] går att sätta i tester; annars används dagens datum.
  bool isOverdue({DateTime? now}) {
    if (isChecked) return false;
    if (finishDate == null || finishDate!.isEmpty) return false;
    final due = DateTime.tryParse(finishDate!);
    if (due == null) return false;
    final today = now ?? DateTime.now();
    return due.isBefore(DateTime(today.year, today.month, today.day));
  }

  // Används för att uppdatera state lokalt (t.ex. vid i-/urbockning) utan att
  // behöva hämta om hela listan från servern.
  TodoItem copyWith({
    bool? isChecked,
    String? status,
    String? priority,
  }) {
    return TodoItem(
      id: id,
      todoListId: todoListId,
      name: name,
      description: description,
      responsibleUserId: responsibleUserId,
      finishDate: finishDate,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      isChecked: isChecked ?? this.isChecked,
      checkedDate: checkedDate,
      checkedUserId: checkedUserId,
      comments: comments,
      connectedPageId: connectedPageId,
      connectedType: connectedType,
      createdDate: createdDate,
      updatedDate: updatedDate,
      isArchived: isArchived,
      archivedDate: archivedDate,
    );
  }
}

// Svenska etiketter och färger, satta för att matcha webbapplikationen.
class TodoLabels {
  static const Map<String, String> priorities = {
    'low': 'Låg',
    'medium': 'Medel',
    'high': 'Hög',
  };

  // Samma ordval som webben: "Ej startad", "Pågår".
  static const Map<String, String> statuses = {
    'not_started': 'Ej startad',
    'in_progress': 'Pågår',
    'waiting': 'Väntar',
    'clear': 'Klar',
    'approved': 'Godkänd',
  };

  // Verifierat mot servern: andra värden faller tillbaka till 'none'.
  // Ordval enligt webben ("Ingen upprepning").
  static const Map<String, String> repeatTypes = {
    'none': 'Ingen upprepning',
    'daily': 'Dagligen',
    'weekly': 'Varje vecka',
    'monthly': 'Varje månad',
    'yearly': 'Varje år',
  };

  static const Map<String, String> connectionTypes = {
    'document': 'Dokument',
    'deviation': 'Avvikelse',
    'eventanalysis': 'Händelseanalys',
    'riskassessment': 'Riskbedömning',
    'checklist': 'Checklista',
  };

  static String priorityLabel(String key) => priorities[key] ?? key;
  static String statusLabel(String key) => statuses[key] ?? key;
  static String connectionTypeLabel(String key) => connectionTypes[key] ?? key;
  static String repeatLabel(String key) => repeatTypes[key] ?? key;

  // ---- Färger, satta för att matcha webbens färgkodning ----

  static Color priorityColor(String key) {
    switch (key) {
      case 'high':
        return const Color(0xFFDC3545); // röd
      case 'medium':
        return const Color(0xFFD98B00); // gul/amber
      case 'low':
        return const Color(0xFF198754); // grön
      default:
        return const Color(0xFF6C757D); // grå
    }
  }

  static Color statusColor(String key) {
    switch (key) {
      case 'in_progress':
        return const Color(0xFF0D6EFD); // blå
      case 'waiting':
        return const Color(0xFFD98B00); // amber
      case 'clear':
      case 'approved':
        return const Color(0xFF198754); // grön
      case 'not_started':
      default:
        return const Color(0xFF6C757D); // grå
    }
  }

  // Webbens gröna primärfärg (t.ex. "Ny lista"-knappen).
  static const Color primaryGreen = Color(0xFF157347);
  static const Color overdueRed = Color(0xFFDC3545);
}

// En liten färgad etikett, som webbens badges.
class TodoBadge extends StatelessWidget {
  final String text;
  final Color color;

  const TodoBadge({required this.text, required this.color, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

// En kopplings-relation mellan en uppgift och en annan entitet.
class TodoConnection {
  final String? connectedPageId;
  final String? connectedType;

  TodoConnection({this.connectedPageId, this.connectedType});

  bool get hasConnection =>
      (connectedPageId?.isNotEmpty ?? false) && (connectedType?.isNotEmpty ?? false);

  factory TodoConnection.fromJson(Map<String, dynamic> json) {
    // Svaret ligger under "connection", men vi tål även platt struktur.
    final conn = json['connection'] as Map<String, dynamic>? ?? json;
    return TodoConnection(
      connectedPageId: conn['connected_page_id']?.toString(),
      connectedType: conn['connected_type']?.toString(),
    );
  }
}

// De tre tvär-list-vyerna i uppgiftsöversikten.
enum TodoOverviewType { pending, overdue, completed }

// Filtreringen bakom flikarna och statusknapparna i en lista.
// Ligger separat från skärmen för att kunna testas.
class TodoItemFilter {
  static const int tabMine = 0;
  static const int tabAll = 1;
  static const int tabOverdue = 2;

  static List<TodoItem> apply(
    List<TodoItem> all, {
    required int tabIndex,
    String? myUserId,
    String status = 'all',
    DateTime? now,
  }) {
    Iterable<TodoItem> items = all;

    switch (tabIndex) {
      case tabMine:
        items = items.where(
          (i) => myUserId != null && myUserId.isNotEmpty && i.responsibleUserId == myUserId,
        );
        break;
      case tabOverdue:
        items = items.where((i) => i.isOverdue(now: now));
        break;
      default:
        break;
    }

    if (status != 'all') {
      items = items.where((i) => i.status == status);
    }

    // Avklarade uppgifter hamnar alltid sist, precis som i webbapplikationen.
    // Inbördes ordning bevaras i övrigt (stabil sortering).
    final result = items.toList();
    final open = result.where((i) => !i.isChecked).toList();
    final done = result.where((i) => i.isChecked).toList();
    return [...open, ...done];
  }
}
