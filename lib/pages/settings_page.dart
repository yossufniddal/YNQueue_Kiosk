import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../printing/ticket_printer.dart';
import '../settings.dart';

class SettingsPage extends StatefulWidget {
  final KioskSettings settings;
  const SettingsPage({super.key, required this.settings});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _backendCtrl;
  late final TextEditingController _printerHostCtrl;
  late final TextEditingController _printerPortCtrl;
  late final TextEditingController _headingCtrl;
  late final TextEditingController _footerCtrl;
  late final TextEditingController _pinCtrl;
  late int _paperWidth;
  late bool _showQueueCount;
  String? _logoPath;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.settings;
    _backendCtrl = TextEditingController(text: s.backendUrl);
    _printerHostCtrl = TextEditingController(text: s.printerHost);
    _printerPortCtrl = TextEditingController(text: s.printerPort.toString());
    _headingCtrl = TextEditingController(text: s.headingText);
    _footerCtrl = TextEditingController(text: s.footerText ?? '');
    _pinCtrl = TextEditingController(text: s.adminPin);
    _paperWidth = s.paperWidthMm;
    _showQueueCount = s.showQueueCount;
    _logoPath = s.logoPath;
  }

  @override
  void dispose() {
    _backendCtrl.dispose();
    _printerHostCtrl.dispose();
    _printerPortCtrl.dispose();
    _headingCtrl.dispose();
    _footerCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final picker = ImagePicker();
    final img = await picker.pickImage(source: ImageSource.gallery);
    if (img == null) return;
    // Copy into the app documents folder so it survives across runs.
    final dir = await getApplicationDocumentsDirectory();
    final dest = File(
        '${dir.path}/kiosk_logo${img.path.substring(img.path.lastIndexOf('.'))}');
    await File(img.path).copy(dest.path);
    setState(() => _logoPath = dest.path);
  }

  void _clearLogo() {
    setState(() => _logoPath = null);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final port = int.tryParse(_printerPortCtrl.text.trim()) ?? 9100;
      widget.settings
        ..backendUrl = _backendCtrl.text.trim()
        ..printerHost = _printerHostCtrl.text.trim()
        ..printerPort = port
        ..paperWidthMm = _paperWidth
        ..headingText = _headingCtrl.text.trim()
        ..footerText =
            _footerCtrl.text.trim().isEmpty ? null : _footerCtrl.text.trim()
        ..logoPath = _logoPath
        ..showQueueCount = _showQueueCount
        ..adminPin = _pinCtrl.text.trim().isEmpty ? '1234' : _pinCtrl.text.trim();
      await widget.settings.save();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _testPrint() async {
    // Persist a snapshot first so the printer uses what's on screen.
    final port = int.tryParse(_printerPortCtrl.text.trim()) ?? 9100;
    final snapshot = KioskSettings(
      backendUrl: _backendCtrl.text.trim(),
      printerHost: _printerHostCtrl.text.trim(),
      printerPort: port,
      paperWidthMm: _paperWidth,
      headingText: _headingCtrl.text.trim(),
      logoPath: _logoPath,
      showQueueCount: _showQueueCount,
      footerText:
          _footerCtrl.text.trim().isEmpty ? null : _footerCtrl.text.trim(),
      adminPin: _pinCtrl.text.trim(),
    );
    final messenger = ScaffoldMessenger.of(context);
    try {
      await TicketPrinter(snapshot).printTest();
      messenger.showSnackBar(
        const SnackBar(content: Text('Test ticket sent to printer')),
      );
    } on PrinterException catch (e) {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text(e.message),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text(e.toString()),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: Colors.white,
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            )
          else
            TextButton(
              onPressed: _save,
              child: const Text('Save', style: TextStyle(fontSize: 16)),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _section('Backend'),
          _field(
            label: 'API base URL',
            controller: _backendCtrl,
            hint: 'http://192.168.1.195:8000',
            keyboard: TextInputType.url,
          ),

          const SizedBox(height: 24),
          _section('Thermal Printer'),
          _field(
            label: 'Printer host (IP)',
            controller: _printerHostCtrl,
            hint: '192.168.1.50',
            keyboard: TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          _field(
            label: 'Printer port',
            controller: _printerPortCtrl,
            hint: '9100',
            keyboard: TextInputType.number,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _paperWidth,
            items: const [
              DropdownMenuItem(value: 58, child: Text('58 mm')),
              DropdownMenuItem(value: 80, child: Text('80 mm')),
            ],
            onChanged: (v) => setState(() => _paperWidth = v ?? 80),
            decoration: const InputDecoration(
              labelText: 'Paper width',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _testPrint,
            icon: const Icon(Icons.print_outlined),
            label: const Text('Test print'),
          ),

          const SizedBox(height: 24),
          _section('Ticket layout'),
          _field(
            label: 'Heading text',
            controller: _headingCtrl,
            hint: 'Welcome — Take your number',
            maxLines: 2,
          ),
          const SizedBox(height: 12),
          _field(
            label: 'Footer text (optional)',
            controller: _footerCtrl,
            hint: 'Thank you for your visit',
            maxLines: 2,
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: _showQueueCount,
            onChanged: (v) => setState(() => _showQueueCount = v),
            title: const Text('Show queue position'),
            subtitle: const Text('"You are number N in queue"'),
            contentPadding: EdgeInsets.zero,
          ),

          const SizedBox(height: 12),
          const Text('Logo',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.black12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                if (_logoPath != null && File(_logoPath!).existsSync())
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.file(
                      File(_logoPath!),
                      height: 110,
                      fit: BoxFit.contain,
                    ),
                  )
                else
                  Container(
                    height: 110,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.black12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('No logo set',
                        style: TextStyle(color: Colors.black38)),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickLogo,
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('Pick image'),
                      ),
                    ),
                    if (_logoPath != null) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _clearLogo,
                        icon: const Icon(Icons.close),
                        label: const Text('Clear'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          _section('Security'),
          _field(
            label: 'Admin PIN',
            controller: _pinCtrl,
            hint: '1234',
            keyboard: TextInputType.number,
            obscure: true,
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: Colors.black54,
          ),
        ),
      );

  Widget _field({
    required String label,
    required TextEditingController controller,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboard,
    bool obscure = false,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboard,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }
}
