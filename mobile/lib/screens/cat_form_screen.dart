import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api_client.dart';
import '../models.dart';

class CatFormScreen extends StatefulWidget {
  final ApiClient api;
  final Cat? cat;
  const CatFormScreen({super.key, required this.api, this.cat});

  @override
  State<CatFormScreen> createState() => _CatFormScreenState();
}

String _decimalText(double value) => value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString();

class _CatFormScreenState extends State<CatFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _breed;
  late final TextEditingController _color;
  late final TextEditingController _microchip;
  late final TextEditingController _bowlWeight;
  late final TextEditingController _notes;
  late String _sex;
  DateTime? _birthDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final cat = widget.cat;
    _name = TextEditingController(text: cat?.name ?? '');
    _breed = TextEditingController(text: cat?.breed ?? '');
    _color = TextEditingController(text: cat?.color ?? '');
    _microchip = TextEditingController(text: cat?.microchip ?? '');
    _bowlWeight = TextEditingController(text: cat == null ? '' : _decimalText(cat.bowlWeightG));
    _notes = TextEditingController(text: cat?.notes ?? '');
    _sex = cat?.sex.isNotEmpty == true ? cat!.sex : 'unknown';
    _birthDate = cat?.birthDate;
  }

  @override
  void dispose() {
    _name.dispose();
    _breed.dispose();
    _color.dispose();
    _microchip.dispose();
    _bowlWeight.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 1),
      firstDate: DateTime(now.year - 30),
      lastDate: now,
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final birthDate = _birthDate == null ? null : DateFormat('yyyy-MM-dd').format(_birthDate!);
      final bowlWeight = double.parse(_bowlWeight.text.replaceAll(',', '.'));
      final result = widget.cat == null
          ? await widget.api.createCat(
              name: _name.text.trim(),
              sex: _sex,
              breed: _breed.text.trim(),
              color: _color.text.trim(),
              microchip: _microchip.text.trim(),
              birthDate: birthDate,
              bowlWeightG: bowlWeight,
              notes: _notes.text.trim(),
            )
          : await widget.api.updateCat(
              id: widget.cat!.id,
              name: _name.text.trim(),
              sex: _sex,
              breed: _breed.text.trim(),
              color: _color.text.trim(),
              microchip: _microchip.text.trim(),
              birthDate: birthDate,
              bowlWeightG: bowlWeight,
              notes: _notes.text.trim(),
            );
      if (mounted) Navigator.of(context).pop(result);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar: $error')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final birthLabel = _birthDate == null ? 'Opcional' : DateFormat('dd/MM/yyyy').format(_birthDate!);
    return Scaffold(
      appBar: AppBar(title: Text(widget.cat == null ? 'Nuevo gato' : 'Editar ${widget.cat!.name}')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nombre', border: OutlineInputBorder(), prefixIcon: Icon(Icons.pets)),
              validator: (value) => value == null || value.trim().isEmpty ? 'Escribe el nombre' : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _sex,
              decoration: const InputDecoration(labelText: 'Sexo', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'female', child: Text('Hembra')),
                DropdownMenuItem(value: 'male', child: Text('Macho')),
                DropdownMenuItem(value: 'unknown', child: Text('No especificado')),
              ],
              onChanged: (value) => setState(() => _sex = value ?? 'unknown'),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _breed,
              decoration: const InputDecoration(labelText: 'Raza o patrón (opcional)', hintText: 'Tabby, criollo...', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _color,
              decoration: const InputDecoration(labelText: 'Color (opcional)', hintText: 'Negra, gris...', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _microchip,
              decoration: const InputDecoration(labelText: 'Microchip o identificación (opcional)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cake_outlined),
              title: const Text('Fecha de nacimiento'),
              subtitle: Text(birthLabel),
              trailing: TextButton(onPressed: _pickBirthDate, child: const Text('Elegir')),
            ),
            const Divider(),
            TextFormField(
              controller: _bowlWeight,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Peso del plato vacío (gramos)',
                helperText: 'Ejemplo: 113 o 114. Se usa para calcular la comida real.',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.scale_outlined),
              ),
              validator: (value) {
                final parsed = double.tryParse((value ?? '').replaceAll(',', '.'));
                if (parsed == null || parsed < 0) return 'Ingresa un peso válido en gramos';
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Notas (opcional)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Guardando...' : 'Guardar gato'),
            ),
          ],
        ),
      ),
    );
  }
}
