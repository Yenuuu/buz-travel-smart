// Purpose: Implements stop search, nearest stop, bus search, fare, and availability APIs.
const express = require("express");
const { query, validationResult } = require("express-validator");
const prisma = require("../utils/prisma");
const { haversine } = require("../socket/tracking");
const {
  deactivateStaleTrips,
  freshActiveTripWhere,
} = require("../utils/tripFreshness");

const router = express.Router();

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

function timeToMinutes(value) {
  if (typeof value !== "string") return null;
  const match = value.trim().match(/^(\d{1,2}):(\d{2})$/);
  if (!match) return null;

  const hours = Number(match[1]);
  const minutes = Number(match[2]);
  if (
    !Number.isInteger(hours) ||
    !Number.isInteger(minutes) ||
    hours < 0 ||
    hours > 23 ||
    minutes < 0 ||
    minutes > 59
  ) {
    return null;
  }

  return hours * 60 + minutes;
}

function parseTimeSlots(value) {
  try {
    const slots = value ? JSON.parse(value) : [];
    if (!Array.isArray(slots)) return [];
    return slots
      .map((slot) => String(slot).trim())
      .filter((slot) => timeToMinutes(slot) != null)
      .sort((a, b) => timeToMinutes(a) - timeToMinutes(b));
  } catch (_) {
    return [];
  }
}

function pickDepartureTime(timeSlots, requestedTime) {
  if (timeSlots.length === 0) return null;
  const requestedMinutes = timeToMinutes(requestedTime);
  if (requestedMinutes == null) return timeSlots[0];

  return (
    timeSlots.find((slot) => timeToMinutes(slot) >= requestedMinutes) ?? null
  );
}

// GET /api/search/stops
// Returns all stops with id, name, routeId, sequence, latitude, longitude
router.get("/stops", async (req, res) => {
  try {
    const stops = await prisma.stop.findMany({
      orderBy: [{ routeId: "asc" }, { sequence: "asc" }],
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
    console.error("[GET /api/search/stops]", err.message);
    res.status(500).json({ error: "Internal server error" });
  }
});

// GET /api/search/nearest-stop?lat=X&lng=X
// Returns the stop closest to the given coordinates
router.get(
  "/nearest-stop",
  [
    query("lat").isFloat().withMessage("lat must be a float"),
    query("lng").isFloat().withMessage("lng must be a float"),
  ],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const userLat = parseFloat(req.query.lat);
    const userLng = parseFloat(req.query.lng);

    try {
      const stops = await prisma.stop.findMany({
        select: { id: true, name: true, latitude: true, longitude: true },
      });

      if (stops.length === 0) {
        return res.status(404).json({ error: "No stops found" });
      }

      let nearest = null;
      let minDistance = Infinity;

      for (const stop of stops) {
        const distMetres = haversine(
          userLat,
          userLng,
          stop.latitude,
          stop.longitude,
        );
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
      console.error("[GET /api/search/nearest-stop]", err.message);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

// GET /api/search/buses?fromStopId=X&toStopId=X
// Returns APPROVED buses on routes where both stops exist with fromStop.sequence < toStop.sequence
// Includes active trip session, fare, and seat availability
router.get(
  "/buses",
  [
    query("fromStopId").notEmpty().withMessage("fromStopId is required"),
    query("toStopId").notEmpty().withMessage("toStopId is required"),
    query("time")
      .optional()
      .matches(/^\d{1,2}:\d{2}$/)
      .withMessage("time must be HH:mm"),
  ],
  async (req, res) => {
    const errors = validationResult(req);
    if (!errors.isEmpty())
      return res.status(422).json({ errors: errors.array() });

    const { fromStopId, toStopId, time } = req.query;

    try {
      await deactivateStaleTrips();

      // Fetch both stops to verify they exist and get their sequences + routeIds
      const [fromStop, toStop] = await Promise.all([
        prisma.stop.findUnique({ where: { id: fromStopId } }),
        prisma.stop.findUnique({ where: { id: toStopId } }),
      ]);

      if (!fromStop)
        return res.status(404).json({ error: "fromStop not found" });
      if (!toStop) return res.status(404).json({ error: "toStop not found" });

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
        routePairs.map((pair) => [pair.fromStop.routeId, pair]),
      );

      // Find all APPROVED buses on that route
      const buses = await prisma.bus.findMany({
        where: { routeId: { in: routeIds }, status: "APPROVED" },
        include: {
          route: { select: { routeNumber: true, name: true } },
          tripSessions: {
            where: freshActiveTripWhere(),
            orderBy: { startedAt: "desc" },
            take: 1,
          },
        },
      });

      // Get today's date range for seat booking count
      const todayStart = new Date();
      todayStart.setHours(0, 0, 0, 0);
      const todayEnd = new Date();
      todayEnd.setHours(23, 59, 59, 999);

      const result = await Promise.all(
        buses.map(async (bus) => {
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

          if (!fareRecord) return null;

          // Calculate fare
          const fare =
            fareRecord.basePrice +
            (bus.type === "AC" ? fareRecord.acSurcharge : 0);

          // Seat availability
          let estimatedSeatsLeft = null;
          let seatDisclaimerRequired = false;
          if (bus.seatBookingEnabled) {
            seatDisclaimerRequired = true;
            const paidBookingsCount = await prisma.seatBooking.count({
              where: {
                busId: bus.id,
                paymentStatus: "PAID",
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

          const timeSlots = parseTimeSlots(bus.timeSlots);
          const departureTime = pickDepartureTime(timeSlots, time);
          if (time && !activeTrip && departureTime == null) return null;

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
            routeId: bus.routeId,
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
            timeSlots,
          };
        }),
      );

      res.json(result.filter(Boolean));
    } catch (err) {
      console.error("[GET /api/search/buses]", err.message);
      res.status(500).json({ error: "Internal server error" });
    }
  },
);

module.exports = router;
