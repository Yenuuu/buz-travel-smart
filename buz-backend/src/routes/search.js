const express = require('express');
const { query, validationResult } = require('express-validator');
const { PrismaClient } = require('../../generated/prisma');
const { haversine } = require('../socket/tracking');

const router = express.Router();
const prisma = new PrismaClient();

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
    // Fetch both stops to verify they exist and get their sequences + routeIds
    const [fromStop, toStop] = await Promise.all([
      prisma.stop.findUnique({ where: { id: fromStopId } }),
      prisma.stop.findUnique({ where: { id: toStopId } }),
    ]);

    if (!fromStop) return res.status(404).json({ error: 'fromStop not found' });
    if (!toStop)   return res.status(404).json({ error: 'toStop not found' });

    // Both stops must be on the same route, with fromStop coming before toStop
    if (fromStop.routeId !== toStop.routeId) {
      return res.json([]); // No buses on the same route
    }
    if (fromStop.sequence >= toStop.sequence) {
      return res.status(400).json({ error: 'fromStop must come before toStop in the route sequence' });
    }

    const routeId = fromStop.routeId;

    // Find all APPROVED buses on that route
    const buses = await prisma.bus.findMany({
      where: { routeId, status: 'APPROVED' },
      include: {
        route: { select: { routeNumber: true, name: true } },
        tripSessions: {
          where: { isActive: true },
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

    // Try to find a fare record for this stop pair
    const fareRecord = await prisma.fare.findFirst({
      where: { routeId, fromStopId, toStopId },
    });

    const result = await Promise.all(buses.map(async (bus) => {
      const activeTrip = bus.tripSessions?.[0] ?? null;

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
            status: 'PAID',
            createdAt: { gte: todayStart, lte: todayEnd },
          },
        });
        // Attempt to get total seats from seatPlanJson
        let totalSeats = 40; // fallback
        try {
          if (bus.seatPlanJson) {
            const plan = JSON.parse(bus.seatPlanJson);
            // Support array of seats or { seats: [...] }
            totalSeats = Array.isArray(plan) ? plan.length : (plan.seats?.length ?? totalSeats);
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
