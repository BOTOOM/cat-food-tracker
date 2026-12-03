import 'package:flutter/material.dart';

import '../settings_store.dart';

class SettingsScreen extends StatefulWidget {
  final AppSettings settings;
  const SettingsScreen({super.key, required this.settings});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _tokenController;
  bool _obscureToken = true;
  String? _baseUrlError;

  @override
  void initState() {
    super.initState();
    _baseUrlController = TextEditingController(text: widget.settings.baseUrl);
    _tokenController = TextEditingController(text: widget.settings.token);
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Conexión al servidor',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Usa la URL HTTPS de tu servidor cuando instales la app en el celular.',
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _baseUrlController,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: 'URL del backend',
              hintText: 'https://gatos.tudominio.com',
              prefixIcon: const Icon(Icons.cloud_outlined),
              border: const OutlineInputBorder(),
              errorText: _baseUrlError,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _tokenController,
            obscureText: _obscureToken,
            decoration: InputDecoration(
              labelText: 'Token privado',
              hintText: 'El mismo API_TOKEN del servidor',
              prefixIcon: const Icon(Icons.key_outlined),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureToken
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _obscureToken = !_obscureToken),
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () {
              final baseUrl = _baseUrlController.text.trim();
              final uri = Uri.tryParse(baseUrl);
              if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
                setState(
                  () => _baseUrlError = 'Ingresa una URL HTTPS válida, por ejemplo https://gatos.tudominio.com',
                );
                return;
              }
              Navigator.of(context).pop(
                AppSettings(
                  baseUrl: baseUrl,
                  token: _tokenController.text.trim(),
                ),
              );
            },
            icon: const Icon(Icons.save_outlined),
            label: const Text('Guardar configuración'),
          ),
        ],
      ),
    );
  }
}
