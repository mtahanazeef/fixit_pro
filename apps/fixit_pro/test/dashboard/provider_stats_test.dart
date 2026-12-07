import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/core/bookings/booking.dart';
import 'package:fixit_pro/core/bookings/booking_status.dart';
import 'package:fixit_pro/core/bookings/provider_stats.dart';
import 'package:fixit_pro/core/discovery/provider_listing.dart';
import 'package:fixit_pro/core/provider_profile/provider_profile.dart';

Booking _b(BookingStatus status, {int? price, DateTime? completedAt}) => Booking(
      bookingId: 'b${status.name}${price ?? 0}',
      customerId: 'c1',
      providerId: 'p1',
      status: status,
      quotedPrice: price,
      completedAt: completedAt,
    );

void main() {
  final now = DateTime(2026, 12, 15, 12);

  test('no bookings means all zeros', () {
    final stats = ProviderStats.from(const [], now);
    expect(stats.newRequests, 0);
    expect(stats.totalEarnings, 0);
    expect(stats.monthEarnings, 0);
  });

  test('every status is counted in the right bucket', () {
    final stats = ProviderStats.from([
      _b(BookingStatus.requested),
      _b(BookingStatus.requested, price: 1),
      _b(BookingStatus.accepted),
      _b(BookingStatus.quotationSent, price: 500),
      _b(BookingStatus.confirmed, price: 500),
      _b(BookingStatus.inProgress, price: 500),
      _b(BookingStatus.rejected),
      _b(BookingStatus.cancelled),
    ], now);
    expect(stats.newRequests, 2);
    expect(stats.awaitingCustomer, 2);
    expect(stats.upcoming, 1);
    expect(stats.inProgress, 1);
    expect(stats.completed, 0);
    expect(stats.totalEarnings, 0); // only completed jobs earn
  });

  test('earnings come from completed jobs only; the month uses completedAt', () {
    final stats = ProviderStats.from([
      _b(BookingStatus.completed, price: 2500, completedAt: DateTime(2026, 12, 3)),
      _b(BookingStatus.completed, price: 1000, completedAt: DateTime(2026, 11, 28)),
      _b(BookingStatus.completed, price: 700), // no time: counts in total only
      _b(BookingStatus.completed), // no price: counts as a job, adds 0
    ], now);
    expect(stats.completed, 4);
    expect(stats.totalEarnings, 4200);
    expect(stats.monthEarnings, 2500);
  });

  test('a booking reads completedAt', () {
    final b = Booking.fromMap('b1', {
      'status': 'completed',
      'completedAt': Timestamp.fromDate(DateTime(2026, 12, 3)),
    });
    expect(b.completedAt, DateTime(2026, 12, 3));
    expect(Booking.fromMap('b2', {}).completedAt, isNull);
  });

  test('provider profile reads totalEarnings and isAvailable', () {
    final p = ProviderProfile.fromMap('p1', {'totalEarnings': 4200, 'isAvailable': false});
    expect(p.totalEarnings, 4200);
    expect(p.isAvailable, isFalse);
  });

  test('missing or odd isAvailable means available', () {
    expect(ProviderProfile.fromMap('p1', {}).isAvailable, isTrue);
    expect(ProviderProfile.fromMap('p1', {'isAvailable': 'no'}).isAvailable, isTrue);
    expect(ProviderListing.fromMap('p1', {}).isAvailable, isTrue);
    expect(ProviderListing.fromMap('p1', {'isAvailable': false}).isAvailable, isFalse);
  });
}
