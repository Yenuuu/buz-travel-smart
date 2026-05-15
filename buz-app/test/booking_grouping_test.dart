// Purpose: Tests Flutter booking grouping so multi-seat reservations display as one booking.
import 'package:buz_app/utils/booking_grouping.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('groups multi-seat bookings by backend bookingGroupId', () {
    final grouped = groupPassengerBookings([
      {
        'id': 'b1',
        'bookingGroupId': 'g1',
        'seatNumber': '2B',
        'travelDate': '2026-05-15T00:00:00.000Z',
      },
      {
        'id': 'b2',
        'bookingGroupId': 'g1',
        'seatNumber': '1A',
        'travelDate': '2026-05-15T00:00:00.000Z',
      },
    ]);

    expect(grouped, hasLength(1));
    expect(grouped.single['ticketCount'], 2);
    expect(grouped.single['bookingIds'], ['b1', 'b2']);
    expect(grouped.single['seatNumbers'], ['1A', '2B']);
  });

  test('groups legacy seat rows from the same checkout window', () {
    final grouped = groupPassengerBookings([
      {
        'id': 'legacy-1',
        'busId': 'bus-1',
        'seatNumber': '1A',
        'travelDate': '2026-05-15T00:00:00.000Z',
        'timeSlot': '06:00',
        'fromStopId': 'from',
        'toStopId': 'to',
        'createdAt': '2026-05-14T10:00:02.000Z',
      },
      {
        'id': 'legacy-2',
        'busId': 'bus-1',
        'seatNumber': '1B',
        'travelDate': '2026-05-15T00:00:00.000Z',
        'timeSlot': '06:00',
        'fromStopId': 'from',
        'toStopId': 'to',
        'createdAt': '2026-05-14T10:00:07.000Z',
      },
    ]);

    expect(grouped, hasLength(1));
    expect(grouped.single['ticketCount'], 2);
    expect(grouped.single['seatNumbers'], ['1A', '1B']);
  });

  test('uses backend calendar date before timezone-sensitive timestamp', () {
    final date = bookingCalendarDate({
      'travelDate': '2026-05-13T18:30:00.000Z',
      'travelDateOnly': '2026-05-14',
    });

    expect(date, DateTime(2026, 5, 14));
  });

  test('combines booking calendar date and time slot', () {
    final startTime = bookingStartDateTime({
      'travelDateOnly': '2026-05-14',
      'timeSlot': '14:00',
    });

    expect(startTime, DateTime(2026, 5, 14, 14));
    expect(startTime!.isBefore(DateTime(2026, 5, 14, 22, 20)), isTrue);
  });
}
