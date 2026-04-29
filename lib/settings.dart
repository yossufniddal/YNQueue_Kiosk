import 'package:shared_preferences/shared_preferences.dart';

/// Persistent kiosk configuration. Everything the user can customize lives
/// here; the home screen, ticket layout, and printer all read from this.
class KioskSettings {
  String backendUrl;
  String printerHost;
  int printerPort;
  int paperWidthMm;       // 58 or 80
  String headingText;
  String? logoPath;       // local file path on device
  bool showQueueCount;
  String? footerText;
  String adminPin;        // pin to enter Settings screen

  KioskSettings({
    required this.backendUrl,
    required this.printerHost,
    required this.printerPort,
    required this.paperWidthMm,
    required this.headingText,
    this.logoPath,
    required this.showQueueCount,
    this.footerText,
    required this.adminPin,
  });

  static const _kBackend = 'kiosk.backend_url';
  static const _kPrinterHost = 'kiosk.printer_host';
  static const _kPrinterPort = 'kiosk.printer_port';
  static const _kPaperWidth = 'kiosk.paper_width_mm';
  static const _kHeading = 'kiosk.heading_text';
  static const _kLogoPath = 'kiosk.logo_path';
  static const _kShowQueue = 'kiosk.show_queue_count';
  static const _kFooter = 'kiosk.footer_text';
  static const _kAdminPin = 'kiosk.admin_pin';

  static Future<KioskSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return KioskSettings(
      backendUrl: p.getString(_kBackend) ?? 'http://192.168.1.195:8000',
      printerHost: p.getString(_kPrinterHost) ?? '192.168.1.50',
      printerPort: p.getInt(_kPrinterPort) ?? 9100,
      paperWidthMm: p.getInt(_kPaperWidth) ?? 80,
      headingText: p.getString(_kHeading) ?? 'Welcome - Take your number',
      logoPath: p.getString(_kLogoPath),
      showQueueCount: p.getBool(_kShowQueue) ?? true,
      footerText: p.getString(_kFooter),
      adminPin: p.getString(_kAdminPin) ?? '1234',
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kBackend, backendUrl);
    await p.setString(_kPrinterHost, printerHost);
    await p.setInt(_kPrinterPort, printerPort);
    await p.setInt(_kPaperWidth, paperWidthMm);
    await p.setString(_kHeading, headingText);
    if (logoPath == null) {
      await p.remove(_kLogoPath);
    } else {
      await p.setString(_kLogoPath, logoPath!);
    }
    await p.setBool(_kShowQueue, showQueueCount);
    if (footerText == null || footerText!.isEmpty) {
      await p.remove(_kFooter);
    } else {
      await p.setString(_kFooter, footerText!);
    }
    await p.setString(_kAdminPin, adminPin);
  }
}
