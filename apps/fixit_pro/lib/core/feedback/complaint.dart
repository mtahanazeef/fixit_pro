import 'package:cloud_firestore/cloud_firestore.dart';

/// Why someone reports a booking. `wire` is what the backend expects.
enum ComplaintReason {
  noShow('no_show', 'Did not show up'),
  poorQuality('poor_quality', 'Poor quality of work'),
  overcharged('overcharged', 'Overcharged or price changed'),
  rudeBehavior('rude_behavior', 'Rude behaviour'),
  safety('safety', 'Safety concern'),
  other('other', 'Something else');

  const ComplaintReason(this.wire, this.label);

  final String wire;
  final String label;

  static ComplaintReason? tryParse(Object? value) {
    for (final reason in values) {
      if (reason.wire == value) return reason;
    }
    return null;
  }
}

const complaintDescriptionMin = 10;
const complaintDescriptionMax = 500;

/// A report about a booking, from `complaints/{bookingId}_{reporterId}`.
class Complaint {
  const Complaint({
    required this.id,
    required this.bookingId,
    this.reporterId = '',
    this.reporterRole = '',
    this.againstId = '',
    this.reason,
    this.description = '',
    this.status = 'open',
    this.resolution,
    this.createdAt,
  });

  final String id;
  final String bookingId;
  final String reporterId;

  /// `customer` or `provider`.
  final String reporterRole;
  final String againstId;
  final ComplaintReason? reason;
  final String description;

  /// `open`, `resolved` or `dismissed`.
  final String status;
  final String? resolution;
  final DateTime? createdAt;

  bool get isOpen => status == 'open';

  String get statusLabel => switch (status) {
        'resolved' => 'Resolved',
        'dismissed' => 'Dismissed',
        _ => 'Open',
      };

  /// Tolerant of missing or wrongly typed fields.
  factory Complaint.fromMap(String id, Map<String, dynamic> data) {
    String text(String key) {
      final value = data[key];
      return value is String ? value.trim() : '';
    }

    final created = data['createdAt'];
    final resolution = text('resolution');
    return Complaint(
      id: id,
      bookingId: text('bookingId'),
      reporterId: text('reporterId'),
      reporterRole: text('reporterRole'),
      againstId: text('againstId'),
      reason: ComplaintReason.tryParse(data['reason']),
      description: text('description'),
      status: text('status').isEmpty ? 'open' : text('status'),
      resolution: resolution.isEmpty ? null : resolution,
      createdAt: created is Timestamp ? created.toDate() : null,
    );
  }
}
