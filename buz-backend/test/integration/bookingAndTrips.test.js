// Purpose: Tests stop search, booking, payment, driver bookings, and trip lifecycle integration flows.
process.env.NODE_ENV = "test";

const assert = require("node:assert/strict");
const test = require("node:test");
const argon2 = require("argon2");

const prisma = require("../../src/utils/prisma");
const { server } = require("../../server");

let baseUrl;
let prefix;
const created = {
  users: [],
  routes: [],
  stops: [],
  fares: [],
  buses: [],
  devices: [],
  drivers: [],
  assignments: [],
  bookings: [],
  trips: [],
};

function sriLankaDateIso(daysFromToday = 0) {
  const date = new Date(Date.now() + daysFromToday * 24 * 60 * 60 * 1000);
  const sriLankaTime = new Date(date.getTime() + 5.5 * 60 * 60 * 1000);
  return sriLankaTime.toISOString().slice(0, 10);
}

function tomorrowIso() {
  return sriLankaDateIso(1);
}

function todayIso() {
  return sriLankaDateIso();
}

async function request(path, options = {}) {
  const response = await fetch(`${baseUrl}${path}`, {
    ...options,
    headers: {
      "content-type": "application/json",
      ...(options.headers || {}),
    },
  });
  const text = await response.text();
  const data = text ? JSON.parse(text) : null;
  return { response, data };
}

async function expectJson(path, options = {}) {
  const { response, data } = await request(path, options);
  if (!response.ok) {
    throw new Error(`${path} ${response.status}: ${JSON.stringify(data)}`);
  }
  return data;
}

async function authHeader(email, password) {
  const login = await expectJson("/api/auth/login", {
    method: "POST",
    body: JSON.stringify({ email, password }),
  });
  return { authorization: `Bearer ${login.token}` };
}

test.before(async () => {
  await new Promise((resolve) => {
    server.listen(0, "127.0.0.1", resolve);
  });
  const address = server.address();
  baseUrl = `http://${address.address}:${address.port}`;

  prefix = `T${Date.now()}`;

  const owner = await prisma.user.create({
    data: {
      name: `${prefix} Owner`,
      email: `${prefix.toLowerCase()}-owner@buz.test`,
      phone: "0700000001",
      role: "BUS_OWNER",
      passwordHash: await argon2.hash("owner1234"),
    },
  });
  const passenger = await prisma.user.create({
    data: {
      name: `${prefix} Passenger`,
      email: `${prefix.toLowerCase()}-passenger@buz.test`,
      phone: "0700000002",
      role: "PASSENGER",
      passwordHash: await argon2.hash("pass1234"),
    },
  });
  created.users.push(owner.id, passenger.id);

  const route = await prisma.route.create({
    data: {
      routeNumber: prefix,
      name: `${prefix} Colombo Fort to Kottawa`,
      description: "Integration test route",
    },
  });
  created.routes.push(route.id);

  const stopA = await prisma.stop.create({
    data: {
      routeId: route.id,
      name: `${prefix} Fort`,
      sequence: 1,
      latitude: 6.9344,
      longitude: 79.8428,
    },
  });
  const stopB = await prisma.stop.create({
    data: {
      routeId: route.id,
      name: `${prefix} Kottawa`,
      sequence: 2,
      latitude: 6.8412,
      longitude: 79.9654,
    },
  });
  created.stops.push(stopA.id, stopB.id);

  const fare = await prisma.fare.create({
    data: {
      routeId: route.id,
      fromStopId: stopA.id,
      toStopId: stopB.id,
      basePrice: 100,
      acSurcharge: 20,
    },
  });
  created.fares.push(fare.id);

  const bus = await prisma.bus.create({
    data: {
      busOwnerId: owner.id,
      plateNumber: `${prefix}-BUS`,
      type: "AC",
      routeId: route.id,
      seatBookingEnabled: true,
      seatPlanJson: JSON.stringify([
        ["1A", "1B"],
        ["2A", "2B"],
        ["3A", "3B"],
      ]),
      timeSlots: JSON.stringify(["06:00", "09:00"]),
      status: "APPROVED",
    },
  });
  created.buses.push(bus.id);

  const busDevice = await prisma.busDevice.create({
    data: {
      busId: bus.id,
      passwordHash: await argon2.hash("bus123"),
    },
  });
  created.devices.push(busDevice.id);

  const driver = await prisma.driver.create({
    data: {
      busOwnerId: owner.id,
      name: `${prefix} Driver`,
      nicNumber: `${prefix}-NIC`,
      nicImageUrl: "data:image/png;base64,test",
      nicBackImageUrl: "data:image/png;base64,test",
      licenseImageUrl: "data:image/png;base64,test",
      licenseBackImageUrl: "data:image/png;base64,test",
      pinHash: await argon2.hash("1234"),
      status: "APPROVED",
    },
  });
  created.drivers.push(driver.id);

  const assignment = await prisma.busDriverAssignment.create({
    data: { busId: bus.id, driverId: driver.id },
  });
  created.assignments.push(assignment.id);

  global.fixture = { owner, passenger, route, stopA, stopB, fare, bus, driver };
});

test.after(async () => {
  await prisma.seatBooking.deleteMany({
    where: { id: { in: created.bookings } },
  });
  await prisma.tripSession.deleteMany({ where: { id: { in: created.trips } } });
  await prisma.busDriverAssignment.deleteMany({
    where: { id: { in: created.assignments } },
  });
  await prisma.busDevice.deleteMany({ where: { id: { in: created.devices } } });
  await prisma.driver.deleteMany({ where: { id: { in: created.drivers } } });
  await prisma.bus.deleteMany({ where: { id: { in: created.buses } } });
  await prisma.fare.deleteMany({ where: { id: { in: created.fares } } });
  await prisma.stop.deleteMany({ where: { id: { in: created.stops } } });
  await prisma.route.deleteMany({ where: { id: { in: created.routes } } });
  await prisma.user.deleteMany({ where: { id: { in: created.users } } });
  await prisma.$disconnect();

  await new Promise((resolve) => server.close(resolve));
});

test("search stops and booking search return configured route data", async () => {
  const { stopB, bus } = global.fixture;
  const stops = await expectJson("/api/search/stops");
  assert.ok(stops.some((stop) => stop.id === stopB.id));

  const auth = await authHeader(global.fixture.passenger.email, "pass1234");
  const results = await expectJson(
    `/api/bookings/search?date=${tomorrowIso()}&toStopId=${stopB.id}`,
    { headers: auth },
  );

  const found = results.find((item) => item.busId === bus.id);
  assert.equal(found.plateNumber, bus.plateNumber);
  assert.equal(found.fare, 120);
  assert.deepEqual(found.timeSlots, ["06:00", "09:00"]);
});

test("seat reservation enforces quantity limits and groups multi-seat bookings", async () => {
  const { passenger, bus, stopA, stopB } = global.fixture;
  const auth = await authHeader(passenger.email, "pass1234");

  const invalid = await request("/api/bookings/reserve", {
    method: "POST",
    headers: auth,
    body: JSON.stringify({
      busId: bus.id,
      seatNumbers: ["1A", "1B", "2A", "2B", "3A", "3B"],
      ticketCount: 6,
      travelDate: todayIso(),
      timeSlot: "06:00",
      fromStopId: stopA.id,
      toStopId: stopB.id,
    }),
  });
  assert.equal(invalid.response.status, 400);
  assert.equal(
    invalid.data.error ?? invalid.data.errors?.[0]?.msg,
    "You can reserve 1 to 5 tickets only.",
  );

  const reserve = await expectJson("/api/bookings/reserve", {
    method: "POST",
    headers: auth,
    body: JSON.stringify({
      busId: bus.id,
      seatNumbers: ["1A", "1B"],
      ticketCount: 2,
      travelDate: tomorrowIso(),
      timeSlot: "06:00",
      fromStopId: stopA.id,
      toStopId: stopB.id,
    }),
  });
  created.bookings.push(...reserve.bookingIds);

  assert.equal(reserve.ticketCount, 2);
  assert.equal(typeof reserve.bookingGroupId, "string");

  const duplicate = await request("/api/bookings/reserve", {
    method: "POST",
    headers: auth,
    body: JSON.stringify({
      busId: bus.id,
      seatNumbers: ["1A"],
      ticketCount: 1,
      travelDate: tomorrowIso(),
      timeSlot: "06:00",
      fromStopId: stopA.id,
      toStopId: stopB.id,
    }),
  });
  assert.equal(duplicate.response.status, 409);

  for (const bookingId of reserve.bookingIds) {
    await expectJson(`/api/bookings/pay/${bookingId}`, {
      method: "POST",
      headers: auth,
    });
  }

  const myBookings = await expectJson("/api/bookings/my-bookings", {
    headers: auth,
  });
  const createdRows = myBookings.filter((booking) =>
    reserve.bookingIds.includes(booking.id),
  );
  assert.equal(createdRows.length, 2);
  assert.deepEqual(
    [...new Set(createdRows.map((booking) => booking.bookingGroupId))],
    [reserve.bookingGroupId],
  );
  assert.deepEqual(
    [...new Set(createdRows.map((booking) => booking.travelDateOnly))],
    [tomorrowIso()],
  );
});

test("driver bookings API returns seat layout rows in configured order", async () => {
  const { passenger, bus, driver, stopA, stopB } = global.fixture;
  const auth = await authHeader(passenger.email, "pass1234");

  const reserve = await expectJson("/api/bookings/reserve", {
    method: "POST",
    headers: auth,
    body: JSON.stringify({
      busId: bus.id,
      seatNumbers: ["2A"],
      ticketCount: 1,
      travelDate: todayIso(),
      timeSlot: "09:00",
      fromStopId: stopA.id,
      toStopId: stopB.id,
    }),
  });
  created.bookings.push(...reserve.bookingIds);
  await expectJson(`/api/bookings/pay/${reserve.bookingId}`, {
    method: "POST",
    headers: auth,
  });

  const trip = await expectJson("/api/trips/start", {
    method: "POST",
    body: JSON.stringify({ busId: bus.id, driverId: driver.id }),
  });
  created.trips.push(trip.tripSessionId);

  const busLogin = await expectJson("/api/driver/bus-login", {
    method: "POST",
    body: JSON.stringify({ busId: bus.plateNumber, password: "bus123" }),
  });
  const driverBookings = await expectJson(
    `/api/driver/trips/${trip.tripSessionId}/bookings`,
    {
      headers: {
        "x-bus-session-token": busLogin.busSessionToken,
        "x-driver-id": driver.id,
      },
    },
  );

  assert.deepEqual(driverBookings.seatLayoutRows, [
    ["1A", "1B"],
    ["2A", "2B"],
    ["3A", "3B"],
  ]);
  assert.ok(
    driverBookings.bookings.some((booking) => booking.seatNumber === "2A"),
  );

  await expectJson("/api/trips/end", {
    method: "POST",
    body: JSON.stringify({ tripSessionId: trip.tripSessionId }),
  });
});

test("journey start reuses one active trip for the same bus and driver", async () => {
  const { bus, driver } = global.fixture;

  const first = await expectJson("/api/trips/start", {
    method: "POST",
    body: JSON.stringify({ busId: bus.id, driverId: driver.id }),
  });
  created.trips.push(first.tripSessionId);

  const second = await expectJson("/api/trips/start", {
    method: "POST",
    body: JSON.stringify({ busId: bus.id, driverId: driver.id }),
  });

  assert.equal(second.tripSessionId, first.tripSessionId);
  assert.equal(second.alreadyActive, true);

  const active = await expectJson("/api/trips/active");
  assert.ok(active.some((trip) => trip.tripSessionId === first.tripSessionId));

  await expectJson("/api/trips/end", {
    method: "POST",
    body: JSON.stringify({ tripSessionId: first.tripSessionId }),
  });
});
