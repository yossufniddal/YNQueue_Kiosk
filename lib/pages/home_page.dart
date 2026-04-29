import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../printing/ticket_printer.dart';
import '../settings.dart';
import 'settings_page.dart';

class HomePage extends StatefulWidget {
  final KioskSettings settings;
  const HomePage({super.key, required this.settings});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late KioskApi _api;
  Future<List<KioskService>>? _servicesFuture;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _api = KioskApi(widget.settings.backendUrl);
    _refresh();
  }

  void _refresh() {
    setState(() {
      _api = KioskApi(widget.settings.backendUrl);
      _servicesFuture = _api.listServices();
    });
  }

  Future<void> _onTapService(KioskService s) async {
    if (_busy) return;
    setState(() => _busy = true);

    final messenger = ScaffoldMessenger.of(context);
    final overlay = _showOverlay('Issuing ticket…');

    try {
      final ticket = await _api.issueTicket(s.code);
      overlay.update('Printing…');
      final printer = TicketPrinter(widget.settings);
      await printer.printTicket(ticket);
      overlay.dismiss();
      if (!mounted) return;
      await _showSuccess(ticket);
      _refresh();
    } catch (e) {
      overlay.dismiss();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(_humanError(e)),
          backgroundColor: Colors.red.shade700,
          duration: const Duration(seconds: 4),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _humanError(Object e) {
    if (e is ApiException) return 'API: ${e.message}';
    if (e is PrinterException) return 'Printer: ${e.message}';
    return e.toString();
  }

  _OverlayHandle _showOverlay(String message) {
    final entry = OverlayEntry(builder: (_) => _ProgressOverlay(message));
    Overlay.of(context).insert(entry);
    return _OverlayHandle(entry);
  }

  Future<void> _showSuccess(IssuedTicket t) async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SuccessDialog(ticket: t),
    );
  }

  Future<void> _openSettings() async {
    final pin = await _askPin();
    if (pin == null) return;
    if (pin != widget.settings.adminPin) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Wrong PIN')),
      );
      return;
    }
    if (!mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SettingsPage(settings: widget.settings),
      ),
    );
    if (changed == true) _refresh();
  }

  Future<String?> _askPin() async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Admin PIN'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'Enter PIN'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.settings.headingText,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _openSettings,
                    icon: const Icon(Icons.settings_outlined),
                    iconSize: 28,
                    tooltip: 'Settings',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Tap a service to take your number',
                  style: TextStyle(fontSize: 16, color: Colors.black54),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Services grid
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  final f = _api.listServices();
                  setState(() => _servicesFuture = f);
                  await f;
                },
                child: FutureBuilder<List<KioskService>>(
                  future: _servicesFuture,
                  builder: (ctx, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snap.hasError) {
                      return _ErrorBox(
                        message: snap.error.toString(),
                        onRetry: _refresh,
                      );
                    }
                    final services = snap.data ?? [];
                    if (services.isEmpty) {
                      return const Center(child: Text('No active services'));
                    }
                    return GridView.count(
                      crossAxisCount: services.length <= 4 ? 2 : 3,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: 1.4,
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: services
                          .map((s) => _ServiceCard(
                                service: s,
                                disabled: _busy,
                                onTap: () => _onTapService(s),
                              ))
                          .toList(),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuccessDialog extends StatefulWidget {
  final IssuedTicket ticket;
  const _SuccessDialog({required this.ticket});

  @override
  State<_SuccessDialog> createState() => _SuccessDialogState();
}

class _SuccessDialogState extends State<_SuccessDialog> {
  static const _autoDismissAfter = Duration(seconds: 3);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_autoDismissAfter, () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, size: 96, color: Color(0xFF10B981)),
            const SizedBox(height: 14),
            const Text(
              'Printed successfully',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 18),
            Text(
              t.ticketNumber,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 84,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              t.serviceNameEn,
              style: const TextStyle(fontSize: 18, color: Colors.black54),
            ),
            const SizedBox(height: 6),
            Text(
              'You are number ${t.queuePosition} in line',
              style: const TextStyle(color: Colors.black45),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: Colors.black,
                ),
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Done', style: TextStyle(fontSize: 18)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final KioskService service;
  final bool disabled;
  final VoidCallback onTap;
  const _ServiceCard({
    required this.service,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 1,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: disabled ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    child: Text(
                      service.code,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 18,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${service.queueSize} waiting',
                    style: const TextStyle(color: Colors.black54),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                service.nameEn,
                style: const TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w700),
              ),
              if (service.nameAr != null) ...[
                const SizedBox(height: 4),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    service.nameAr!,
                    style: const TextStyle(
                        fontSize: 20, color: Colors.black54),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorBox({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 64, color: Colors.black26),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _OverlayHandle {
  final OverlayEntry entry;
  _OverlayHandle(this.entry);
  void update(String message) {
    entry.markNeedsBuild();
    _ProgressOverlay.currentMessage = message;
  }

  void dismiss() {
    try {
      entry.remove();
    } catch (_) {}
  }
}

class _ProgressOverlay extends StatelessWidget {
  static String currentMessage = '';
  final String message;
  const _ProgressOverlay(this.message);

  @override
  Widget build(BuildContext context) {
    final m = currentMessage.isNotEmpty ? currentMessage : message;
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 48,
                  height: 48,
                  child: CircularProgressIndicator(strokeWidth: 4),
                ),
                const SizedBox(height: 16),
                Text(m, style: const TextStyle(fontSize: 16)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
