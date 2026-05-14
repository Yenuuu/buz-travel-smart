const MAX_TICKETS_PER_RESERVATION = 5;
const BOOKING_WINDOW_DAYS = 3;

function bookingWindow(now = new Date()) {
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const end = new Date(start);
  end.setDate(end.getDate() + BOOKING_WINDOW_DAYS);
  end.setHours(23, 59, 59, 999);
  return { start, end };
}

function dateRangeForBooking(date) {
  const parsedDate = new Date(date);
  const startOfDay = new Date(parsedDate);
  startOfDay.setHours(0, 0, 0, 0);
  const endOfDay = new Date(parsedDate);
  endOfDay.setHours(23, 59, 59, 999);
  return { parsedDate, startOfDay, endOfDay };
}

function validateBookingDate(date, now = new Date()) {
  const { parsedDate, startOfDay, endOfDay } = dateRangeForBooking(date);
  if (Number.isNaN(parsedDate.getTime())) {
    return { error: 'Valid booking date is required' };
  }

  const window = bookingWindow(now);
  if (endOfDay < window.start || startOfDay > window.end) {
    return { error: 'Booking date must be from today to 3 days ahead' };
  }

  return { parsedDate, startOfDay, endOfDay };
}

function normalizeRequestedSeats(body) {
  if (Array.isArray(body.seatNumbers)) {
    return body.seatNumbers
      .map((seat) => seat.toString().trim())
      .filter(Boolean);
  }
  if (body.seatNumber)
    return [body.seatNumber.toString().trim()].filter(Boolean);
  return [];
}

function normalizeSeatPlan(plan) {
  const seats = Array.isArray(plan) ? plan : plan?.seats;
  if (!Array.isArray(seats)) return [];

  return seats
    .flat(Infinity)
    .map((seat) => {
      if (typeof seat === 'string') return seat;
      if (seat && typeof seat === 'object') {
        return seat.label ?? seat.seatNumber ?? seat.number ?? seat.name;
      }
      return null;
    })
    .filter((seat) => typeof seat === 'string' && seat.trim().length > 0)
    .map((seat) => seat.trim());
}

function validateTicketSelection(seatNumbers, ticketCount) {
  if (
    seatNumbers.length < 1 ||
    seatNumbers.length > MAX_TICKETS_PER_RESERVATION ||
    ticketCount !== seatNumbers.length
  ) {
    return { error: 'You can reserve 1 to 5 tickets only.' };
  }

  return { ok: true };
}

function calculateFare(fareRecord, busType) {
  if (!fareRecord) return 0;
  return fareRecord.basePrice + (busType === 'AC' ? fareRecord.acSurcharge : 0);
}

module.exports = {
  MAX_TICKETS_PER_RESERVATION,
  BOOKING_WINDOW_DAYS,
  bookingWindow,
  dateRangeForBooking,
  validateBookingDate,
  normalizeRequestedSeats,
  normalizeSeatPlan,
  validateTicketSelection,
  calculateFare,
};
