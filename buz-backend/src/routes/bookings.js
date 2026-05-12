const express = require('express');
const { body, query, validationResult } = require('express-validator');
const prisma = require('../utils/prisma');
const { verifyToken } = require('../middleware/auth');

const router = express.Router();

// All booking routes require passenger authentication
router.use(verifyToken);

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
// GET /api/bookings/search
// Search for buses enabling seat booking that serve the destination stop
// ─────────────────────────────────────────────────────────────────────────────
router.get('/search', [
  query('date').isISO8601().withMessage('Valid date is required'),
  query('toStopId').notEmpty().withMessage('toStopId is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(400).json({ errors: errors.array() });

  const { toStopId, date } = req.query;

  try {
    const buses = await prisma.bus.findMany({
      where: {
        status: 'APPROVED',
        seatBookingEnabled: true,
        route: {
          stops: {
            some: { id: toStopId },
          },
        },
      },
      include: {
        route: {
          include: {
            stops: {
              where: { sequence: 1 },
              take: 1,
            },
          },
        },
      },
    });

    const results = buses.map(bus => {
      let timeSlots = [];
      try {
        timeSlots = bus.timeSlots ? JSON.parse(bus.timeSlots) : [];
      } catch (e) {
        timeSlots = [];
      }
      const firstStop = bus.route.stops[0];
      return {
        busId: bus.id,
        plateNumber: bus.plateNumber,
        type: bus.type,
        routeNumber: bus.route.routeNumber,
        routeName: bus.route.name,
        firstStopId: firstStop?.id,
        firstStopName: firstStop?.name,
        timeSlots,
      };
    });

    res.json(results);
  } catch (err) {
    console.error('[GET /api/bookings/search]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/bookings/seats/:busId
// Returns available and booked seats for a bus on a specific date and time slot
// ─────────────────────────────────────────────────────────────────────────────
router.get('/seats/:busId', [
  query('date').isISO8601().withMessage('Valid date is required'),
  query('timeSlot').notEmpty().withMessage('timeSlot is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(400).json({ errors: errors.array() });

  const { busId } = req.params;
  const { date, timeSlot } = req.query;

  try {
    const bus = await prisma.bus.findUnique({
      where: { id: busId },
    });

    if (!bus) return res.status(404).json({ error: 'Bus not found' });
    if (!bus.seatPlanJson) return res.json([]);

    let seatPlan = [];
    try {
      seatPlan = JSON.parse(bus.seatPlanJson); // Assumed array of strings e.g. ["1","2","3"...] or objects {label: "1"}
    } catch (e) {
      return res.json([]);
    }

    const allSeats = normalizeSeatPlan(seatPlan);

    // Get paid bookings
    const parsedDate = new Date(date);
    // Use start and end of day to match the same date exactly disregarding time
    const startOfDay = new Date(parsedDate);
    startOfDay.setHours(0, 0, 0, 0);
    const endOfDay = new Date(parsedDate);
    endOfDay.setHours(23, 59, 59, 999);

    const paidBookings = await prisma.seatBooking.findMany({
      where: {
        busId,
        timeSlot,
        travelDate: {
          gte: startOfDay,
          lte: endOfDay,
        },
        paymentStatus: 'PAID',
      },
      select: { seatNumber: true },
    });

    const bookedSeatNumbers = new Set(paidBookings.map(b => b.seatNumber));

    const result = allSeats.map(seatLabel => ({
      seatNumber: seatLabel,
      status: bookedSeatNumbers.has(seatLabel) ? 'BOOKED' : 'AVAILABLE',
    }));

    res.json(result);
  } catch (err) {
    console.error('[GET /api/bookings/seats/:busId]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/bookings/reserve
// Creates a PENDING seat booking (validates fromStop is sequence 1)
// ─────────────────────────────────────────────────────────────────────────────
router.post('/reserve', [
  body('busId').notEmpty().withMessage('busId is required'),
  body('seatNumber').notEmpty().withMessage('seatNumber is required'),
  body('travelDate').isISO8601().withMessage('Valid travelDate is required'),
  body('timeSlot').notEmpty().withMessage('timeSlot is required'),
  body('fromStopId').notEmpty().withMessage('fromStopId is required'),
  body('toStopId').notEmpty().withMessage('toStopId is required'),
], async (req, res) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) return res.status(400).json({ errors: errors.array() });

  const { busId, seatNumber, travelDate, timeSlot, fromStopId, toStopId } = req.body;
  const userId = req.user.userId;

  try {
    const bus = await prisma.bus.findUnique({
      where: { id: busId },
      include: {
        route: {
          include: {
            stops: {
              orderBy: { sequence: 'asc' },
            },
          },
        },
      },
    });

    if (!bus) return res.status(404).json({ error: 'Bus not found' });

    const fromStop = bus.route.stops.find((stop) => stop.id === fromStopId);
    const toStop = bus.route.stops.find((stop) => stop.id === toStopId);
    if (!fromStop || !toStop) {
      return res.status(400).json({
        error: 'Selected stops are not on this bus route',
      });
    }
    if (fromStop.sequence >= toStop.sequence) {
      return res.status(400).json({
        error: 'Destination must be after the boarding stop',
      });
    }

    const parsedDate = new Date(travelDate);
    const startOfDay = new Date(parsedDate);
    startOfDay.setHours(0, 0, 0, 0);
    const endOfDay = new Date(parsedDate);
    endOfDay.setHours(23, 59, 59, 999);

    // Check availability
    const existing = await prisma.seatBooking.findFirst({
      where: {
        busId,
        seatNumber,
        timeSlot,
        travelDate: { gte: startOfDay, lte: endOfDay },
        paymentStatus: 'PAID',
      },
    });

    if (existing) {
      return res.status(409).json({ error: 'Seat is already booked' });
    }

    // Create PENDING booking
    const booking = await prisma.seatBooking.create({
      data: {
        userId,
        busId,
        seatNumber,
        travelDate: parsedDate,
        timeSlot,
        fromStopId,
        toStopId,
        paymentStatus: 'PENDING',
      },
    });

    res.status(201).json({ bookingId: booking.id });
  } catch (err) {
    console.error('[POST /api/bookings/reserve]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/bookings/pay/:bookingId
// Dummy payment execution
// ─────────────────────────────────────────────────────────────────────────────
router.post('/pay/:bookingId', async (req, res) => {
  const { bookingId } = req.params;
  const userId = req.user.userId;

  try {
    const booking = await prisma.seatBooking.findFirst({
      where: { id: bookingId, userId },
    });

    if (!booking) return res.status(404).json({ error: 'Booking not found' });
    if (booking.paymentStatus === 'PAID') {
      return res.status(400).json({ error: 'Booking is already paid' });
    }

    // Mark as PAID
    await prisma.seatBooking.update({
      where: { id: bookingId },
      data: { paymentStatus: 'PAID' },
    });

    // Generate random confirmation number
    const rand = Math.floor(Math.random() * 100000000).toString().padStart(8, '0');
    
    res.json({
      success: true,
      confirmationNumber: `BUZ-${rand}`,
    });
  } catch (err) {
    console.error('[POST /api/bookings/pay]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/bookings/my-bookings
// Returns users upcoming and past bookings
// ─────────────────────────────────────────────────────────────────────────────
router.get('/my-bookings', async (req, res) => {
  const userId = req.user.userId;

  try {
    const bookings = await prisma.seatBooking.findMany({
      where: { userId, paymentStatus: 'PAID' },
      orderBy: { travelDate: 'desc' },
      include: {
        bus: {
          include: { route: true },
        },
      },
    });

    // Enrich stops
    const enriched = await Promise.all(bookings.map(async (b) => {
      const fromStop = await prisma.stop.findUnique({ where: { id: b.fromStopId } });
      const toStop = await prisma.stop.findUnique({ where: { id: b.toStopId } });

      return {
        ...b,
        fromStop: { name: fromStop?.name || 'Unknown' },
        toStop: { name: toStop?.name || 'Unknown' },
      };
    }));

    res.json(enriched);
  } catch (err) {
    console.error('[GET /api/bookings/my-bookings]', err.message);
    res.status(500).json({ error: 'Internal server error' });
  }
});

module.exports = router;
