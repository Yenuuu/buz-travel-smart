// Purpose: Tests active-trip freshness rules used to decide whether buses appear live.
const assert = require("node:assert/strict");
const test = require("node:test");

const {
  ACTIVE_TRIP_GRACE_MS,
  freshActiveTripWhere,
} = require("../../src/utils/tripFreshness");

test("fresh active trip filter requires active journeys only", () => {
  const where = freshActiveTripWhere({ busId: "bus-1" });

  assert.equal(where.busId, "bus-1");
  assert.equal(where.isActive, true);
  assert.equal(Array.isArray(where.OR), true);
  assert.equal(where.OR.length, 2);
});

test("active trip grace period is long enough for same-day journeys", () => {
  assert.equal(ACTIVE_TRIP_GRACE_MS, 12 * 60 * 60 * 1000);
});
