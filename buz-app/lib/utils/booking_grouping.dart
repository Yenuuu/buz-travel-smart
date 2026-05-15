// Purpose: Groups multi-seat bookings so passengers see one reservation instead of duplicate tickets.
List<Map<String, dynamic>> groupPassengerBookings(List<dynamic> bookings) {
  final grouped = <String, Map<String, dynamic>>{};

  for (final item in bookings) {
    if (item is! Map) continue;
    final booking = Map<String, dynamic>.from(item);
    final key = bookingGroupKey(booking);
    final seatNumber = booking['seatNumber']?.toString();

    final existing = grouped[key];
    if (existing == null) {
      grouped[key] = {
        ...booking,
        'bookingIds': [booking['id']],
        'seatNumbers': [
          if (seatNumber != null && seatNumber.trim().isNotEmpty) seatNumber,
        ],
        'ticketCount': 1,
      };
      continue;
    }

    final bookingIds = existing['bookingIds'];
    if (bookingIds is List) {
      bookingIds.add(booking['id']);
    }

    final seatNumbers = existing['seatNumbers'];
    if (seatNumbers is List) {
      if (seatNumber != null &&
          seatNumber.trim().isNotEmpty &&
          !seatNumbers.contains(seatNumber)) {
        seatNumbers.add(seatNumber);
        seatNumbers.sort(compareSeatNumbers);
      }
      existing['ticketCount'] = seatNumbers.length;
    } else {
      existing['ticketCount'] = (existing['ticketCount'] as int? ?? 1) + 1;
    }
  }

  final values = grouped.values.toList();
  values.sort((a, b) {
    final aDateTime = bookingStartDateTime(a) ?? bookingCalendarDate(a);
    final bDateTime = bookingStartDateTime(b) ?? bookingCalendarDate(b);
    if (aDateTime == null && bDateTime == null) return 0;
    if (aDateTime == null) return 1;
    if (bDateTime == null) return -1;
    return bDateTime.compareTo(aDateTime);
  });
  return values;
}

String bookingGroupKey(Map<String, dynamic> booking) {
  final groupId = booking['bookingGroupId']?.toString().trim();
  if (groupId != null && groupId.isNotEmpty) {
    return 'group:$groupId';
  }

  final createdAt = DateTime.tryParse(booking['createdAt']?.toString() ?? '');
  final createdBucket = createdAt == null
      ? booking['id']?.toString() ?? ''
      : DateTime(
          createdAt.year,
          createdAt.month,
          createdAt.day,
          createdAt.hour,
          createdAt.minute,
          (createdAt.second ~/ 10) * 10,
        ).toIso8601String();

  return [
    'legacy',
    booking['busId']?.toString() ?? booking['bus']?['id']?.toString() ?? '',
    booking['travelDateOnly']?.toString() ??
        booking['travelDate']?.toString() ??
        '',
    booking['timeSlot']?.toString() ?? '',
    booking['fromStopId']?.toString() ?? '',
    booking['toStopId']?.toString() ?? '',
    createdBucket,
  ].join('|');
}

int compareSeatNumbers(dynamic a, dynamic b) {
  final left = a.toString();
  final right = b.toString();
  final leftMatch = RegExp(r'^(\d+)(.*)$').firstMatch(left);
  final rightMatch = RegExp(r'^(\d+)(.*)$').firstMatch(right);

  if (leftMatch != null && rightMatch != null) {
    final leftNumber = int.tryParse(leftMatch.group(1) ?? '') ?? 0;
    final rightNumber = int.tryParse(rightMatch.group(1) ?? '') ?? 0;
    if (leftNumber != rightNumber) return leftNumber.compareTo(rightNumber);
    return (leftMatch.group(2) ?? '').compareTo(rightMatch.group(2) ?? '');
  }

  return left.compareTo(right);
}

DateTime? bookingCalendarDate(Map booking) {
  final dateOnly = booking['travelDateOnly']?.toString().trim();
  if (dateOnly != null && dateOnly.isNotEmpty) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateOnly);
    if (match != null) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
    }
  }

  final parsed = DateTime.tryParse(booking['travelDate']?.toString() ?? '');
  if (parsed == null) return null;
  final local = parsed.toLocal();
  return DateTime(local.year, local.month, local.day);
}

DateTime? bookingStartDateTime(Map booking) {
  final date = bookingCalendarDate(booking);
  if (date == null) return null;

  final timeSlot = booking['timeSlot']?.toString().trim();
  if (timeSlot == null || timeSlot.isEmpty) return date;

  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(timeSlot);
  if (match == null) return date;

  final hour = int.tryParse(match.group(1)!);
  final minute = int.tryParse(match.group(2)!);
  if (hour == null || minute == null || hour > 23 || minute > 59) return date;

  return DateTime(date.year, date.month, date.day, hour, minute);
}
