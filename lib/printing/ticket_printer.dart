import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:image/image.dart' as img;

import '../models.dart';
import '../settings.dart';

String _fmtDateTime(DateTime dt) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)}  ${two(dt.hour)}:${two(dt.minute)}';
}

// ESC/POS default code page (CP437) only covers ASCII + a few box-drawing
// chars. Any character outside that throws an "Invalid argument" from
// gen.text(). Replace common typographic characters with ASCII equivalents
// and strip anything remaining outside the printable ASCII range.
const Map<String, String> _asciiReplacements = {
  '—': '-',   // em-dash
  '–': '-',   // en-dash
  '−': '-',   // minus sign
  '‘': "'",   // left single quote
  '’': "'",   // right single quote / apostrophe
  '“': '"',   // left double quote
  '”': '"',   // right double quote
  '…': '...', // ellipsis
  ' ': ' ',   // non-breaking space
  '•': '*',   // bullet
};

String _asciiSafe(String input) {
  var out = input;
  _asciiReplacements.forEach((from, to) {
    out = out.replaceAll(from, to);
  });
  // Replace any remaining non-printable / non-ASCII char with '?'.
  return out.replaceAllMapped(RegExp(r'[^\x20-\x7E\n\r\t]'), (_) => '?');
}

class PrinterException implements Exception {
  final String message;
  PrinterException(this.message);
  @override
  String toString() => 'PrinterException: $message';
}

class TicketPrinter {
  final KioskSettings settings;
  TicketPrinter(this.settings);

  PaperSize get _paperSize =>
      settings.paperWidthMm == 58 ? PaperSize.mm58 : PaperSize.mm80;

  // Cached across prints — these are the slowest things in the build path.
  static CapabilityProfile? _profileCache;
  static String? _logoCacheKey;     // "<path>|<paperMm>|<mtimeMs>"
  static img.Image? _logoCache;

  Future<CapabilityProfile> _profile() async {
    return _profileCache ??= await CapabilityProfile.load();
  }

  /// Build the ESC/POS byte stream for a freshly issued ticket and send it
  /// to the configured network printer.
  Future<void> printTicket(IssuedTicket ticket) async {
    final bytes = await _buildTicketBytes(ticket);
    await _send(bytes);
  }

  /// Print a sample ticket (no DB call) — wired up to the "Test print"
  /// button on the settings page.
  Future<void> printTest() async {
    final sample = IssuedTicket(
      ticketId: 0,
      ticketNumber: 'A001',
      serviceId: 0,
      serviceCode: 'A',
      serviceNameEn: 'Test Service',
      serviceNameAr: 'خدمة اختبار',
      queuePosition: 1,
      queueSize: 1,
      issuedAt: DateTime.now(),
    );
    await printTicket(sample);
  }

  Future<List<int>> _buildTicketBytes(IssuedTicket t) async {
    final profile = await _profile();
    final gen = Generator(_paperSize, profile);
    final out = <int>[];

    out.addAll(gen.reset());
    out.addAll(gen.setStyles(const PosStyles(align: PosAlign.center)));

    // 1) Logo
    if (settings.logoPath != null) {
      final logoBytes = await _loadLogoForPrint(settings.logoPath!);
      if (logoBytes != null) {
        out.addAll(gen.image(logoBytes));
        out.addAll(gen.feed(1));
      }
    }

    // 2) Heading — bold but normal size (not doubled)
    if (settings.headingText.trim().isNotEmpty) {
      out.addAll(gen.text(
        _asciiSafe(settings.headingText),
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
        ),
      ));
      out.addAll(gen.feed(1));
    }

    // 3) Service name
    out.addAll(gen.text(
      _asciiSafe(t.serviceNameEn),
      styles: const PosStyles(align: PosAlign.center),
    ));
    out.addAll(gen.feed(1));

    // 4) BIG ticket number — largest text the printer supports
    out.addAll(gen.text(
      _asciiSafe(t.ticketNumber),
      styles: const PosStyles(
        align: PosAlign.center,
        bold: true,
        height: PosTextSize.size6,
        width: PosTextSize.size6,
      ),
    ));
    out.addAll(gen.feed(1));

    // 5) Queue position
    if (settings.showQueueCount) {
      out.addAll(gen.text(
        _asciiSafe('You are number ${t.queuePosition} in queue'),
        styles: const PosStyles(align: PosAlign.center),
      ));
      out.addAll(gen.text(
        _asciiSafe(
            '${t.queueSize} ticket${t.queueSize == 1 ? '' : 's'} waiting'),
        styles: const PosStyles(align: PosAlign.center),
      ));
      out.addAll(gen.feed(1));
    }

    // 6) Date/time
    out.addAll(gen.text(
      _fmtDateTime(t.issuedAt.toLocal()),
      styles: const PosStyles(align: PosAlign.center),
    ));

    // 7) Optional footer
    final footer = settings.footerText;
    if (footer != null && footer.trim().isNotEmpty) {
      out.addAll(gen.feed(1));
      out.addAll(gen.text(
        _asciiSafe(footer),
        styles: const PosStyles(align: PosAlign.center),
      ));
    }

    out.addAll(gen.feed(2));
    out.addAll(gen.cut());
    return out;
  }

  Future<img.Image?> _loadLogoForPrint(String path) async {
    try {
      final f = File(path);
      if (!await f.exists()) return null;

      // Cache key includes the file path, paper width, and mtime so picking
      // a new logo (or replacing the file) automatically invalidates.
      final stat = await f.stat();
      final key =
          '$path|${settings.paperWidthMm}|${stat.modified.millisecondsSinceEpoch}';
      if (_logoCacheKey == key && _logoCache != null) return _logoCache;

      final raw = await f.readAsBytes();
      var decoded = img.decodeImage(raw);
      if (decoded == null) return null;

      // Width budget for the logo (ESC/POS dot count for the paper width).
      // 58mm ≈ 384 dots, 80mm ≈ 512 dots. Constrain to 70% of that.
      final maxDots = settings.paperWidthMm == 58 ? 270 : 360;
      if (decoded.width > maxDots) {
        decoded = img.copyResize(decoded, width: maxDots);
      }
      decoded = img.grayscale(decoded);

      _logoCache = decoded;
      _logoCacheKey = key;
      return decoded;
    } catch (_) {
      return null;
    }
  }

  Future<void> _send(List<int> bytes) async {
    Socket? socket;
    try {
      socket = await Socket.connect(
        settings.printerHost,
        settings.printerPort,
        timeout: const Duration(seconds: 3),
      );
      // Disable Nagle's algorithm — small ESC/POS bursts shouldn't be batched
      // with a 40ms pause waiting for more bytes.
      socket.setOption(SocketOption.tcpNoDelay, true);
      socket.add(Uint8List.fromList(bytes));
      await socket.flush();
      // Brief tail wait so the printer's buffer has time to drain before close.
      await Future<void>.delayed(const Duration(milliseconds: 80));
    } on SocketException catch (e) {
      throw PrinterException(
        'Could not reach printer at ${settings.printerHost}:${settings.printerPort} — ${e.message}',
      );
    } catch (e) {
      throw PrinterException('Print failed: $e');
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
    }
  }
}
