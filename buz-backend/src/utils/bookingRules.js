// Purpose: Validates booking dates, ticket counts, seat selection, and seat-plan parsing.
const MAX_TICKETS_PER_RESERVATION = 5;
const BOOKING_WINDOW_DAYS = 3;
const BOOKING_TIME_ZONE = "Asia/Colombo";

function parseCalendarDate(date) {
  const match = String(date ?? "").match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (!match) return null;

  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const parsedDate = new Date(year, month - 1, day);

  if (
    parsedDate.getFullYear() !== year ||
    parsedDate.getMonth() !== month - 1 ||
    parsedDate.getDate() !== day
  ) {
    return null;
  }

  return parsedDate;
}

function formatDateOnly(date, timeZone = BOOKING_TIME_ZONE) {
  const parsedDate = date instanceof Date ? date : new Date(date);
  if (Number.isNaN(parsedDate.getTime())) return null;

  const parts = new Intl.DateTimeFormat("en", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(parsedDate);
  const values = Object.fromEntries(
    parts
      .filter((part) => part.type !== "literal")
      .map((part) => [part.type, part.value]),
  );

  return `${values.year}-${values.month}-${values.day}`;
}

function bookingWindow(now = new Date()) {
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const end = new Date(start);
  end.setDate(end.getDate() + BOOKING_WINDOW_DAYS);
  end.setHours(23, 59, 59, 999);
  return { start, end };
}

function dateRangeForBooking(date) {
  const parsedDate = parseCalendarDate(date);
  if (!parsedDate) {
    return {
      parsedDate: new Date(Number.NaN),
      startOfDay: new Date(Number.NaN),
      endOfDay: new Date(Number.NaN),
    };
  }

  const startOfDay = new Date(parsedDate);
  startOfDay.setHours(0, 0, 0, 0);
  const endOfDay = new Date(parsedDate);
  endOfDay.setHours(23, 59, 59, 999);
  return { parsedDate, startOfDay, endOfDay };
}

function validateBookingDate(date, now = new Date()) {
  const { parsedDate, startOfDay, endOfDay } = dateRangeForBooking(date);
  if (Number.isNaN(parsedDate.getTime())) {
    return { error: "Valid booking date is required" };
  }

  const window = bookingWindow(now);
  if (endOfDay < window.start || startOfDay > window.end) {
    return { error: "Booking date must be from today to 3 days ahead" };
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
      if (typeof seat === "string") return seat;
      if (seat && typeof seat === "object") {
        return seat.label ?? seat.seatNumber ?? seat.number ?? seat.name;
      }
      return null;
    })
    .filter((seat) => typeof seat === "string" && seat.trim().length > 0)
    .map((seat) => seat.trim());
}

function validateTicketSelection(seatNumbers, ticketCount) {
  if (
    seatNumbers.length < 1 ||
    seatNumbers.length > MAX_TICKETS_PER_RESERVATION ||
    ticketCount !== seatNumbers.length
  ) {
    return { error: "You can reserve 1 to 5 tickets only." };
  }

  return { ok: true };
}

function calculateFare(fareRecord, busType) {
  if (!fareRecord) return 0;
  return fareRecord.basePrice + (busType === "AC" ? fareRecord.acSurcharge : 0);
}

module.exports = {
  MAX_TICKETS_PER_RESERVATION,
  BOOKING_WINDOW_DAYS,
  BOOKING_TIME_ZONE,
  bookingWindow,
  dateRangeForBooking,
  formatDateOnly,
  parseCalendarDate,
  validateBookingDate,
  normalizeRequestedSeats,
  normalizeSeatPlan,
  validateTicketSelection,
  calculateFare,
};
