// lib/providers/checklist_provider.dart

import 'package:flutter/foundation.dart';
import 'package:kvalprak_app/models/api_checklist_models.dart';
import 'package:kvalprak_app/services/checklist_service.dart';
import 'package:kvalprak_app/services/exceptions.dart';

class ChecklistProvider with ChangeNotifier {
  final ChecklistService _checklistService = ChecklistService();

  // State för listan med checklistor
  List<ApiChecklist> _checklists = [];
  List<ApiChecklist> get checklists => List.unmodifiable(_checklists);

  // State för den checklista som användaren just nu tittar på
  ChecklistPageData? _currentPageData;
  ChecklistPageData? get currentPageData => _currentPageData;

  // State för historik
  List<ApiSubmission> _submissions = [];
  List<ApiSubmission> get submissions => List.unmodifiable(_submissions);

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _error;
  String? get error => _error;

  // Fel vid inskick hålls isär från laddningsfel, så att formuläret (och det
  // användaren fyllt i) står kvar om inskicket misslyckas.
  String? _submitError;
  String? get submitError => _submitError;

  // Hämtar listan med alla tillgängliga checklistor
  Future<void> fetchChecklists() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _checklists = await _checklistService.getChecklists();
    } catch (e) {
      _error = e.toString();
      if (e is SessionExpiredException) rethrow; // Kastar vidare felet till skärmen om utloggad
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Hämtar frågorna för en specifik checklista
  Future<void> fetchQuestions(String pageId) async {
    _isLoading = true;
    _error = null;
    _currentPageData = null; // Rensa gammal data
    notifyListeners();

    try {
      _currentPageData = await _checklistService.getQuestionsForPage(pageId);
    } catch (e) {
      _error = e.toString();
      if (e is SessionExpiredException) rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Skickar in svaren för en checklista
  Future<bool> submitAnswers(String pageId, Map<String, dynamic> answers) async {
    _isLoading = true;
    _submitError = null;
    notifyListeners();

    try {
      final surveyId = await _checklistService.submitChecklist(pageId, answers);
      return surveyId != null;
    } catch (e) {
      _submitError = e.toString();
      if (e is SessionExpiredException) rethrow;
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Hämtar historik för en specifik checklista
  Future<void> fetchSubmissions(String pageId) async {
    _isLoading = true;
    _error = null;
    _submissions = []; // Rensa gammal data
    notifyListeners();

    try {
      _submissions = await _checklistService.getSubmissionsForPage(pageId);
    } catch (e) {
      _error = e.toString();
      if (e is SessionExpiredException) rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Metod för att rensa state när användaren lämnar en detaljvy
  void clearCurrentPage() {
    _currentPageData = null;
    _error = null;
    _submitError = null;
    notifyListeners();
  }

  // Tömmer allt som hämtats, så att inget ligger kvar till nästa användare.
  void reset() {
    _checklists = [];
    _currentPageData = null;
    _submissions = [];
    _isLoading = false;
    _error = null;
    _submitError = null;
    notifyListeners();
  }
}
