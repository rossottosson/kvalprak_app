// lib/screens/clinic_selection_screen.dart
// UPPDATERAD: Använder nu en textinmatning och validerar mot API.

import 'package:flutter/material.dart';
import 'package:kvalprak_app/models/clinic_model.dart';
import 'package:kvalprak_app/services/url_service.dart';
import 'package:kvalprak_app/login_screen.dart';

class ClinicSelectionScreen extends StatefulWidget {
  const ClinicSelectionScreen({super.key});

  @override
  State<ClinicSelectionScreen> createState() => _ClinicSelectionScreenState();
}

class _ClinicSelectionScreenState extends State<ClinicSelectionScreen> {
  final TextEditingController _clinicInputController = TextEditingController();
  final FocusNode _clinicInputFocusNode = FocusNode();
  bool _isLoading = false;
  String? _feedbackMessage;

  // Ändrad logik för att validera mot API
  Future<void> _validateAndProceedToClinic() async {
    final userInput = _clinicInputController.text.trim();
    if (userInput.isEmpty) {
      if (mounted) {
        setState(() {
          _feedbackMessage = "Ange din verksamhets adresskod för att fortsätta.";
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _feedbackMessage = null;
      });
    }

    // Använd den nya valideringsmetoden i UrlService
    Clinic? foundClinic = await UrlService.validateAndGetClinic(userInput);

    if (!mounted) return;

    if (foundClinic != null) {
      await UrlService.setSelectedClinic(foundClinic);
      setState(() {
        _isLoading = false;
        _feedbackMessage = "Klinik '${foundClinic.name}' hittades. Omdirigerar till login...";
      });
      
      await Future.delayed(const Duration(milliseconds: 1500));
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const LoginScreen()),
        );
      }
    } else {
      setState(() {
        _isLoading = false;
        final angivenKod = UrlService.normalizeSubdomain(userInput);
        _feedbackMessage =
            "Kunde inte hitta någon verksamhet med adresskoden \"$angivenKod\".\n"
            "Kontrollera adressen ni använder när ni loggar in på datorn, "
            "eller fråga er administratör.";
      });
    }
  }

  @override
  void dispose() {
    _clinicInputController.dispose();
    _clinicInputFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hitta din verksamhet'),
        automaticallyImplyLeading: false,
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Image.asset(
                'assets/images/logo.png',
                height: 120,
              ),
              const SizedBox(height: 30),
              Text(
                'Ange den första delen av webbadressen du har fått från Vårdna.',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(height: 1.4),
              ),
              const SizedBox(height: 20),
              // Exemplet visar mönstret: hela adressen och vilken del man skriver.
              Container(
                padding: const EdgeInsets.all(16.0),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12.0),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Exempel', style: theme.textTheme.labelLarge?.copyWith(color: Colors.grey[700])),
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                        children: [
                          const TextSpan(text: 'Har du adressen\n'),
                          TextSpan(
                            text: 'solgården',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const TextSpan(
                            text: '.orna.vardna.se\n',
                            style: TextStyle(color: Colors.grey),
                          ),
                          const TextSpan(text: 'skriver du '),
                          TextSpan(
                            text: 'solgården',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 25),
              TextField(
                controller: _clinicInputController,
                focusNode: _clinicInputFocusNode,
                autofocus: true,
                autocorrect: false,
                textCapitalization: TextCapitalization.none,
                decoration: InputDecoration(
                  labelText: 'Din verksamhets adresskod',
                  // Visar resten av adressen så det syns att man bara fyller i första delen.
                  suffixText: '.orna.vardna.se',
                  suffixStyle: TextStyle(color: Colors.grey[600]),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                  suffixIcon: _clinicInputController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => _clinicInputController.clear(),
                      )
                    : null,
                ),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (!_isLoading) _validateAndProceedToClinic();
                },
              ),
              const SizedBox(height: 25),
              if (_isLoading)
                const Center(child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 16.0),
                  child: CircularProgressIndicator(),
                ))
              else
                ElevatedButton.icon(
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Fortsätt'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: _validateAndProceedToClinic,
                ),
              const SizedBox(height: 20),
              if (_feedbackMessage != null && _feedbackMessage!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16.0),
                  child: Text(
                    _feedbackMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _feedbackMessage!.startsWith("Kunde inte") ? Colors.redAccent : Colors.green[700],
                      fontWeight: FontWeight.w500
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}