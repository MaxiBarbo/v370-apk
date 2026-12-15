import 'package:flutter/material.dart';

typedef InquiryContactEdit = Future<void> Function(
  int id,
  String name,
  String phone,
  String? email,
);

Future<bool> confirmWebInquiryDelete(BuildContext context, bool english) async {
  final error = Theme.of(context).colorScheme.error;
  return await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(english ? 'Delete inquiry?' : '¿Eliminar consulta?'),
          content: Text(
            english
                ? 'It will disappear from this device. A registered customer will not be deleted.'
                : 'Se quitará de la bandeja de este dispositivo. No se eliminará ningún cliente registrado.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(english ? 'Cancel' : 'Cancelar'),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: error),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(english ? 'Delete' : 'Eliminar'),
            ),
          ],
        ),
      ) ??
      false;
}

class InquiryContactDialog extends StatefulWidget {
  const InquiryContactDialog({
    super.key,
    required this.row,
    required this.english,
  });
  final Map<String, Object?> row;
  final bool english;
  @override
  State<InquiryContactDialog> createState() => _InquiryContactDialogState();
}

class _InquiryContactDialogState extends State<InquiryContactDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.row['nombre'] as String?,
  );
  late final _phone = TextEditingController(
    text: widget.row['telefono'] as String?,
  );
  late final _email = TextEditingController(
    text: widget.row['correo'] as String?,
  );
  String tr(String es, String en) => widget.english ? en : es;
  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(tr('Editar datos de contacto', 'Edit contact details')),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tr(
              'Se corrigen los datos de esta consulta, sin modificar el mensaje original ni la ficha de un cliente ya registrado.',
              'Corrections apply to this inquiry, not the original message or an existing customer record.',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _name,
            decoration: InputDecoration(labelText: tr('Nombre', 'Name')),
            validator: (v) => (v ?? '').trim().isEmpty
                ? tr('Ingresá el nombre.', 'Enter a name.')
                : null,
          ),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: tr('Teléfono o WhatsApp', 'Phone or WhatsApp'),
            ),
            validator: (v) =>
                RegExp(
                  r'^\+?[0-9]{6,15}$',
                ).hasMatch((v ?? '').trim().replaceAll(RegExp(r'[\s().-]'), ''))
                ? null
                : tr('Ingresá un teléfono válido.', 'Enter a valid phone.'),
          ),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: tr('Correo electrónico', 'Email'),
            ),
            validator: (v) {
              final s = (v ?? '').trim();
              return s.isEmpty ||
                      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(s)
                  ? null
                  : tr('Ingresá un correo válido.', 'Enter a valid email.');
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Cancelar', 'Cancel')),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, <String, Object?>{
              'nombre': _name.text.trim(),
              'telefono': _phone.text.trim(),
              'correo': _email.text.trim().isEmpty ? null : _email.text.trim(),
            });
          }
        },
        child: Text(tr('Guardar', 'Save')),
      ),
    ],
  );
}
