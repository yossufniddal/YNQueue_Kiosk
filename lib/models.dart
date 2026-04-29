class KioskService {
  final int serviceId;
  final String code;
  final String nameEn;
  final String? nameAr;
  final String? description;
  final int displayOrder;
  final int queueSize;

  KioskService({
    required this.serviceId,
    required this.code,
    required this.nameEn,
    this.nameAr,
    this.description,
    required this.displayOrder,
    required this.queueSize,
  });

  factory KioskService.fromJson(Map<String, dynamic> json) => KioskService(
    serviceId: json['service_id'] as int,
    code: json['code'] as String,
    nameEn: json['name_en'] as String,
    nameAr: json['name_ar'] as String?,
    description: json['description'] as String?,
    displayOrder: json['display_order'] as int,
    queueSize: (json['queue_size'] as num).toInt(),
  );
}

class IssuedTicket {
  final int ticketId;
  final String ticketNumber;
  final int serviceId;
  final String serviceCode;
  final String serviceNameEn;
  final String? serviceNameAr;
  final int queuePosition; // 1-based
  final int queueSize;
  final DateTime issuedAt;

  IssuedTicket({
    required this.ticketId,
    required this.ticketNumber,
    required this.serviceId,
    required this.serviceCode,
    required this.serviceNameEn,
    this.serviceNameAr,
    required this.queuePosition,
    required this.queueSize,
    required this.issuedAt,
  });

  factory IssuedTicket.fromJson(Map<String, dynamic> json) => IssuedTicket(
    ticketId: (json['ticket_id'] as num).toInt(),
    ticketNumber: json['ticket_number'] as String,
    serviceId: json['service_id'] as int,
    serviceCode: json['service_code'] as String,
    serviceNameEn: json['service_name_en'] as String,
    serviceNameAr: json['service_name_ar'] as String?,
    queuePosition: (json['queue_position'] as num).toInt(),
    queueSize: (json['queue_size'] as num).toInt(),
    issuedAt: DateTime.parse(json['issued_at'] as String),
  );
}
