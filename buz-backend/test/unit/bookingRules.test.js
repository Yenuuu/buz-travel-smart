// Purpose: Tests booking validation helpers such as ticket limits, dates, fares, and seat parsing.
const assert = require("node:assert/strict");
const test = require("node:test");

const {
  calculateFare,
  formatDateOnly,
  normalizeRequestedSeats,
  normalizeSeatPlan,
  parseCalendarDate,
  validateBookingDate,
  validateTicketSelection,
} = require("../../src/utils/bookingRules");

test("ticket selection allows only 1 to 5 matching seats", () => {
  assert.deepEqual(validateTicketSelection(["1A"], 1), { ok: true });
  assert.deepEqual(validateTicketSelection(["1A", "1B", "2A", "2B", "3A"], 5), {
    ok: true,
  });

  assert.equal(
    validateTicketSelection([], 0).error,
    "You can reserve 1 to 5 tickets only.",
  );
  assert.equal(
    validateTicketSelection(["1A", "1B", "2A", "2B", "3A", "3B"], 6).error,
    "You can reserve 1 to 5 tickets only.",
  );
  assert.equal(
    validateTicketSelection(["1A", "1B"], 1).error,
    "You can reserve 1 to 5 tickets only.",
  );
});

test("booking date accepts today through 3 days ahead only", () => {
  const fixedNow = new Date("2026-05-14T10:00:00.000Z");

  assert.equal(validateBookingDate("2026-05-14", fixedNow).error, undefined);
  assert.equal(validateBookingDate("2026-05-17", fixedNow).error, undefined);
  assert.equal(
    validateBookingDate("2026-05-18", fixedNow).error,
    "Booking date must be from today to 3 days ahead",
  );
  assert.equal(
    validateBookingDate("2026-05-13", fixedNow).error,
    "Booking date must be from today to 3 days ahead",
  );
  assert.equal(
    validateBookingDate("not-a-date", fixedNow).error,
    "Valid booking date is required",
  );
});

test("booking dates stay as Sri Lanka calendar dates", () => {
  const parsed = parseCalendarDate("2026-05-14T00:00:00.000");
  assert.equal(parsed.getFullYear(), 2026);
  assert.equal(parsed.getMonth(), 4);
  assert.equal(parsed.getDate(), 14);

  assert.equal(
    formatDateOnly(new Date("2026-05-13T18:30:00.000Z")),
    "2026-05-14",
  );
});

test("seat normalizers support current and legacy payload shapes", () => {
  assert.deepEqual(
    normalizeRequestedSeats({ seatNumbers: [" 1A ", "", "1B"] }),
    ["1A", "1B"],
  );
  assert.deepEqual(normalizeRequestedSeats({ seatNumber: " 2A " }), ["2A"]);

  assert.deepEqual(
    normalizeSeatPlan([
      ["1A", { label: "1B" }],
      [{ seatNumber: "2A" }, { number: "2B" }, { name: "3A" }],
      ["", null],
    ]),
    ["1A", "1B", "2A", "2B", "3A"],
  );
});

test("fare calculation applies AC surcharge only for AC buses", () => {
  const fare = { basePrice: 100, acSurcharge: 25 };

  assert.equal(calculateFare(fare, "AC"), 125);
  assert.equal(calculateFare(fare, "NON_AC"), 100);
  assert.equal(calculateFare(null, "AC"), 0);
});
