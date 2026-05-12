const express = require('express');
const { query, validationResult } = require('express-validator');
const prisma = require('../utils/prisma');
const { haversine } = require('../socket/tracking');

const router = express.Router();
const ACTIVE_TRIP_GRACE_MS = 90 * 1000;

function activeTripCutoff() {
  return new Date(Date.now() - ACTIVE_TRIP_GRACE_MS);
}

function freshActiveTripWhere() {
  const cutoff = activeTripCutoff();
  return {
    isActive: true,
    OR: [
      { lastLocationAt: { gte: cutoff } },
      { lastLocationAt: null, startedAt: { gte: cutoff } },
    ],
  };
}

async function deactivateStaleTrips() {
  const cutoff = activeTripCutoff();
  await prisma.tripSession.updateMany({
    where: {
      isActive: true,
      OR: [
        { lastLocationAt: { lt: cutoff } },
        { lastLocationAt: null, startedAt: { lt: cutoff } },
      ],
    },
    data: { isActive: false, endedAt: new Date() },
  });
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

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/search/stops
// Returns all stops with id, name, routeId, sequence, latitude, longitude
// ─────────────────────────────────────────────────────────────────────────────
router.get('/stops', async (req, res) => {
  try {
    const stops = await prisma.stop.findMany({
      orderBy: [{ routeId: 'asc' }, { sequence: 'asc' }],
      select: {
        id: true,
        name: true,
        routeId: true,
        sequence: true,
        latitude: true,
        longitude: true,
      },
    });
    res.json(stops);
  } catch (err) {
    console.error('[GET /api/search/stops]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/search/nearest-stop?lat=X&lng=X
// Returns the stop closest to the given coordinates
// ─────────────────────────────────────────────────────────────────────────────
router.get('/nearest-stop', [
  query('lat').isFloat().withMessage('lat must be a float'),
  query('lng').isFloat().withMessage('lng must be a float'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const userLat = parseFloat(req.query.lat);
  const userLng = parseFloat(req.query.lng);

  try {
    const stops = await prisma.stop.findMany({
      select: { id: true, name: true, latitude: true, longitude: true },
    });

    if (stops.length === 0) {
      return res.status(404).json({ error: 'No stops found' });
    }

    let nearest = null;
    let minDistance = Infinity;

    for (const stop of stops) {
      const distMetres = haversine(userLat, userLng, stop.latitude, stop.longitude);
      if (distMetres < minDistance) {
        minDistance = distMetres;
        nearest = stop;
      }
    }

    res.json({
      stopId: nearest.id,
      name: nearest.name,
      distanceMetres: Math.round(minDistance),
    });
  } catch (err) {
    console.error('[GET /api/search/nearest-stop]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/search/buses?fromStopId=X&toStopId=X
// Returns APPROVED buses on routes where both stops exist with fromStop.sequence < toStop.sequence
// Includes active trip session, fare, and seat availability
// ─────────────────────────────────────────────────────────────────────────────
router.get('/buses', [
  query('fromStopId').notEmpty().withMessage('fromStopId is required'),
  query('toStopId').notEmpty().withMessage('toStopId is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(422).json({ errors: errors.array() });

  const { fromStopId, toStopId } = req.query;

  try {
    await deactivateStaleTrips();

    // Fetch both stops to verify they exist and get their sequences + routeIds
    const [fromStop, toStop] = await Promise.all([
      prisma.stop.findUnique({ where: { id: fromStopId } }),
      prisma.stop.findUnique({ where: { id: toStopId } }),
    ]);

    if (!fromStop) return res.status(404).json({ error: 'fromStop not found' });
    if (!toStop)   return res.status(404).json({ error: 'toStop not found' });

    // A public stop name can exist on multiple routes. Resolve by name so
    // users can select "Colombo Fort" once and still search all matching routes.
    const [fromCandidates, toCandidates] = await Promise.all([
      prisma.stop.findMany({ where: { name: fromStop.name } }),
      prisma.stop.findMany({ where: { name: toStop.name } }),
    ]);

    const routePairs = [];
    for (const fromCandidate of fromCandidates) {
      for (const toCandidate of toCandidates) {
        if (
          fromCandidate.routeId === toCandidate.routeId &&
          fromCandidate.sequence < toCandidate.sequence
        ) {
          routePairs.push({ fromStop: fromCandidate, toStop: toCandidate });
        }
      }
    }

    if (routePairs.length === 0) {
      return res.json([]);
    }

    const routeIds = routePairs.map((pair) => pair.fromStop.routeId);
    const pairByRouteId = new Map(
      routePairs.map((pair) => [pair.fromStop.routeId, pair])
    );

    // Find all APPROVED buses on that route
    const buses = await prisma.bus.findMany({
      where: { routeId: { in: routeIds }, status: 'APPROVED' },
      include: {
        route: { select: { routeNumber: true, name: true } },
        tripSessions: {
          where: freshActiveTripWhere(),
          orderBy: { startedAt: 'desc' },
          take: 1,
        },
      },
    });

    // Get today's date range for seat booking count
    const todayStart = new Date();
    todayStart.setHours(0, 0, 0, 0);
    const todayEnd = new Date();
    todayEnd.setHours(23, 59, 59, 999);

    const result = await Promise.all(buses.map(async (bus) => {
      const activeTrip = bus.tripSessions?.[0] ?? null;
      const routePair = pairByRouteId.get(bus.routeId);

      // Try to find a fare record for the matching route-specific stop pair.
      const fareRecord = routePair
        ? await prisma.fare.findFirst({
            where: {
              routeId: bus.routeId,
              fromStopId: routePair.fromStop.id,
              toStopId: routePair.toStop.id,
            },
          })
        : null;

      // Calculate fare
      let fare = 0;
      if (fareRecord) {
        fare = fareRecord.basePrice + (bus.type === 'AC' ? fareRecord.acSurcharge : 0);
      }

      // Seat availability
      let estimatedSeatsLeft = null;
      let seatDisclaimerRequired = false;
      if (bus.seatBookingEnabled) {
        seatDisclaimerRequired = true;
        const paidBookingsCount = await prisma.seatBooking.count({
          where: {
            busId: bus.id,
            paymentStatus: 'PAID',
            createdAt: { gte: todayStart, lte: todayEnd },
          },
        });
        // Attempt to get total seats from seatPlanJson
        let totalSeats = 40; // fallback
        try {
          if (bus.seatPlanJson) {
            const plan = JSON.parse(bus.seatPlanJson);
            totalSeats = normalizeSeatPlan(plan).length || totalSeats;
          }
        } catch (_) {}
        estimatedSeatsLeft = Math.max(0, totalSeats - paidBookingsCount);
      }

      // Parse time slots
      let departureTime = null;
      try {
        if (bus.timeSlots) {
          const slots = JSON.parse(bus.timeSlots);
          departureTime = Array.isArray(slots) && slots.length > 0 ? slots[0] : null;
        }
      } catch (_) {}

      return {
        busId: bus.id,
        plateNumber: bus.plateNumber,
        type: bus.type,
        fromStopId: routePair?.fromStop.id ?? fromStopId,
        toStopId: routePair?.toStop.id ?? toStopId,
        fromStopName: routePair?.fromStop.name ?? fromStop.name,
        toStopName: routePair?.toStop.name ?? toStop.name,
        fromStopLat: routePair?.fromStop.latitude ?? fromStop.latitude,
        fromStopLng: routePair?.fromStop.longitude ?? fromStop.longitude,
        toStopLat: routePair?.toStop.latitude ?? toStop.latitude,
        toStopLng: routePair?.toStop.longitude ?? toStop.longitude,
        routeNumber: bus.route.routeNumber,
        routeName: bus.route.name,
        fare,
        tripSessionId: activeTrip?.id ?? null,
        currentLat: activeTrip?.currentLatitude ?? null,
        currentLng: activeTrip?.currentLongitude ?? null,
        currentSpeedKmh: activeTrip?.currentSpeedKmh ?? null,
        estimatedSeatsLeft,
        seatDisclaimerRequired,
        seatBookingEnabled: bus.seatBookingEnabled,
        departureTime,
      };
    }));

    res.json(result);
  } catch (err) {
    console.error('[GET /api/search/buses]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

module.exports = router;
