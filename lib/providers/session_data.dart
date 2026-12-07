// lib/providers/session_data.dart

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:kvalprak_app/providers/checklist_provider.dart';
import 'package:kvalprak_app/providers/document_provider.dart';
import 'package:kvalprak_app/providers/todo_provider.dart';

// Tömmer allt appen hämtat åt den inloggade användaren. Anropas vid
// utloggning och vid ny inloggning, så att nästa person på en delad enhet
// aldrig ser den förra användarens checklistor, dokument eller uppgifter.
void clearSessionData(BuildContext context) {
  context.read<ChecklistProvider>().reset();
  context.read<DocumentProvider>().reset();
  context.read<TodoProvider>().reset();
}
