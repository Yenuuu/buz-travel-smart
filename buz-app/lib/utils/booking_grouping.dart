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
    final aDate = DateTime.tryParse(a['travelDate']?.toString() ?? '');
    final bDate = DateTime.tryParse(b['travelDate']?.toString() ?? '');
    if (aDate == null && bDate == null) return 0;
    if (aDate == null) return 1;
    if (bDate == null) return -1;
    return bDate.compareTo(aDate);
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
    booking['travelDate']?.toString() ?? '',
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
